"""Chunk 19: check a real phone's reminder alarms against the saved timetable.

Independent of the app's Dart code: reads the timetable the app saved (over
`adb run-as`, debug builds only), works out the reminders the next 7 days
should have, and compares them with Android's own alarm list (`dumpsys alarm`).

    python -I tool/phone_check.py alarms            # PASS/FAIL, exits 1 on FAIL
    python -I tool/phone_check.py wait-notification 180
                                                    # wait for the app to post a notification
    python -I tool/phone_check.py snapshot MD/chunk20_snapshots.csv
                                                    # chunk 20: log alarms + shown notifications

Needs: adb on PATH or ANDROID_SDK/LOCALAPPDATA, one device (or ADB_SERIAL),
the debug app installed. Python 3.9+, standard library only.
"""
import datetime as dt
import html
import json
import os
import re
import subprocess
import sys
import time

PKG = os.environ.get('FASD_PACKAGE', 'com.example.flutter_catalog')
IST = dt.timezone(dt.timedelta(hours=5, minutes=30))  # campus time (CampusTime)
DEFAULT_LEAD = 10


def adb(*args: str) -> str:
    exe = 'adb'
    local = os.path.join(os.environ.get('LOCALAPPDATA', ''), 'Android', 'Sdk', 'platform-tools', 'adb.exe')
    if os.path.exists(local):
        exe = local
    serial = os.environ.get('ADB_SERIAL')
    cmd = [exe] + (['-s', serial] if serial else []) + list(args)
    return subprocess.run(cmd, capture_output=True, text=True, encoding='utf-8', errors='replace').stdout


def prefs() -> dict:
    xml = adb('exec-out', 'run-as', PKG, 'cat', 'shared_prefs/FlutterSharedPreferences.xml')
    return {k.removeprefix('flutter.'): html.unescape(v)
            for k, v in re.findall(r'<string name="([^"]+)">(.*?)</string>', xml, re.S)}


def blocks(sessions: list) -> list:
    """Back-to-back periods of one course and kind on one day are one class."""
    out = []
    for s in sorted(sessions, key=lambda s: (s['weekday'], s['start'])):
        last = out[-1] if out else None
        if (last and last['weekday'] == s['weekday'] and last['end'] == s['start']
                and last['courseCode'] == s['courseCode'] and last['kind'] == s['kind']):
            last['end'] = s['end']
        else:
            out.append(dict(s))
    return out


def expected(now: dt.datetime) -> list:
    p = prefs()
    if 'fasd.timetable' not in p:
        return []
    settings = json.loads(p.get('fasd.reminderSettings', '{}') or '{}')
    if settings.get('enabled') is False:
        return []
    lead = settings.get('leadMinutes', DEFAULT_LEAD)
    tt = json.loads(p['fasd.timetable'])['timetable']
    want = []
    for d in range(0, 8):
        day = (now + dt.timedelta(days=d)).date()
        for b in blocks(tt['sessions']):
            if b['weekday'] != day.isoweekday():
                continue
            h, m = map(int, b['start'].split(':'))
            at = dt.datetime(day.year, day.month, day.day, h, m, tzinfo=IST) - dt.timedelta(minutes=lead)
            if now < at <= now + dt.timedelta(days=7):
                want.append(at)
    # Pauses (holidays/exams) are not modelled here: report them instead.
    if p.get('fasd.pauses', '[]') not in ('[]', ''):
        print('NOTE breaks are saved; expected list ignores them:', p['fasd.pauses'])
    return sorted(want)


def scheduled() -> list:
    dump = adb('shell', 'dumpsys', 'alarm')
    return sorted(dt.datetime.fromtimestamp(int(t) / 1000, IST)
                  for t in re.findall(r'origWhen (\d+) whenElapsed \d+ %s' % re.escape(PKG), dump))


def check_alarms() -> int:
    now = dt.datetime.now(IST)
    want, got = expected(now), scheduled()
    # Alarms within the next 7 days only (a weekly repeat is one alarm each).
    missing = [w for w in want if all(abs((w - g).total_seconds()) > 60 for g in got)]
    extra = [g for g in got if all(abs((w - g).total_seconds()) > 60 for w in want)]
    print(f'{now:%a %d %b %H:%M} IST: {len(got)} alarms scheduled, {len(want)} expected')
    for w in missing:
        print('  MISSING', f'{w:%a %d %b %H:%M}')
    for g in extra:
        print('  EXTRA  ', f'{g:%a %d %b %H:%M:%S}')
    ok = not missing and not extra
    print('PASS' if ok else 'FAIL')
    return 0 if ok else 1


def wait_notification(seconds: int) -> int:
    """Waits for a notification of the app posted AFTER this call started (an
    older one still in the shade does not count)."""
    start_ms = int(time.time() * 1000) - 2000
    end = time.time() + seconds
    while time.time() < end:
        dump = adb('shell', 'dumpsys', 'notification', '--noredact')
        for r in dump.split('NotificationRecord(')[1:]:
            if f'pkg={PKG}' not in r.split('\n')[0]:
                continue
            when = re.search(r'when=(\d+)', r)
            if not when or int(when.group(1)) < start_ms:
                continue
            title = re.search(r'android\.title=\S+ \((.*?)\)', r)
            at = dt.datetime.fromtimestamp(int(when.group(1)) / 1000, IST)
            print('POSTED', title.group(1) if title else '?', f'{at:%H:%M:%S.%f}'[:-3])
            return 0
        time.sleep(3)
    print('NOT POSTED within', seconds, 's')
    return 1


def snapshot(csv_path: str) -> int:
    """Chunk 20: append what the phone shows right now (alarm count, the app's
    notifications still in the shade with their post time) to a CSV log."""
    now = dt.datetime.now(IST)
    got = scheduled()
    dump = adb('shell', 'dumpsys', 'notification', '--noredact')
    shown = []
    for r in dump.split('NotificationRecord(')[1:]:
        if f'pkg={PKG}' not in r.split('\n')[0]:
            continue
        when = re.search(r'when=(\d+)', r)
        title = re.search(r'android\.title=\S+ \((.*?)\)', r)
        if when:
            at = dt.datetime.fromtimestamp(int(when.group(1)) / 1000, IST)
            shown.append(f"{at:%a %H:%M:%S} {title.group(1) if title else '?'}")
    new = not os.path.exists(csv_path)
    with open(csv_path, 'a', encoding='utf-8') as f:
        if new:
            f.write('checked_at_ist,alarms_scheduled,next_alarm,app_notifications_in_shade\n')
        nxt = f'{got[0]:%a %d %H:%M}' if got else ''
        joined = '; '.join(shown)
        f.write(f'{now:%Y-%m-%d %H:%M},{len(got)},{nxt},"{joined}"\n')
    print(f'{now:%a %H:%M}: {len(got)} alarms, next {got[0]:%a %d %H:%M}' if got else 'no alarms', '| shade:', shown or 'none')
    return 0


if __name__ == '__main__':
    if len(sys.argv) > 2 and sys.argv[1] == 'snapshot':
        sys.exit(snapshot(sys.argv[2]))
    if len(sys.argv) > 1 and sys.argv[1] == 'wait-notification':
        sys.exit(wait_notification(int(sys.argv[2]) if len(sys.argv) > 2 else 180))
    sys.exit(check_alarms())
