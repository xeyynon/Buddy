import 'package:flutter/widgets.dart';
import 'package:flutter/material.dart' show ThemeMode;

import '../core/storage/timetable_repository.dart';
import '../features/import/screenshot_importer.dart';
import '../features/import/slot_template.dart';
import '../features/import_flow/import_platform.dart';
import '../features/reminders/reminder_service.dart';
import '../features/schedule/campus_time.dart';
import '../features/schedule/weekly_schedule.dart';
import '../features/settings/phone_maker.dart';
import '../features/settings/reminder_settings_store.dart';
import 'tokens.dart';
import '../models/timetable.dart';
import 'device_platform.dart';

/// The app's tabs, in bar order.
enum AppTab { today, timetable, import, settings }

/// What a reminder sync covered, for Settings' "Last updated" line.
class SyncSummary {
  const SyncSummary({required this.at, required this.reminders, required this.semester, required this.leadMinutes});

  /// When the service says it rebuilt reminders (UTC).
  final DateTime at;

  /// Reminders it planned (the service's `expected`).
  final int reminders;

  /// The saved semester they are for; null when nothing is saved.
  final String? semester;
  final int leadMinutes;
}

/// Everything the screens share. Screens read it through [AppScope] and rebuild
/// with `ListenableBuilder`; all side effects (storage, reminders, Android
/// settings screens) go through here so widget tests can inject fakes.
class AppState extends ChangeNotifier {
  AppState({
    required this.repository,
    required this.settingsStore,
    required this.reminders,
    required this.screenshots,
    required this.layouts,
    DateTime Function()? clock,
    this.platform = const ImportPlatform(),
    this.device = const DevicePlatform(),
    this.campus = const CampusTime(),
  }) : clock = clock ?? DateTime.now;

  final TimetableRepository repository;
  final ReminderSettingsStore settingsStore;
  final ReminderService reminders;
  final ScreenshotImporter screenshots;

  /// Shipped semester layouts (seed templates), for import cross-checks and
  /// manual entry.
  final List<SlotTemplate> layouts;

  /// Current instant. Injected so tests can fix the time.
  final DateTime Function() clock;
  final ImportPlatform platform;
  final DevicePlatform device;
  final CampusTime campus;

  /// Null while loading.
  TimetableLoad? get load => _load;
  TimetableLoad? _load;

  /// The saved timetable as a week of classes, with the student's breaks;
  /// null unless one is loaded.
  WeeklySchedule? get schedule => _schedule;
  WeeklySchedule? _schedule;

  Timetable? get timetable => switch (_load) {
        LoadedTimetable(:final timetable) => timetable,
        _ => null,
      };

  ReminderSettings get settings => _settings;
  ReminderSettings _settings = const ReminderSettings();

  /// Holidays and exams, sorted by start (campus dates).
  List<Pause> get pauses => _pauses;
  List<Pause> _pauses = const [];

  ReminderSetup get setup => _setup;
  ReminderSetup _setup = const ReminderSetup();

  /// Null until the reminder service has answered.
  ReminderHealth? get health => _health;
  ReminderHealth? _health;

  /// What the last successful sync covered; null before one.
  SyncSummary? get lastSync => _lastSync;
  SyncSummary? _lastSync;

  /// Plain words when the reminder service failed; null otherwise.
  String? get reminderProblem => _reminderProblem;
  String? _reminderProblem;

  /// The phone maker when it is one known to stop apps in the background; null
  /// when unknown or not read.
  PhoneMaker? get phoneMaker => _phoneMaker;
  PhoneMaker? _phoneMaker;

  /// Android's own answer to "is this app free of battery limits?"; null if
  /// unknown.
  bool? get batteryUnrestricted => _batteryUnrestricted;
  bool? _batteryUnrestricted;

  /// True once after a save when reminders still need a permission and the
  /// set-up sheet was never shown. The shell shows it and calls [setupOffered].
  bool get offerSetup => _offerSetup;
  bool _offerSetup = false;

  AppTab get tab => _tab;
  AppTab _tab = AppTab.today;

