// TEST-ONLY: reads the 4 header lines + day lines of a VTOP Ctrl+A copy into a
// RawGrid, assuming clean tab-separated lines (true for the fixtures). The real,
// tolerant parser for pasted text is built in chunk 4.
import 'dart:io';

import 'package:timetable/features/import/raw_grid.dart';

RawGrid gridFromCopyFile(String path) {
  final lines = File(path).readAsStringSync().replaceAll('\r', '').split('\n');
  final i = lines.indexWhere((l) => l.startsWith('THEORY\tStart\t'));
  if (i < 0) throw StateError('no grid in $path');
  List<String> cells(String line, int skip) => line.split('\t').sublist(skip);
  final days = <RawDay>[];
  var k = i + 4;
  while (k + 1 < lines.length && RegExp(r'^[A-Z]{3}\tTHEORY\t').hasMatch(lines[k])) {
    final t = lines[k].split('\t');
    days.add(RawDay(t[0], t.sublist(2), cells(lines[k + 1], 1)));
    k += 2;
  }
  return RawGrid(
    theoryStart: cells(lines[i], 2),
    theoryEnd: cells(lines[i + 1], 1),
    labStart: cells(lines[i + 2], 2),
    labEnd: cells(lines[i + 3], 1),
    days: days,
  );
}

const vtopDir = 'test/fixtures/vtop';
String copyOf(String semesterFolder) => '$vtopDir/$semesterFolder/ctrlA_selection.txt';

/// VTOP capture folders that have a grid, with the user's semester number.
const gridSemesters = {
  'AP2023243_fall_2023-24': 'sem1 layout D',
  'AP2023247_winter_2023-24': 'sem2 layout B',
  'AP2024252_fall_2024-25': 'sem3 layout C',
  'AP2024254_winter_2024-25': 'sem4 layout A',
  'AP2024257_summer_2024-25': 'summer 2024-25',
  'AP2025262_fall_2025-26': 'sem5',
  'AP2025264_winter_2025-26': 'sem6',
  'AP2025266_summer_2025-26': 'summer 2025-26',
};

/// The best copy text for a capture folder: the Ctrl+A copy, or the page text
/// for semesters captured without one.
String text(String folder) {
  final f = File('$vtopDir/$folder/ctrlA_selection.txt');
  return (f.existsSync() ? f : File('$vtopDir/$folder/page_text.txt')).readAsStringSync();
}
