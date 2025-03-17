// Joining screenshots, with hand-built screenshot grids (no images, no OCR).
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/shot_reader.dart';
import 'package:timetable/features/import/ocr/stitcher.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';

import '../../../support/grid_from_copy.dart';
import 'ocr_test_support.dart';

final sem4 = gridFromCopyFile(copyOf('AP2024254_winter_2024-25'));

void main() {
  test('hand-typed corner of semester 4 (TUE, labels visible) lands in place, layout found', () {
    // As read off test/fixtures/screenshots/sem4_layoutA.png, TUE rows, first 5 columns.
    final shot = shotOf(0, 'tl', [
      ['TUE', 'THEORY', 'TEE1', 'A1-\nCSE2007-\nETH-101-\nAB-2-ALL', '', 'B1-\nSTS2009-\nTH-307-CB-\nALL', ''],
      ['', 'LAB', 'L1', 'L2', '', 'L3', ''],
    ]);
    final g = stitch([shot], layouts: allLayouts);
    expect(g.layout?.semesterId, 'AP2024254');
    expect(g.placements, [(4, -2)]);
    expect(g.cells[(4, 1)]!.registeredReads.single.canonical, 'A1-CSE2007-ETH-101-AB-2-ALL');
    expect(g.cells[(4, 3)]!.registeredReads.single.canonical, 'B1-STS2009-TH-307-CB-ALL');
    expect(g.cells[(4, 1)]!.green, isTrue);
    expect(g.cells[(5, 0)]!.tokenReads, ['L1']);
    expect(g.cells[(6, 0)]!.covered, isFalse, reason: 'WED was not in the screenshot');
  });

  test('two overlapping screenshots, no known layout: the label-less one is placed by the overlap', () {
    // THU + FRI rows; left shot has the labels and columns up to 15:00,
    // right shot starts at column 6 (11:01) and has no labels.
    final left = sliceShot(0, sem4, fromRow: 8, toRow: 11, fromCol: -2, toCol: 13);
    final right = sliceShot(1, sem4, fromRow: 8, toRow: 11, fromCol: 6, toCol: 21);
    final g = stitch([left, right], layouts: const []);
    expect(g.layout, isNull);
    expect(g.weekdays, [DateTime.thursday, DateTime.friday]);
    // Without a layout the grid starts at THU: THU THEORY is row 4 here.
    expect(g.placements, [(4, -2), (4, 6)]);
    expect(g.cols, 22, reason: 'the right shot shows the end of the grid');
    // L45 (THU LAB, 16:00) is only in the right-hand shot.
    expect(g.cells[(5, 15)]!.registeredReads.single.canonical, 'L45-MAT1011-ELA-301-CB-ALL');
    // An overlapping cell was seen twice.
    expect(g.cells[(5, 11)]!.observations.length, 2);
  });

  test('a label-less screenshot alone is placed by a known layout\'s slot names', () {
    final right = sliceShot(0, sem4, fromRow: 8, toRow: 11, fromCol: 6, toCol: 21);
    final g = stitch([right], layouts: allLayouts);
    expect(g.layout?.semesterId, 'AP2024254');
    expect(g.placements, [(8, 6)], reason: 'THU THEORY is row 8 in TUE..SAT; 11:01 is column 6');
    expect(g.cells[(9, 15)]!.registeredReads.single.slot, 'L45');
  });

  test('the same screenshots in another order give the same grid', () {
    final a = sliceShot(0, sem4, fromRow: 0, toRow: 7, fromCol: -2, toCol: 12);
    final b = sliceShot(1, sem4, fromRow: 0, toRow: 7, fromCol: 8, toCol: 21);
    final g1 = stitch([a, b], layouts: allLayouts);
    final g2 = stitch([sliceShot(0, sem4, fromRow: 0, toRow: 7, fromCol: 8, toCol: 21),
      sliceShot(1, sem4, fromRow: 0, toRow: 7, fromCol: -2, toCol: 12)], layouts: allLayouts);
    expect(g1.placements, [(0, -2), (0, 8)]);
    expect(g2.placements, [(0, 8), (0, -2)]);
  });

  test('a screenshot that matches nothing is reported, not guessed into place', () {
    final good = sliceShot(0, sem4, fromRow: 4, toRow: 7, fromCol: -2, toCol: 12);
    final junk = shotOf(1, 'tl', [
      ['QQ1', 'ZZ9', 'XY2', 'QQ1', 'ZZ9', 'XY2'],
      ['K1', 'K2', 'K3', 'K4', 'K5', 'K6'],
    ]);
    final g = stitch([good, junk], layouts: allLayouts);
    expect(g.placements, [(4, -2), null]);
    expect(g.notes.single, contains('Screenshot 2 could not be matched'));
  });

  test('a label-less screenshot with no layout and no overlap is not guessed', () {
    final right = sliceShot(0, sem4, fromRow: 8, toRow: 11, fromCol: 6, toCol: 21);
    final g = stitch([right], layouts: const []);
    expect(g.placements, [null]);
  });

  test('text in a cut-off cell is not trusted (e.g. "L2" read from a cut "L29")', () {
    // Semester 4, SAT rows, columns 0..7; column 7 is cut by the screen edge.
    final shot = shotOf(0, 'tl', [
      ['SAT', 'THEORY', 'TDD1-\nECE2002-\nTH-323-\nCB-ALL', 'E1', 'SE2', 'C1-\nMAT1011-\nETH-322-\nCB-ALL', '',
        'TBB1', 'G1', 'A1-'],
      ['', 'LAB', 'L25', 'L26', '', 'L27', '', 'L28', '', 'L2'],
    ], clipped: {(0, 9), (1, 9)});
    final g = stitch([shot], layouts: allLayouts);
    expect(g.layout?.semesterId, 'AP2024254');
    expect(g.placements, [(12, -2)]);
    expect(g.cells[(13, 7)]!.tokenReads, isEmpty);
    expect(g.cells[(13, 7)]!.covered, isFalse);
    expect(g.cells[(12, 7)]!.registeredReads, isEmpty, reason: '"A1-" alone is half a class cell');
    expect(g.cells[(12, 3)]!.registeredReads.single.course, 'MAT1011');
  });

  test('left-hand screenshot whose label text OCR missed: placed by the layout, labels inferred', () {
    final full = sliceShot(0, sem4, fromRow: 8, toRow: 11, fromCol: -2, toCol: 12);
    final noLabels = ShotGrid(0, [
      for (final row in full.cells)
        [
          for (var c = 0; c < row.length; c++)
            c < 2 ? const ShotCell(lines: [], tone: CellTone.grey, clipped: false) : row[c],
        ],
    ]);
    final g = stitch([noLabels], layouts: allLayouts);
    expect(g.placements, [(8, -2)]);
    expect(g.cells[(8, 0)]!.registeredReads.single.slot, 'TF1');
  });

  test('a lone "!" in a cell is not a slot (bugs.md O-03)', () {
    expect(observedSlot(const ShotCell(lines: ['!'], tone: CellTone.lab, clipped: false)), isNull);
    expect(observedSlot(const ShotCell(lines: ['L28'], tone: CellTone.lab, clipped: false)), 'L28');
  });
}
