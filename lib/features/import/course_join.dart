import '../../models/class_session.dart';
import 'course_list.dart';
import 'grid_cell.dart';
import 'raw_grid.dart';

/// A registered grid cell and the course-list row it belongs to (if found).
class JoinedCell {
  const JoinedCell({
    required this.dayLabel,
    required this.kind,
    required this.column,
    required this.cell,
    required this.course,
  });

  final String dayLabel;
  final SessionKind kind;
  final int column;
  final RegisteredCell cell;
  final CourseEntry? course;
}

/// One disagreement between the course list and the grid.
sealed class CourseIssue {
  const CourseIssue(this.message);
  final String message;
}

/// A grid cell with no course-list row, or with a different room.
class CellIssue extends CourseIssue {
  const CellIssue(super.message, this.dayLabel, this.kind, this.column);
  final String dayLabel;
  final SessionKind kind;
  final int column;
}

/// A course-list row whose slot the grid does not show.
class MissingSlotIssue extends CourseIssue {
  const MissingSlotIssue(super.message, this.entry, this.slot);
  final CourseEntry entry;
  final String slot;
}

class CourseCheck {
  CourseCheck(List<JoinedCell> cells, List<CourseEntry> withoutClasses, List<CourseIssue> issues)
      : cells = List.unmodifiable(cells),
        withoutClasses = List.unmodifiable(withoutClasses),
        issues = List.unmodifiable(issues),
        warnings = List.unmodifiable([for (final i in issues) i.message]);

  final List<CourseIssue> issues;

  /// Every registered grid cell in grid order, with its course row when found.
  final List<JoinedCell> cells;

  /// Course rows that have no classes in the grid (projects, internships, clubs).
  final List<CourseEntry> withoutClasses;

  /// Disagreements between the course list and the grid, in plain words.
  final List<String> warnings;
}

/// Matches registered grid cells to course-list rows (by course code and slot,
/// then venue) and checks both directions. Never throws.
CourseCheck checkCourses(RawGrid grid, List<CourseEntry> entries) {
  final cells = <JoinedCell>[];
  final issues = <CourseIssue>[];

  for (final d in grid.days) {
    for (final (kind, row) in [(SessionKind.theory, d.theory), (SessionKind.lab, d.lab)]) {
      for (var col = 0; col < row.length; col++) {
        final c = classifyCell(row[col]);
        if (c is! RegisteredCell) continue;
        final bySlot = entries
            .where((e) => !e.hasNoClasses && e.courseCode == c.courseCode && e.slots.contains(c.slot))
            .toList();
        final byVenue = bySlot.where((e) => e.venue == c.venue).toList();
        final match = byVenue.isNotEmpty ? byVenue.first : (bySlot.isNotEmpty ? bySlot.first : null);
        if (match == null) {
          issues.add(CellIssue(
              '${d.label}: ${c.slot} ${c.courseCode} in ${c.venue} is in the grid '
              'but not in the course list.',
              d.label, kind, col));
        } else if (match.venue != c.venue) {
          issues.add(CellIssue(
              '${d.label}: ${c.slot} ${c.courseCode} is in ${c.venue} in the grid '
              'but ${match.venue} in the course list.',
              d.label, kind, col));
        }
        cells.add(JoinedCell(dayLabel: d.label, kind: kind, column: col, cell: c, course: match));
      }
    }
  }

  for (final e in entries.where((e) => !e.hasNoClasses)) {
    for (final slot in e.slots) {
      final found = cells.any((j) => j.cell.courseCode == e.courseCode && j.cell.slot == slot);
      if (!found) {
        issues.add(MissingSlotIssue(
            'The course list gives ${e.courseCode} slot $slot, but the grid does not show it.',
            e, slot));
      }
    }
  }

  return CourseCheck(cells, entries.where((e) => e.hasNoClasses).toList(), issues);
}
