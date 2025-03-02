import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/grid_cell.dart';

void main() {
  test('empty markers and blanks', () {
    for (final s in ['-', '--', '---', '------', '_', '___', '', '  ', ' - ']) {
      expect(classifyCell(s), isA<EmptyCell>(), reason: '"$s"');
    }
  });

  test('lunch', () {
    expect(classifyCell('Lunch'), isA<LunchCell>());
    expect(classifyCell('LUNCH'), isA<LunchCell>());
  });

  test('bare slot names stay as written', () {
    for (final s in ['TEE1', 'L31', 'TAA', 'D', 'SC2', 'STA2', 'TGG1', 'CLUBS/ECS', 'ECS', 'CLUB']) {
      final c = classifyCell(s);
      expect(c, isA<SlotCell>(), reason: s);
      expect((c as SlotCell).slot, s);
    }
  });

  group('registered cells are read from both ends', () {
    final cases = {
      'A1-CSE2007-ETH-101-AB-2-ALL': ('A1', 'CSE2007', 'ETH', '101-AB-2'),
      'L43-CSE2007-ELA-306-AB-2-ALL': ('L43', 'CSE2007', 'ELA', '306-AB-2'),
      'L4-ECE1002-ELA-219-A-AB-2-ALL': ('L4', 'ECE1002', 'ELA', '219-A-AB-2'),
      'L31-MGT1001-LO-ONL01015-ONL-ALL': ('L31', 'MGT1001', 'LO', 'ONL01015-ONL'),
      'C2-MAT1011-ETH-G17-CB-ALL': ('C2', 'MAT1011', 'ETH', 'G17-CB'),
      'TFF1-CSE2025-TH-502A-CB-ALL': ('TFF1', 'CSE2025', 'TH', '502A-CB'),
      'TAA-STS2008-TH-G11-CB-ALL': ('TAA', 'STS2008', 'TH', 'G11-CB'),
      'E1-LIB2003-TH-312-AB-2-ALL': ('E1', 'LIB2003', 'TH', '312-AB-2'),
    };
    cases.forEach((raw, want) {
      test(raw, () {
        final c = classifyCell(raw) as RegisteredCell;
        expect((c.slot, c.courseCode, c.component, c.venue), want);
      });
    });

    test('line breaks inside a wrapped cell are ignored', () {
      final c = classifyCell('A1-\nCSE2007-\nETH-101-\nAB-2-ALL') as RegisteredCell;
      expect(c.venue, '101-AB-2');
    });
  });

  test('look-alikes that are not registered cells become slot names', () {
    // no ALL / course code not CCCDDDD / missing venue
    for (final s in ['A1-CSE2007-ETH-101', 'A1-CS207-ETH-101-ALL', 'A1-CSE2007-ETH-ALL', 'A1--ETH-101-ALL']) {
      expect(classifyCell(s), isA<SlotCell>(), reason: s);
    }
  });
}
