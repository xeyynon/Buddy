import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/app.dart';
import 'package:timetable/core/storage/timetable_repository.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/features/review/review_screen.dart';
import 'package:timetable/models/clock_time.dart';
import 'package:timetable/models/timetable.dart';

import '../../../support/app_harness.dart';
import '../../../support/fixture_variants.dart';
import '../../../support/grid_from_copy.dart';
import '../../../support/import_helpers.dart';


Future<void> openReview(WidgetTester tester, Harness h) async {
  await h.pump(tester);
  await tapAndSettle(tester, tab('Import'));
  await tapAndSettle(tester, find.text('Copy the page'));
  await tapAndSettle(tester, find.text('Paste copied page'));
  expect(find.text('Review'), findsOneWidget);
}

/// Scrolls down in steps until [f] matches something (it may match several).
Future<void> scrollTo(WidgetTester tester, Finder f) async {
  for (var i = 0; i < 60 && f.evaluate().isEmpty; i++) {
    await tester.drag(pageScroll, const Offset(0, -200));
    await tester.pump();
  }
  expect(f, findsWidgets);
}

/// Back to the summary at the top of the review list.
Future<void> scrollToTop(WidgetTester tester) async {
  await tester.drag(pageScroll, const Offset(0, 20000));
  await settle(tester);
}

/// Opens the 24-hour time picker of the field labelled [label] in the front
/// sheet, types [hour]:[minute] in its text mode, and confirms.
Future<void> pickTime(WidgetTester tester, String label, int hour, int minute, {bool checkTwentyFour = false}) async {
  await tapAndSettle(tester, find.text(label).last);
  expect(find.byType(TimePickerDialog), findsOneWidget);
  await tapAndSettle(tester, find.byTooltip('Switch to text input mode'));
  if (checkTwentyFour) {
    expect(find.text('AM'), findsNothing);
    expect(find.text('PM'), findsNothing);
  }
  final fields = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
  await tester.enterText(fields.at(0), '$hour');
  await tester.enterText(fields.at(1), minute.toString().padLeft(2, '0'));
  await tapAndSettle(tester, find.text('OK'));
  expect(find.byType(TimePickerDialog), findsNothing);
}

/// What was saved, read back through the real repository.
Future<Timetable> savedTimetable(Harness h) async =>
    (await TimetableRepository(h.store).load() as LoadedTimetable).timetable;

