import 'dart:io';
import 'dart:ui' as ui;

import 'ocr_engine.dart';
import 'pixel_image.dart';
import 'shot_reader.dart';
import 'table_detector.dart';

// Tiled, upscaled OCR for screenshots whose text is too small for ML Kit
// (bugs.md O-09).
//
// Why: ML Kit asks for Latin characters of at least 16x16 px and gains nothing
// above 24x24 px (developers.google.com/ml-kit/vision/text-recognition/v2/android,
// "Input image guidelines", read 2026-12-09). Measured on the fixtures with the
// real recordings (2026-12-09, characters inside the detected grid): the S23
// landscape phone shots have a median character height of 25-33 px and read
// well; every whole-grid screenshot has 8-13 px, and four of them
// (sem4_layoutA, the desktop Winter 2025-26 capture, both classmate JPEGs) came
// back with only 0-28 % of the header and class cells read. sem1-3 have the
// same 13 px text but 100 % of those cells read, so text size alone does not
// predict the failure: the rule needs both. That upscaling fixes sem4 (13 px,
// like the passing sem1-3) is a hypothesis until it is re-recorded on a phone.

/// Below this median character height (px) text counts as small: ML Kit's own
/// documented minimum. Measured gap: largest small-text image 13 px, smallest
/// phone shot 25 px.
const smallTextPx = 16.0;

/// Below this share of header / class cells with any text the first read
/// counts as incomplete. Measured gap: failing images 0-28 %, passing
/// whole-grid images 100 % (phone shots go as low as 60 %, but their text is
/// large, so this test never applies to them).
const minCellCoverage = 0.9;

/// Character height the tiles are scaled to: about what the phone shots that
/// read well have (25-33 px), above ML Kit's 24 px "no further benefit".
const targetTextPx = 30.0;

/// Tile output size: the size class of the phone screenshots ML Kit reads well
/// (2316x1080). A single row or column larger than this is scaled down instead,
/// never above [hardMaxTilePx].
const maxTileWidth = 2400;
const maxTileHeight = 1200;
const hardMaxTilePx = 4000;

/// What the first, whole-image read says about the text.
class ReadQuality {
  const ReadQuality({required this.medianCharPx, required this.cellsWithText, required this.cellsExpectingText});

  /// Median height of the characters (or words, when the engine gives no
  /// characters) whose centre lies in the grid; null when nothing was read there.
  final double? medianCharPx;

  /// Header cells (THEORY / LAB times) and registered (green) class cells:
  /// VTOP always prints text in them, so an empty one is a missed read.
  final int cellsWithText;
  final int cellsExpectingText;

  double get coverage => cellsExpectingText == 0 ? 1 : cellsWithText / cellsExpectingText;

  /// Small text and an incomplete read. Large-text screenshots never qualify,
  /// so they keep the single whole-image read.
  bool get needsTiling {
    final h = medianCharPx;
    // Nothing read in the grid at all: nothing to lose by reading tiles.
    if (h == null) return true;
    return h < smallTextPx && coverage < minCellCoverage;
  }

  /// Upscale that brings the text to [targetTextPx]; 3x when no text was seen.
  double get scale {
    final h = medianCharPx;
    if (h == null || h <= 0) return 3;
    return (targetTextPx / h).clamp(1.5, 4.0);
  }

  @override
  String toString() => 'ReadQuality(charPx: $medianCharPx, cells $cellsWithText/$cellsExpectingText)';
}

ReadQuality measureRead(OcrPage page, TableLattice lattice) {
  final heights = <double>[];
  for (final w in page.words) {
    if (w.symbols.isEmpty) {
      if (lattice.cellAt(w.box.centerX, w.box.centerY) != null) heights.add(w.box.height);
      continue;
    }
    for (final s in w.symbols) {
      if (lattice.cellAt(s.box.centerX, s.box.centerY) != null) heights.add(s.box.height);
    }
  }
  heights.sort();
  final shot = readShot(0, lattice, page);
  var expecting = 0, read = 0;
  for (final row in shot.cells) {
    for (final cell in row) {
      if (cell.tone == CellTone.registered ||
          cell.tone == CellTone.theoryHeader ||
          cell.tone == CellTone.labHeader) {
        expecting++;
        if (!cell.isBlank) read++;
      }
    }
  }
  return ReadQuality(
    medianCharPx: heights.isEmpty ? null : heights[heights.length ~/ 2],
    cellsWithText: read,
    cellsExpectingText: expecting,
  );
}

/// One piece of the grid read on its own.
class Tile {
  const Tile({
    required this.rows,
    required this.cols,
    required this.srcLeft,
    required this.srcTop,
    required this.srcRight,
    required this.srcBottom,
    required this.outWidth,
    required this.outHeight,
  });

  /// Grid cells this tile owns: rows `rows.$1 <= r < rows.$2`, same for cols.
  /// Text is kept only from the tile that owns its cell, so every cell is read
  /// exactly once although the tiles overlap by their margins.
  final (int, int) rows;
  final (int, int) cols;

