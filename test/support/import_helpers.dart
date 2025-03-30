import 'dart:convert';
import 'dart:io';

import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/models/timetable.dart';

import 'grid_from_copy.dart';

/// The shipped seed layouts, read from disk.
final seedLayouts = [
  for (final f in gridSemesters.keys)
    SlotTemplate.fromJson(jsonDecode(File('assets/templates/vitap/$f.json').readAsStringSync())),
];

/// A captured semester imported end to end and confirmed as-is.
Timetable timetableOf(String folder) {
  final r = importFromText(text(folder), layouts: seedLayouts);
  if (r is! ImportReady) throw StateError('import failed: ${(r as ImportFailed).message}');
  final d = r.draft;
  return d.toTimetable(
      semester: d.semesterName ?? folder, campus: 'VIT-AP', importedAt: DateTime.utc(2026, 12, 9));
}
