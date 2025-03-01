import 'class_session.dart';

/// How a timetable reached the app (MD/decisions.md DEC-011).
enum ImportSource {
  /// Route B: text copied from the VTOP Time Table page.
  copiedText,

  /// Route A: screenshots read with OCR.
  screenshots,

  /// Route C: VTOP opened inside the app.
  vtopInApp,

  /// Typed in by the student.
  manual,
}

/// One semester's weekly classes, as confirmed by the student on the review screen.
class Timetable {
  Timetable({
    required this.semester,
    required this.campus,
    required this.importedAt,
    required this.source,
    required List<ClassSession> sessions,
  }) : sessions = List.unmodifiable(sessions) {
    if (semester.trim().isEmpty) {
      throw ArgumentError.value(semester, 'semester', 'must not be empty');
    }
  }

  /// As VTOP names it, e.g. "Winter Semester 2025-26".
  final String semester;

  /// e.g. "VIT-AP".
  final String campus;

  /// When the student confirmed the import (stored in UTC).
  final DateTime importedAt;
  final ImportSource source;

  /// May be empty: some semesters have no classes (capstone / internship only).
  final List<ClassSession> sessions;

  Map<String, Object?> toJson() => {
        'semester': semester,
        'campus': campus,
        'importedAt': importedAt.toUtc().toIso8601String(),
        'source': source.name,
        'sessions': [for (final s in sessions) s.toJson()],
      };

  /// Strict: throws [FormatException] for any missing or ill-typed field.
  factory Timetable.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('timetable is not an object');
    T field<T>(String key) {
      final v = json[key];
      if (v is! T) throw FormatException('timetable.$key missing or not $T', v);
      return v;
    }

    final importedAt = DateTime.tryParse(field<String>('importedAt'));
    if (importedAt == null) {
      throw FormatException('timetable.importedAt not a date', json['importedAt']);
    }
    final sourceName = field<String>('source');
    final source = ImportSource.values.where((s) => s.name == sourceName);
    if (source.isEmpty) throw FormatException('timetable.source unknown', sourceName);
    try {
      return Timetable(
        semester: field<String>('semester'),
        campus: field<String>('campus'),
        importedAt: importedAt.toUtc(),
        source: source.first,
        sessions: [for (final s in field<List>('sessions')) ClassSession.fromJson(s)],
      );
    } on ArgumentError catch (e) {
      throw FormatException('timetable invalid: ${e.message}');
    }
  }

  @override
  bool operator ==(Object other) {
    if (other is! Timetable ||
        other.semester != semester ||
        other.campus != campus ||
        !other.importedAt.isAtSameMomentAs(importedAt) ||
        other.source != source ||
        other.sessions.length != sessions.length) {
      return false;
    }
    for (var i = 0; i < sessions.length; i++) {
      if (other.sessions[i] != sessions[i]) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(semester, campus,
      importedAt.toUtc().microsecondsSinceEpoch, source, Object.hashAll(sessions));
}
