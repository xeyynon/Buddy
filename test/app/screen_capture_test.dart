// Renders the main screens to PNG for a person to look at (TS-26). Not a
// golden assertion: font rendering differs between machines. Runs only with
//   CAPTURE=1 flutter test test/app/screen_capture_test.dart
// and writes test/goldens/<screen>_<theme>_<scale>x.png.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';

import '../support/fixture_variants.dart';
import '../support/grid_from_copy.dart';
import '../support/app_harness.dart';
import '../support/import_helpers.dart';

final _capture = Platform.environment['CAPTURE'] == '1';
final _boundary = GlobalKey();

/// Loads Roboto and the Material icon font from the Flutter SDK cache, so the
/// images show real text and icons instead of test boxes.
Future<void> loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String f) async => ByteData.sublistView(await File('$dir/$f').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final f in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']) {
    roboto.addFont(bytes(f));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(bytes('materialicons-regular.otf'))).load();
}

Future<void> shoot(WidgetTester tester, String name) async {
  await settle(tester);
  final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory('test/goldens').createSync(recursive: true);
    File('test/goldens/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Widget wrap(Widget app) => RepaintBoundary(key: _boundary, child: app);

void main() {
  setUpAll(() async {
    if (_capture) await loadFonts();
  });

  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    for (final scale in [1.0, 2.0]) {
      final suffix = '${theme.name}_${scale.toStringAsFixed(0)}x';

      testWidgets('capture tabs $suffix', (tester) async {
        // Healthy reminders as the real service reports them (not the no-op).
        final h = Harness(
          reminders: FakeReminderService(
            report: ReminderHealth(
              notificationsAllowed: true,
              exactAlarmsAllowed: true,
              mode: ReminderMode.exact,
              expected: 19,
              pending: 19,
              lastSync: DateTime.utc(2026, 12, 17, 8, 50),
            ),
          ),
          stored: {
            ReminderSettingsStore.pausesKey: '[{"from":"2026-12-22","to":"2027-01-02"}]',
            ReminderSettingsStore.setupKey: '{"offered":true,"testReceivedAt":"2026-12-17T08:40:00.000Z"}',
          },
        )
          ..device.manufacturer = 'Xiaomi'
          ..device.batteryUnrestricted = false;
        await h.seed(timetableOf('AP2024254_winter_2024-25'));
        await h.pump(tester, textScale: scale, theme: theme, wrap: wrap);
        await shoot(tester, 'today_$suffix');
        await tapAndSettle(tester, tab('Timetable'));
        await shoot(tester, 'timetable_$suffix');
        await scrollToFind(tester, find.text('Thursday'));
        await tester.ensureVisible(find.text('Thursday'));
        await shoot(tester, 'timetable_today_mark_$suffix');
        await tapAndSettle(tester, tab('Import'));
        await shoot(tester, 'import_$suffix');
        await tapAndSettle(tester, tab('Settings'));
        await shoot(tester, 'settings_$suffix');
        await scrollToFind(tester, find.text('Test reminder'));
        await tester.ensureVisible(find.text('Test reminder'));
        await shoot(tester, 'settings_test_$suffix');
        await scrollToFind(tester, find.text('Battery and phone maker'));
        await tester.ensureVisible(find.text('Battery and phone maker'));
        await shoot(tester, 'settings_breaks_battery_$suffix');
      }, skip: !_capture);

      testWidgets('capture degraded reminders $suffix', (tester) async {
        final h = Harness(
          reminders: FakeReminderService(
            report: const ReminderHealth(
                notificationsAllowed: true,
                exactAlarmsAllowed: false,
                mode: ReminderMode.inexact,
                expected: 19,
                pending: 19),
          ),
        );
        await h.seed(timetableOf('AP2024254_winter_2024-25'));
        await h.pump(tester, textScale: scale, theme: theme, wrap: wrap);
        await shoot(tester, 'today_degraded_$suffix');
        await tapAndSettle(tester, tab('Settings'));
        await scrollToFind(tester, find.text('Reminder status'));
        await tester.ensureVisible(find.text('Reminder status'));
        await shoot(tester, 'settings_degraded_$suffix');
      }, skip: !_capture);

      testWidgets('capture first-save set-up sheet $suffix', (tester) async {
        final h = Harness(
          reminders: FakeReminderService(
            report: const ReminderHealth(
                notificationsAllowed: false, exactAlarmsAllowed: false, mode: ReminderMode.off, expected: 19, pending: 0),
          ),
          clipboard: text('AP2024254_winter_2024-25'),
        );
        await h.pump(tester, textScale: scale, theme: theme, wrap: wrap);
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await tapAndSettle(tester, find.text('Paste copied page'));
        await tapAndSettle(tester, find.text('Save timetable'));
        await shoot(tester, 'setup_sheet_$suffix');
      }, skip: !_capture);

      testWidgets('capture review asking for the semester $suffix', (tester) async {
        final h = Harness(clipboard: text('AP2026275_winter_2026-27'));
        await h.pump(tester, textScale: scale, theme: theme, wrap: wrap);
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await tapAndSettle(tester, find.text('Paste copied page'));
        await shoot(tester, 'review_semester_$suffix');
      }, skip: !_capture);

      testWidgets('capture review with doubtful classes $suffix', (tester) async {
        final h = Harness(clipboard: copyWithWrongLabEnd());
        await h.pump(tester, textScale: scale, theme: theme, wrap: wrap);
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await shoot(tester, 'copy_page_$suffix');
        await tapAndSettle(tester, find.text('Paste copied page'));
        await shoot(tester, 'review_top_$suffix');
        await scrollToFind(tester, find.textContaining('The copy says 16:00-16:45'));
        await tester.ensureVisible(find.textContaining('The copy says 16:00-16:45').first);
        await shoot(tester, 'review_doubtful_$suffix');
      }, skip: !_capture);

      testWidgets('capture blocked review on a small phone $suffix', (tester) async {
        final h = Harness(clipboard: text('AP2026275_winter_2026-27'));
        await h.pump(tester, size: const Size(320, 640), textScale: scale, theme: theme, wrap: wrap);
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await tapAndSettle(tester, find.text('Paste copied page'));
        await shoot(tester, 'review_blocked_320_$suffix');
      }, skip: !_capture);

      testWidgets('capture empty state $suffix', (tester) async {
        final h = Harness();
        await h.pump(tester, textScale: scale, theme: theme, wrap: wrap);
        await shoot(tester, 'today_empty_$suffix');
      }, skip: !_capture);
    }
  }
}
