import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/manual_entry.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/models/class_session.dart';

import '../../support/import_helpers.dart';

ManualEntry entry(String line) => (parseManualEntry(line) as ManualEntryOk).entry;

/// Winter 2024-25 (layout A, AP2024254), read from the shipped seed.
SlotTemplate get winter2425 => seedLayouts.firstWhere((t) => t.semesterId == 'AP2024254');

String show(DraftSession s) => '${s.dayLabel} ${s.kind.name} ${s.slot} ${s.time} ${s.venue}';

void main() {
  test('every grid position of every typed slot, with times from the layout', () {
    // Positions read by hand from the AP2024254 VTOP copy: A1 = TUE col 1 and
    // SAT col 7, TA1 = THU col 5 (theory header rows 09:00-09:50, 12:00-12:50,
    // 11:00-11:50).
    final r = sessionsFromManualEntry(entry('A1+TA1 CSE2007 101-AB-2 Database Systems'), winter2425,
        semesterId: 'AP2024254');
    final sessions = (r as ManualSessionsOk).sessions;
    expect(sessions.map(show).toList()..sort(), [
      'SAT theory A1 12:00-12:50 101-AB-2',
      'THU theory TA1 11:00-11:50 101-AB-2',
      'TUE theory A1 09:00-09:50 101-AB-2',
    ]);
    expect(sessions.every((s) => s.courseCode == 'CSE2007' && s.title == 'Database Systems'), isTrue);
    expect(sessions.map((s) => s.weekday).toSet(), {DateTime.tuesday, DateTime.thursday, DateTime.saturday});
  });

  test('lab slots land in the lab row; component is left empty (not typed in)', () {
    final r = sessionsFromManualEntry(entry('L43+L44 CSE2007 306-AB-2'), winter2425, semesterId: 'AP2024254');
    final sessions = (r as ManualSessionsOk).sessions;
    expect(sessions.map(show), [
      'THU lab L43 14:00-14:50 306-AB-2',
      'THU lab L44 14:50-15:40 306-AB-2',
    ]);
    expect(sessions.every((s) => s.kind == SessionKind.lab && s.component == ''), isTrue);
  });

  test('same semester as the import: times confirmed, nothing to review', () {
    final r = sessionsFromManualEntry(entry('A1 CSE2007 101-AB-2'), winter2425, semesterId: 'AP2024254');
    expect((r as ManualSessionsOk).sessions.any((s) => s.needsReview), isFalse);
  });

  test('another semester\'s layout: times inferred, with a note naming the layout', () {
    final r = sessionsFromManualEntry(entry('A1 CSE2007 101-AB-2'), winter2425, semesterId: 'AP2026275');
    final s = (r as ManualSessionsOk).sessions.first;
    expect(s.certainty[DraftField.time], Certainty.inferred);
    expect(s.needsReview, isTrue);
    expect(s.notes.single, 'Time taken from the Winter Semester 2024-25 timetable, which you chose. Check it against VTOP.');
  });

  test('no semester id at all also counts as another semester', () {
    final r = sessionsFromManualEntry(entry('A1 CSE2007 101-AB-2'), winter2425);
    expect((r as ManualSessionsOk).sessions.first.certainty[DraftField.time], Certainty.inferred);
  });

  test('a slot the layout does not have is an error, not silently dropped', () {
    final r = sessionsFromManualEntry(entry('A1+ZZ9 CSE2007 101-AB-2'), winter2425, semesterId: 'AP2024254');
    expect((r as ManualSessionsError).message,
        'ZZ9 is not a slot in the Winter Semester 2024-25 timetable. Check the slots on VTOP, or pick another '
        'semester in "Class times from".');
    final two = sessionsFromManualEntry(entry('ZZ8+ZZ9 CSE2007 101-AB-2'), winter2425);
    expect((two as ManualSessionsError).message, startsWith('ZZ8, ZZ9 are not a slot'));
  });

  test("the import's own grid (no semester name) is called this semester's timetable, never a layout", () {
    final own = SlotTemplate(campus: winter2425.campus, semester: null, columns: winter2425.columns, days: winter2425.days);
    final ok = sessionsFromManualEntry(entry('A1 CSE2007 101-AB-2'), own);
    expect((ok as ManualSessionsOk).sessions.first.notes.single,
        'Time taken from the class times in this import. Check it against VTOP.');
    final bad = sessionsFromManualEntry(entry('ZZ9 CSE2007 101-AB-2'), own);
    expect((bad as ManualSessionsError).message,
        "ZZ9 is not a slot in this semester's timetable. Check the slots on VTOP, or pick another semester in "
        '"Class times from".');
  });
}
