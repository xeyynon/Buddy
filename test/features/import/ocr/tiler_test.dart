// O-09: tile geometry, mapping tile reads back to the screenshot, ownership,
// the tiling decision and temp-file cleanup, on hand-built grids.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/pixel_image.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';
import 'package:timetable/features/import/ocr/tiler.dart';

/// [w]x[h] pale-yellow image; dark rules at [xs] / [ys] (interior ones), except
/// where [gaps] says a cell spans the line (a VTOP label cell over two rows):
/// `(lineY, x0, x1)` leaves the horizontal rule at lineY out between x0 and x1.
PixelImage ruledImage(int w, int h, List<int> xs, List<int> ys, {List<(int, int, int)> gaps = const []}) {
  final px = Uint8List(w * h * 4);
  void put(int x, int y, int r, int g, int b) {
    final i = (y * w + x) * 4;
    px[i] = r;
    px[i + 1] = g;
    px[i + 2] = b;
    px[i + 3] = 255;
  }

  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      put(x, y, 255, 255, 204);
    }
  }
  for (final x in xs) {
    if (x <= 0 || x >= w) continue;
    for (var y = 0; y < h; y++) {
      put(x, y, 40, 90, 160);
    }
  }
  for (final y in ys) {
    if (y <= 0 || y >= h) continue;
    for (var x = 0; x < w; x++) {
      if (gaps.any((g) => g.$1 == y && x >= g.$2 && x < g.$3)) continue;
      put(x, y, 40, 90, 160);
    }
  }
  return PixelImage(w, h, px);
}

TableLattice latticeOf(List<int> xs, List<int> ys) => TableLattice(
      xs: xs,
      ys: ys,
      clippedTop: false,
      clippedBottom: false,
      clippedLeft: false,
      clippedRight: false,
      tones: [
        for (var r = 0; r < ys.length - 1; r++) [for (var c = 0; c < xs.length - 1; c++) CellTone.theory],
      ],
    );

/// Answers each tile read with the words the test scripted for that tile index
/// (tile pixels), and checks the tile file while it exists.
class ScriptedEngine implements OcrEngine {
  ScriptedEngine(this.byTile, {this.failAt});
  final Map<int, List<OcrWord>> byTile;
  final int? failAt;
  final paths = <String>[];
  final images = <PixelImage>[];
  List<(int, int)> get sizes => [for (final im in images) (im.width, im.height)];

  @override
  Future<OcrPage> read(String imagePath) async {
    paths.add(imagePath);
    images.add(await const UiImageLoader().load(imagePath));
    final i = paths.length - 1;
    if (i == failAt) throw StateError('native crash in tile $i');
    return OcrPage(byTile[i] ?? const []);
  }

  @override
  Future<void> close() async {}
}

OcrWord word(String text, double l, double t, double r, double b, {bool symbols = true}) {
  final n = text.length;
  final cw = (r - l) / n;
  return OcrWord(text, OcrBox(l, t, r, b), symbols: [
    if (symbols)
      for (var i = 0; i < n; i++) OcrSymbol(text[i], OcrBox(l + i * cw, t, l + (i + 1) * cw, b)),
  ]);
}

void expectBox(OcrBox got, List<double> want) =>
    expect([got.left, got.top, got.right, got.bottom], want, reason: '$got');

