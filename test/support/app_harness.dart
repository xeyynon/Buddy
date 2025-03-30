// Fakes and helpers for widget tests of the app shell and screens.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/app.dart';
import 'package:timetable/app/app_state.dart';
import 'package:timetable/app/device_platform.dart';
import 'package:timetable/core/storage/key_value_store.dart';
import 'package:timetable/core/storage/timetable_repository.dart';
import 'package:timetable/features/import/screenshot_importer.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import_flow/import_platform.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/schedule/weekly_schedule.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';
import 'package:timetable/models/timetable.dart';

import 'import_helpers.dart';

/// Thu 17 Dec 2026, 14:20 on campus (IST).
final thu1420 = DateTime.parse('2026-12-17T14:20:00+05:30');

/// Records what the app asked of the reminder service and answers like it:
/// a granted permission changes the next report. Starts from [report] and
/// copies every field of [ReminderHealth].
class FakeReminderService implements ReminderService {
  FakeReminderService({
    ReminderHealth report = const ReminderHealth(
        notificationsAllowed: true, exactAlarmsAllowed: true, mode: ReminderMode.exact, expected: 0, pending: 0),
    this.grantNotifications = true,
    this.grantExactAlarms = true,
    this.failTest = false,
  })  : notificationsAllowed = report.notificationsAllowed,
        exactAlarmsAllowed = report.exactAlarmsAllowed,
        mode = report.mode,
        expected = report.expected,
        pending = report.pending,
        lastSync = report.lastSync;

  bool notificationsAllowed;
  bool exactAlarmsAllowed;
  ReminderMode mode;
  int expected;
  int pending;
  DateTime? lastSync;

  /// What Android answers when asked.
  bool grantNotifications;
  bool grantExactAlarms;
  bool failTest;

  final syncs = <(WeeklySchedule, ReminderSettings)>[];
  final testReminders = <Duration>[];
  int cancelAllCalls = 0;
  int initCalls = 0;
  int notificationRequests = 0;
  int exactAlarmRequests = 0;

  ReminderHealth get report => ReminderHealth(
        notificationsAllowed: notificationsAllowed,
        exactAlarmsAllowed: exactAlarmsAllowed,
        mode: mode,
        expected: expected,
        pending: pending,
        lastSync: lastSync,
      );

  @override
  Future<void> init() async => initCalls++;

  @override
  Future<ReminderHealth> sync(WeeklySchedule schedule, ReminderSettings settings) async {
    syncs.add((schedule, settings));
    return report;
  }

  @override
  Future<ReminderHealth> health(WeeklySchedule schedule, ReminderSettings settings) async => report;

  @override
  Future<bool> requestNotificationPermission() async {
    notificationRequests++;
    if (grantNotifications) notificationsAllowed = true;
    return notificationsAllowed;
  }

  @override
  Future<bool> requestExactAlarmPermission() async {
    exactAlarmRequests++;
    if (grantExactAlarms) exactAlarmsAllowed = true;
    return exactAlarmsAllowed;
  }

  @override
  Future<void> showTestReminder({Duration after = const Duration(minutes: 2)}) async {
    if (failTest) throw StateError('plugin said no');
    testReminders.add(after);
  }

  @override
  Future<void> cancelAll() async => cancelAllCalls++;
}

/// Phone features for Settings, recorded.
class FakeDevice {
  String? manufacturer;
  bool? batteryUnrestricted;
  bool opens = true;
  int batterySettingsOpened = 0;
  int notificationSettingsOpened = 0;
  final webPages = <Uri>[];

  DevicePlatform get platform => DevicePlatform(
        manufacturer: () async => manufacturer,
        batteryUnrestricted: () async => batteryUnrestricted,
        openBatterySettings: () async {
          batterySettingsOpened++;
          return opens;
        },
        openNotificationSettings: () async {
          notificationSettingsOpened++;
          return opens;
        },
        openWebPage: (page) async {
          webPages.add(page);
          return opens;
        },
      );
}

/// Returns a fixed outcome and records the paths it was given.
class FakeScreenshotImporter implements ScreenshotImporter {
  FakeScreenshotImporter(this.outcome);

