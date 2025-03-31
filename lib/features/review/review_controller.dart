import 'package:flutter/foundation.dart';

import '../../models/time_range.dart';
import '../../models/timetable.dart';
import '../import/timetable_draft.dart';

/// The student's working copy of an import on the review screen.
///
/// [DraftSession] is read-only, so edits replace the class with a new one.
/// Nothing is saved from here: [buildTimetable] hands the result to the caller.
class ReviewController extends ChangeNotifier {
  ReviewController(this.draft)
      : _sessions = [...draft.sessions],
        _semester = draft.semesterName ?? '';

  final TimetableDraft draft;
  final List<DraftSession> _sessions;
  final Set<DraftSession> _added = Set.identity();
  String _semester;

  /// Classes the student typed in (not read from the import).
  int get addedCount => _sessions.where(_added.contains).length;

  /// Classes from the import still in the list.
  int get readCount => _sessions.length - addedCount;

  List<DraftSession> get sessions => List.unmodifiable(_sessions);

  /// True when the import did not name the semester and the student must.
  bool get asksSemester => draft.semesterName == null;

  String get semester => _semester;
  set semester(String value) {
    _semester = value;
    notifyListeners();
  }

  int get toReviewCount => _sessions.where((s) => s.needsReview).length;
  int get missingTimeCount => _sessions.where((s) => s.time == null).length;

  /// What must change before Save can run, as short phrases; empty when it can.
  List<String> get blockers => [
        if (_semester.trim().isEmpty) 'name the semester',
        if (missingTimeCount > 0)
          'give ${missingTimeCount == 1 ? '1 period' : '$missingTimeCount periods'} a time or delete '
              '${missingTimeCount == 1 ? 'it' : 'them'}',
      ];

  /// Why Save can't run yet, in plain words; null when it can. Short, because
  /// it sits beside the button; each cause is also shown where it is (U-09).
  String? get saveBlocker {
    final reasons = blockers;
    if (reasons.isEmpty) return null;
    return 'To save, ${reasons.join(' and ')}.';
  }

  /// Replaces a class with the student's corrected values. The student has
  /// looked at it, so every field counts as confirmed and it leaves the
  /// "to check" list.
  void confirm(DraftSession original, {required TimeRange? time, required String venue, String? title}) {
    final i = _indexOf(original);
    final t = title?.trim();
    final replacement = DraftSession(
      dayLabel: original.dayLabel,
      weekday: original.weekday,
      kind: original.kind,
      column: original.column,
      slot: original.slot,
      courseCode: original.courseCode,
      component: original.component,
      venue: venue.trim(),
      time: time,
      title: t == null || t.isEmpty ? null : t,
      courseType: original.courseType,
      notes: original.notes,
    );
    if (_added.contains(original)) _added.add(replacement);
    _sessions[i] = replacement;
    notifyListeners();
  }

  /// Removes a class; returns where it was, for Undo.
  int delete(DraftSession session) {
    final i = _indexOf(session);
    _sessions.removeAt(i);
    notifyListeners();
    return i;
  }

  void restore(int index, DraftSession session) {
    _sessions.insert(index.clamp(0, _sessions.length), session);
    notifyListeners();
  }

  void add(List<DraftSession> added) {
    _sessions.addAll(added);
    _added.addAll(added);
    notifyListeners();
  }

  /// The timetable to save. Throws [StateError] if [saveBlocker] is not null.
  Timetable buildTimetable(DateTime importedAt) {
    final blocker = saveBlocker;
    if (blocker != null) throw StateError(blocker);
    final edited = TimetableDraft(
      source: draft.source,
      sessions: _sessions,
      withoutClasses: draft.withoutClasses,
      notes: draft.notes,
      semesterId: draft.semesterId,
      semesterName: _semester.trim(),
      layout: draft.layout,
      matchedSemesters: draft.matchedSemesters,
    );
    return edited.toTimetable(semester: _semester.trim(), campus: 'VIT-AP', importedAt: importedAt.toUtc());
  }

  int _indexOf(DraftSession s) {
    final i = _sessions.indexWhere((x) => identical(x, s));
    if (i < 0) throw StateError('Class not in this review');
    return i;
  }
}
