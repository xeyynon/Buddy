// O-09 on the real fixtures: the tiling decision on the real ML Kit recordings
// (S23 Ultra, 2026-12-09) and the tile plan on the real screenshots.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/pixel_image.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';
import 'package:timetable/features/import/ocr/tiler.dart';

const fx = 'test/fixtures';
const rec = 'test/fixtures/ocr_recordings';
const phone = 'phone_screenshots/AP2025264_s23ultra_landscape';

/// (recording set, image under test/fixtures, should it be tiled).
final fixtures = <(String, String, bool)>[
  for (var i = 1; i <= 8; i++) ('phone_s23ultra_landscape_8_shots', '$phone/shot_$i.png', false),
  for (var i = 1; i <= 10; i++)
    (
      'phone_s23ultra_landscape_10_shots',
      '${phone}_10shots/fasd_test_winter2526_${'$i'.padLeft(2, '0')}.png',
      false,
    ),
  // Same 13 px text as sem4, but ML Kit read every header and class cell.
  for (final s in ['sem1_layoutD', 'sem2_layoutB', 'sem3_layoutC']) (s, 'screenshots/$s.png', false),
  ('sem4_layoutA', 'screenshots/sem4_layoutA.png', true),
  ('classmate_phone_jpg', 'screenshots/classmate_layoutA_phone.jpg', true),
  ('classmate_phone_pageheader_jpg', 'screenshots/classmate_layoutA_phone_pageheader.jpg', true),
  ('desktop_winter_2025-26', 'vtop/AP2025264_winter_2025-26/screenshot.png', true),
];

void main() {
  final available = fixtures.every((f) =>
      File('$fx/${f.$2}').existsSync() && File('$rec/ocr_${f.$1}_${f.$2.split('/').last}.json').existsSync());
  final skip = available ? false : 'recordings or fixture images missing';

  final loaded = <String, (PixelImage, TableLattice, ReadQuality)>{};
  setUpAll(() async {
    if (!available) return;
    for (final (set, img, _) in fixtures) {
      final image = await const UiImageLoader().load('$fx/$img');
      final lattice = detectTable(image)!;
      final page = OcrPage.fromJson(
          jsonDecode(File('$rec/ocr_${set}_${img.split('/').last}.json').readAsStringSync()));
      loaded[img] = (image, lattice, measureRead(page, lattice));
    }
  });

  test('tiled exactly where ML Kit read small text and missed most cells', () {
    for (final (_, img, tiled) in fixtures) {
      final q = loaded[img]!.$3;
      expect(q.needsTiling, tiled, reason: '$img $q');
    }
  }, skip: skip);

  test('every tile plan covers each cell exactly once, cuts on grid lines, stays within the size cap', () {
    for (final (_, img, _) in fixtures) {
      final (image, lattice, q) = loaded[img]!;
      final tiles = planTiles(image, lattice, q.scale);
      final owners = <(int, int), int>{};
      for (final t in tiles) {
        for (var r = t.rows.$1; r < t.rows.$2; r++) {
          for (var c = t.cols.$1; c < t.cols.$2; c++) {
            owners[(r, c)] = (owners[(r, c)] ?? 0) + 1;
          }
        }
        // The owned cells sit inside the source rectangle, margin included.
        expect(t.srcLeft, lessThanOrEqualTo(lattice.xs[t.cols.$1]), reason: '$img $t');
        expect(t.srcRight, greaterThanOrEqualTo(lattice.xs[t.cols.$2]), reason: '$img $t');
        expect(t.srcTop, lessThanOrEqualTo(lattice.ys[t.rows.$1]), reason: '$img $t');
        expect(t.srcBottom, greaterThanOrEqualTo(lattice.ys[t.rows.$2]), reason: '$img $t');
        expect(t.outWidth, lessThanOrEqualTo(hardMaxTilePx), reason: '$img $t');
        expect(t.outHeight, lessThanOrEqualTo(hardMaxTilePx), reason: '$img $t');
      }
      expect(owners.length, lattice.rows * lattice.cols, reason: img);
      expect(owners.values.every((n) => n == 1), isTrue, reason: img);
    }
  }, skip: skip);

  test('report: measurements and tile plans', () {
    for (final (set, img, _) in fixtures) {
      final (image, lattice, q) = loaded[img]!;
      final rowH = [for (var i = 0; i < lattice.rows; i++) lattice.ys[i + 1] - lattice.ys[i]]..sort();
      final colW = [for (var i = 0; i < lattice.cols; i++) lattice.xs[i + 1] - lattice.xs[i]]..sort();
      final tiles = q.needsTiling ? planTiles(image, lattice, q.scale) : const <Tile>[];
      // ignore: avoid_print
      print('$set ${img.split('/').last} ${image.width}x${image.height} grid ${lattice.rows}x${lattice.cols} '
          'rowH ${rowH[rowH.length ~/ 2]} colW ${colW[colW.length ~/ 2]} charPx ${q.medianCharPx} '
          'cells ${q.cellsWithText}/${q.cellsExpectingText} tile ${q.needsTiling}'
          "${q.needsTiling ? " x${q.scale.toStringAsFixed(2)} ${tiles.length} tiles ${tiles.map((t) => "${t.rows}${t.cols} ${t.outWidth}x${t.outHeight}").join(" ")}" : ""}");
    }
  }, skip: skip);
}
