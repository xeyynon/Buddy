import 'dart:typed_data';

import 'pixel_image.dart';

/// The background colour family of one grid cell, as VTOP paints it
/// (measured on the fixtures, 2026-12-09: theory rows #FFFFCC, lab rows
/// #F9EFA4, registered #CCFF33, lunch / label cells #E2E2E2, THEORY header
/// #CCCCFF, LAB header #99CCFF; desktop captures are a little shifted, e.g.
/// registered #D6FE5E, so every test has a tolerance).
enum CellTone { theory, lab, registered, grey, theoryHeader, labHeader, other }

/// The ruled grid found in one screenshot: line positions and each cell's tone.
///
/// Rows/columns are the bands between detected lines. When the grid runs off
/// an edge of the screenshot (or under the browser's top bar), the cut-off band
/// is kept as an extra first/last row or column and flagged as clipped: its text
/// may be incomplete.
class TableLattice {
  TableLattice({
    required List<int> xs,
    required List<int> ys,
    required this.clippedTop,
    required this.clippedBottom,
    required this.clippedLeft,
    required this.clippedRight,
    required List<List<CellTone>> tones,
  })  : xs = List.unmodifiable(xs),
        ys = List.unmodifiable(ys),
        tones = List.unmodifiable([for (final r in tones) List<CellTone>.unmodifiable(r)]);

  /// Column boundaries (pixels), left to right; `cols + 1` entries.
  final List<int> xs;

  /// Row boundaries (pixels), top to bottom; `rows + 1` entries.
  final List<int> ys;
  final bool clippedTop, clippedBottom, clippedLeft, clippedRight;

  /// `[row][col]`.
  final List<List<CellTone>> tones;

  int get rows => ys.length - 1;
  int get cols => xs.length - 1;

  bool isClipped(int row, int col) =>
      (clippedTop && row == 0) ||
      (clippedBottom && row == rows - 1) ||
      (clippedLeft && col == 0) ||
      (clippedRight && col == cols - 1);

  /// The cell containing a point, or null outside the grid.
  (int, int)? cellAt(double x, double y) {
    final r = _band(ys, y), c = _band(xs, x);
    return r == null || c == null ? null : (r, c);
  }

  static int? _band(List<int> edges, double v) {
    if (v < edges.first || v >= edges.last) return null;
    for (var i = 0; i < edges.length - 1; i++) {
      if (v < edges[i + 1]) return i;
    }
    return null;
  }
}

/// Tone of one pixel, or null for text, lines, white and anything else.
CellTone? toneOf(int r, int g, int b) {
  if (g >= 200 && g - r >= 25 && b <= 150 && r >= 130) return CellTone.registered;
  if (r >= 235 && g >= 215 && b >= 130 && b <= 225) {
    return g >= 248 && b >= 185 ? CellTone.theory : CellTone.lab;
  }
  if (r >= 212 && r <= 233 && (r - g).abs() <= 8 && (g - b).abs() <= 8) return CellTone.grey;
  if (b >= 235 && g >= 185 && g <= 222) {
    if (r >= 185 && r <= 222 && (r - g).abs() <= 12) return CellTone.theoryHeader;
    if (r >= 125 && r <= 182) return CellTone.labHeader;
  }
  return null;
}