  void selectTab(AppTab tab) {
    if (tab == _tab) return;
    _tab = tab;
    notifyListeners();
  }

  /// Loads settings and the saved timetable, then brings reminders in line.
  Future<void> start() async {
    _settings = await settingsStore.load();
    _setup = await settingsStore.loadSetup();
    _pauses = await settingsStore.loadPauses();
    await _loadTimetable();
    try {
      await reminders.init();
    } on Object {
      _reminderProblem = 'Reminders could not start on this phone. Close the app and open it again; '
          'if this keeps happening, reinstall the app.';
    }
    await _syncReminders();
    await _readDevice();
  }

  /// When the app comes back to the front: the phone's permissions and
  /// battery setting may have changed while it was away.
  Future<void> resumed() async {
    await _syncReminders();
    await _readDevice();
  }

  /// Saves a reviewed timetable (only the review screen calls this, R-3) and
  /// rebuilds reminders. Throws if storage fails, so the review screen can say so.
  Future<void> saveTimetable(Timetable timetable) async {
    await repository.save(timetable);
    await _loadTimetable();
    await _syncReminders();
    final h = _health;
    if (!_setup.offered &&
        _settings.enabled &&
        timetable.sessions.isNotEmpty &&
        h != null &&
        (!h.notificationsAllowed || !h.exactAlarmsAllowed)) {
      _offerSetup = true;
      notifyListeners();
    }
  }

  /// The set-up sheet has been shown: never offer it by itself again.
  Future<void> setupOffered() async {
    _offerSetup = false;
    _setup = _setup.copyWith(offered: true);
    await settingsStore.saveSetup(_setup);
  }

  /// Colour theme (Settings → Appearance). Only the accent colour changes.
  AppAccent get accent => _accent;
  AppAccent _accent = AppAccent.ink;

  /// Light, dark, or follow the phone.
  ThemeMode get themeMode => _themeMode;
  ThemeMode _themeMode = ThemeMode.system;

  /// Read before the first frame (main.dart), so the app never flashes the
  /// default colours.
  Future<void> loadAppearance() async {
    final (accent, mode) = await settingsStore.loadAppearance();
    _accent = accent;
    _themeMode = mode;
    notifyListeners();
  }

  Future<void> setAppearance({AppAccent? accent, ThemeMode? mode}) async {
    _accent = accent ?? _accent;
    _themeMode = mode ?? _themeMode;
    notifyListeners();
    await settingsStore.saveAppearance(_accent, _themeMode);
  }

  Future<void> updateSettings(ReminderSettings settings) async {
    _settings = settings;
    notifyListeners();
    await settingsStore.save(settings);
    await _syncReminders();
  }

  /// Cancels every reminder, then deletes the saved timetable.
  Future<void> clearTimetable() async {
    await reminders.cancelAll();
    await repository.delete();
    await _loadTimetable();
    await _syncReminders();
  }

  // ---- Permissions (Android asks; the app re-checks right after) ----------

  /// Android's notification question. Returns whether notifications are
  /// allowed afterwards. Android stops showing the question after two
  /// refusals; then the caller offers [openNotificationSettings].
  Future<bool> allowNotifications() async {
    try {
      await reminders.requestNotificationPermission();
    } on Object {
      // Re-checked below; the report says what is true.
    }
    await _syncReminders();
    return _health?.notificationsAllowed ?? false;
  }

  /// Opens Android's "Alarms & reminders" setting. Re-checked now and again
  /// when the student comes back (see [resumed]).
  Future<bool> allowExactAlarms() async {
    try {
      await reminders.requestExactAlarmPermission();
    } on Object {
      // Re-checked below.
    }
    await _syncReminders();
    return _health?.exactAlarmsAllowed ?? false;
  }

  Future<bool> openNotificationSettings() => device.openNotificationSettings();

  Future<bool> openBatterySettings() => device.openBatterySettings();

  Future<bool> openWebPage(Uri page) => device.openWebPage(page);

  // ---- Test reminder -------------------------------------------------------

  /// How long after asking the test reminder is due.
  static const testDelay = Duration(minutes: 2);