  /// Source rectangle in the screenshot: the owned cells plus a margin, so a
  /// word that crosses a grid line is not cut in half.
  final int srcLeft, srcTop, srcRight, srcBottom;
  final int outWidth, outHeight;

  double get scaleX => outWidth / (srcRight - srcLeft);
  double get scaleY => outHeight / (srcBottom - srcTop);

  bool owns((int, int) cell) => cell.$1 >= rows.$1 && cell.$1 < rows.$2 && cell.$2 >= cols.$1 && cell.$2 < cols.$2;

  /// Tile pixels -> screenshot pixels.
  OcrBox toImage(OcrBox b) => OcrBox(
        srcLeft + b.left / scaleX,
        srcTop + b.top / scaleY,
        srcLeft + b.right / scaleX,
        srcTop + b.bottom / scaleY,
      );

  @override
  String toString() => 'Tile(rows $rows, cols $cols, src ($srcLeft,$srcTop)-($srcRight,$srcBottom), out ${outWidth}x$outHeight)';
}

/// Splits the grid into tiles of whole cells, each at most
/// [maxTileWidth] x [maxTileHeight] after scaling by [scale].
List<Tile> planTiles(PixelImage image, TableLattice lattice, double scale,
    {int maxWidth = maxTileWidth, int maxHeight = maxTileHeight}) {
  int median(List<int> edges) {
    final d = [for (var i = 0; i < edges.length - 1; i++) edges[i + 1] - edges[i]]..sort();
    return d[d.length ~/ 2];
  }

  final padX = median(lattice.xs) ~/ 2, padY = median(lattice.ys) ~/ 2;
  final colGroups = _groups(lattice.xs, (maxWidth / scale).floor() - 2 * padX,
      (i) => _ruleAcross(image, lattice, vertical: true, index: i));
  final rowGroups = _groups(lattice.ys, (maxHeight / scale).floor() - 2 * padY,
      (i) => _ruleAcross(image, lattice, vertical: false, index: i));
  return [
    for (final rg in rowGroups)
      for (final cg in colGroups) _tile(image, lattice, rg, cg, padX, padY, scale),
  ];
}

Tile _tile(PixelImage image, TableLattice l, (int, int) rows, (int, int) cols, int padX, int padY, double scale) {
  final left = (l.xs[cols.$1] - padX).clamp(0, image.width);
  final right = (l.xs[cols.$2] + padX).clamp(0, image.width);
  final top = (l.ys[rows.$1] - padY).clamp(0, image.height);
  final bottom = (l.ys[rows.$2] + padY).clamp(0, image.height);
  final w = right - left, h = bottom - top;
  // A single row / column wider than the cap: scale less rather than exceed it.
  final s = [scale, hardMaxTilePx / w, hardMaxTilePx / h].reduce((a, b) => a < b ? a : b);
  return Tile(
    rows: rows,
    cols: cols,
    srcLeft: left,
    srcTop: top,
    srcRight: right,
    srcBottom: bottom,
    outWidth: (w * s).round(),
    outHeight: (h * s).round(),
  );
}

/// Greedy runs of bands between [edges] whose span fits [maxSpan]. A cut is
/// moved back to the nearest line that is ruled across the whole grid when
/// there is one: VTOP's day / THEORY / LAB labels span two rows and sit right
/// on the line between them, and a cut there would read them twice or never.
List<(int, int)> _groups(List<int> edges, int maxSpan, bool Function(int index) clean) {
  final out = <(int, int)>[];
  final n = edges.length - 1;
  var start = 0;
  while (start < n) {
    var end = start + 1;
    while (end < n && edges[end + 1] - edges[start] <= maxSpan) {
      end++;
    }
    if (end < n && !clean(end)) {
      var back = end - 1;
      while (back > start && !clean(back)) {
        back--;
      }
      if (back > start) end = back;
    }
    out.add((start, end));
    start = end;
  }
  return out;
}

int _lum(PixelImage im, int x, int y) => (im.r(x, y) * 299 + im.g(x, y) * 587 + im.b(x, y) * 114) ~/ 1000;

/// Whether grid line [index] (of ys, or of xs when [vertical]) is drawn through
/// every cell it borders, i.e. no cell spans across it. Same "darker than 3 px
/// on both sides" test as the detector.
bool _ruleAcross(PixelImage im, TableLattice l, {required bool vertical, required int index}) {
  const d = 3, contrast = 14;
  final pos = vertical ? l.xs[index] : l.ys[index];
  final cross = vertical ? l.ys : l.xs;
  final limit = vertical ? im.width : im.height;
  bool on(int along, int at) {
    if (at - d < 0 || at + d >= limit) return false;
    int px(int a) => vertical ? _lum(im, a, along) : _lum(im, along, a);
    final c = px(at);
    return c + contrast < px(at - d) && c + contrast < px(at + d);
  }

  for (var k = 0; k < cross.length - 1; k++) {
    var hit = 0, n = 0;
    for (var a = cross[k] + 2; a < cross[k + 1] - 2; a++) {
      n++;
      if (on(a, pos - 1) || on(a, pos) || on(a, pos + 1)) hit++;
    }
    if (n > 0 && hit * 2 < n) return false;
  }
  return true;
}

