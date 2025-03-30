// End to end with fakes: empty app → paste a real VTOP copy → review → save →
// Today and Timetable show the right classes for a fixed campus time.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/core/storage/timetable_repository.dart';
import 'package:timetable/models/class_session.dart';

import '../support/app_harness.dart';
import '../support/grid_from_copy.dart';
import '../support/import_helpers.dart';

void main() {
  testWidgets('paste the Winter 2024-25 copy, review 22 classes, save, see now/next on Thu 14:20',
      (tester) async {
    final reminders = FakeReminderService();
    final h = Harness(reminders: reminders, clipboard: text('AP2024254_winter_2024-25'));
    await h.pump(tester);

    // Empty state points to Import.
    expect(find.text('No timetable yet'), findsOneWidget);
    await tapAndSettle(tester, find.text('Import timetable'));
    expect(find.text('Copy the page'), findsOneWidget);

    await tapAndSettle(tester, find.text('Copy the page'));
    await tapAndSettle(tester, find.text('Paste copied page'));

    // Review: 22 imported classes (VTOP cells), nothing flagged, name known.
    expect(find.text('Review'), findsOneWidget);
    expect(find.text('22 periods read from copied VTOP page'), findsOneWidget);
    expect(find.text('Nothing flagged. Look them over, then save.'), findsOneWidget);
    expect(find.text('Winter Semester 2024-25'), findsOneWidget);
    expect(find.text('Check'), findsNothing);
    expect(find.textContaining('need checking'), findsNothing);
    // Nothing saved before Save (R-3).
    expect(h.store.values.containsKey(TimetableRepository.storageKey), isFalse);

    await tapAndSettle(tester, find.text('Save timetable'));

    // Saved, reminders rebuilt from the saved week.
    expect(h.store.values.containsKey(TimetableRepository.storageKey), isTrue);
    final (week, settings) = reminders.syncs.last;
    expect(week.sessions.where((s) => s.courseCode == 'CSE2007' && s.kind == SessionKind.lab).single.slots,
        ['L43', 'L44']);
    expect(settings.enabled, isTrue);

    // Today at Thu 17 Dec 2026 14:20 IST.
    expect(find.text('Thursday 17 December'), findsOneWidget);
    expect(find.text('14:20 campus time · Winter Semester 2024-25'), findsOneWidget);
    final now = find.ancestor(of: find.text('Ends in 1 h 20 min'), matching: find.byType(Column)).first;
    expect(find.descendant(of: now, matching: find.text('306-AB-2')), findsOneWidget);
    expect(find.descendant(of: now, matching: find.text('14:00–15:40')), findsOneWidget);
    expect(find.descendant(of: now, matching: find.textContaining('CSE2007')), findsOneWidget);
    expect(find.descendant(of: now, matching: find.text('Lab · L43+L44')), findsOneWidget);

    final next = find.ancestor(of: find.text('Starts in 1 h 40 min'), matching: find.byType(Column)).first;
    expect(find.descendant(of: next, matching: find.textContaining('MAT1011')), findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('16:00–17:40')), findsOneWidget);
    expect(find.descendant(of: next, matching: find.text('301-CB')), findsOneWidget);

    // Timetable tab: the grid's days only (TUE–SAT for this semester).
    await tapAndSettle(tester, tab('Timetable'));
    expect(find.text('Winter Semester 2024-25'), findsOneWidget);
    for (final day in ['Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday']) {
      await tester.scrollUntilVisible(find.text(day), 200, scrollable: pageScroll);
      expect(find.text(day), findsOneWidget);
    }
    await tester.drag(pageScroll, const Offset(0, 5000));
    await settle(tester);
    expect(find.text('Monday', skipOffstage: false), findsNothing);
    expect(find.text('Sunday', skipOffstage: false), findsNothing);
  });

  testWidgets('countdown text moves on as the clock moves (UI timer only)', (tester) async {
    var now = thu1420;
    final h = Harness(clock: () => now);
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester);
    expect(find.text('Starts in 1 h 40 min'), findsOneWidget);
    now = now.add(const Duration(minutes: 5));
    await tester.pump(const Duration(seconds: 21));
    expect(find.text('Starts in 1 h 35 min'), findsOneWidget);
  });
}
