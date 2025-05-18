/// Building a semester name when the import did not name it (U-03).
///
/// VTOP's semester ids encode the academic year: the 4 digits after "AP" are
/// the start year and the next 2 the end year (`AP2026275` → 2026-27; checked
/// on 10 real ids, 2026-12-09). The digit after that is NOT a reliable term
/// code, so the student picks the term.
library;

/// The three kinds of term VTOP names.
enum SemesterTerm { fall, winter, shortSummer }

/// "Fall Semester", "Winter Semester", "Short Summer Semester".
String termLabel(SemesterTerm term) => switch (term) {
      SemesterTerm.fall => 'Fall Semester',
      SemesterTerm.winter => 'Winter Semester',
      SemesterTerm.shortSummer => 'Short Summer Semester',
    };

final _id = RegExp(r'^AP(\d{4})(\d{2})\d$');

/// "2026-27" from `AP2026275`; null when [semesterId] does not have that shape
/// or the end year is not the year after the start year.
String? academicYearOf(String? semesterId) {
  if (semesterId == null) return null;
  final m = _id.firstMatch(semesterId.trim());
  if (m == null) return null;
  final start = int.parse(m.group(1)!);
  final end = int.parse(m.group(2)!);
  if ((start + 1) % 100 != end) return null;
  return '$start-${m.group(2)}';
}

/// "Winter Semester 2026-27".
String semesterName(SemesterTerm term, String academicYear) => '${termLabel(term)} $academicYear';

/// The term whose built name is exactly [name] for [academicYear], if any (so
/// a name the student edited by hand selects no term).
SemesterTerm? termOfName(String name, String academicYear) {
  for (final t in SemesterTerm.values) {
    if (semesterName(t, academicYear) == name.trim()) return t;
  }
  return null;
}

/// The academic year a date falls in: VTOP's year starts with the Fall
/// semester around July (Fall 2026-27 was July-November 2026 and Winter 2026-27
/// starts in December 2026, per the semester list on 2026-12-09). A guess for
/// imports that carry no class numbers (screenshots, bugs.md O-07).
String academicYearAt(DateTime date) {
  final start = date.month >= 7 ? date.year : date.year - 1;
  return '$start-${((start + 1) % 100).toString().padLeft(2, '0')}';
}

/// The names Review offers when the import did not name the semester (O-07):
/// [matched] are the known semesters whose grid the import matched, in their
/// given order, each once; [terms] are the term names for [academicYear]
/// (none when it is null), leaving out any already in [matched]. Nothing is
/// chosen here: two semesters can share a grid, so the student picks.
({List<String> matched, List<String> terms}) semesterChoices({
  List<String> matched = const [],
  String? academicYear,
}) {
  final known = <String>{
    for (final m in matched)
      if (m.trim().isNotEmpty) m.trim(),
  };
  return (
    matched: known.toList(),
    terms: academicYear == null
        ? const []
        : [
            for (final t in SemesterTerm.values)
              if (!known.contains(semesterName(t, academicYear))) semesterName(t, academicYear),
          ],
  );
}
