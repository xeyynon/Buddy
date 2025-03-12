import '../../models/class_session.dart';
import '../../models/clock_time.dart';
import '../../models/time_range.dart';
import 'grid_cell.dart';
import 'raw_grid.dart';

/// Why a grid or stored template could not be turned into a [SlotTemplate].
class TemplateException implements Exception {
  TemplateException(this.message);
  final String message;
  @override
  String toString() => 'TemplateException: $message';
}

/// One grid column's real class times. Lunch columns have neither.
///
/// VTOP adds extra columns to show two slots sharing an hour, printed either one
/// minute later (`09:01`) or with the same time (`10:00` twice). Those are marked
/// [theoryDuplicate] / [labDuplicate] and carry the previous column's real time.
class GridColumn {
  const GridColumn({
    this.theory,
    this.lab,
    this.theoryDuplicate = false,
    this.labDuplicate = false,
  });

  final TimeRange? theory;
  final TimeRange? lab;
  final bool theoryDuplicate;
  final bool labDuplicate;

  bool get isLunch => theory == null && lab == null;

  TimeRange? timeFor(SessionKind kind) => kind == SessionKind.theory ? theory : lab;

  @override
  bool operator ==(Object other) =>
      other is GridColumn &&
      other.theory == theory &&
      other.lab == lab &&
      other.theoryDuplicate == theoryDuplicate &&
      other.labDuplicate == labDuplicate;

  @override
  int get hashCode => Object.hash(theory, lab, theoryDuplicate, labDuplicate);
}

/// Where a slot sits in the grid.
class SlotPosition {
  const SlotPosition(this.weekday, this.kind, this.column);
  final int weekday;
  final SessionKind kind;
  final int column;

  @override
  bool operator ==(Object other) =>
      other is SlotPosition &&
      other.weekday == weekday &&
      other.kind == kind &&
      other.column == column;

  @override
  int get hashCode => Object.hash(weekday, kind, column);

  @override
  String toString() => 'SlotPosition($weekday ${kind.name} col$column)';
}

/// One day row of a template: slot name per column, null for empty or lunch.
class TemplateDay {
  TemplateDay(this.weekday, List<String?> theory, List<String?> lab)
      : theory = List.unmodifiable(theory),
        lab = List.unmodifiable(lab);

  final int weekday;
  final List<String?> theory;
  final List<String?> lab;

  List<String?> row(SessionKind kind) => kind == SessionKind.theory ? theory : lab;
}

/// A semester's slot grid: column times and which slot sits at each position.
///
/// The same for every student of that semester. Read from a grid itself
/// ([SlotTemplate.fromRawGrid]); nothing about slot names, lab numbering or days
/// is assumed (regular semesters are TUE–SAT with slots like `A1`; summer terms
/// are MON–SAT with slots like `TAA` and other lab numbers).
class SlotTemplate {
  SlotTemplate({
    required this.campus,
    required this.semester,
    this.semesterId,
    required List<GridColumn> columns,
    required List<TemplateDay> days,
  })  : columns = List.unmodifiable(columns),
        days = List.unmodifiable(days) {
    _validate();
  }

  final String campus;

  /// As VTOP names it, e.g. "Winter Semester 2025-26"; null when unknown.
  final String? semester;

  /// VTOP's semester id, e.g. `AP2025264` (also the first 9 characters of every
  /// class number in that semester); null when unknown.
  final String? semesterId;
  final List<GridColumn> columns;

  /// In grid order (top to bottom).
  final List<TemplateDay> days;

  static const dayLabels = {
    'MON': DateTime.monday,
    'TUE': DateTime.tuesday,
    'WED': DateTime.wednesday,
    'THU': DateTime.thursday,
    'FRI': DateTime.friday,
    'SAT': DateTime.saturday,
    'SUN': DateTime.sunday,
  };

