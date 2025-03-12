import '../../models/class_session.dart';
import '../../models/timetable.dart';
import 'course_join.dart';
import 'course_list.dart';
import 'grid_text_parser.dart';
import 'slot_template.dart';
import 'timetable_draft.dart';

sealed class ImportOutcome {
  const ImportOutcome();
}

class ImportReady extends ImportOutcome {
  const ImportReady(this.draft);
  final TimetableDraft draft;
}

class ImportFailed extends ImportOutcome {
  const ImportFailed(this.message);

  /// Plain words for the student, saying what to do.
  final String message;
}

// Verified on 226 class cells over 8 grids (2026-12-09).
const _rowComponents = {
  SessionKind.theory: {'TH', 'ETH'},
  SessionKind.lab: {'ELA', 'LO'},
};
const _typeComponent = {
  'Theory Only': 'TH',
  'Embedded Theory': 'ETH',
  'Embedded Lab': 'ELA',
  'Lab Only': 'LO',
};

/// Turns copied VTOP Time Table text (route B) or in-app page text (route C)
/// into a [TimetableDraft] for the review screen. Never throws.
///
/// Times come from the copy's own class-time rows (DEC-003). [layouts] (the
/// shipped seed templates) are only a cross-check, and the source of times when
/// the copy has no class-time rows and exactly one known layout matches.
ImportOutcome importFromText(
  String text, {
  required List<SlotTemplate> layouts,
  ImportSource source = ImportSource.copiedText,
}) {
  final parsed = parseGridText(text, allowMissingHeader: true);
  if (parsed is GridParseFailure) {
    // A semester with only projects / internships has a course list but no grid.
    final list = parseCourseList(text);
    if (parsed.error == GridParseError.noGrid &&
        list.entries.isNotEmpty &&
        list.entries.every((e) => e.hasNoClasses)) {
      final notes = [...list.warnings];
      return ImportReady(TimetableDraft(
        source: source,
        sessions: const [],
        withoutClasses: list.entries,
        notes: [
          ...notes,
          'This semester has no scheduled classes (only '
              '${list.entries.map((e) => e.courseType.toLowerCase()).toSet().join(', ')}), '
              'so there is nothing to remind you about.',
        ],
        semesterId: _semesterId(list.entries, notes),
      ));
    }
    return ImportFailed(parsed.message);
  }
  final grid = (parsed as GridParsed).grid;
  final notes = <String>[...parsed.warnings.where((w) => grid.hasHeader || !w.contains('class-time rows'))];

  final courses = parseCourseList(text);
  notes.addAll(courses.warnings);
  final semesterId = _semesterId(courses.entries, notes);

  // Known layouts with exactly this slot grid; prefer the one with our id.
  final sameLayout = layouts.where((t) => t.matchesLayoutOf(grid)).toList()
    ..sort((a, b) => (b.semesterId == semesterId ? 1 : 0) - (a.semesterId == semesterId ? 1 : 0));
  final known = sameLayout.isEmpty ? null : sameLayout.first;

  final SlotTemplate own;
  var timesInferred = false;
  if (grid.hasHeader) {
    try {
      own = SlotTemplate.fromRawGrid(grid, semesterId: semesterId);
    } on TemplateException catch (e) {
      return ImportFailed('The timetable grid could not be read: ${e.message} '
          'Copy the page again; if it keeps happening, the page layout may have changed.');
    }
  } else {
    if (known == null) {
      return const ImportFailed('The class times (THEORY / LAB Start and End rows) are '
          'missing from the copy, and this timetable does not match any semester layout the '
          'app knows. Select all on the Time Table page and copy again.');
    }
    final timesAgree = sameLayout.every((t) => t.timeDifferences(known).isEmpty);
    if (!timesAgree) {
      return const ImportFailed('The class times are missing from the copy and more than '
          'one known semester has this layout with different times. Select all on the Time '
          'Table page and copy again.');
    }
    own = known;
    timesInferred = true;
    notes.add('The class times were not in the copied text, so they were taken from the '
        '${known.semester ?? 'matching'} layout. Check them.');
  }

  final differing = known == null || timesInferred
      ? const <(SessionKind, int)>{}
      : own.timeDifferences(known).toSet();

  final hasList = courses.entries.isNotEmpty;
  if (!hasList) {
    notes.add('The course list was not in the copied text, so course names are missing. '
        'Select all on the page to include it.');
  }
  final check = checkCourses(grid, courses.entries);
  final issues = hasList ? check.issues : const <CourseIssue>[];

  final sessions = <DraftSession>[];
  for (final j in check.cells) {
    final c = j.cell;
    final weekday = SlotTemplate.dayLabels[j.dayLabel.trim().toUpperCase()]!;
    final s = DraftSession(
      dayLabel: j.dayLabel,
      weekday: weekday,
      kind: j.kind,
      column: j.column,
      slot: c.slot,
      courseCode: c.courseCode,
      component: c.component,
      venue: c.venue,
      time: own.timeAt(j.kind, j.column),
      title: j.course?.title,
      courseType: j.course?.courseType,
    );
    if (timesInferred) {
      s.mark(DraftField.time, Certainty.inferred,
          'Time taken from the ${own.semester ?? 'known'} layout (not in the copy).');
    }
    if (differing.contains((j.kind, j.column))) {
      final theirs = known!.timeAt(j.kind, j.column);
      s.mark(DraftField.time, Certainty.doubtful,
          'The copy says ${s.time} but the ${known.semester ?? 'known'} layout says $theirs.');
    }
    final otherRow = _rowComponents[j.kind == SessionKind.theory ? SessionKind.lab : SessionKind.theory]!;
    if (otherRow.contains(c.component)) {
      s.mark(DraftField.cell, Certainty.doubtful,
          '${c.component} is a ${j.kind == SessionKind.theory ? 'lab' : 'theory'} code but this '
          'class is in the ${j.kind == SessionKind.theory ? 'THEORY' : 'LAB'} row.');
    }
    final expected = _typeComponent[j.course?.courseType];
    if (expected != null && expected != c.component) {
      s.mark(DraftField.cell, Certainty.doubtful,
          'The course list says "${j.course!.courseType}" (usually $expected) but the grid says ${c.component}.');
    }
    for (final i in issues) {
      final hit = switch (i) {
        CellIssue(:final dayLabel, :final kind, :final column) =>
          dayLabel == j.dayLabel && kind == j.kind && column == j.column,
        // Flag the classes of that course-list row (e.g. L43 when its pair L44 is missing).
        MissingSlotIssue(:final entry) => identical(entry, j.course),
      };
      if (hit) s.mark(DraftField.cell, Certainty.doubtful, i.message);
    }
    sessions.add(s);
  }
  // Problems that touch no imported class (e.g. a whole course missing from the
  // grid) stay as whole-import notes.
  for (final i in issues) {
    if (!sessions.any((s) => s.notes.contains(i.message))) notes.add(i.message);
  }

  return ImportReady(TimetableDraft(
    source: source,
    sessions: sessions,
    withoutClasses: hasList ? check.withoutClasses : const [],
    notes: notes,
    semesterId: semesterId,
    semesterName: known != null && known.semesterId == semesterId ? known.semester : null,
  ));
}

/// The semester id shared by every class number (first 9 characters,
/// e.g. `AP2025264`), or null. Notes a mix of semesters.
String? _semesterId(List<CourseEntry> entries, List<String> notes) {
  final ids = {for (final e in entries) if (e.classNumber.length >= 9) e.classNumber.substring(0, 9)};
  if (ids.length > 1) {
    notes.add('The course list mixes semesters (${ids.join(', ')}). Copy one semester at a time.');
    return null;
  }
  return ids.isEmpty ? null : ids.first;
}
