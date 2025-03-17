import 'ocr_engine.dart';
import 'table_detector.dart';

/// One grid cell as seen in one screenshot.
class ShotCell {
  const ShotCell({required this.lines, required this.tone, required this.clipped, this.confidence});

  /// Text lines top to bottom (words on a line joined by a space).
  final List<String> lines;
  final CellTone tone;

  /// Cut off by the screenshot edge or the browser bar: text may be partial.
  final bool clipped;

  /// Lowest character confidence the engine gave for this cell, if any.
  final double? confidence;

  String get text => lines.join(' ');
  bool get isBlank => lines.every((l) => l.trim().isEmpty);
}

/// One screenshot reduced to its grid: `cells[row][col]` in the screenshot's own
/// (local) rows and columns.
class ShotGrid {
  ShotGrid(this.index, List<List<ShotCell>> cells)
      : cells = List.unmodifiable([for (final r in cells) List<ShotCell>.unmodifiable(r)]);

  /// 0-based position in the list the student picked.
  final int index;
  final List<List<ShotCell>> cells;

  int get rows => cells.length;
  int get cols => cells.isEmpty ? 0 : cells.first.length;
}

class _Piece {
  _Piece(this.text, this.box, this.confidence);
  final String text;
  final OcrBox box;
  final double? confidence;
}

/// Puts each recognised character (or word, if the engine gave no characters)
/// into the grid cell that contains its centre, then rebuilds each cell's lines.
ShotGrid readShot(int index, TableLattice lattice, OcrPage page) {
  final pieces = <(int, int), List<_Piece>>{};
  void add((int, int) cell, _Piece p) => (pieces[cell] ??= []).add(p);

  for (final w in page.words) {
    if (w.symbols.isEmpty) {
      final cell = lattice.cellAt(w.box.centerX, w.box.centerY);
      if (cell != null) add(cell, _Piece(w.text, w.box, w.confidence));
      continue;
    }
    // Characters of one word stay together while they fall in the same cell
    // (a word can straddle a grid line, e.g. "13:00|Lunch").
    (int, int)? current;
    final buf = StringBuffer();
    double l = 0, t = 0, r = 0, b = 0;
    double? conf;
    void flush() {
      final cell = current;
      if (cell != null && buf.isNotEmpty) add(cell, _Piece(buf.toString(), OcrBox(l, t, r, b), conf));
      buf.clear();
      conf = null;
    }

    for (final s in w.symbols) {
      final cell = lattice.cellAt(s.box.centerX, s.box.centerY);
      if (cell != current) {
        flush();
        current = cell;
        l = s.box.left;
        t = s.box.top;
        r = s.box.right;
        b = s.box.bottom;
      }
      if (cell == null) continue;
      buf.write(s.text);
      l = l < s.box.left ? l : s.box.left;
      t = t < s.box.top ? t : s.box.top;
      r = r > s.box.right ? r : s.box.right;
      b = b > s.box.bottom ? b : s.box.bottom;
      final c = s.confidence;
      if (c != null) conf = conf == null || c < conf! ? c : conf;
    }
    flush();
  }

  return ShotGrid(index, [
    for (var row = 0; row < lattice.rows; row++)
      [
        for (var col = 0; col < lattice.cols; col++)
          _cell(pieces[(row, col)] ?? const [], lattice.tones[row][col], lattice.isClipped(row, col)),
      ],
  ]);
}

ShotCell _cell(List<_Piece> pieces, CellTone tone, bool clipped) {
  final sorted = [...pieces]..sort((a, b) => a.box.centerY.compareTo(b.box.centerY));
  final lines = <List<_Piece>>[];
  for (final p in sorted) {
    final last = lines.isEmpty ? null : lines.last;
    if (last != null && (p.box.centerY - last.first.box.centerY).abs() < 0.5 * last.first.box.height) {
      last.add(p);
    } else {
      lines.add([p]);
    }
  }
  double? conf;
  for (final p in pieces) {
    final c = p.confidence;
    if (c != null) conf = conf == null || c < conf ? c : conf;
  }
  return ShotCell(
    lines: [
      for (final line in lines)
        ([...line]..sort((a, b) => a.box.left.compareTo(b.box.left))).map((p) => p.text).join(' '),
    ],
    tone: tone,
    clipped: clipped,
    confidence: conf,
  );
}