void main() {
  testWidgets('a doubtful class is flagged in words with the importer\'s note', (tester) async {
    final h = Harness(clipboard: copyWithWrongLabEnd());
    await openReview(tester, h);

    expect(find.text('2 periods need checking. Tap a period to correct or confirm it.'), findsOneWidget);
    const message = 'The copy says 16:00–16:45 but the Winter Semester 2024-25 timetable says 16:00–16:50.';
    final note = find.text(message);
    await scrollTo(tester, note);
    // Bring the second flagged row (Friday) into view as well.
    for (var i = 0; i < 20 && note.evaluate().length < 2; i++) {
      await tester.drag(pageScroll, const Offset(0, -100));
      await tester.pump();
    }
    final rows = find.ancestor(of: note, matching: find.byType(InkWell));
    expect(rows, findsNWidgets(2));
    expect(find.text('Check'), findsNWidgets(2));
    // The flagged rows are the two classes in that column, with the copy's time.
    expect(find.descendant(of: rows.at(0), matching: find.textContaining('MAT1011')), findsOneWidget);
    expect(find.descendant(of: rows.at(1), matching: find.textContaining('CSE1005')), findsOneWidget);
    expect(find.descendant(of: rows.at(0), matching: find.text('16:00–16:45')), findsOneWidget);
  });

  testWidgets('correcting the flagged time confirms it and saves the corrected time', (tester) async {
    final h = Harness(clipboard: copyWithWrongLabEnd());
    await openReview(tester, h);
    final note = find.textContaining('The copy says 16:00–16:45');
    await scrollTo(tester, note);
    await tapAndSettle(tester, note.first); // THU L45 MAT1011

    // The time picker is 24-hour (no AM/PM), and an end before the start is refused.
    await pickTime(tester, 'Ends', 15, 0, checkTwentyFour: true);
    await tapAndSettle(tester, find.text('Confirm class'));
    expect(find.text('Must be after the start time'), findsOneWidget);

    await pickTime(tester, 'Ends', 16, 50);
    await tapAndSettle(tester, find.text('Confirm class'));
    await scrollToTop(tester);
    expect(find.text('1 period needs checking. Tap a period to correct or confirm it.'), findsOneWidget);

    await tapAndSettle(tester, find.text('Save timetable'));
    final t = await savedTimetable(h);
    final l45 = t.sessions.singleWhere((s) => s.slots.single == 'L45');
    expect((l45.start, l45.end), (const ClockTime(16, 0), const ClockTime(16, 50)));
    // The other flagged class was saved as imported (the student did not change it).
    final l51 = t.sessions.singleWhere((s) => s.slots.single == 'L51');
    expect((l51.start, l51.end), (const ClockTime(16, 0), const ClockTime(16, 45)));
  });

  testWidgets('editing a room is saved; delete has Undo', (tester) async {
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);

    // Tuesday's first class (A1 CSE2007 at 09:00 per the VTOP grid; TEE1 at 08:00 is empty).
    final a1 = find.text('101-AB-2 · Theory · ETH · A1');
    expect(a1, findsWidgets);
    await tapAndSettle(tester, a1.first);
    await tester.enterText(find.widgetWithText(TextField, 'Room'), '999-XY');
    await tapAndSettle(tester, find.text('Confirm class'));
    expect(find.text('999-XY · Theory · ETH · A1'), findsOneWidget);

    // Delete, then Undo brings it back; delete again and it is gone.
    await tapAndSettle(tester, find.text('999-XY · Theory · ETH · A1'));
    await tapAndSettle(tester, find.text('Delete class'));
    await scrollToTop(tester);
    expect(find.text('21 periods read from copied VTOP page'), findsOneWidget);
    await tapAndSettle(tester, find.text('Undo'));
    await scrollToTop(tester);
    expect(find.text('22 periods read from copied VTOP page'), findsOneWidget);
    await tapAndSettle(tester, find.text('999-XY · Theory · ETH · A1'));
    await tapAndSettle(tester, find.text('Delete class'));
    await scrollToTop(tester);
    expect(find.text('21 periods read from copied VTOP page'), findsOneWidget);

    await tapAndSettle(tester, find.text('Save timetable'));
    final t = await savedTimetable(h);
    expect(t.sessions.length, 21);
    expect(t.sessions.where((s) => s.venue == '999-XY'), isEmpty);
    // The other A1 (Saturday) is untouched.
    expect(t.sessions.where((s) => s.slots.single == 'A1').single.weekday, DateTime.saturday);
  });

  testWidgets('add a class from one typed line and a layout', (tester) async {
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);
    await scrollTo(tester, find.text('Add a class'));
    await tapAndSettle(tester, find.text('Add a class'));

    // The import's own grid is preselected (U-17: the draft carries it).
    expect(find.text('This import'), findsOneWidget);
    expect(find.textContaining('another semester'), findsNothing);
    final line = find.widgetWithText(TextField, 'Class');
    await tester.enterText(line, 'E2 CSE9999 G01');
    await tapAndSettle(tester, find.text('Add class'));
    expect(find.text('Add class'), findsNothing); // the sheet closed
    // E2 is TUE col 11 and WED col 13 in the Winter 2024-25 grid (14:00-14:50, 15:00-15:50).
    await scrollToTop(tester);
    expect(find.text('22 periods read from copied VTOP page'), findsOneWidget);
    expect(find.text('2 periods added by you'), findsOneWidget);
    // Times from the import's own grid count as confirmed: nothing new to check.
    expect(find.text('Nothing flagged. Look them over, then save.'), findsOneWidget);
    expect(find.textContaining('still to check'), findsNothing);

    await tapAndSettle(tester, find.text('Save timetable'));
    final t = await savedTimetable(h);
    final added = t.sessions.where((s) => s.courseCode == 'CSE9999').toList()
      ..sort((a, b) => a.weekday.compareTo(b.weekday));
    expect([for (final s in added) '${s.weekday} ${s.start}-${s.end} ${s.venue}'],
        ['2 14:00-14:50 G01', '3 15:00-15:50 G01']);
  });

  testWidgets('a typed line that is not a class shows the reason in the sheet', (tester) async {
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);
    await scrollTo(tester, find.text('Add a class'));
    await tapAndSettle(tester, find.text('Add a class'));
    await tester.enterText(find.widgetWithText(TextField, 'Class'), 'ZZ9 CSE9999 G01');
    await tapAndSettle(tester, find.text('Add class'));
    expect(find.text("ZZ9 is not a slot in this semester's timetable. Check the slots on VTOP, "
        'or pick another semester in "Class times from".'), findsOneWidget);
  });

  testWidgets('unknown semester: asks for the name, Save says why it is blocked; no-class semester saves',
      (tester) async {
    final h = Harness(clipboard: text('AP2026275_winter_2026-27'));
    await openReview(tester, h);

    expect(find.text('0 periods read from copied VTOP page'), findsOneWidget);
    expect(find.text('This semester has no scheduled classes (only project), so there is nothing to '
        'remind you about.'), findsOneWidget);
    await scrollTo(tester, find.textContaining('BIC4002'));
    expect(find.textContaining('BIC4002'), findsOneWidget);

    // Blocked, with the reason beside the button and at the field (U-09).
    expect(find.text('To save, name the semester.'), findsOneWidget);
    // The reason sits at the field as plain helper text (red only once the student empties it).
    expect(find.textContaining("The copied page doesn't include the semester name. "
        'The year 2026-27 comes from your class numbers.'), findsOneWidget);
    expect(find.textContaining('Needed to save'), findsNothing);
    final save = find.widgetWithText(FilledButton, 'Save timetable');
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    // The internal id is not shown (U-17).
    expect(find.textContaining('AP2026275'), findsNothing);

    // The year comes from the id; the student picks the term (U-03).
    for (final name in ['Fall Semester 2026-27', 'Winter Semester 2026-27', 'Short Summer Semester 2026-27']) {
      expect(find.text(name), findsOneWidget);
    }
    await tapAndSettle(tester, find.text('Winter Semester 2026-27'));
    final field = find.widgetWithText(TextField, 'Semester name');
    expect(tester.widget<TextField>(field).controller!.text, 'Winter Semester 2026-27');
    expect(find.text('To save, name the semester.'), findsNothing);
    // Emptied by hand: now the field itself says it is needed.
    await tester.enterText(field, '');
    await tester.pump();
    expect(find.textContaining('Needed to save. The copied page'), findsOneWidget);
    expect(find.text('To save, name the semester.'), findsOneWidget);
    // Edited by hand to VTOP's exact name: no term is selected, and it is kept as typed.
    await tester.enterText(field, 'Winter Semester 2026-27 Freshers');
    await tester.pump();
    await tapAndSettle(tester, save);

    final t = await savedTimetable(h);
    expect((t.semester, t.sessions.length), ('Winter Semester 2026-27 Freshers', 0));
    expect(find.text('No classes this semester'), findsOneWidget);
  });

  testWidgets('leaving the review asks first; nothing is saved', (tester) async {
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);
    await tester.pageBack();
    await settle(tester);
    expect(find.text('Leave without saving?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Keep checking'));
    expect(find.text('Review'), findsOneWidget);
    await tester.pageBack();
    await settle(tester);
    await tapAndSettle(tester, find.text('Leave'));
    expect(find.text('Review'), findsNothing);
    expect(h.store.values.containsKey(TimetableRepository.storageKey), isFalse);
  });

  testWidgets('one word per count (U-05): Review counts periods and says how Today counts them',
      (tester) async {
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);
    expect(find.text('22 periods read from copied VTOP page'), findsOneWidget);
    expect(find.text('One period per VTOP grid cell. Back-to-back periods of a lab show as one class on '
        'Today and Timetable.'), findsOneWidget);
    expect(find.textContaining('classes read'), findsNothing);
    // Thursday: TF1, TC1, TD1, TA1 + L43, L44, L45, L46 = 8 periods (6 classes on Today).
    await scrollTo(tester, find.text('Thursday'));
    expect(find.text('8 periods'), findsOneWidget);
  });

  testWidgets('flags left unchecked are counted beside Save (U-08)', (tester) async {
    final h = Harness(clipboard: copyWithWrongLabEnd());
    await openReview(tester, h);
    expect(find.text('2 periods still to check'), findsOneWidget);
    final save = find.widgetWithText(FilledButton, 'Save timetable');
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull); // a reminder, not a blocker
  });

  testWidgets('saving a no-class semester over a working timetable warns and asks first (U-10)',
      (tester) async {
    final h = Harness(clipboard: text('AP2026275_winter_2026-27'));
    await h.seed(timetableOf(winter2425));
    await openReview(tester, h);
    // Winter 2024-25 by hand from its grid: TUE 4, WED 3, THU 4 + L43+L44 + L45+L46, FRI 2 + L51+L52,
    // SAT 3 = 19 weekly classes (22 periods).
    expect(find.text('This import has no classes. Saving it replaces Winter Semester 2024-25 and its '
        '19 classes a week, and their reminders stop.'), findsOneWidget);
    await tapAndSettle(tester, find.text('Winter Semester 2026-27'));
    expect(find.text('Saving replaces 19 classes with none'), findsOneWidget);

    await tapAndSettle(tester, find.text('Save timetable'));
    expect(find.text('Replace your timetable with no classes?'), findsOneWidget);
    await tapAndSettle(tester, find.text('Keep current'));
    expect((await savedTimetable(h)).semester, 'Winter Semester 2024-25');
    expect(find.text('Review'), findsOneWidget);

    await tapAndSettle(tester, find.text('Save timetable'));
    await tapAndSettle(tester, find.text('Replace'));
    expect((await savedTimetable(h)).semester, 'Winter Semester 2026-27');
    expect(find.text('No classes this semester'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Import timetable'), findsOneWidget);
  });

  testWidgets('a storage failure is told in plain words, never the exception (U-06)', (tester) async {
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);
    h.store.failWrites = true;
    await tapAndSettle(tester, find.text('Save timetable'));
    expect(find.text("Couldn't save the timetable: the phone's storage did not accept it. Try again. "
        'If it keeps failing, free some storage space first.'), findsOneWidget);
    expect(find.textContaining('disk full'), findsNothing);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('Review'), findsOneWidget);
  });

  testWidgets('TalkBack hears each period in words, with "edit" as its action (U-13)', (tester) async {
    final handle = tester.ensureSemantics();
    final h = Harness(clipboard: text(winter2425));
    await openReview(tester, h);
    final row = find.ancestor(of: find.text('101-AB-2 · Theory · ETH · A1').first, matching: find.byType(InkWell));
    final node = tester.getSemantics(row.first);
    expect(node.label, '09:00 to 09:50. CSE2007, Database Management Systems. room 101-AB-2. Theory. ETH. slot A1');
    expect(node.hint, isEmpty);
    expect(node.hintOverrides?.onTapHint, 'edit this period');
    handle.dispose();
  });

  testWidgets('a screenshots draft also offers its own grid, and added classes are marked Check', (tester) async {
    // Route A drafts carry the grid they took times from but no semester id (DEC-025).
    final seed = seedLayouts.singleWhere((t) => t.semesterId == 'AP2024254');
    final grid = SlotTemplate(campus: seed.campus, semester: null, columns: seed.columns, days: seed.days);
    final draft = TimetableDraft(
        source: ImportSource.screenshots, sessions: [], withoutClasses: [], notes: [], layout: grid);
    final h = Harness();
    await h.pump(tester);
    ReviewScreen.open(tester.element(find.byType(HomeShell)), draft);
    await settle(tester);
    await tapAndSettle(tester, find.text('Add a class'));
    expect(find.text('This import'), findsOneWidget);
    expect(find.text('Added classes will be marked Check: these times are not confirmed for your semester.'),
        findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Class'), 'E2 CSE9999 G01');
    await tapAndSettle(tester, find.text('Add class'));
    await scrollToTop(tester);
    expect(find.text('2 periods added by you'), findsOneWidget);
    expect(find.text('2 periods need checking. Tap a period to correct or confirm it.'), findsOneWidget);
  });

  testWidgets('screenshots carry no semester: term choices for this academic year, hint goes once named (O-07, O-08)',
      (tester) async {
    final draft = TimetableDraft(source: ImportSource.screenshots, sessions: [], withoutClasses: [], notes: []);
    final h = Harness(clock: () => DateTime(2026, 12, 9, 18, 30));
    await h.pump(tester);
    ReviewScreen.open(tester.element(find.byType(HomeShell)), draft);
    await settle(tester);
    expect(find.text('Which semester is this?'), findsOneWidget);
    for (final name in ['Fall Semester 2026-27', 'Winter Semester 2026-27', 'Short Summer Semester 2026-27']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.textContaining("Screenshots don't show the semester name. 2026-27 is this academic year."),
        findsOneWidget);
    await tapAndSettle(tester, find.text('Winter Semester 2026-27'));
    final field = find.widgetWithText(TextField, 'Semester name');
    expect(tester.widget<TextField>(field).controller!.text, 'Winter Semester 2026-27');
    // Named: the "doesn't show the semester" hint is gone (O-08).
    expect(find.textContaining("Screenshots don't show the semester name"), findsNothing);
    // An older semester's screenshots: typed by hand.
    await tester.enterText(field, 'Winter Semester 2025-26');
    await tester.pump();
    expect(find.textContaining("Screenshots don't show the semester name"), findsNothing);
  });

  testWidgets('screenshots: the semesters whose grid matched come first, labelled, and none is picked (O-07)',
      (tester) async {
    // As on the real phone run: the grid matched Fall and Winter 2025-26 (the
    // screenshots were Winter 2025-26) while the clock says 2026-27.
    final draft = TimetableDraft(
        source: ImportSource.screenshots,
        sessions: [],
        withoutClasses: [],
        notes: [],
        matchedSemesters: ['Fall Semester 2025-26', 'Winter Semester 2025-26']);
    final h = Harness(clock: () => DateTime(2026, 12, 9, 18, 30));
    await h.pump(tester);
    ReviewScreen.open(tester.element(find.byType(HomeShell)), draft);
    await settle(tester);

    // Matched names first under their own label, then this academic year's terms.
    const order = [
      'Which semester is this?',
      'Your grid matches these semesters',
      'More than one semester can have the same grid, so yours may not be listed here.',
      'Fall Semester 2025-26',
      'Winter Semester 2025-26',
      'This academic year',
      'Fall Semester 2026-27',
      'Winter Semester 2026-27',
      'Short Summer Semester 2026-27',
    ];
    final tops = [
      for (final t in order) tester.getTopLeft(find.text(t)).dy,
    ];
    for (var i = 1; i < tops.length; i++) {
      expect(tops[i], greaterThan(tops[i - 1]), reason: order[i]);
    }
    expect(find.byType(RadioListTile<String>), findsNWidgets(5));
    expect(find.textContaining("Screenshots don't show the semester name. Pick it from the list, or type it as "
        'VTOP shows it.'), findsOneWidget);

    // Nothing is picked for the student: two semesters can share a grid.
    final field = find.widgetWithText(TextField, 'Semester name');
    String? picked() => tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>)).groupValue;
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(picked(), isNull);
    expect(find.text('To save, name the semester.'), findsOneWidget);

    await tapAndSettle(tester, find.text('Winter Semester 2025-26'));
    expect(tester.widget<TextField>(field).controller!.text, 'Winter Semester 2025-26');
    expect(picked(), 'Winter Semester 2025-26');
    expect(find.text('To save, name the semester.'), findsNothing);

    // The name stays editable; an edited name selects nothing and is saved as typed.
    await tester.enterText(field, 'Winter Semester 2025-26 Freshers');
    await tester.pump();
    expect(picked(), isNull);
    await tester.enterText(field, 'Winter Semester 2025-26');
    await tester.pump();
    expect(picked(), 'Winter Semester 2025-26');
    await tapAndSettle(tester, find.widgetWithText(FilledButton, 'Save timetable'));
    expect((await savedTimetable(h)).semester, 'Winter Semester 2025-26');
  });

  testWidgets('without matched semesters the matched group is not shown (O-07)', (tester) async {
    final draft = TimetableDraft(source: ImportSource.screenshots, sessions: [], withoutClasses: [], notes: []);
    final h = Harness(clock: () => DateTime(2026, 12, 9, 18, 30));
    await h.pump(tester);
    ReviewScreen.open(tester.element(find.byType(HomeShell)), draft);
    await settle(tester);
    expect(find.text('Your grid matches these semesters'), findsNothing);
    expect(find.text('This academic year'), findsNothing);
    expect(find.byType(RadioListTile<String>), findsNWidgets(3));
  });
}