  final ImportOutcome outcome;
  final calls = <List<String>>[];

  @override
  Future<ImportOutcome> importScreenshots(List<String> imagePaths,
      {required List<SlotTemplate> layouts}) async {
    calls.add(imagePaths);
    return outcome;
  }
}

/// Answers only when the test calls [finish], to show the reading state.
class SlowScreenshotImporter implements ScreenshotImporter {
  final _done = Completer<ImportOutcome>();

  void finish(ImportOutcome outcome) => _done.complete(outcome);

  @override
  Future<ImportOutcome> importScreenshots(List<String> imagePaths,
          {required List<SlotTemplate> layouts}) =>
      _done.future;
}

/// In-memory storage that can be told to refuse writes, like a full phone.
class TestStore extends InMemoryKeyValueStore {
  TestStore([super.initial]);

  bool failWrites = false;

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('disk full');
    await super.write(key, value);
  }
}

class Harness {
  Harness({
    Map<String, String>? stored,
    DateTime Function()? clock,
    ReminderService? reminders,
    ScreenshotImporter? screenshots,
    this.clipboard,
    this.picked = const [],
    this.vtopText,
    FakeDevice? device,
  })  : store = TestStore(stored),
        device = device ?? FakeDevice() {
    state = AppState(
      repository: TimetableRepository(store),
      settingsStore: ReminderSettingsStore(store),
      reminders: reminders ?? FakeReminderService(),
      screenshots: screenshots ?? const UnavailableScreenshotImporter(),
      layouts: seedLayouts,
      clock: clock ?? () => thu1420,
      platform: ImportPlatform(
        readClipboard: () async => clipboard,
        pickImages: () async => picked,
        openVtopInBrowser: () async => browserOpens,
        openVtopInApp: (_) async => vtopText,
      ),
      device: this.device.platform,
    );
  }

  final TestStore store;
  final FakeDevice device;
  late final AppState state;
  String? clipboard;
  List<String> picked;
  String? vtopText;
  bool browserOpens = true;

  /// Puts a timetable in storage as if it had been saved earlier.
  Future<void> seed(Timetable timetable) => TimetableRepository(store).save(timetable);

  /// Starts the app state and shows the app at [size] logical pixels.
  Future<void> pump(WidgetTester tester,
      {Size size = const Size(390, 844),
      double textScale = 1,
      ThemeMode? theme = ThemeMode.light,
      Widget Function(Widget app)? wrap,
      bool startFirst = true}) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    // main.dart shows the app first and starts it after; startFirst: false does the same.
    // main.dart reads the colour choice before the first frame.
    await state.loadAppearance();
    if (startFirst) await state.start();
    final app = FasdApp(state: state, themeMode: theme);
    await tester.pumpWidget(wrap == null ? app : wrap(app));
    if (startFirst) await settle(tester);
  }
}

/// Bounded pumps instead of pumpAndSettle (TS-25): spinners never settle.
Future<void> settle(WidgetTester tester, {int frames = 12}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

/// The scrollable of the topmost visible page or sheet. Offstage tabs and
/// covered routes are skipped by finders, so the last match is the front one.
Finder get pageScroll => find
    .byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down)
    .last; // vertical only: a TextField has its own horizontal Scrollable

/// Scrolls the front page down in steps until [finder] matches something.
Future<void> scrollToFind(WidgetTester tester, Finder finder) async {
  bool found() {
    try {
      return finder.evaluate().isNotEmpty;
    } on StateError {
      return false; // `.first` of nothing
    }
  }

  for (var i = 0; i < 60 && !found(); i++) {
    if (find.byType(Scrollable).evaluate().isEmpty) break;
    await tester.drag(pageScroll, const Offset(0, -200));
    await tester.pump();
  }
}

/// Taps a widget (scrolling to it first if needed) and lets transitions finish.
Future<void> tapAndSettle(WidgetTester tester, Finder finder) async {
  await scrollToFind(tester, finder);
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

/// The bottom-bar destination with [label].
Finder tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));
