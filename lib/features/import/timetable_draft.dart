import '../../models/class_session.dart';
import '../../models/time_range.dart';
import '../../models/timetable.dart';
import 'course_list.dart';
import 'slot_template.dart';

/// How sure the importer is about one field.
enum Certainty {
  /// Read directly and consistent with every check.
  confirmed,

  /// Filled in from another source (e.g. times from a known semester layout
  /// because the copy had no class-time rows). Probably right; show it.
  inferred,

  /// Checks disagree, or a reader was unsure. The student must look at it.
  doubtful,
}

enum DraftField { time, cell, title }

/// One class as imported, before the student confirms it on the review screen.
class DraftSession {
  DraftSession({
    required this.dayLabel,
    required this.weekday,
    required this.kind,
    required this.column,
    required this.slot,
    required this.courseCode,
    required this.component,
    required this.venue,
    required this.time,
    this.title,
    this.courseType,
    Map<DraftField, Certainty>? certainty,
    List<String>? notes,
  })  : certainty = {
          for (final f in DraftField.values) f: Certainty.confirmed,
          ...?certainty,
        },
        notes = [...?notes];

  final String dayLabel;
  final int weekday;
  final SessionKind kind;
  final int column;
  final String slot;
  final String courseCode;
  final String component;
  final String venue;

  /// Null only if no time could be found at all (the draft then needs review).
  final TimeRange? time;
  final String? title;
  final String? courseType;

  final Map<DraftField, Certainty> certainty;

  /// Plain-words reasons for anything not confirmed.
  final List<String> notes;

  void mark(DraftField field, Certainty level, String note) {
    if (level.index > certainty[field]!.index) certainty[field] = level;
    if (!notes.contains(note)) notes.add(note);
  }

  bool get needsReview =>
      time == null || certainty.values.any((c) => c != Certainty.confirmed);

  @override
  String toString() => 'DraftSession($dayLabel ${kind.name} col$column $slot $courseCode '
      '$component $venue ${time ?? 'no time'}${needsReview ? ' REVIEW' : ''})';
}

/// The importer's result: every class it found, how sure it is, and what the
/// student should check. Nothing here is saved until the student confirms.
class TimetableDraft {
  TimetableDraft({
    required this.source,
    required List<DraftSession> sessions,
    required List<CourseEntry> withoutClasses,
    required List<String> notes,
    this.semesterId,
    this.semesterName,
    this.layout,
    List<String> matchedSemesters = const [],
  })  : sessions = List.unmodifiable(sessions),
        withoutClasses = List.unmodifiable(withoutClasses),
        notes = List.unmodifiable(notes),
        matchedSemesters = List.unmodifiable(matchedSemesters);

  final ImportSource source;
  final List<DraftSession> sessions;

  /// Courses with no scheduled classes (projects, internships, clubs).
  final List<CourseEntry> withoutClasses;

  /// Whole-import messages (e.g. course list missing, credits don't add up).
  final List<String> notes;

  /// From the class numbers, e.g. `AP2025264`; null if not in the copy.
  final String? semesterId;

  /// From a known layout with the same id; null if unknown (ask the student).
  final String? semesterName;

  /// The slot grid and times this import read (or, when its own times were
  /// missing, the known layout it used), so classes added on the review screen
  /// get the same times. Null when the import has no grid.
  final SlotTemplate? layout;

  /// Names of the known semesters whose slot grid this import matched, when
  /// the import does not name its semester (screenshots, bugs.md O-07). Only
  /// suggestions: two semesters can share a grid, so none is ever picked for
  /// the student. Empty when nothing matched or the import names its semester.
  final List<String> matchedSemesters;

  List<DraftSession> get toReview => [for (final s in sessions) if (s.needsReview) s];

  /// True when nothing needs the student's attention beyond a final look.
  bool get isClean => toReview.isEmpty && notes.isEmpty;

  /// Builds the timetable to save, after the review screen. Throws [StateError]
  /// if a class still has no time.
  Timetable toTimetable({required String semester, required String campus, required DateTime importedAt}) {
    final missing = sessions.where((s) => s.time == null);
    if (missing.isNotEmpty) {
      throw StateError('${missing.length} class(es) still have no time.');
    }
    return Timetable(
      semester: semester,
      campus: campus,
      importedAt: importedAt,
      source: source,
      sessions: [
        for (final s in sessions)
          ClassSession(
            weekday: s.weekday,
            start: s.time!.start,
            end: s.time!.end,
            kind: s.kind,
            slots: [s.slot],
            courseCode: s.courseCode,
            component: s.component,
            venue: s.venue,
            courseTitle: s.title,
          ),
      ],
    );
  }
}
