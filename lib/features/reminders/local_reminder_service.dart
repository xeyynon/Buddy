import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../schedule/weekly_schedule.dart';
import 'notification_platform.dart';
import 'reminder_plan.dart';
import 'reminder_service.dart';

/// The real [ReminderService]: plans with [ReminderPlan], schedules through a
/// [NotificationPlatform]. Calls run one at a time, so a launch sync and a
/// resume sync cannot interleave.
class LocalReminderService implements ReminderService {
  LocalReminderService(this._platform, {DateTime Function()? now, this.campusZone = 'Asia/Kolkata'})
      : _now = now ?? DateTime.now;

  final NotificationPlatform _platform;
  final DateTime Function() _now;

  /// Reminders are scheduled in the campus zone, not the phone's: a weekly
  /// repeat then stays on IST class time whatever zone (or DST) the phone uses.
  final String campusZone;

  tz.Location? _zone;
  Future<void>? _init;
  Future<void> _queue = Future.value();

  DateTime? _lastSync;
  bool _lastExact = true;
  ({DateTime at, String title, String body})? _test;

  static const _testTitle = 'Test reminder';
  static const _testBody = 'Class reminders can reach you.';

  DateTime _utcNow() => _now().toUtc();

  @override
  Future<void> init() => _init ??= _doInit().catchError((Object e, StackTrace st) {
        _init = null; // allow a retry
        Error.throwWithStackTrace(e, st);
      });

  Future<void> _doInit() async {
    tzdata.initializeTimeZones();
    _zone = tz.getLocation(campusZone);
    await _platform.initialize();
  }

  Future<T> _serial<T>(Future<T> Function() task) {
    final run = _queue.then((_) async {
      await init();
      return task();
    });
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  @override
  Future<ReminderHealth> sync(WeeklySchedule schedule, ReminderSettings settings) => _serial(() async {
        final now = _utcNow();
        final notif = await _platform.notificationsAllowed();
        var exact = await _platform.exactAlarmsAllowed();
        final plan = ReminderPlan.build(schedule, settings, now);
        await _platform.cancelAllPending();
        // Scheduled even while notifications are blocked: Android just doesn't
        // show them, and a student who allows notifications again in Android's
        // own settings (without opening the app) gets reminders straight away.
        // Health still reports the block.
        for (final r in plan) {
          exact = await _schedule(r.id, r.at, r.weekly, exact, r.title, r.body);
        }
        await _rearmTest(exact);
        _lastSync = now;
        _lastExact = exact;
        return _health(_stillDue(plan), settings, notif: notif, exactAllowed: exact, exactInUse: exact);
      });

  @override
  Future<ReminderHealth> health(WeeklySchedule schedule, ReminderSettings settings) => _serial(() async {
        final now = _utcNow();
        final notif = await _platform.notificationsAllowed();
        final exact = await _platform.exactAlarmsAllowed();
        // What the last sync scheduled and is still due (fired one-shots leave
        // the system's list and are not missing).
        final plan = _stillDue(ReminderPlan.build(schedule, settings, _lastSync ?? now));
        return _health(plan, settings,
            notif: notif, exactAllowed: exact, exactInUse: exact && (_lastSync == null || _lastExact));
      });

  /// Weekly repeats, and one-shots whose time is still ahead right now.
  List<PlannedReminder> _stillDue(List<PlannedReminder> plan) {
    final now = _utcNow();
    return [for (final r in plan) if (r.weekly || r.at.isAfter(now)) r];
  }

  Future<ReminderHealth> _health(List<PlannedReminder> plan, ReminderSettings settings,
      {required bool notif, required bool exactAllowed, required bool exactInUse}) async {
    final pending = await _platform.pendingIds();
    final mode = !settings.enabled || !notif || plan.isEmpty
        ? ReminderMode.off
        : (exactInUse ? ReminderMode.exact : ReminderMode.inexact);
    return ReminderHealth(
      notificationsAllowed: notif,
      exactAlarmsAllowed: exactAllowed,
      mode: mode,
      expected: plan.length,
      pending: plan.where((r) => pending.contains(r.id)).length,
      lastSync: _lastSync,
    );
  }

  /// Schedules one reminder; falls back to inexact if exact is refused.
  /// Returns whether exact alarms are still in use. A one-shot that has just
  /// fallen due is skipped ([ReminderInPast]); any other platform failure for
  /// one reminder (e.g. the alarm cap) leaves it missing, which health reports.
  Future<bool> _schedule(int id, DateTime at, bool weekly, bool exact, String title, String body) async {
    final when = tz.TZDateTime.from(at, _zone!);
    Future<void> go(bool e) =>
        _platform.schedule(id: id, at: when, weekly: weekly, exact: e, title: title, body: body);
    if (exact) {
      try {
        await go(true);
        return true;
      } on ExactAlarmsDenied {
        // Permission gone: this and every later reminder go inexact.
      } on Exception {
        return true;
      }
    }
    try {
      await go(false);
    } on Exception {
      // Left missing; health shows pending < expected.
    }
    return false;
  }

  /// A test reminder still ahead survives a sync (a resume would otherwise
  /// cancel it while the student waits for it).
  Future<void> _rearmTest(bool exact) async {
    final t = _test;
    if (t == null) return;
    if (!t.at.isAfter(_utcNow())) {
      _test = null;
      return;
    }
    await _schedule(ReminderPlan.testId, t.at, false, exact, t.title, t.body);
  }

  // Not queued: a permission screen may stay open a long time and must not
  // hold up syncs (the app re-syncs on resume anyway).
  @override
  Future<bool> requestNotificationPermission() async {
    await init();
    return _platform.requestNotifications();
  }

  @override
  Future<bool> requestExactAlarmPermission() async {
    await init();
    return _platform.requestExactAlarms();
  }

  @override
  Future<void> showTestReminder({Duration after = const Duration(minutes: 2)}) => _serial(() async {
        if (after <= Duration.zero) throw ArgumentError.value(after, 'after', 'must be in the future');
        final at = _utcNow().add(after);
        _test = (at: at, title: _testTitle, body: _testBody);
        await _schedule(ReminderPlan.testId, at, false, await _platform.exactAlarmsAllowed(), _testTitle, _testBody);
      });

  @override
  Future<void> cancelAll() => _serial(() async {
        _test = null;
        await _platform.cancelAllPending();
      });
}
