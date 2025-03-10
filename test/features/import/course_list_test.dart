import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/course_list.dart';

import '../../support/grid_from_copy.dart';

/// Hand-checked from the VTOP pages: rows (Sl.No count) and printed credit total.
const expected = {
  'AP2023243_fall_2023-24': (11, 22.0),
  'AP2023247_winter_2023-24': (10, 22.0),
  'AP2024252_fall_2024-25': (10, 23.0),
  'AP2024254_winter_2024-25': (9, 21.0),
  'AP2024257_summer_2024-25': (5, 10.0),
  'AP2025262_fall_2025-26': (11, 25.0),
  'AP2025264_winter_2025-26': (11, 27.0),
  'AP2025266_summer_2025-26': (4, 11.0),
  'AP2026272_fall_2026-27': (1, 6.0),
  'AP2026275_winter_2026-27': (1, 12.0),
};

void main() {
  group('every semester: all rows read, credits add up, no warnings', () {
    expected.forEach((folder, want) {
      test(folder, () {
        final r = parseCourseList(text(folder));
        expect(r.warnings, isEmpty);
        expect(r.entries.length, want.$1);
        expect(r.totalCredits, want.$2);
      });
    });
  });

  test('a full row, read field by field (Winter 2025-26 row 1)', () {
    final e = parseCourseList(text('AP2025264_winter_2025-26')).entries.first;
    expect(e.courseCode, 'CSE1008');
    expect(e.title, 'Theory of Computation');
    expect(e.courseType, 'Theory Only');
    expect(e.credits, 4.0);
    expect(e.classNumber, 'AP2025264000407');
    expect(e.slots, ['B1', 'TB1', 'TBB1']);
    expect(e.venue, '506-CB');
    expect(e.faculty, 'Udit Narayana Kar');
    expect(e.school, 'SCOPE');
    expect(e.hasNoClasses, isFalse);
  });

  test('a title containing " - ", with NILL slots', () {
    final e = parseCourseList(text('AP2025264_winter_2025-26')).entries.last;
    expect((e.courseCode, e.title, e.courseType), ('INC2075', 'Hashgraph - IDS', 'Project'));
    expect(e.slots, isEmpty);
    expect(e.venue, 'NIL-ONL');
    expect(e.hasNoClasses, isTrue);
  });

  test('a course type containing a hyphen (Non-Credit Club)', () {
    final e = parseCourseList(text('AP2024254_winter_2024-25'))
        .entries
        .singleWhere((e) => e.courseCode == 'EXC1059');
    expect((e.title, e.courseType), ('Entrepreneurship Club', 'Non-Credit Club'));
  });

  test('summer term: long slot lists and a Grade Improvement option line', () {
    final first = parseCourseList(text('AP2024257_summer_2024-25')).entries.first;
    expect(first.courseCode, 'ECE1002');
    expect(first.slots, ['C', 'C1', 'TC', 'TC1', 'TCC', 'TCC1']);
    expect(first.venue, 'G14-CB');
    expect(first.classNumber, 'AP2024257000004');
  });

  test('online lab venue is kept whole', () {
    final e = parseCourseList(text('AP2024252_fall_2024-25'))
        .entries
        .singleWhere((e) => e.courseCode == 'MGT1001');
    expect(e.slots, ['L31', 'L32']);
    expect(e.venue, 'ONL01015-ONL');
  });

  group('survives mangled text (Winter 2025-26)', () {
    final original = text('AP2025264_winter_2025-26');
    final variants = {
      'tabs to spaces': original.replaceAll('\t', '   '),
      'one line': original.replaceAll(RegExp(r'[\r\n]+'), ' '),
      'Windows line endings': original.replaceAll('\n', '\r\n'),
    };
    variants.forEach((name, t) {
      test(name, () {
        final a = parseCourseList(original).entries;
        final b = parseCourseList(t);
        expect(b.warnings, isEmpty);
        expect(b.entries.map((e) => e.toString()), a.map((e) => e.toString()));
        expect(b.entries.map((e) => e.title), a.map((e) => e.title));
      });
    });
  });

  test('a row cut from the copy is reported through the credit total', () {
    final original = text('AP2025264_winter_2025-26');
    final cut = original.replaceFirst(RegExp(r'\n\t4\t[\s\S]*?(?=\n\t5\t)'), '');
    final r = parseCourseList(cut);
    expect(r.entries.length, 10);
    expect(r.warnings.single, contains('add up to 23.0 credits but VTOP shows 27.0'));
  });

  test('text without a course list gives no entries and no crash', () {
    expect(parseCourseList('').entries, isEmpty);
    expect(parseCourseList('Spotlight COE').entries, isEmpty);
  });
}