/// Finds the VTOP timetable grid in [image], or null if there is none.
///
/// Plain Dart on RGBA pixels: grid lines are thin rules darker than the cells on
/// both sides (works for the blue 1-3 px rules of desktop and phone captures and
/// for blurred low-resolution JPEGs); the grid is the longest run of line bands
/// whose background is a timetable colour, so the course list above it is ignored.
TableLattice? detectTable(PixelImage image) {
  final w = image.width, h = image.height;
  if (w < 40 || h < 40) return null;
  final lum = Uint8List(w * h);
  final px = image.rgba;
  for (var i = 0, p = 0; i < w * h; i++, p += 4) {
    lum[i] = (px[p] * 299 + px[p + 1] * 587 + px[p + 2] * 114) ~/ 1000;
  }
  const d = 3, contrast = 14;

  // Horizontal rules: per row, pixels on long runs of "darker than 3 px above
  // and below".
  final minRunH = (w ~/ 80).clamp(10, 60);
  final hCount = Int32List(h);
  for (var y = d; y < h - d; y++) {
    var run = 0, total = 0;
    final row = y * w, up = (y - d) * w, down = (y + d) * w;
    for (var x = 0; x <= w; x++) {
      final on = x < w &&
          lum[row + x] + contrast < lum[up + x] &&
          lum[row + x] + contrast < lum[down + x];
      if (on) {
        run++;
      } else {
        if (run >= minRunH) total += run;
        run = 0;
      }
    }
    hCount[y] = total;
  }
  final hLines = _peaks(hCount, (w * 0.25).round());
  if (hLines.length < 2) return null;

  // The grid: the longest run of bands painted in timetable colours.
  bool gridBand(int y0, int y1) => _toneShare(image, 0, w, y0, y1) >= 0.35;
  var bestStart = -1, bestLen = 0;
  for (var i = 0; i < hLines.length - 1;) {
    if (!gridBand(hLines[i], hLines[i + 1])) {
      i++;
      continue;
    }
    var j = i;
    while (j < hLines.length - 1 && gridBand(hLines[j], hLines[j + 1])) {
      j++;
    }
    if (j - i > bestLen) {
      bestLen = j - i;
      bestStart = i;
    }
    i = j;
  }
  // A single band can still be a grid if a clipped band joins it; require one.
  if (bestStart < 0) return null;
  final ys = hLines.sublist(bestStart, bestStart + bestLen + 1);
  final heights = [for (var i = 0; i < ys.length - 1; i++) ys[i + 1] - ys[i]]..sort();
  final rowH = heights[heights.length ~/ 2];

  // Bands cut off at the top / bottom (under the browser bar or the screen edge).
  // Steps over the rule itself (up to 3 px), then walks while the rows still
  // look like grid cells.
  int extend(int from, int step, int limit) {
    var y = from + 3 * step;
    var moved = false;
    while (y + step >= 0 && y + step < h && (y - from).abs() < limit * 3) {
      if (_toneShare(image, 0, w, y + step, y + step + 1, stepX: 3) < 0.35) break;
      y += step;
      moved = true;
    }
    return moved ? y : from;
  }

  final top = extend(ys.first, -1, rowH);
  final bottom = extend(ys.last, 1, rowH) + 1;
  final minBand = (rowH * 0.25).round().clamp(6, 1 << 30);
  final clippedTop = ys.first - top >= minBand;
  final clippedBottom = bottom - ys.last >= minBand;
  final allYs = [if (clippedTop) top, ...ys, if (clippedBottom) bottom];

  // Vertical rules within the grid's height.
  final y0 = allYs.first, y1 = allYs.last;
  final minRunV = (rowH * 0.3).round().clamp(5, 60);
  final vCount = Int32List(w);
  for (var x = d; x < w - d; x++) {
    var run = 0, total = 0;
    for (var y = y0; y <= y1; y++) {
      final i = y * w + x;
      final on = y < y1 && lum[i] + contrast < lum[i - d] && lum[i] + contrast < lum[i + d];
      if (on) {
        run++;
      } else {
        if (run >= minRunV) total += run;
        run = 0;
      }
    }
    vCount[x] = total;
  }
  final xs = _peaks(vCount, ((y1 - y0) * 0.5).round());
  if (xs.length < 2) return null;

  int extendX(int from, int step) {
    var x = from + 3 * step;
    var moved = false;
    while (x + step >= 0 && x + step < w) {
      if (_toneShareColumn(image, x + step, y0, y1) < 0.35) break;
      x += step;
      moved = true;
    }
    return moved ? x : from;
  }

  final widths = [for (var i = 0; i < xs.length - 1; i++) xs[i + 1] - xs[i]]..sort();
  final colW = widths[widths.length ~/ 2];
  final left = extendX(xs.first, -1);
  final right = extendX(xs.last, 1) + 1;
  final minCol = (colW * 0.08).round().clamp(3, 1 << 30);
  final clippedLeft = xs.first - left >= minCol;
  final clippedRight = right - xs.last >= minCol;
  final allXs = [if (clippedLeft) left, ...xs, if (clippedRight) right];

  final tones = [
    for (var r = 0; r < allYs.length - 1; r++)
      [
        for (var c = 0; c < allXs.length - 1; c++)
          _cellTone(image, allXs[c], allXs[c + 1], allYs[r], allYs[r + 1]),
      ],
  ];
  return TableLattice(
    xs: allXs,
    ys: allYs,
    clippedTop: clippedTop,
    clippedBottom: clippedBottom,
    clippedLeft: clippedLeft,
    clippedRight: clippedRight,
    tones: tones,
  );
}

/// Centres of runs of positions whose count is at least [min].
List<int> _peaks(Int32List count, int min) {
  final out = <int>[];
  var i = 0;
  while (i < count.length) {
    if (count[i] < min) {
      i++;
      continue;
    }
    var best = i;
    var j = i;
    while (j < count.length && count[j] >= min) {
      if (count[j] > count[best]) best = j;
      j++;
    }
    // Rules closer than 3 px are one rule.
    if (out.isNotEmpty && best - out.last <= 3) {
      if (count[best] > count[out.last]) out[out.length - 1] = best;
    } else {
      out.add(best);
    }
    i = j;
  }
  return out;
}

/// Share of sampled pixels in the box that have a timetable tone.
double _toneShare(PixelImage im, int x0, int x1, int y0, int y1, {int stepX = 4}) {
  var hit = 0, n = 0;
  final yStep = (y1 - y0) > 8 ? (y1 - y0) ~/ 8 : 1;
  final ya = (y1 - y0) > 8 ? y0 + (y1 - y0) ~/ 5 : y0;
  final yb = (y1 - y0) > 8 ? y1 - (y1 - y0) ~/ 5 : y1;
  for (var y = ya; y < yb; y += yStep) {
    for (var x = x0; x < x1; x += stepX) {
      n++;
      if (toneOf(im.r(x, y), im.g(x, y), im.b(x, y)) != null) hit++;
    }
  }
  return n == 0 ? 0 : hit / n;
}

double _toneShareColumn(PixelImage im, int x, int y0, int y1) {
  var hit = 0, n = 0;
  for (var y = y0; y < y1; y += 3) {
    n++;
    if (toneOf(im.r(x, y), im.g(x, y), im.b(x, y)) != null) hit++;
  }
  return n == 0 ? 0 : hit / n;
}

CellTone _cellTone(PixelImage im, int x0, int x1, int y0, int y1) {
  final ix = ((x1 - x0) * 0.2).round(), iy = ((y1 - y0) * 0.2).round();
  final counts = <CellTone, int>{};
  var n = 0;
  final stepX = ((x1 - x0) ~/ 12).clamp(1, 1 << 30), stepY = ((y1 - y0) ~/ 12).clamp(1, 1 << 30);
  for (var y = y0 + iy; y < y1 - iy; y += stepY) {
    for (var x = x0 + ix; x < x1 - ix; x += stepX) {
      final t = toneOf(im.r(x, y), im.g(x, y), im.b(x, y));
      n++;
      if (t != null) counts[t] = (counts[t] ?? 0) + 1;
    }
  }
  if (n == 0 || counts.isEmpty) return CellTone.other;
  final best = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
  return best.value * 2 >= n ? best.key : CellTone.other;
}