  /// Builds a template from a grid. Throws [TemplateException] with a reason a
  /// person can act on if the grid is not a usable VTOP timetable grid.
  factory SlotTemplate.fromRawGrid(RawGrid grid,
      {String campus = 'VIT-AP', String? semester, String? semesterId}) {
    final n = grid.theoryStart.length;
    if (n == 0) throw TemplateException('The grid has no columns.');
    for (final (name, row) in [
      ('THEORY End', grid.theoryEnd),
      ('LAB Start', grid.labStart),
      ('LAB End', grid.labEnd),
    ]) {
      if (row.length != n) {
        throw TemplateException('$name row has ${row.length} columns, THEORY Start has $n.');
      }
    }
    bool isLunch(String s) => s.trim().toLowerCase() == 'lunch';
    final lunch = [for (var i = 0; i < n; i++) isLunch(grid.theoryStart[i])];
    for (var i = 0; i < n; i++) {
      final all = [grid.theoryStart[i], grid.theoryEnd[i], grid.labStart[i], grid.labEnd[i]];
      if (all.any(isLunch) && !all.every(isLunch)) {
        throw TemplateException('Column ${i + 1}: "Lunch" is not in all four header rows.');
      }
    }

    List<(TimeRange?, bool)> times(List<String> starts, List<String> ends, String kind) {
      final out = <(TimeRange?, bool)>[];
      ClockTime? prevStart;
      TimeRange? prevReal;
      for (var i = 0; i < n; i++) {
        if (lunch[i]) {
          out.add((null, false));
          prevStart = null;
          prevReal = null;
          continue;
        }
        final ClockTime s, e;
        try {
          s = ClockTime.parse(starts[i]);
          e = ClockTime.parse(ends[i]);
        } on FormatException {
          throw TemplateException(
              '$kind column ${i + 1}: "${starts[i]}"–"${ends[i]}" is not a time.');
        }
        final dup = prevStart != null &&
            prevReal != null &&
            s.minutesOfDay - prevStart.minutesOfDay >= 0 &&
            s.minutesOfDay - prevStart.minutesOfDay <= 1;
        if (dup) {
          out.add((prevReal, true));
        } else {
          if (prevStart != null && !prevStart.isBefore(s)) {
            throw TemplateException('$kind column ${i + 1}: $s does not come after $prevStart.');
          }
          final TimeRange r;
          try {
            r = TimeRange(s, e);
          } on ArgumentError {
            throw TemplateException('$kind column ${i + 1}: ends ($e) before it starts ($s).');
          }
          out.add((r, false));
          prevReal = r;
        }
        prevStart = s;
      }
      return out;
    }

    final theory = times(grid.theoryStart, grid.theoryEnd, 'THEORY');
    final lab = times(grid.labStart, grid.labEnd, 'LAB');
    final columns = [
      for (var i = 0; i < n; i++)
        GridColumn(
          theory: theory[i].$1,
          theoryDuplicate: theory[i].$2,
          lab: lab[i].$1,
          labDuplicate: lab[i].$2,
        ),
    ];

    final days = <TemplateDay>[];
    for (final d in grid.days) {
      final weekday = dayLabels[d.label.trim().toUpperCase()];
      if (weekday == null) throw TemplateException('Unknown day "${d.label}".');
      for (final (name, row) in [('THEORY', d.theory), ('LAB', d.lab)]) {
        if (row.length != n) {
          throw TemplateException('${d.label} $name row has ${row.length} cells, expected $n.');
        }
      }
      days.add(TemplateDay(weekday, [for (final c in d.theory) slotOfCell(c)],
          [for (final c in d.lab) slotOfCell(c)]));
    }
    return SlotTemplate(
        campus: campus, semester: semester, semesterId: semesterId, columns: columns, days: days);
  }

  void _validate() {
    if (columns.isEmpty) throw TemplateException('The template has no columns.');
    if (days.isEmpty) throw TemplateException('The grid has no day rows.');
    final seen = <int>{};
    for (final d in days) {
      if (d.weekday < DateTime.monday || d.weekday > DateTime.sunday) {
        throw TemplateException('Weekday ${d.weekday} is not 1..7.');
      }
      if (!seen.add(d.weekday)) throw TemplateException('Weekday ${d.weekday} appears twice.');
      if (d.theory.length != columns.length || d.lab.length != columns.length) {
        throw TemplateException('Weekday ${d.weekday} row length differs from the columns.');
      }
      for (var i = 0; i < columns.length; i++) {
        if (columns[i].isLunch && (d.theory[i] != null || d.lab[i] != null)) {
          throw TemplateException('Weekday ${d.weekday} has a slot in the Lunch column.');
        }
      }
    }
  }

  /// The slot name a grid cell shows, or null for empty / lunch.
  static String? slotOfCell(String raw) => switch (classifyCell(raw)) {
        EmptyCell() || LunchCell() => null,
        SlotCell(:final slot) => slot,
        RegisteredCell(:final slot) => slot,
      };

  /// True when [grid]'s day rows show exactly this template's slots in the same
  /// days, columns and positions. Ignores the grid's header times, so it also
  /// works for a grid whose class-time rows are missing.
  bool matchesLayoutOf(RawGrid grid) {
    if (grid.days.length != days.length) return false;
    for (var i = 0; i < days.length; i++) {
      final g = grid.days[i];
      final t = days[i];
      if (dayLabels[g.label.trim().toUpperCase()] != t.weekday) return false;
      if (g.theory.length != columns.length || g.lab.length != columns.length) return false;
      for (var c = 0; c < columns.length; c++) {
        if (slotOfCell(g.theory[c]) != t.theory[c] || slotOfCell(g.lab[c]) != t.lab[c]) {
          return false;
        }
      }
    }
    return true;
  }

