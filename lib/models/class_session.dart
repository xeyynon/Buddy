import 'clock_time.dart';

/// Theory row or lab row of the VTOP grid.
enum SessionKind { theory, lab }

/// One weekly class block: a course on a weekday between two times, in a room.
///
/// Built from a registered VTOP grid cell such as `A1-CSE2007-ETH-101-AB-2-ALL`:
/// slot `A1`, course `CSE2007`, component `ETH`, venue `101-AB-2`. Consecutive lab
/// periods may later be merged into one session, so [slots] can hold more than one
/// slot (e.g. `[L43, L44]`).
class ClassSession {
  ClassSession({
    required this.weekday,
    required this.start,
    required this.end,
    required this.kind,
    required List<String> slots,
    required this.courseCode,
    required this.component,
    required this.venue,
    this.courseTitle,
  }) : slots = List.unmodifiable(slots) {
    if (weekday < DateTime.monday || weekday > DateTime.sunday) {
      throw ArgumentError.value(weekday, 'weekday', 'must be 1 (Mon) .. 7 (Sun)');
    }
    if (!start.isBefore(end)) {
      throw ArgumentError('start $start must be before end $end');
    }
    if (this.slots.isEmpty || this.slots.any((s) => s.trim().isEmpty)) {
      throw ArgumentError.value(slots, 'slots', 'needs at least one non-empty slot');
    }
    if (courseCode.trim().isEmpty) {
      throw ArgumentError.value(courseCode, 'courseCode', 'must not be empty');
    }
  }

  /// [DateTime.monday] (1) .. [DateTime.sunday] (7). Days come from the grid
  /// (TUE–SAT in regular semesters, MON–SAT in summer terms), never assumed.
  final int weekday;
  final ClockTime start;
  final ClockTime end;
  final SessionKind kind;
  final List<String> slots;
  final String courseCode;

  /// VTOP component code as printed: TH, ETH, ELA, LO, ...
  final String component;

  /// Room as printed, may contain hyphens: `101-AB-2`, `G17-CB`, `ONL01015-ONL`.
  final String venue;

  /// From the course list when available (e.g. "Data Structures and Algorithms").
  final String? courseTitle;

  Map<String, Object?> toJson() => {
        'weekday': weekday,
        'start': start.toString(),
        'end': end.toString(),
        'kind': kind.name,
        'slots': slots,
        'courseCode': courseCode,
        'component': component,
        'venue': venue,
        if (courseTitle != null) 'courseTitle': courseTitle,
      };

  /// Strict: throws [FormatException] for any missing or ill-typed field.
  factory ClassSession.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('session is not an object');
    T field<T>(String key) {
      final v = json[key];
      if (v is! T) throw FormatException('session.$key missing or not $T', v);
      return v;
    }

    final kindName = field<String>('kind');
    final kind = SessionKind.values.where((k) => k.name == kindName);
    if (kind.isEmpty) throw FormatException('session.kind unknown', kindName);
    final slots = field<List>('slots');
    if (slots.any((s) => s is! String)) {
      throw FormatException('session.slots must be strings', slots);
    }
    final title = json['courseTitle'];
    if (title != null && title is! String) {
      throw FormatException('session.courseTitle not a String', title);
    }
    try {
      return ClassSession(
        weekday: field<int>('weekday'),
        start: ClockTime.parse(field<String>('start')),
        end: ClockTime.parse(field<String>('end')),
        kind: kind.first,
        slots: slots.cast<String>(),
        courseCode: field<String>('courseCode'),
        component: field<String>('component'),
        venue: field<String>('venue'),
        courseTitle: title as String?,
      );
    } on ArgumentError catch (e) {
      throw FormatException('session invalid: ${e.message}');
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ClassSession &&
      other.weekday == weekday &&
      other.start == start &&
      other.end == end &&
      other.kind == kind &&
      _listEquals(other.slots, slots) &&
      other.courseCode == courseCode &&
      other.component == component &&
      other.venue == venue &&
      other.courseTitle == courseTitle;

  @override
  int get hashCode => Object.hash(weekday, start, end, kind, Object.hashAll(slots),
      courseCode, component, venue, courseTitle);

  @override
  String toString() =>
      'ClassSession(${_dayNames[weekday - 1]} $start-$end ${slots.join('+')} '
      '$courseCode $component $venue)';
}

const _dayNames = ['MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'];

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
