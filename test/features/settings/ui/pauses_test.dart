// Holidays and exams (U-18): breaks added in Settings reach Today, Timetable's
// "today" mark and the reminder service.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';

import '../../../support/app_harness.dart';
import '../../../support/import_helpers.dart';

/// Tue 22 Dec 2026 – Sat 2 Jan 2027, as stored.
const winterBreak = '[{"from":"2026-12-22","to":"2027-01-02"}]';

/// [text] inside the open date dialog (the visible month; neighbours are built too).
Finder inDialog(String text) =>
    find.descendant(of: find.byType(DatePickerDialog), matching: find.text(text)).hitTestable();

void main() {
  testWidgets('add a break with the date picker: listed, stored, and passed to reminders', (tester) async {
    final reminders = FakeReminderService();
    final h = Harness(reminders: reminders);
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester, size: const Size(390, 2400));
    await tapAndSettle(tester, tab('Settings'));
    expect(find.text('No breaks added'), findsOneWidget);
    expect(find.textContaining('Open the app at least once in the two weeks before a break'), findsOneWidget);

    // Two calendar dialogs: today (Thu 17 Dec) is shown first.
    await tapAndSettle(tester, find.text('Add a break'));
    expect(find.text('First day of the break'), findsOneWidget);
    await tapAndSettle(tester, inDialog('22'));
    await tapAndSettle(tester, find.text('OK'));
    expect(find.text('Last day of the break'), findsOneWidget);
    await tapAndSettle(tester, find.byTooltip('Next month'));
    await tapAndSettle(tester, inDialog('2'));
    await tapAndSettle(tester, find.text('OK'));

    expect(find.text('Tuesday 22 December 2026 to Saturday 2 January 2027'), findsOneWidget);
    expect(h.store.values[ReminderSettingsStore.pausesKey], winterBreak);
    final week = reminders.syncs.last.$1;
    expect(week.pauses.single.from, DateTime.utc(2026, 12, 22));
    expect(week.pauses.single.to, DateTime.utc(2027, 1, 2));
    expect(week.isPaused(DateTime.utc(2026, 12, 21)), isFalse);
    expect(week.isPaused(DateTime.utc(2027, 1, 2)), isTrue);
  });

  testWidgets('remove a break, with Undo', (tester) async {
    final reminders = FakeReminderService();
    final h = Harness(reminders: reminders, stored: {ReminderSettingsStore.pausesKey: winterBreak});
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester, size: const Size(390, 2400));
    await tapAndSettle(tester, tab('Settings'));
    await tapAndSettle(tester, find.byTooltip('Remove the break Tuesday 22 December 2026 to Saturday 2 January 2027'));
    expect(find.text('No breaks added'), findsOneWidget);
    expect(h.store.values[ReminderSettingsStore.pausesKey], '[]');
    expect(reminders.syncs.last.$1.pauses, isEmpty);
    await tapAndSettle(tester, find.text('Undo'));
    expect(h.store.values[ReminderSettingsStore.pausesKey], winterBreak);
    expect(reminders.syncs.last.$1.pauses, hasLength(1));
  });

  testWidgets('during a break Today says so and the next class is after it', (tester) async {
    // Wed 23 Dec 2026, 10:00 campus time, inside the break.
    final h = Harness(
      clock: () => DateTime.parse('2026-12-23T10:00:00+05:30'),
      stored: {ReminderSettingsStore.pausesKey: winterBreak},
    );
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester, size: const Size(390, 1600));
    expect(find.text('No classes today: it is in your break from Tuesday 22 December to Saturday 2 January '
        '(Settings, Holidays and exams).'), findsOneWidget);
    expect(find.text('No class right now'), findsOneWidget);
    expect(find.text('No classes on a break day'), findsOneWidget);
    // Sat 2 Jan is still the break, Sun and Mon have no classes: Tue 5 Jan, A1 at 09:00.
    expect(find.text('Tuesday 5 January'), findsOneWidget);
    expect(find.text('09:00–09:50'), findsOneWidget);

    await tapAndSettle(tester, tab('Timetable'));
    expect(find.text('Today, on a break'), findsOneWidget);
  });

  testWidgets('without a break the same Wednesday has its classes and Timetable marks it Today', (tester) async {
    final h = Harness(clock: () => DateTime.parse('2026-12-23T10:00:00+05:30'));
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester, size: const Size(390, 1600));
    expect(find.textContaining('No classes today'), findsNothing);
    expect(find.text('Wednesday'), findsOneWidget);
    await tapAndSettle(tester, tab('Timetable'));
    final marks = find.text('Today');
    expect(find.descendant(of: find.byType(ListView), matching: marks), findsOneWidget);
    // The mark sits in Wednesday's heading.
    expect(tester.getTopLeft(marks.first).dy, closeTo(tester.getTopLeft(find.text('Wednesday')).dy, 8));
  });

  test('stored breaks: damaged entries are skipped, not guessed', () async {
    final h = Harness(stored: {
      ReminderSettingsStore.pausesKey:
          '[{"from":"2027-01-10","to":"2027-01-05"},{"from":"x","to":"2027-01-05"},7,{"from":"2026-12-22","to":"2026-12-22"}]',
    });
    final pauses = await h.state.settingsStore.loadPauses();
    expect([for (final p in pauses) (p.from, p.to)], [(DateTime.utc(2026, 12, 22), DateTime.utc(2026, 12, 22))]);
    expect(await Harness(stored: {ReminderSettingsStore.pausesKey: '{not json'}).state.settingsStore.loadPauses(),
        isEmpty);
  });
}