/// Puts the tile reads back into screenshot coordinates as one page, keeping
/// each character only from the tile that owns its cell.
OcrPage mergeTilePages(TableLattice lattice, List<Tile> tiles, List<OcrPage> pages) {
  final words = <OcrWord>[];
  for (var t = 0; t < tiles.length; t++) {
    final tile = tiles[t];
    bool keep(OcrBox b) {
      final cell = lattice.cellAt(b.centerX, b.centerY);
      return cell != null && tile.owns(cell);
    }

    for (final w in pages[t].words) {
      if (w.symbols.isEmpty) {
        final box = tile.toImage(w.box);
        if (keep(box)) words.add(OcrWord(w.text, box, confidence: w.confidence));
        continue;
      }
      // Keep the word's characters that fall in owned cells; a word read whole
      // in the margin belongs to the neighbouring tile.
      final kept = [
        for (final s in w.symbols)
          if (keep(tile.toImage(s.box))) OcrSymbol(s.text, tile.toImage(s.box), confidence: s.confidence),
      ];
      if (kept.isEmpty) continue;
      if (kept.length == w.symbols.length) {
        words.add(OcrWord(w.text, tile.toImage(w.box), confidence: w.confidence, symbols: kept));
      } else {
        words.add(OcrWord(
          kept.map((s) => s.text).join(),
          OcrBox(
            kept.map((s) => s.box.left).reduce((a, b) => a < b ? a : b),
            kept.map((s) => s.box.top).reduce((a, b) => a < b ? a : b),
            kept.map((s) => s.box.right).reduce((a, b) => a > b ? a : b),
            kept.map((s) => s.box.bottom).reduce((a, b) => a > b ? a : b),
          ),
          confidence: w.confidence,
          symbols: kept,
        ));
      }
    }
  }
  return OcrPage(words);
}

/// Reads [lattice]'s grid tile by tile at [scale] with [engine] and returns one
/// page in screenshot coordinates. Tiles are written as PNGs to a fresh temp
/// folder named `<source file name>.t<i>.png` (joined with '/', so a recording
/// keyed by `path.split('/').last` matches on every platform) and deleted
/// afterwards, also when the engine throws.
Future<OcrPage> readTiled(OcrEngine engine, String sourcePath, PixelImage image, TableLattice lattice, double scale,
    {Directory? tempRoot}) async {
  final tiles = planTiles(image, lattice, scale);
  final dir = await (tempRoot ?? Directory.systemTemp).createTemp('ocr_tiles_');
  final name = sourcePath.replaceAll(r'\', '/').split('/').last;
  final source = await _toUiImage(image);
  try {
    final pages = <OcrPage>[];
    for (var i = 0; i < tiles.length; i++) {
      final path = '${dir.path}/$name.t$i.png';
      await File(path).writeAsBytes(await _renderTile(source, tiles[i]), flush: true);
      pages.add(await engine.read(path));
      // Done with this tile: do not keep up to a dozen large PNGs around.
      await File(path).delete();
    }
    return mergeTilePages(lattice, tiles, pages);
  } finally {
    source.dispose();
    try {
      await dir.delete(recursive: true);
    } on FileSystemException {
      // Leftovers in the OS temp folder are cleaned by the OS; the import still worked.
    }
  }
}

Future<ui.Image> _toUiImage(PixelImage image) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(image.rgba);
  final descriptor = ui.ImageDescriptor.raw(buffer,
      width: image.width, height: image.height, pixelFormat: ui.PixelFormat.rgba8888);
  final codec = await descriptor.instantiateCodec();
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
    descriptor.dispose();
    buffer.dispose();
  }
}

/// Crops and upscales one tile (cubic filtering, so glyph edges stay smooth
/// instead of blocky) and encodes it as PNG.
Future<List<int>> _renderTile(ui.Image source, Tile t) async {
  final recorder = ui.PictureRecorder();
  ui.Canvas(recorder).drawImageRect(
    source,
    ui.Rect.fromLTRB(t.srcLeft.toDouble(), t.srcTop.toDouble(), t.srcRight.toDouble(), t.srcBottom.toDouble()),
    ui.Rect.fromLTWH(0, 0, t.outWidth.toDouble(), t.outHeight.toDouble()),
    ui.Paint()..filterQuality = ui.FilterQuality.high,
  );
  final picture = recorder.endRecording();
  final img = await picture.toImage(t.outWidth, t.outHeight);
  picture.dispose();
  try {
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    if (data == null) throw const FormatException('tile could not be encoded');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  } finally {
    img.dispose();
  }
}
