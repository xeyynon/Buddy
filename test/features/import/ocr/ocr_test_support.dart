// TEST-ONLY helpers for route A: synthetic OCR results placed on real
// screenshots, and hand-built screenshot grids.
import 'dart:convert';
import 'dart:io';

import 'package:timetable/features/import/ocr/cell_text.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/pixel_image.dart';
import 'package:timetable/features/import/ocr/shot_reader.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';
import 'package:timetable/features/import/raw_grid.dart';
import 'package:timetable/features/import/slot_template.dart';

import '../../../support/grid_from_copy.dart';

final allLayouts = [
  for (final f in gridSemesters.keys)
    SlotTemplate.fromJson(jsonDecode(File('assets/templates/vitap/$f.json').readAsStringSync())),
];

const phoneDir = 'test/fixtures/phone_screenshots/AP2025264_s23ultra_landscape';
List<String> get phoneShots => [for (var i = 1; i <= 8; i++) '$phoneDir/shot_$i.png'];

/// Where each phone screenshot's top-left grid band sits in the whole grid
/// (row, col), read by eye from the images (rows: 0-3 class-time rows, then
/// THEORY/LAB per day TUE..SAT; cols: -2 day label, -1 THEORY/LAB, 0.. times).
/// Used only to synthesise OCR text; the importer has to find these itself.
const phoneTruth = [(0, -2), (0, 3), (6, -2), (6, 3), (8, -2), (8, 3), (11, -2), (11, 3)];

/// What VTOP prints in a whole-grid cell (labels included).
String? truthText(RawGrid g, int row, int col) {
  const headerLabels = ['THEORY', null, 'LAB', null];
  if (row < 4) {
    if (col == -2) return headerLabels[row];
    if (col == -1) return row.isEven ? 'Start' : 'End';
    return [g.theoryStart, g.theoryEnd, g.labStart, g.labEnd][row][col];
  }
  final day = g.days[(row - 4) ~/ 2];
  final theory = (row - 4).isEven;
  if (col == -2) return theory ? day.label : null;
  if (col == -1) return theory ? 'THEORY' : 'LAB';
  return (theory ? day.theory : day.lab)[col];
}

/// VTOP wraps class cells only after a hyphen; roughly 2-3 fields per line.
List<String> wrapLikeVtop(String text) {
  if (!text.contains('-') || text.length <= 8) return [text];
  final parts = text.split('-');
  final lines = <String>[];
  var cur = '';
  for (var i = 0; i < parts.length; i++) {
    final piece = parts[i] + (i < parts.length - 1 ? '-' : '');
    if (cur.isNotEmpty && cur.length + piece.length > 8) {
      lines.add(cur);
      cur = '';
    }
    cur += piece;
  }
  if (cur.isNotEmpty) lines.add(cur);
  return lines;
}

/// An [OcrEngine] that "reads" exactly what VTOP printed, at the cell positions
/// the real detector finds in the real image, given the true placement of each
/// image. Cut-off cells yield only their first line (as a partial read would),
/// dash-only cells yield nothing (ML Kit tends to skip them), and [mangle] can
/// corrupt chosen texts.
class SyntheticOcr implements OcrEngine {
  SyntheticOcr(this.truth, this.placement, {this.mangle});
  final RawGrid truth;
  final Map<String, (int, int)> placement;
  final String Function(String text)? mangle;

