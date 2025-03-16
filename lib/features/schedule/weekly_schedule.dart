import '../../models/class_session.dart';
import 'campus_time.dart';

/// One real occurrence of a weekly class on a specific date.
class ClassOccurrence {
  const ClassOccurrence(this.session, this.start, this.end);

  final ClassSession session;

  /// Instants (UTC).
  final DateTime start;
  final DateTime end;

  @override
  bool operator ==(Object other) =>
      other is ClassOccurrence && other.session == session && other.start == start;

  @override
  int get hashCode => Object.hash(session, start);

  @override
  String toString() => 'ClassOccurrence(${start.toIso8601String()} $session)';
}

/// A span of campus calendar dates (both ends included) with no classes,
/// e.g. a holiday or exam week.
class Pause {
  Pause(DateTime from, DateTime to)
      : from = DateTime.utc(from.year, from.month, from.day),
        to = DateTime.utc(to.year, to.month, to.day) {
    if (this.to.isBefore(this.from)) throw ArgumentError('Pause ends before it starts');
  }

  final DateTime from;
  final DateTime to;

  bool covers(DateTime campusDate) => !campusDate.isBefore(from) && !campusDate.isAfter(to);
}

/// The student's week of classes, ready to ask "what now, what next?".
///
/// Built from the saved sessions. Back-to-back periods of the same course,
/// component and room are merged into one block (e.g. lab L43 14:00–14:50 +
/// L44 14:50–15:40 → 14:00–15:40). Periods with any gap stay separate, exactly
/// as VTOP prints them (MD/decisions.md DEC-018).
class WeeklySchedule {
  WeeklySchedule(List<ClassSession> sessions,
      {this.campus = const CampusTime(), List<Pause> pauses = const []})
      : sessions = List.unmodifiable(mergeBackToBack(sessions)),
        pauses = List.unmodifiable(pauses);

  final CampusTime campus;
  final List<Pause> pauses;

  /// Merged and sorted by weekday, then start time.
  final List<ClassSession> sessions;

  /// How far ahead [next] looks (covers a long vacation pause).
  static const searchDays = 400;

  List<ClassSession> sessionsOn(int weekday) => [for (final s in sessions) if (s.weekday == weekday) s];

  bool isPaused(DateTime campusDate) => pauses.any((p) => p.covers(campusDate));

  /// Occurrences on the campus date of [now] (empty on a paused day).
  List<ClassOccurrence> today(DateTime now) => _onDate(campus.dateOf(now));

  /// The class in progress at [now] (start ≤ now < end), if any.
  ClassOccurrence? current(DateTime now) {
    for (final o in today(now)) {
      if (!now.isBefore(o.start) && now.isBefore(o.end)) return o;
    }
    return null;
  }

  /// The next class to start strictly after [now].
  ClassOccurrence? next(DateTime now) {
    final u = upcoming(now, limit: 1);
    return u.isEmpty ? null : u.first;
  }

  /// Up to [limit] classes starting strictly after [now], in order.
  List<ClassOccurrence> upcoming(DateTime now, {int limit = 10}) {
    final out = <ClassOccurrence>[];
    if (sessions.isEmpty) return out;
    final first = campus.dateOf(now);
    for (var d = 0; d < searchDays && out.length < limit; d++) {
      final date = DateTime.utc(first.year, first.month, first.day + d);
      for (final o in _onDate(date)) {
        if (o.start.isAfter(now)) {
          out.add(o);
          if (out.length == limit) break;
        }
      }
    }
    return out;
  }

  List<ClassOccurrence> _onDate(DateTime campusDate) {
    if (isPaused(campusDate)) return const [];
    return [
      for (final s in sessionsOn(campusDate.weekday))
        ClassOccurrence(s, campus.instantOf(campusDate, s.start), campus.instantOf(campusDate, s.end)),
    ];
  }
}

/// Merges periods where one ends exactly when the next begins, for the same
/// weekday, kind, course, component and venue. Returns sessions sorted by
/// weekday then start.
List<ClassSession> mergeBackToBack(List<ClassSession> input) {
  final sorted = [...input]..sort((a, b) {
      final d = a.weekday.compareTo(b.weekday);
      return d != 0 ? d : a.start.compareTo(b.start);
    });
  final out = <ClassSession>[];
  for (final s in sorted) {
    final i = out.lastIndexWhere((p) =>
        p.weekday == s.weekday &&
        p.end == s.start &&
        p.kind == s.kind &&
        p.courseCode == s.courseCode &&
        p.component == s.component &&
        p.venue == s.venue);
    if (i < 0) {
      out.add(s);
      continue;
    }
    final p = out[i];
    out[i] = ClassSession(
      weekday: p.weekday,
      start: p.start,
      end: s.end,
      kind: p.kind,
      slots: [...p.slots, ...s.slots],
      courseCode: p.courseCode,
      component: p.component,
      venue: p.venue,
      courseTitle: p.courseTitle ?? s.courseTitle,
    );
  }
  out.sort((a, b) {
    final d = a.weekday.compareTo(b.weekday);
    return d != 0 ? d : a.start.compareTo(b.start);
  });
  return out;
}
