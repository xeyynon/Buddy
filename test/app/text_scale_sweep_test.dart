// Every screen at large text with worst-case data must lay out without
// overflow (an overflow is a FlutterError, which fails the test).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/app.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';
import 'package:timetable/features/review/review_screen.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/clock_time.dart';
import 'package:timetable/models/time_range.dart';
import 'package:timetable/models/timetable.dart';

import '../support/app_harness.dart';
import '../support/grid_from_copy.dart';
import '../support/import_helpers.dart';

// Worst-case values (TS-15): long words that cannot break, diacritics, Tamil,
// many merged slots. Not real courses; they only exist to stress the layout.
const longTitle = 'Introduction to Électronique and Ångström-scale Nanofabrication Laboratory '
    'for Undergraduate Engineering (Extended)';
const tamilTitle = 'தரவுத்தள மேலாண்மை அமைப்புகள் மற்றும் பயன்பாடுகள்';
const longRoom = 'ONL01015-ONL-VIRTUALCLASSROOMEXTENSIONBLOCKWING';
const longSemester = 'Short Summer Semester I 2025-26 (Extended Registration Window)';

ClassSession session(int weekday, int h1, int m1, int h2, int m2, String title, List<String> slots) =>
    ClassSession(
      weekday: weekday,
      start: ClockTime(h1, m1),
      end: ClockTime(h2, m2),
      kind: slots.length > 1 ? SessionKind.lab : SessionKind.theory,
      slots: slots,
      courseCode: 'CSE2007',
      component: 'ELA',
      venue: longRoom,
      courseTitle: title,
    );

final worstTimetable = Timetable(
  semester: longSemester,
  campus: 'VIT-AP',
  importedAt: DateTime.utc(2026, 12, 9),
  source: ImportSource.copiedText,
  sessions: [
    for (final d in [DateTime.monday, DateTime.thursday, DateTime.saturday]) ...[
      session(d, 14, 0, 15, 40, longTitle, ['L43', 'L44', 'L45', 'L46', 'L47', 'L48']),
      session(d, 16, 0, 16, 50, tamilTitle, ['TCC1']),
    ],
  ],
);

TimetableDraft worstDraft() {
  final base = (importFromText(text('AP2025264_winter_2025-26'), layouts: seedLayouts) as ImportReady).draft;
  final odd = DraftSession(
    dayLabel: 'THU',
    weekday: DateTime.thursday,
    kind: SessionKind.lab,
    column: 3,
    slot: 'L43',
    courseCode: 'CSE2007',
    component: 'ELA',
    venue: longRoom,
    time: TimeRange(const ClockTime(14, 0), const ClockTime(14, 50)),
    title: longTitle,
  )..mark(DraftField.cell, Certainty.doubtful,
      'The course list says "Embedded Theory" (usually ETH) but the grid says ELA. $longTitle');
  final noTime = DraftSession(
    dayLabel: 'FRI',
    weekday: DateTime.friday,
    kind: SessionKind.theory,
    column: 2,
    slot: 'TCC1',
    courseCode: 'MAT1011',
    component: 'ETH',
    venue: longRoom,
    time: null,
    title: tamilTitle,
  );
  return TimetableDraft(
    source: ImportSource.screenshots,
    sessions: [...base.sessions, odd, noTime],
    withoutClasses: base.withoutClasses,
    notes: ['The course list mixes semesters (AP2025264, AP2025266). Copy one semester at a time.'],
  );
}

Future<void> scrollThrough(WidgetTester tester) async {
  if (find.byType(Scrollable).evaluate().isEmpty) return;
  for (var i = 0; i < 40; i++) {
    final s = tester.state<ScrollableState>(pageScroll);
    if (s.position.pixels >= s.position.maxScrollExtent) break;
    await tester.drag(pageScroll, const Offset(0, -300));
    await tester.pump();
  }
  await settle(tester, frames: 2);
}

Future<void> back(WidgetTester tester) async {
  await tester.pageBack();
  await settle(tester);
}

