// Grid-line and green-cell detection on the real fixture images (plain Dart,
// pixels decoded by dart:ui; runs in `flutter test`, no phone needed).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/grid_cell.dart';
import 'package:timetable/features/import/ocr/pixel_image.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';

import '../../../support/grid_from_copy.dart';
import 'ocr_test_support.dart';

Future<TableLattice?> latticeOf(String path) async => detectTable(await const UiImageLoader().load(path));

/// Whole-grid (row, col) of every registered cell in an expected.json.
Set<(int, int)> expectedGreen(String name) {
  final j = jsonDecode(File('test/fixtures/screenshots/$name.expected.json').readAsStringSync()) as Map;
  final days = (j['days'] as List).cast<String>();
  return {
    for (final s in (j['sessions'] as List).cast<Map>())
      (4 + 2 * days.indexOf(s['day'] as String) + (s['row'] == 'LAB' ? 1 : 0), s['col'] as int),
  };
}

Set<(int, int)> greenOf(TableLattice l, int ro, int co) => {
      for (var r = 0; r < l.rows; r++)
        for (var c = 0; c < l.cols; c++)
          if (l.tones[r][c] == CellTone.registered && !l.isClipped(r, c)) (r + ro, c + co),
    };

void main() {
  group('whole-grid screenshots: every class cell found, nothing else', () {
    const images = {
      'sem1_layoutD.png': ('sem1_layoutD', 18),
      'sem2_layoutB.png': ('sem2_layoutB', 19),
      'sem3_layoutC.png': ('sem3_layoutC', 19),
      'sem4_layoutA.png': ('sem4_layoutA', 22),
      'classmate_layoutA_phone.jpg': ('classmate_layoutA', 22),
      'classmate_layoutA_phone_pageheader.jpg': ('classmate_layoutA', 22),
    };
    images.forEach((file, want) {
      test(file, () async {
        final l = (await latticeOf('test/fixtures/screenshots/$file'))!;
        expect(l.rows, 4 + 2 * 5, reason: '4 class-time rows + THEORY/LAB for 5 days');
        expect(l.cols, 2 + want.$2, reason: 'two label columns + the time columns');
        // Rows/cols of the lattice are the grid's rows/cols (labels at -2, -1).
        final green = {
          for (var r = 0; r < l.rows; r++)
            for (var c = 0; c < l.cols; c++)
              if (l.tones[r][c] == CellTone.registered) (r, c - 2),
        };
        expect(green, expectedGreen(want.$1));
      });
    });
  });

  test('the low-res JPEG: rules found although they are blurred (not blue)', () async {
    final l = (await latticeOf('test/fixtures/screenshots/classmate_layoutA_phone.jpg'))!;
    // The top rule sits on the image edge, so the first row is kept but flagged.
    expect(l.clippedTop, isTrue);
    expect(l.isClipped(0, 5), isTrue);
    expect(l.isClipped(1, 5), isFalse);
    expect(l.tones[0].skip(2).every((t) => t == CellTone.theoryHeader), isTrue);
    expect(l.tones[2].skip(2).every((t) => t == CellTone.labHeader), isTrue);
  });

  group('phone landscape shots (S23 Ultra): green cells match VTOP, cut-off cells flagged', () {
    final truth = gridFromCopyFile(copyOf('AP2025264_winter_2025-26'));
    for (var i = 0; i < 8; i++) {
      test('shot_${i + 1}', () async {
        final l = (await latticeOf(phoneShots[i]))!;
        final (ro, co) = phoneTruth[i];
        final want = <(int, int)>{};
        for (var r = 0; r < l.rows; r++) {
          for (var c = 0; c < l.cols; c++) {
            final R = r + ro, C = c + co;
            if (l.isClipped(r, c) || R < 4 || C < 0) continue;
            if (classifyCell(truthText(truth, R, C) ?? '') is RegisteredCell) want.add((R, C));
          }
        }
        expect(greenOf(l, ro, co), want);
        // Odd shots are scrolled left (labels visible, right edge cut);
        // even shots scrolled right (a sliver of a column at the left edge).
        expect(l.clippedLeft, i.isOdd);
        expect(l.clippedRight, i.isEven);
      });
    }
  });

  test('shot_1: four class-time rows, the last cut off by the screen edge', () async {
    final l = (await latticeOf(phoneShots[0]))!;
    expect(l.rows, 4);
    expect(l.clippedBottom, isTrue);
    expect([for (final row in l.tones) row[5]],
        [CellTone.theoryHeader, CellTone.theoryHeader, CellTone.labHeader, CellTone.labHeader]);
  });

  test('page captures without a grid on screen give no grid', () async {
    for (final f in ['AP2023243_fall_2023-24', 'AP2023247_winter_2023-24', 'AP2025262_fall_2025-26']) {
      expect(await latticeOf('test/fixtures/vtop/$f/screenshot.png'), isNull, reason: f);
    }
  });

  test('a blank image gives no grid', () {
    final white = PixelImage(200, 100, Uint8List(200 * 100 * 4)..fillRange(0, 200 * 100 * 4, 255));
    expect(detectTable(white), isNull);
  });
}
