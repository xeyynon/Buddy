/// One row of the VTOP Time Table course list.
class CourseEntry {
  CourseEntry({
    required this.courseCode,
    required this.title,
    required this.courseType,
    required this.credits,
    required this.classNumber,
    required List<String> slots,
    required this.venue,
    this.faculty,
    this.school,
  }) : slots = List.unmodifiable(slots);

  final String courseCode;

  /// As printed, may contain " - " (e.g. "Hashgraph - IDS").
  final String title;

  /// As printed: "Theory Only", "Embedded Theory", "Embedded Lab", "Lab Only",
  /// "Project", "Embedded Project", "Non-Credit Club", ...
  final String courseType;

  /// The C of L T P J C.
  final double credits;

  /// VTOP class number, e.g. AP2025264000407.
  final String classNumber;

  /// Empty for `NILL` (projects, internships, clubs).
  final List<String> slots;

  /// As printed, e.g. `506-CB`, `NIL-ONL`, `ONL01015-ONL`.
  final String venue;

  /// Faculty name and school as printed, when they could be read.
  final String? faculty;
  final String? school;

  /// True when this row has no classes in the grid: `NILL` slots or a `NIL-…`
  /// venue (projects, internships, clubs).
  bool get hasNoClasses => slots.isEmpty || venue.startsWith('NIL');

  @override
  String toString() => 'CourseEntry($courseCode ${slots.isEmpty ? 'NILL' : slots.join('+')} - $venue)';
}

class CourseListResult {
  CourseListResult(List<CourseEntry> entries, List<String> warnings, this.totalCredits)
      : entries = List.unmodifiable(entries),
        warnings = List.unmodifiable(warnings);

  final List<CourseEntry> entries;
  final List<String> warnings;

  /// Total printed under the list ("Total Number Of Credits: 27.0"), if found.
  final double? totalCredits;
}

// `CSE1008 - Theory of Computation ( Theory Only ) 4 0 0 0 4.0 `
final _row = RegExp(r'([A-Z]{3,4}\d{4}) - (.+?) \( ?([A-Za-z][A-Za-z -]*?) ?\) '
    r'(\d+) (\d+) (\d+) (\d+) (\d+(?:\.\d+)?) ');
// `AP2025264000407 B1+TB1+TBB1 - 506-CB `
final _slotVenue = RegExp(r'\b([A-Z]{2}\d{10,}) ((?:[A-Z]+\d*\+)*[A-Z]+\d*) - (\S+) ');
// `Udit Narayana Kar - SCOPE 16-Nov-2025`
final _faculty = RegExp(r'^(.+?) - ([A-Z]{2,8}) \d{2}-[A-Z][a-z]{2}-\d{4}');
final _total = RegExp(r'Total Number Of Credits: (\d+(?:\.\d+)?)');

/// Reads the course list from copied VTOP Time Table text (routes B and C).
///
/// Works on whitespace-flattened text, so tabs turned into spaces or lost line
/// breaks do not matter. Never throws; problems come back as [warnings].
CourseListResult parseCourseList(String text) {
  var flat = text
      .replaceAll(RegExp('[​-‍﻿⁠]'), '')
      .replaceAll(RegExp(r'\s+'), ' ');
  final grid = flat.indexOf('THEORY Start');
  final listPart = grid >= 0 ? flat.substring(0, grid) : flat;
  flat = '$listPart ';

  final rows = _row.allMatches(flat).toList();
  final entries = <CourseEntry>[];
  final warnings = <String>[];
  for (var i = 0; i < rows.length; i++) {
    final m = rows[i];
    final end = i + 1 < rows.length ? rows[i + 1].start : flat.length;
    final rest = flat.substring(m.end, end);
    final sv = _slotVenue.firstMatch(rest);
    if (sv == null) {
      warnings.add('Could not read the slot and room for ${m[1]} (${m[3]}).');
      continue;
    }
    final slotText = sv[2]!;
    final fac = _faculty.firstMatch(rest.substring(sv.end));
    entries.add(CourseEntry(
      courseCode: m[1]!,
      title: m[2]!.trim(),
      courseType: m[3]!.trim(),
      credits: double.parse(m[8]!),
      classNumber: sv[1]!,
      slots: slotText == 'NILL' ? const [] : slotText.split('+'),
      venue: sv[3]!,
      faculty: fac?[1]?.trim(),
      school: fac?[2],
    ));
  }

  // The total is printed after the list, so search the whole text, not listPart.
  final total = _total.firstMatch(text.replaceAll(RegExp(r'\s+'), ' '));
  final printed = total == null ? null : double.parse(total[1]!);
  if (printed != null) {
    final sum = entries.fold<double>(0, (a, e) => a + e.credits);
    if ((sum - printed).abs() > 0.001) {
      warnings.add('The courses read add up to ${_fmt(sum)} credits but VTOP shows '
          '${_fmt(printed)}: a course row may be missing from the copy.');
    }
  }
  return CourseListResult(entries, warnings, printed);
}

String _fmt(double v) => v.toStringAsFixed(1);
