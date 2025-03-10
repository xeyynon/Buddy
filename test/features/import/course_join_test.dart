import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/course_join.dart';
import 'package:timetable/features/import/course_list.dart';
import 'package:timetable/features/import/grid_text_parser.dart';
import 'package:timetable/features/import/raw_grid.dart';
import 'package:timetable/models/class_session.dart';

import '../../support/grid_from_copy.dart';

RawGrid gridOf(String t) => (parseGridText(t) as GridParsed).grid;

/// Hand-listed from the raw pages: course rows with no classes in the grid.
const noClasses = {
  'AP2023243_fall_2023-24': <String>[],
  'AP2023247_winter_2023-24': <String>[],
  'AP2024252_fall_2024-25': ['ECS2002'],
  'AP2024254_winter_2024-25': ['EXC1059'],
  'AP2024257_summer_2024-25': <String>[],
  'AP2025262_fall_2025-26': ['INC2001'],
  'AP2025264_winter_2025-26': ['CSE2003', 'CSE4011', 'ECS3001', 'INC2075'],
  'AP2025266_summer_2025-26': <String>[],
};

void main() {
  group('grid and course list agree in every captured semester', () {
    noClasses.forEach((folder, nil) {
      test(folder, () {
        final t = text(folder);
        final check = checkCourses(gridOf(t), parseCourseList(t).entries);
        expect(check.warnings, isEmpty);
        expect(check.cells.every((c) => c.course != null), isTrue);
        expect(check.withoutClasses.map((e) => e.courseCode), nil);
      });
    });
  });

  test('cells get their title and course type (semester 4, THU lab L43)', () {
    final t = text('AP2024254_winter_2024-25');
    final check = checkCourses(gridOf(t), parseCourseList(t).entries);
    final l43 = check.cells.singleWhere((c) => c.cell.slot == 'L43');
    expect((l43.dayLabel, l43.kind, l43.column), ('THU', SessionKind.lab, 11));
    expect(l43.course!.title, 'Database Management Systems');
    expect(l43.course!.courseType, 'Embedded Lab');
    expect(check.cells.length, 22);
  });

  group('disagreements are reported, by name', () {
    final t = text('AP2024254_winter_2024-25');
    final grid = gridOf(t);
    final entries = parseCourseList(t).entries;

    test('a course row missing from the list', () {
      final fewer = entries.where((e) => e.courseCode != 'STS2009').toList();
      final w = checkCourses(grid, fewer).warnings;
      expect(w, contains('TUE: B1 STS2009 in 307-CB is in the grid but not in the course list.'));
      expect(w.length, 3); // B1 on TUE and WED, TB1 on FRI
    });

    test('a slot in the list that the grid does not show', () {
      final changed = [
        for (final e in entries)
          e.courseCode == 'CSE2007' && e.courseType == 'Embedded Theory'
              ? CourseEntry(
                  courseCode: e.courseCode,
                  title: e.title,
                  courseType: e.courseType,
                  credits: e.credits,
                  classNumber: e.classNumber,
                  slots: [...e.slots, 'TAA1'],
                  venue: e.venue)
              : e,
      ];
      expect(checkCourses(grid, changed).warnings,
          ['The course list gives CSE2007 slot TAA1, but the grid does not show it.']);
    });

    test('a room that differs between list and grid', () {
      final moved = [
        for (final e in entries)
          e.courseCode == 'MAT1011' && e.courseType == 'Embedded Lab'
              ? CourseEntry(
                  courseCode: e.courseCode,
                  title: e.title,
                  courseType: e.courseType,
                  credits: e.credits,
                  classNumber: e.classNumber,
                  slots: e.slots,
                  venue: '999-CB')
              : e,
      ];
      final w = checkCourses(grid, moved).warnings;
      expect(w, contains('THU: L45 MAT1011 is in 301-CB in the grid but 999-CB in the course list.'));
    });
  });
}
