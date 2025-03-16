import 'package:timezone/timezone.dart' as tz;

/// The few things the reminder service needs from the notification system.
/// The real one wraps the plugin (plugin_notification_platform.dart); tests
/// use a fake, so all planning stays plain Dart.
abstract interface class NotificationPlatform {
  Future<void> initialize();

  /// POST_NOTIFICATIONS granted (Android 13+) / notifications enabled.
  Future<bool> notificationsAllowed();

  /// "Alarms & reminders" allowed (Android 12+; always true before).
  Future<bool> exactAlarmsAllowed();

  Future<bool> requestNotifications();

  /// Opens the "Alarms & reminders" screen; returns the state afterwards.
  Future<bool> requestExactAlarms();

  /// Schedules one notification. [weekly] repeats on the weekday and wall-clock
  /// time of [at] in [at]'s own zone. Throws [ExactAlarmsDenied] when [exact] is
  /// asked for without permission, and [ReminderInPast] for a one-shot whose
  /// time has passed by the moment of the call.
  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required bool weekly,
    required bool exact,
    required String title,
    required String body,
  });

  /// Ids the system holds as scheduled (the plugin's own record).
  Future<Set<int>> pendingIds();

  /// Cancels every scheduled alarm; notifications already shown stay.
  Future<void> cancelAllPending();
}

/// The system refused an exact alarm (permission missing or just revoked).
class ExactAlarmsDenied implements Exception {
  const ExactAlarmsDenied();
  @override
  String toString() => 'ExactAlarmsDenied';
}

/// A one-shot reminder's time had already passed when it reached the system
/// (e.g. it fell due while a sync was running). Skipped, not an error.
class ReminderInPast implements Exception {
  const ReminderInPast();
  @override
  String toString() => 'ReminderInPast';
}
