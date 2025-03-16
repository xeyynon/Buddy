// CONTRACT (MD/decisions.md DEC-021). The UI codes against this; lane/reminders
// implements it. Change it only through the manager.
import '../schedule/weekly_schedule.dart';

/// The student's reminder preferences.
class ReminderSettings {
  const ReminderSettings({this.enabled = true, this.leadMinutes = 10});

  /// Master switch: when false, no reminders are scheduled at all.
  final bool enabled;

  /// How many minutes before a class starts the reminder appears.
  final int leadMinutes;

  ReminderSettings copyWith({bool? enabled, int? leadMinutes}) => ReminderSettings(
      enabled: enabled ?? this.enabled, leadMinutes: leadMinutes ?? this.leadMinutes);

  Map<String, Object?> toJson() => {'enabled': enabled, 'leadMinutes': leadMinutes};

  /// Lenient: unknown or bad values fall back to the defaults.
  factory ReminderSettings.fromJson(Object? json) {
    if (json is! Map) return const ReminderSettings();
    final lead = json['leadMinutes'];
    return ReminderSettings(
      enabled: json['enabled'] is bool ? json['enabled'] as bool : true,
      leadMinutes: lead is int && lead >= 0 && lead <= 120 ? lead : 10,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ReminderSettings && other.enabled == enabled && other.leadMinutes == leadMinutes;

  @override
  int get hashCode => Object.hash(enabled, leadMinutes);
}

/// How reminders are being delivered right now.
enum ReminderMode {
  /// On time (exact alarms allowed).
  exact,

  /// May arrive late (exact alarms not allowed; Android may delay up to an hour).
  inexact,

  /// Reminders will not appear: switched off, nothing to remind, or notifications
  /// blocked (then they stay scheduled, so they come back as soon as Android
  /// allows notifications again).
  off,
}

/// What the UI shows about reminder reliability. Never claims more than is known.
class ReminderHealth {
  const ReminderHealth({
    required this.notificationsAllowed,
    required this.exactAlarmsAllowed,
    required this.mode,
    required this.expected,
    required this.pending,
    this.lastSync,
  });

  /// Android 13+: POST_NOTIFICATIONS granted (or not needed on older Android).
  final bool notificationsAllowed;

  /// Android 12+: "Alarms & reminders" allowed for this app.
  final bool exactAlarmsAllowed;
  final ReminderMode mode;

  /// Reminders the app intends to have scheduled.
  final int expected;

  /// Reminders the system actually has pending.
  final int pending;

  /// When reminders were last rebuilt (UTC), if ever.
  final DateTime? lastSync;

  /// Reminders are wanted ([expected] > 0) but something stops them arriving on
  /// time: notifications blocked, exact alarms denied, or fewer pending than
  /// expected. (A student who blocked notifications must see a warning even
  /// though nothing could be scheduled.)
  bool get degraded =>
      expected > 0 && (!notificationsAllowed || !exactAlarmsAllowed || pending < expected);
}

/// Owns every scheduled class reminder. No screen talks to the notification
/// plugin directly (MD/rules.md R-2).
abstract interface class ReminderService {
  /// Set up the plugin and time zones. Safe to call more than once.
  Future<void> init();

  /// Rebuilds all reminders from [schedule] (idempotent: cancel all, schedule
  /// again with deterministic ids). Called on launch, resume, after an import or
  /// edit, and after a permission change.
  Future<ReminderHealth> sync(WeeklySchedule schedule, ReminderSettings settings);

  /// Current state without changing anything.
  Future<ReminderHealth> health(WeeklySchedule schedule, ReminderSettings settings);

  /// Android 13+ notification permission prompt. Returns whether it is granted.
  Future<bool> requestNotificationPermission();

  /// Opens Android's "Alarms & reminders" setting for this app. Returns whether
  /// exact alarms are allowed afterwards (re-check on resume as well).
  Future<bool> requestExactAlarmPermission();

  /// One reminder in [after] (default 2 minutes) to prove delivery works.
  Future<void> showTestReminder({Duration after = const Duration(minutes: 2)});

  /// Cancels every reminder (e.g. when the timetable is cleared).
  Future<void> cancelAll();
}

/// Does nothing; reports reminders as off. For tests, previews, and the app
/// until the real service is wired in.
class NoopReminderService implements ReminderService {
  const NoopReminderService();

  static const _off = ReminderHealth(
      notificationsAllowed: false, exactAlarmsAllowed: false, mode: ReminderMode.off, expected: 0, pending: 0);

  @override
  Future<void> init() async {}

  @override
  Future<ReminderHealth> sync(WeeklySchedule schedule, ReminderSettings settings) async => _off;

  @override
  Future<ReminderHealth> health(WeeklySchedule schedule, ReminderSettings settings) async => _off;

  @override
  Future<bool> requestNotificationPermission() async => false;

  @override
  Future<bool> requestExactAlarmPermission() async => false;

  @override
  Future<void> showTestReminder({Duration after = const Duration(minutes: 2)}) async {}

  @override
  Future<void> cancelAll() async {}
}