  @override
  Future<OcrPage> read(String imagePath) async {
    final image = await const UiImageLoader().load(imagePath);
    final lattice = detectTable(image)!;
    final (ro, co) = placement[imagePath]!;
    final words = <OcrWord>[];
    final nRows = 4 + 2 * truth.days.length;
    for (var r = 0; r < lattice.rows; r++) {
      for (var c = 0; c < lattice.cols; c++) {
        final R = ro + r, C = co + c;
        if (R < 0 || R >= nRows) continue;
        var top = lattice.ys[r].toDouble(), bottom = lattice.ys[r + 1].toDouble();
        // Label cells that span two rows: text sits in the middle of both.
        final spans = C == -2 && (R < 4 ? R.isEven : (R - 4).isEven);
        if (spans) {
          final otherBottom = r + 2 < lattice.ys.length ? lattice.ys[r + 2].toDouble() : null;
          final mid = otherBottom == null ? null : (top + otherBottom) / 2;
          // Off screen (the other half is cut away): skip; centre otherwise.
          if (mid == null) continue;
          top = mid - 10;
          bottom = mid + 10;
        }
        var text = truthText(truth, R, C);
        if (text == null || RegExp(r'^[-_]*$').hasMatch(text)) continue;
        if (mangle != null) text = mangle!(text);
        var lines = wrapLikeVtop(text);
        if (lattice.isClipped(r, c)) lines = [lines.first];
        final left = lattice.xs[c].toDouble(), right = lattice.xs[c + 1].toDouble();
        final h = (bottom - top) / (lines.length + 1);
        for (var i = 0; i < lines.length; i++) {
          final cy = top + h * (i + 1);
          final w = (right - left) * 0.8 * lines[i].length / 10;
          final cx = (left + right) / 2;
          words.add(OcrWord(lines[i], OcrBox(cx - w / 2, cy - h * 0.3, cx + w / 2, cy + h * 0.3)));
        }
      }
    }
    return OcrPage(words);
  }

  @override
  Future<void> close() async {}
}

/// A hand-built screenshot grid. [rows] are cell texts ('' = blank); [kinds]
/// one letter per row: h = THEORY header, b = LAB header, t = THEORY day row,
/// l = LAB day row. Class cells are green, label / Lunch cells grey.
ShotGrid shotOf(int index, String kinds, List<List<String>> rows, {Set<(int, int)> clipped = const {}}) {
  return ShotGrid(index, [
    for (var r = 0; r < rows.length; r++)
      [
        for (var c = 0; c < rows[r].length; c++)
          ShotCell(
            lines: rows[r][c].isEmpty ? const [] : rows[r][c].split('\n'),
            tone: _tone(kinds[r], rows[r][c]),
            clipped: clipped.contains((r, c)),
          ),
      ],
  ]);
}

CellTone _tone(String kind, String text) {
  final t = text.toUpperCase();
  if ((t == 'LUNCH' && (kind == 't' || kind == 'l')) || t == 'THEORY' || t == 'LAB' || t == 'START' || t == 'END' ||
      SlotTemplate.dayLabels.containsKey(t)) {
    return CellTone.grey;
  }
  if (parseRegistered(text.split('\n')) != null) return CellTone.registered;
  return switch (kind) {
    'h' => CellTone.theoryHeader,
    'b' => CellTone.labHeader,
    't' => CellTone.theory,
    _ => CellTone.lab,
  };
}

/// The part of a VTOP grid a screenshot would show: whole-grid rows
/// [fromRow]..[toRow] and columns [fromCol]..[toCol] (inclusive), with VTOP's
/// cell colours. Dash-only cells come out blank, as ML Kit tends to skip them.
ShotGrid sliceShot(int index, RawGrid truth,
    {required int fromRow, required int toRow, required int fromCol, required int toCol}) {
  const kindLetters = ['h', 'h', 'b', 'b'];
  final kinds = StringBuffer();
  final rows = <List<String>>[];
  for (var r = fromRow; r <= toRow; r++) {
    kinds.write(r < 4 ? kindLetters[r] : ((r - 4).isEven ? 't' : 'l'));
    rows.add([
      for (var c = fromCol; c <= toCol; c++)
        switch (truthText(truth, r, c)) {
          null => '',
          final t when RegExp(r'^[-_]*$').hasMatch(t) => '',
          final t => wrapLikeVtop(t).join('\n'),
        },
    ]);
  }
  return shotOf(index, kinds.toString(), rows);
}
