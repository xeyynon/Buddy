import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/reminders/local_reminder_service.dart';
import 'package:timetable/features/reminders/plugin_notification_platform.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/schedule/weekly_schedule.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../support/import_helpers.dart';
import 'fake_notification_platform.dart';

void main() {
  const on = ReminderSettings();
  const labId = 1411915021; // Thu 14:00 L43+L44 (see reminder_plan_test.dart)
  final week = WeeklySchedule(timetableOf('AP2024254_winter_2024-25').sessions);
  final empty = WeeklySchedule(const []);

  late DateTime clock;
  late FakeNotificationPlatform fake;
  late LocalReminderService service;

  setUpAll(tzdata.initializeTimeZones);

  setUp(() {
    clock = DateTime.utc(2026, 12, 9, 6, 30); // Wed 9 Dec 2026, 12:00 IST
    fake = FakeNotificationPlatform(() => clock);
    service = LocalReminderService(fake, now: () => clock);
  });

  Map<int, String> snapshot() => {for (final a in fake.pending.values) a.id: '$a ${a.title} | ${a.body}'};

  test('sync schedules the whole week: 19 weekly exact reminders, healthy', () async {
    final h = await service.sync(week, on);
    expect(fake.pending.length, 19);
    expect(fake.pending.values.every((a) => a.weekly && a.exact), isTrue);
    expect([h.mode, h.expected, h.pending, h.degraded, h.lastSync], [ReminderMode.exact, 19, 19, false, clock]);
  });

  test('the Thu lab reminder is 13:50 IST in the campus zone, whatever the phone zone', () async {
    tz.setLocalLocation(tz.getLocation('America/New_York')); // phone set abroad
    final local = DateTime.utc(2026, 12, 9, 6, 30).toLocal(); // same instant, written as local time
    service = LocalReminderService(fake, now: () => local);
    await service.sync(week, on);
    final lab = fake.pending[labId]!;
    expect(lab.at.location.name, 'Asia/Kolkata');
    expect([lab.at.weekday, lab.at.hour, lab.at.minute], [DateTime.thursday, 13, 50]);
    expect(lab.at.toUtc(), DateTime.utc(2026, 12, 10, 8, 20));
    final ny = tz.TZDateTime.from(lab.at, tz.getLocation('America/New_York'));
    expect([ny.day, ny.hour, ny.minute], [10, 3, 20]); // 03:20 EST on the phone's clock
    expect(lab.title, 'CSE2007 Database Management Systems');
    expect(lab.body, '14:00 in 306-AB-2');
  });

  test('sync is idempotent and clears stale alarms (old id 0 from the 2025 code)', () async {
    fake.pending[0] = FakeAlarm(0, tz.TZDateTime.utc(2026, 12, 10), false, true, 'old', 'old');
    await service.sync(week, on);
    final first = snapshot();
    await service.sync(week, on);
    expect(snapshot(), first);
    expect(first.containsKey(0), isFalse);
    expect(first.length, 19);
  });

  test('exact alarms not allowed: everything inexact, mode inexact, degraded', () async {
    fake.exact = false;
    final h = await service.sync(week, on);
    expect(fake.pending.length, 19);
    expect(fake.pending.values.any((a) => a.exact), isFalse);
    expect([h.mode, h.exactAlarmsAllowed, h.degraded], [ReminderMode.inexact, false, true]);
  });

  test('exact refused mid-sync (permission just revoked): falls back to inexact, nothing lost', () async {
    fake.refuseExact = true;
    final h = await service.sync(week, on);
    expect(fake.pending.length, 19);
    expect(fake.pending.values.any((a) => a.exact), isFalse);
    expect([h.mode, h.pending, h.degraded], [ReminderMode.inexact, 19, true]);
  });

  test('a one-shot that falls due during the sync is skipped; the rest still get scheduled', () async {
    final exams = WeeklySchedule(week.sessions, pauses: [Pause(DateTime(2026, 12, 14), DateTime(2026, 12, 19))]);
    clock = DateTime.utc(2026, 12, 10, 2, 19, 59); // Thu 07:49:59 IST; first reminder due 07:50:00
    fake.onSchedule = () => clock = clock.add(const Duration(seconds: 2));
    final h = await service.sync(exams, on);
    expect(fake.pending.length, 30);
    expect(fake.pending.values.any((a) => a.at.toUtc() == DateTime.utc(2026, 12, 10, 2, 20)), isFalse);
    expect([h.mode, h.expected, h.pending, h.degraded], [ReminderMode.exact, 30, 30, false]);
  });

  test('notifications blocked: the week is still scheduled, mode off, degraded; allowed later → no resync needed',
      () async {
    fake.notifications = false;
    final h = await service.sync(week, on);
    expect(fake.pending.length, 19);
    expect(fake.pending.values.every((a) => a.weekly && a.exact), isTrue);
    expect([h.mode, h.notificationsAllowed, h.expected, h.pending], [ReminderMode.off, false, 19, 19]);
    expect(h.degraded, isTrue); // the student must see a warning (contract change, DEC-022)

    // Allowed again in Android's own settings, app not opened: alarms already there.
    fake.notifications = true;
    final calls = fake.scheduleCalls;
    final later = await service.health(week, on);
    expect(fake.scheduleCalls, calls);
    expect([later.mode, later.notificationsAllowed, later.expected, later.pending, later.degraded],
        [ReminderMode.exact, true, 19, 19, false]);
  });

  test('switched off: cancels everything, mode off, not degraded', () async {
    await service.sync(week, on);
    final h = await service.sync(week, const ReminderSettings(enabled: false));
    expect(fake.pending, isEmpty);
    expect([h.mode, h.expected, h.pending, h.degraded], [ReminderMode.off, 0, 0, false]);
  });

  test('no classes: mode off', () async {
    final h = await service.sync(empty, on);
    expect([h.mode, h.expected, h.degraded], [ReminderMode.off, 0, false]);
  });

  group('health', () {
    test('changes nothing and spots a lost reminder (the test reminder does not hide it)', () async {
      await service.sync(week, on);
      await service.showTestReminder();
      final calls = fake.scheduleCalls;
      fake.pending.remove(labId); // e.g. dropped by the system
      final h = await service.health(week, on);
      expect(fake.scheduleCalls, calls);
      expect(fake.pending.length, 19); // 18 classes + the test reminder
      expect([h.expected, h.pending, h.degraded], [19, 18, true]);
    });

    test('fired one-shots are not counted as missing', () async {
      final exams = WeeklySchedule(week.sessions, pauses: [Pause(DateTime(2026, 12, 14), DateTime(2026, 12, 19))]);
      await service.sync(exams, on);
      expect(fake.pending.length, 31);
      clock = DateTime.utc(2026, 12, 20, 6, 30); // Sun 20 Dec, after the exams
      fake.fireDue(); // 10-12 Dec fired (24); left: Tue 22 (4), Wed 23 (3), Thu-Sat 24-26 (12)
      final h = await service.health(exams, on);
      expect([h.expected, h.pending, h.degraded], [19, 19, false]);
    });

    test('exact permission granted after an inexact sync: still inexact until the next sync', () async {
      fake.exact = false;
      await service.sync(week, on);
      fake.exact = true;
      expect((await service.health(week, on)).mode, ReminderMode.inexact);
      expect((await service.sync(week, on)).mode, ReminderMode.exact);
    });
  });

  group('test reminder', () {
    test('fires `after` from now (default 2 minutes), once, with the reserved id', () async {
      await service.showTestReminder();
      final t = fake.pending[1]!;
      expect([t.at.toUtc(), t.weekly], [DateTime.utc(2026, 12, 9, 6, 32), false]);
      await service.showTestReminder(after: const Duration(seconds: 30));
      expect(fake.pending[1]!.at.toUtc(), DateTime.utc(2026, 12, 9, 6, 30, 30));
      expect(() => service.showTestReminder(after: Duration.zero), throwsArgumentError);
    });

    test('survives a sync (resume while waiting); gone once past; cancelAll clears it', () async {
      await service.showTestReminder();
      await service.sync(week, on);
      expect(fake.pending.containsKey(1), isTrue);
      expect(fake.pending.length, 20);
      clock = clock.add(const Duration(minutes: 3));
      fake.fireDue();
      await service.sync(week, on);
      expect(fake.pending.containsKey(1), isFalse);
      await service.showTestReminder();
      await service.cancelAll();
      expect(fake.pending, isEmpty);
      await service.sync(week, on);
      expect(fake.pending.containsKey(1), isFalse);
    });
  });

  test('overlapping syncs run in order: the later call wins', () async {
    fake.slow = true;
    final a = service.sync(week, on);
    final b = service.sync(empty, on);
    await Future.wait([a, b]);
    expect(fake.pending, isEmpty);
  });

  test('permission requests report the result; init runs once', () async {
    fake
      ..notifications = false
      ..exact = false;
    expect(await service.requestNotificationPermission(), isTrue);
    expect(await service.requestExactAlarmPermission(), isTrue);
    fake.grantExactOnRequest = false;
    fake.exact = false;
    expect(await service.requestExactAlarmPermission(), isFalse);
    await service.init();
    expect(fake.initCalls, 1);
  });

  test('the service campus zone is Asia/Kolkata, UTC+05:30, matching CampusTime', () {
    tz.setLocalLocation(tz.UTC);
    expect(service.campusZone, 'Asia/Kolkata');
    final k = tz.TZDateTime(tz.getLocation(service.campusZone), 2026, 12, 10, 13, 50);
    expect(k.timeZoneOffset, week.campus.offset);
  });

  test('plugin mapping: weekly = day of week and time; exact/inexact allow-while-idle', () {
    expect(repeatFor(weekly: true), DateTimeComponents.dayOfWeekAndTime);
    expect(repeatFor(weekly: false), isNull);
    expect(scheduleModeFor(exact: true), AndroidScheduleMode.exactAllowWhileIdle);
    expect(scheduleModeFor(exact: false), AndroidScheduleMode.inexactAllowWhileIdle);
  });
}