void main() {
  for (final (size, scale) in [(const Size(320, 640), 2.0), (const Size(390, 844), 1.3)]) {
    for (final theme in [ThemeMode.light, ThemeMode.dark]) {
      final label = '${size.width.toInt()} dp, ${scale}x text, ${theme.name}';

      testWidgets('tabs and import routes fit: $label', (tester) async {
        final h = Harness(clock: () => DateTime.parse('2026-12-17T14:20:00+05:30'));
        await h.seed(worstTimetable);
        await h.pump(tester, size: size, textScale: scale, theme: theme);
        await scrollThrough(tester);
        for (final t in ['Timetable', 'Import', 'Settings']) {
          await tapAndSettle(tester, tab(t));
          await scrollThrough(tester);
        }
        await tapAndSettle(tester, tab('Import'));
        for (final route in ['Copy the page', 'Screenshots', 'Open VTOP in the app']) {
          await tapAndSettle(tester, find.text(route));
          await scrollThrough(tester);
          await back(tester);
        }
        expect(tester.takeException(), isNull);
      });

      testWidgets('empty and unreadable states fit: $label', (tester) async {
        final h = Harness(stored: {'fasd.timetable': 'x'});
        await h.pump(tester, size: size, textScale: scale, theme: theme);
        expect(find.text('Your saved timetable can\'t be read'), findsOneWidget);
        await tapAndSettle(tester, tab('Timetable'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('review screen and its sheets fit: $label', (tester) async {
        final h = Harness()..picked = ['/storage/emulated/0/Pictures/Screenshots/Screenshot_20261217-142000_Chrome_landscape_part_one_of_three.jpg'];
        await h.pump(tester, size: size, textScale: scale, theme: theme);
        final context = tester.element(find.byType(HomeShell));
        ReviewScreen.open(context, worstDraft());
        await settle(tester);
        expect(find.text('Semester name'), findsOneWidget);
        // The doubtful worst-case row opens the edit sheet.
        // Its note is taller than the screen at 2x: tap near its top, not its centre.
        final note = find.textContaining('but the grid says ELA').first;
        await scrollToFind(tester, note);
        await tester.ensureVisible(note);
        await tester.pump();
        await tester.tapAt(tester.getTopLeft(note) + const Offset(8, 8));
        await settle(tester);
        await scrollThrough(tester);
        Navigator.of(tester.element(find.text('Confirm class'))).pop(); // close the sheet
        await settle(tester);
        await tapAndSettle(tester, find.text('Add a class'));
        await tester.enterText(find.widgetWithText(TextField, 'Class'), 'nonsense');
        await tapAndSettle(tester, find.text('Add class'));
        await scrollThrough(tester);
        Navigator.of(tester.element(find.text('Add class'))).pop();
        await settle(tester);
        await scrollThrough(tester); // the rest of the review list
        expect(tester.takeException(), isNull);
      });

      testWidgets('screenshot list with a long file name fits: $label', (tester) async {
        final reader = SlowScreenshotImporter();
        final h = Harness(screenshots: reader)..picked = ['/storage/emulated/0/Pictures/Screenshots/Screenshot_20261217-142000_Chrome_landscape_part_one_of_three.jpg'];
        await h.pump(tester, size: size, textScale: scale, theme: theme);
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Screenshots'));
        await tapAndSettle(tester, find.text('Choose screenshots'));
        await tapAndSettle(tester, find.text('Read screenshots'));
        await scrollToFind(tester, find.text('Reading 1 screenshot…'));
        expect(find.text('Reading 1 screenshot…'), findsOneWidget);
        await scrollThrough(tester);
        reader.finish(const ImportFailed('Reading screenshots is not available in this version yet. '
            'Use "Copy the page" instead.'));
        await settle(tester);
        await scrollThrough(tester);
        expect(tester.takeException(), isNull);
      });

      testWidgets('reminder set-up, Settings with every reliability part, and the pickers fit: $label',
          (tester) async {
        const degraded = ReminderHealth(
            notificationsAllowed: false, exactAlarmsAllowed: false, mode: ReminderMode.off, expected: 18, pending: 0);
        final h = Harness(
          reminders: FakeReminderService(report: degraded, grantNotifications: false),
          clipboard: text('AP2024254_winter_2024-25'),
          stored: {
            ReminderSettingsStore.pausesKey: '[{"from":"2026-12-22","to":"2027-01-02"},{"from":"2027-03-09","to":"2027-03-09"}]',
            ReminderSettingsStore.setupKey: '{"offered":false,"testSentAt":"2026-12-17T08:49:00.000Z"}',
          },
        )
          ..device.manufacturer = 'OnePlus'
          ..device.batteryUnrestricted = false;
        await h.seed(worstTimetable);
        await h.pump(tester, size: size, textScale: scale, theme: theme);
        await scrollThrough(tester); // Today with the "can't appear" notice
        // Save through Review: the set-up sheet, then its refused state.
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await tapAndSettle(tester, find.text('Paste copied page'));
        await scrollThrough(tester);
        await tapAndSettle(tester, find.text('Save timetable'));
        expect(find.text('Get a reminder before each class'), findsOneWidget);
        await scrollThrough(tester);
        await tapAndSettle(tester, find.text('Allow notifications').last);
        await scrollThrough(tester);
        await tapAndSettle(tester, find.text('Not now'));
        await tapAndSettle(tester, tab('Settings'));
        await scrollThrough(tester);
        await tester.drag(pageScroll, const Offset(0, 20000)); // back to the top
        await settle(tester);
        await tapAndSettle(tester, find.text('Add a break'));
        expect(find.text('First day of the break'), findsOneWidget);
        await tapAndSettle(tester, find.text('Cancel'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('review with the semester terms and the time picker fits: $label', (tester) async {
        final h = Harness(clipboard: text('AP2026275_winter_2026-27'));
        await h.pump(tester, size: size, textScale: scale, theme: theme);
        await tapAndSettle(tester, tab('Import'));
        await tapAndSettle(tester, find.text('Copy the page'));
        await tapAndSettle(tester, find.text('Paste copied page'));
        expect(find.text('Short Summer Semester 2026-27'), findsOneWidget);
        await scrollThrough(tester);
        // A draft with periods, to open the edit sheet and its time picker.
        final context = tester.element(find.byType(HomeShell, skipOffstage: false));
        ReviewScreen.open(context, worstDraft());
        await settle(tester);
        final note = find.textContaining('but the grid says ELA').first;
        await scrollToFind(tester, note);
        await tester.ensureVisible(note);
        await tester.pump();
        await tester.tapAt(tester.getTopLeft(note) + const Offset(8, 8));
        await settle(tester);
        await tapAndSettle(tester, find.text('Starts').last);
        // The dial (the default). Its text-entry mode is Flutter's own layout and
        // overflows a 320 dp phone at 2x; not swept here (reported).
        expect(find.byType(TimePickerDialog), findsOneWidget);
        await tapAndSettle(tester, find.text('Cancel'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('loading state fits: $label', (tester) async {
        final h = Harness();
        await h.pump(tester, size: size, textScale: scale, theme: theme, startFirst: false);
        await tester.pump(const Duration(milliseconds: 400));
        expect(find.text('Loading your timetable'), findsOneWidget);
        await h.state.start();
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