void main() {
  // 4x4 cells of 100x50 px; scale 2, tiles at most 700x300 px out:
  // col span 700/2 - 2*50 = 250 -> 2 columns per tile; row span 300/2 - 2*25 =
  // 100 -> 2 rows per tile.
  const xs = [0, 100, 200, 300, 400], ys = [0, 50, 100, 150, 200];
  final lattice = latticeOf(xs, ys);
  final image = ruledImage(400, 200, xs, ys);

  group('planTiles', () {
    test('whole cells, every cell in exactly one tile, margins clamped to the image', () {
      final tiles = planTiles(image, lattice, 2, maxWidth: 700, maxHeight: 300);
      expect([for (final t in tiles) (t.rows, t.cols)], [
        ((0, 2), (0, 2)),
        ((0, 2), (2, 4)),
        ((2, 4), (0, 2)),
        ((2, 4), (2, 4)),
      ]);
      final t0 = tiles[0], t3 = tiles[3];
      expect((t0.srcLeft, t0.srcTop, t0.srcRight, t0.srcBottom), (0, 0, 250, 125));
      expect((t3.srcLeft, t3.srcTop, t3.srcRight, t3.srcBottom), (150, 75, 400, 200));
      expect((t0.outWidth, t0.outHeight), (500, 250));
      expect((t3.outWidth, t3.outHeight), (500, 250));
    });

    test('a cut never runs through a cell that spans two rows', () {
      // Fits 3 rows; but the line at y=150 is not drawn in column 0 (a label
      // over rows 2-3), so the cut moves back to y=100.
      final spanned = ruledImage(400, 200, xs, ys, gaps: [(150, 0, 100)]);
      final cut = planTiles(spanned, lattice, 2, maxWidth: 2000, maxHeight: 420);
      expect([for (final t in cut) t.rows], [(0, 2), (2, 4)]);
      // Same grid with every line drawn: the greedy cut stays.
      final plain = planTiles(image, lattice, 2, maxWidth: 2000, maxHeight: 420);
      expect([for (final t in plain) t.rows], [(0, 3), (3, 4)]);
    });

    test('a row bigger than the cap is scaled down, never past the hard cap', () {
      final tall = latticeOf(const [0, 400], const [0, 3000]);
      final big = ruledImage(400, 3000, const [0, 400], const [0, 3000]);
      final t = planTiles(big, tall, 3).single;
      expect(t.outHeight, lessThanOrEqualTo(hardMaxTilePx));
      expect(t.outWidth / t.outHeight, closeTo(400 / 3000, 0.01));
    });
  });

  group('mergeTilePages', () {
    final tiles = planTiles(image, lattice, 2, maxWidth: 700, maxHeight: 300);

    test('maps tile pixels back: divide by the scale, add the tile origin', () {
      // Tile 3 starts at (150, 75): tile (100, 100)-(140, 120) -> (200, 125)-(220, 135).
      final page = mergeTilePages(lattice, tiles, [
        OcrPage([]),
        OcrPage([]),
        OcrPage([]),
        OcrPage([word('L1', 100, 100, 140, 120)]),
      ]);
      final w = page.words.single;
      expect(w.text, 'L1');
      expectBox(w.box, [200, 125, 220, 135]);
      expectBox(w.symbols[0].box, [200, 125, 210, 135]);
      expectBox(w.symbols[1].box, [210, 125, 220, 135]);
    });

    test('text read twice in overlapping margins is kept once, by the tile owning its cell', () {
      // Screen (210, 30)-(230, 45) is cell (0, 2): owned by tile 1. Tile 0
      // sees it in its right margin at (420, 60)-(460, 90); tile 1 at
      // (120, 60)-(160, 90).
      final page = mergeTilePages(lattice, tiles, [
        OcrPage([word('A1', 220, 60, 260, 90), word('B1', 420, 60, 460, 90)]),
        OcrPage([word('B1', 120, 60, 160, 90)]),
        OcrPage([]),
        OcrPage([]),
      ]);
      expect([for (final w in page.words) w.text], ['A1', 'B1']);
      expectBox(page.words[0].box, [110, 30, 130, 45]);
      expectBox(page.words[1].box, [210, 30, 230, 45]);
    });

    test('a word crossing a tile boundary keeps only its owned characters per tile', () {
      // "13:00|Lunch" style: screen x 190-210 crosses the column line at 200.
      final page = mergeTilePages(lattice, tiles, [
        OcrPage([word('ab', 380, 60, 420, 90)]),
        OcrPage([word('ab', 80, 60, 120, 90)]),
        OcrPage([]),
        OcrPage([]),
      ]);
      expect([for (final w in page.words) w.text], ['a', 'b']);
      expectBox(page.words[0].box, [190, 30, 200, 45]);
      expectBox(page.words[1].box, [200, 30, 210, 45]);
    });

    test('words without characters are kept by their centre; text outside the grid is dropped', () {
      final page = mergeTilePages(lattice, tiles, [
        OcrPage([word('X', 20, 20, 60, 40, symbols: false)]),
        OcrPage([]),
        OcrPage([]),
        OcrPage([word('far', 600, 600, 640, 620, symbols: false)]),
      ]);
      expect([for (final w in page.words) w.text], ['X']);
      expectBox(page.words.single.box, [10, 10, 30, 20]);
    });
  });

  group('ReadQuality', () {
    test('small text and most cells missed: tile, scaled to about 30 px', () {
      const q = ReadQuality(medianCharPx: 13, cellsWithText: 31, cellsExpectingText: 110);
      expect(q.needsTiling, isTrue);
      expect(q.scale, closeTo(30 / 13, 1e-9));
    });
    test('small text but every cell read (sem1-3): one read', () {
      expect(const ReadQuality(medianCharPx: 13, cellsWithText: 99, cellsExpectingText: 99).needsTiling, isFalse);
    });
    test('large text with cells missed (phone shots): one read', () {
      expect(const ReadQuality(medianCharPx: 25, cellsWithText: 3, cellsExpectingText: 5).needsTiling, isFalse);
    });
    test('nothing read in the grid: tile at 3x', () {
      const q = ReadQuality(medianCharPx: null, cellsWithText: 0, cellsExpectingText: 117);
      expect(q.needsTiling, isTrue);
      expect(q.scale, 3);
    });
    test('scale stays between 1.5x and 4x', () {
      expect(const ReadQuality(medianCharPx: 4, cellsWithText: 0, cellsExpectingText: 1).scale, 4);
      expect(const ReadQuality(medianCharPx: 15, cellsWithText: 0, cellsExpectingText: 1).scale, 2);
    });
  });

  group('readTiled', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('tiler_test_'));
    tearDown(() => root.deleteSync(recursive: true));

    test('one read per tile on scaled PNGs named after the screenshot; temp files removed', () async {
      final engine = ScriptedEngine({3: [word('L1', 100, 100, 140, 120)]});
      final page = await readTiled(engine, r'C:\shots\sem4_layoutA.png', image, lattice, 2, tempRoot: root);
      // Default caps fit this small grid in one tile: 400x200 + margins at 2x.
      expect(engine.paths, hasLength(1));
      expect(engine.paths.single.split('/').last, 'sem4_layoutA.png.t0.png');
      expect(engine.sizes.single, (800, 400));
      expect(page.words, isEmpty, reason: 'the scripted word was for tile 3');
      expect(root.listSync(), isEmpty);
    });

    test('several tiles, mapped back with the real renderer', () async {
      final wide = latticeOf([for (var i = 0; i <= 24; i++) i * 100], const [0, 50, 100, 150, 200]);
      final wideImage = ruledImage(2400, 200, wide.xs, wide.ys);
      final plan = planTiles(wideImage, wide, 2);
      expect(plan.length, greaterThan(1));
      final last = plan.length - 1;
      // Centre of cell (0, 23) in the last tile's pixels.
      final t = plan[last];
      final cx = (2350 - t.srcLeft) * t.scaleX, cy = (25 - t.srcTop) * t.scaleY;
      final engine = ScriptedEngine({last: [word('Z9', cx - 20, cy - 10, cx + 20, cy + 10)]});
      final page = await readTiled(engine, 'x/shot.png', wideImage, wide, 2, tempRoot: root);
      expect(engine.paths, hasLength(plan.length));
      for (var i = 0; i < plan.length; i++) {
        expect(engine.paths[i].split('/').last, 'shot.png.t$i.png');
        expect(engine.sizes[i], (plan[i].outWidth, plan[i].outHeight));
      }
      final w = page.words.single;
      expect(wide.cellAt(w.box.centerX, w.box.centerY), (0, 23));
      expect(w.box.centerX, closeTo(2350, 1e-9));
      expect(w.box.centerY, closeTo(25, 1e-9));
      expect(root.listSync(), isEmpty);
      // The pixels match the mapping: the screenshot's rule at x=2300 is at
      // tile x (2300 - 2150) * 2 = 300 (upscaled to about 2 px), cell
      // background 20 px further.
      final tilePx = engine.images[last];
      expect(tilePx.r(300, 50), lessThan(120));
      expect(tilePx.r(320, 50), greaterThan(240));
      expect(tilePx.b(320, 50), lessThan(230));
    });

    test('an engine error in one tile propagates and still removes the temp files', () async {
      final wide = latticeOf([for (var i = 0; i <= 24; i++) i * 100], const [0, 50, 100, 150, 200]);
      final wideImage = ruledImage(2400, 200, wide.xs, wide.ys);
      final engine = ScriptedEngine({}, failAt: 1);
      await expectLater(readTiled(engine, 'shot.png', wideImage, wide, 2, tempRoot: root), throwsStateError);
      expect(engine.paths, hasLength(2));
      expect(root.listSync(), isEmpty);
    });
  });
}