  /// Columns whose real class time differs from [other] (same column count assumed).
  List<(SessionKind, int)> timeDifferences(SlotTemplate other) => [
        for (var i = 0; i < columns.length && i < other.columns.length; i++)
          for (final kind in SessionKind.values)
            if (columns[i].timeFor(kind) != other.columns[i].timeFor(kind)) (kind, i),
      ];

  List<int> get weekdays => [for (final d in days) d.weekday];

  TemplateDay? day(int weekday) {
    for (final d in days) {
      if (d.weekday == weekday) return d;
    }
    return null;
  }

  /// Slot name at a position, or null for empty / lunch / no such day.
  String? slotAt(int weekday, SessionKind kind, int column) {
    final d = day(weekday);
    if (d == null || column < 0 || column >= columns.length) return null;
    return d.row(kind)[column];
  }

  /// Real class time of a column for theory or lab; null for lunch.
  TimeRange? timeAt(SessionKind kind, int column) => columns[column].timeFor(kind);

  /// Every position where [slot] appears, in grid order.
  List<SlotPosition> positionsOf(String slot) => [
        for (final d in days)
          for (final kind in SessionKind.values)
            for (var i = 0; i < columns.length; i++)
              if (d.row(kind)[i] == slot) SlotPosition(d.weekday, kind, i),
      ];

  /// All slot names in the grid (closed vocabulary for checking OCR text).
  Set<String> get vocabulary => {
        for (final d in days)
          for (final kind in SessionKind.values) ...d.row(kind).whereType<String>(),
      };

  Map<String, Object?> toJson() => {
        'campus': campus,
        'semester': semester,
        if (semesterId != null) 'semesterId': semesterId,
        'columns': [
          for (final c in columns)
            {
              'theory': c.theory?.toString(),
              'theoryDuplicate': c.theoryDuplicate,
              'lab': c.lab?.toString(),
              'labDuplicate': c.labDuplicate,
            },
        ],
        'days': [
          for (final d in days) {'weekday': d.weekday, 'theory': d.theory, 'lab': d.lab},
        ],
      };

  /// Throws [TemplateException] for any missing, ill-typed or inconsistent field.
  factory SlotTemplate.fromJson(Object? json) {
    if (json is! Map) throw TemplateException('Template is not an object.');
    T field<T>(Map m, String key) {
      final v = m[key];
      if (v is! T) throw TemplateException('Template field "$key" missing or not $T.');
      return v;
    }

    TimeRange? range(Object? v) {
      if (v == null) return null;
      if (v is! String) throw TemplateException('Column time "$v" is not text.');
      final parts = v.split('-');
      try {
        if (parts.length != 2) throw const FormatException();
        return TimeRange(ClockTime.parse(parts[0]), ClockTime.parse(parts[1]));
      } on Object {
        throw TemplateException('Column time "$v" is not HH:MM-HH:MM.');
      }
    }

    List<String?> slotRow(Object? v) {
      if (v is! List || v.any((s) => s != null && s is! String)) {
        throw TemplateException('A day row is not a list of slot names.');
      }
      return v.cast<String?>();
    }

    final semester = json['semester'];
    if (semester != null && semester is! String) {
      throw TemplateException('Template field "semester" is not text.');
    }
    final semesterId = json['semesterId'];
    if (semesterId != null && semesterId is! String) {
      throw TemplateException('Template field "semesterId" is not text.');
    }
    return SlotTemplate(
      campus: field<String>(json, 'campus'),
      semester: semester as String?,
      semesterId: semesterId as String?,
      columns: [
        for (final c in field<List>(json, 'columns'))
          if (c is! Map)
            throw TemplateException('A column is not an object.')
          else
            GridColumn(
              theory: range(c['theory']),
              lab: range(c['lab']),
              theoryDuplicate: c['theoryDuplicate'] == true,
              labDuplicate: c['labDuplicate'] == true,
            ),
      ],
      days: [
        for (final d in field<List>(json, 'days'))
          if (d is! Map)
            throw TemplateException('A day is not an object.')
          else
            TemplateDay(field<int>(d, 'weekday'), slotRow(d['theory']), slotRow(d['lab'])),
      ],
    );
  }

  @override
  bool operator ==(Object other) {
    if (other is! SlotTemplate ||
        other.campus != campus ||
        other.semester != semester ||
        other.semesterId != semesterId ||
        other.columns.length != columns.length ||
        other.days.length != days.length) {
      return false;
    }
    for (var i = 0; i < columns.length; i++) {
      if (other.columns[i] != columns[i]) return false;
    }
    for (var i = 0; i < days.length; i++) {
      final a = days[i], b = other.days[i];
      if (a.weekday != b.weekday) return false;
      for (var c = 0; c < columns.length; c++) {
        if (a.theory[c] != b.theory[c] || a.lab[c] != b.lab[c]) return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(campus, semester, columns.length, days.length);
}
