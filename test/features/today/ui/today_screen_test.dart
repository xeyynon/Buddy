import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/widgets.dart';
import 'package:timetable/core/storage/timetable_repository.dart';

import '../../../support/app_harness.dart';
import '../../../support/import_helpers.dart';

void main() {
  testWidgets('damaged saved data: says so plainly and offers Import (data left in place)', (tester) async {
    final h = Harness(stored: {TimetableRepository.storageKey: '{not json'});
    await h.pump(tester);
    expect(find.text('Your saved timetable can\'t be read'), findsOneWidget);
    expect(find.text('The saved data is damaged. Import your timetable again to replace it.'), findsOneWidget);
    expect(h.store.values[TimetableRepository.storageKey], '{not json');
    await tapAndSettle(tester, find.text('Import timetable'));
    expect(find.text('Copy the page'), findsOneWidget);
  });

  testWidgets('data from a newer app version: says to update or re-import', (tester) async {
    final h = Harness(stored: {TimetableRepository.storageKey: '{"schemaVersion": 99, "timetable": {}}'});
    await h.pump(tester);
    expect(find.text('Saved by a newer version of the app'), findsOneWidget);
    expect(find.textContaining('Update the app, or import your timetable again'), findsOneWidget);
  });

  testWidgets('a day without classes (Monday in a TUE–SAT semester): next is tomorrow', (tester) async {
    final h = Harness(clock: () => DateTime.parse('2026-12-14T14:20:00+05:30'));
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester);
    expect(find.text('Monday 14 December'), findsOneWidget);
    expect(find.text('No class right now'), findsOneWidget);
    expect(find.text('No classes today'), findsOneWidget);
    // Tuesday's first registered class is A1 CSE2007 at 09:00 (TEE1 at 08:00 is empty).
    expect(find.text('Tomorrow, Tuesday 15 December'), findsOneWidget);
    expect(find.text('09:00–09:50'), findsOneWidget);
    expect(find.text('101-AB-2'), findsOneWidget);
  });

  testWidgets('before the first class: no current class, countdown to it, today\'s list', (tester) async {
    final h = Harness(clock: () => DateTime.parse('2026-12-17T07:00:00+05:30'));
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester);
    expect(find.text('No class right now'), findsOneWidget);
    expect(find.text('Starts in 1 h'), findsOneWidget);
    // The day's list is headed by the day, not a third "Today" (U-18): the
    // word stays in the app bar and the tab only.
    expect(find.text('Today'), findsNWidgets(2));
    expect(find.text('Thursday'), findsOneWidget);
    // Thursday in this semester: TF1, TC1, TD1, TA1 theory + L43+L44, L45+L46 labs.
    expect(find.text('6 classes'), findsOneWidget);
  });

  testWidgets('during a class the list marks it Now and dims finished ones', (tester) async {
    final h = Harness();
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester, size: const Size(390, 2400)); // tall, so the whole list is built
    expect(find.text('Now'), findsNWidgets(2)); // section heading + the row's status word
    expect(find.text('Done'), findsNWidgets(4)); // TF1, TC1, TD1, TA1 have ended by 14:20
    final ended = tester.widget<SessionRow>(find.ancestor(
        of: find.text('08:00–08:50'), matching: find.byType(SessionRow)));
    // Finished: muted and the word "Done", not tone alone (U-14).
    expect((ended.muted, ended.status), (true, 'Done'));
    final later = tester.widget<SessionRow>(find.ancestor(
        of: find.text('16:00–17:40').last, matching: find.byType(SessionRow)));
    expect((later.muted, later.status), (false, null));
  });

  testWidgets('a semester with no classes says so instead of an empty list', (tester) async {
    final h = Harness();
    await h.seed(timetableOf('AP2026275_winter_2026-27'));
    await h.pump(tester);
    expect(find.text('No classes this semester'), findsOneWidget);
  });
}
