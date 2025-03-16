import 'package:timetable/features/reminders/notification_platform.dart';
import 'package:timezone/timezone.dart' as tz;

/// One pending notification as the fake system holds it.
class FakeAlarm {
  FakeAlarm(this.id, this.at, this.weekly, this.exact, this.title, this.body);
  final int id;
  final tz.TZDateTime at;
  final bool weekly;
  final bool exact;
  final String title;
  final String body;

  @override
  String toString() => '$id ${at.toUtc().toIso8601String()} ${weekly ? 'weekly' : 'once'} ${exact ? 'exact' : 'inexact'}';
}

/// Behaves like flutter_local_notifications 23 (through the adapter) where it
/// matters: a repeated id replaces the earlier entry, a one-shot already past
/// at the moment of the call is refused, exact without permission is refused
/// (as `exact_alarms_not_permitted`).
class FakeNotificationPlatform implements NotificationPlatform {
  FakeNotificationPlatform(this.now);

  DateTime Function() now;
  bool notifications = true;
  bool exact = true;

  /// The check says yes but the system refuses (permission revoked mid-sync).
  bool refuseExact = false;
  bool grantNotificationsOnRequest = true;
  bool grantExactOnRequest = true;

  /// Yield to the event loop inside schedule (to interleave concurrent calls).
  bool slow = false;

  /// Runs at the start of every schedule call (e.g. to move the clock on).
  void Function() onSchedule = () {};

  final pending = <int, FakeAlarm>{};
  int scheduleCalls = 0;
  int initCalls = 0;

  @override
  Future<void> initialize() async => initCalls++;

  @override
  Future<bool> notificationsAllowed() async => notifications;

  @override
  Future<bool> exactAlarmsAllowed() async => exact;

  @override
  Future<bool> requestNotifications() async => notifications = notifications || grantNotificationsOnRequest;

  @override
  Future<bool> requestExactAlarms() async => exact = exact || grantExactOnRequest;

  @override
  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required bool weekly,
    required bool exact,
    required String title,
    required String body,
  }) async {
    scheduleCalls++;
    onSchedule();
    if (slow) await Future<void>.delayed(Duration.zero);
    if (id < 0 || id > 0x7FFFFFFF) throw ArgumentError.value(id, 'id', 'not a 32-bit positive int');
    if (exact && (!this.exact || refuseExact)) throw const ExactAlarmsDenied();
    if (!weekly && at.isBefore(now())) throw const ReminderInPast();
    pending[id] = FakeAlarm(id, at, weekly, exact, title, body);
  }

  @override
  Future<Set<int>> pendingIds() async => pending.keys.toSet();

  @override
  Future<void> cancelAllPending() async => pending.clear();

  /// Lets one-shots due by now "fire" (the plugin then drops them).
  void fireDue() => pending.removeWhere((_, a) => !a.weekly && !a.at.isAfter(now()));
}
