import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/review/semester_name.dart';

void main() {
  test('the academic year of every real VTOP semester id (hand-checked against VTOP names)', () {
    // id → the year VTOP prints in that semester's name (test/fixtures/vtop/*/meta.json and the brief).
    const expected = {
      'AP2023243': '2023-24', // Fall Semester 2023-24 Freshers
      'AP2023247': '2023-24', // Winter Semester 2023-24 Freshers
      'AP2024252': '2024-25', // Fall Semester 2024-25
      'AP2024254': '2024-25', // Winter Semester 2024-25
      'AP2024257': '2024-25', // Short Summer Semester I 2024-25
      'AP2025262': '2025-26', // Fall Semester 2025-26
      'AP2025264': '2025-26', // Winter Semester 2025-26
      'AP2025266': '2025-26', // Short Summer Semester I 2025-26
      'AP2026272': '2026-27', // Fall Semester 2026-27
      'AP2026275': '2026-27', // Winter Semester 2026-27
    };
    for (final e in expected.entries) {
      expect(academicYearOf(e.key), e.value, reason: e.key);
    }
  });

  test('anything not shaped like a VTOP id gives no year (nothing is guessed)', () {
    for (final bad in [null, '', 'AP202627', 'AP20262751', 'XP2026275', 'ap2026275', 'AP2026285', 'AP2026265',
        'AP20A6275']) {
      expect(academicYearOf(bad), isNull, reason: '$bad');
    }
    // The century turns over: 2099-00 is start + 1.
    expect(academicYearOf('AP2099002'), '2099-00');
    // Spaces around a copied id are ignored.
    expect(academicYearOf(' AP2026275 '), '2026-27');
  });

  test('a name is built from the term and the year, and read back only when it matches exactly', () {
    expect(semesterName(SemesterTerm.fall, '2026-27'), 'Fall Semester 2026-27');
    expect(semesterName(SemesterTerm.winter, '2026-27'), 'Winter Semester 2026-27');
    expect(semesterName(SemesterTerm.shortSummer, '2026-27'), 'Short Summer Semester 2026-27');
    expect(termOfName('Winter Semester 2026-27', '2026-27'), SemesterTerm.winter);
    expect(termOfName('  Fall Semester 2026-27 ', '2026-27'), SemesterTerm.fall);
    // Edited by hand (VTOP also writes "I" and "Freshers"): no term is selected.
    expect(termOfName('Short Summer Semester I 2026-27', '2026-27'), isNull);
    expect(termOfName('Winter Semester 2026-27 Freshers', '2026-27'), isNull);
    expect(termOfName('Winter Semester 2025-26', '2026-27'), isNull);
  });

  test('academicYearAt: the year turns over in July (Fall starts it)', () {
    expect(academicYearAt(DateTime(2026, 12, 9)), '2026-27');
    expect(academicYearAt(DateTime(2027, 3, 1)), '2026-27');
    expect(academicYearAt(DateTime(2027, 6, 30)), '2026-27');
    expect(academicYearAt(DateTime(2027, 7, 1)), '2027-28');
    expect(academicYearAt(DateTime(2099, 8, 1)), '2099-00');
  });

  test("semesterChoices: matched names first as given, then the year's terms, each name once (O-07)", () {
    // The real phone run: the screenshots' grid matched these two shipped semesters.
    final real = semesterChoices(
        matched: ['Fall Semester 2025-26', 'Winter Semester 2025-26'], academicYear: '2026-27');
    expect(real.matched, ['Fall Semester 2025-26', 'Winter Semester 2025-26']);
    expect(real.terms, ['Fall Semester 2026-27', 'Winter Semester 2026-27', 'Short Summer Semester 2026-27']);

    // A matched name that is also a term of the year is listed once, among the matched.
    final overlap = semesterChoices(
        matched: ['Winter Semester 2026-27', ' Winter Semester 2026-27 ', '', 'Fall Semester 2025-26'],
        academicYear: '2026-27');
    expect(overlap.matched, ['Winter Semester 2026-27', 'Fall Semester 2025-26']);
    expect(overlap.terms, ['Fall Semester 2026-27', 'Short Summer Semester 2026-27']);

    // No year: only the matched names; nothing at all: no choices.
    final noYear = semesterChoices(matched: ['Winter Semester 2024-25']);
    expect(noYear.matched, ['Winter Semester 2024-25']);
    expect(noYear.terms, isEmpty);
    final none = semesterChoices();
    expect([...none.matched, ...none.terms], isEmpty);
  });
}