  /// Asks for one reminder in [testDelay]. Returns false with
  /// [reminderProblem] set if the service refused.
  Future<bool> sendTestReminder() async {
    try {
      await reminders.showTestReminder(after: testDelay);
    } on Object {
      _reminderProblem = 'The test reminder could not be set. Check that notifications are allowed, '
          'then try again.';
      notifyListeners();
      return false;
    }
    _reminderProblem = null;
    _setup = _setup.copyWith(testSentAt: () => clock().toUtc());
    notifyListeners();
    await settingsStore.saveSetup(_setup);
    return true;
  }

  /// The student saw the test reminder.
  Future<void> confirmTestReceived() async {
    _setup = _setup.copyWith(testSentAt: () => null, testReceivedAt: () => clock().toUtc());
    notifyListeners();
    await settingsStore.saveSetup(_setup);
  }

  /// The test reminder did not come. Any earlier "received" no longer holds.
  Future<void> testNotReceived() async {
    _setup = _setup.copyWith(testSentAt: () => null, testReceivedAt: () => null);
    notifyListeners();
    await settingsStore.saveSetup(_setup);
  }

  // ---- Holidays and exams -------------------------------------------------

  /// Adds a break (campus dates, both included) and rebuilds the week and
  /// reminders around it.
  Future<void> addPause(Pause pause) => _setPauses(sortPauses([..._pauses, pause]));

  Future<void> removePause(Pause pause) => _setPauses([
        for (final p in _pauses)
          if (!(p.from == pause.from && p.to == pause.to)) p,
      ]);

  Future<void> _setPauses(List<Pause> pauses) async {
    _pauses = List.unmodifiable(pauses);
    _schedule = _buildSchedule();
    notifyListeners();
    await settingsStore.savePauses(_pauses);
    await _syncReminders();
  }

  // ---- Internals ----------------------------------------------------------

  WeeklySchedule? _buildSchedule() => switch (_load) {
        LoadedTimetable(:final timetable) => WeeklySchedule(timetable.sessions, campus: campus, pauses: _pauses),
        _ => null,
      };

  Future<void> _loadTimetable() async {
    _load = await repository.load();
    _schedule = _buildSchedule();
    notifyListeners();
  }

  Future<void> _readDevice() async {
    try {
      _phoneMaker = phoneMakerOf(await device.manufacturer());
      _batteryUnrestricted = await device.batteryUnrestricted();
    } on Object {
      _phoneMaker = null;
      _batteryUnrestricted = null;
    }
    notifyListeners();
  }

  /// Rebuilds reminders from the saved week; with nothing saved, the service is
  /// still asked so its health reflects "nothing to remind".
  Future<void> _syncReminders() async {
    final week = _schedule ?? WeeklySchedule(const []);
    try {
      final h = await reminders.sync(week, _settings);
      _health = h;
      _reminderProblem = null;
      final at = h.lastSync;
      _lastSync = at == null
          ? null
          : SyncSummary(at: at, reminders: h.expected, semester: timetable?.semester, leadMinutes: _settings.leadMinutes);
    } on Object {
      _health = null;
      _reminderProblem = 'Reminders could not be updated. Close the app and open it again; '
          'your timetable is still saved.';
    }
    await _rearmTestReminder();
    notifyListeners();
  }

  /// A sync cancels every pending alarm. The service re-arms a waiting test
  /// reminder only while it remembers one; after the app was closed and opened
  /// again it does not, so the stored [ReminderSetup.testSentAt] puts it back at
  /// the same time. Past its time nothing is re-armed (no second test).
  Future<void> _rearmTestReminder() async {
    final sent = _setup.testSentAt;
    if (sent == null) return;
    final left = sent.add(testDelay).difference(clock().toUtc());
    if (left <= Duration.zero) return;
    try {
      await reminders.showTestReminder(after: left);
    } on Object {
      // Best effort: the student can still answer "It didn't come" and resend.
    }
  }
}

/// Gives every screen below it the one [AppState].
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.state, required super.child});

  final AppState state;

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'No AppScope above this widget');
    return scope!.state;
  }

  @override
  bool updateShouldNotify(AppScope oldWidget) => oldWidget.state != state;
}
