// Characters -> cells, on the shape real ML Kit output has (words with symbols).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/shot_reader.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';

/// Two rows x three columns, 100 px cells starting at (0, 0).
final lattice = TableLattice(
  xs: [0, 100, 200, 300],
  ys: [0, 100, 200],
  clippedTop: false,
  clippedBottom: false,
  clippedLeft: false,
  clippedRight: true,
  tones: [
    [CellTone.theoryHeader, CellTone.theoryHeader, CellTone.theoryHeader],
    [CellTone.theory, CellTone.registered, CellTone.theory],
  ],
);

/// A word whose characters are 10 px wide, starting at [x], centred on [y].
OcrWord word(String text, double x, double y) => OcrWord(
      text,
      OcrBox(x, y - 8, x + 10.0 * text.length, y + 8),
      confidence: 0.9,
      symbols: [
        for (var i = 0; i < text.length; i++)
          OcrSymbol(text[i], OcrBox(x + 10.0 * i, y - 8, x + 10.0 * i + 10, y + 8), confidence: i == 0 ? 0.4 : 0.95),
      ],
    );

void main() {
  test('a word straddling a grid rule is split between the two cells', () {
    // "13:00Lunch" read as one word across the rule at x = 100.
    final shot = readShot(0, lattice, OcrPage([word('13:00Lunch', 50, 50)]));
    expect(shot.cells[0][0].lines, ['13:00']);
    expect(shot.cells[0][1].lines, ['Lunch']);
  });

  test('a wrapped class cell comes back as its lines, top to bottom', () {
    final shot = readShot(0, lattice, OcrPage([
      // Engine order is not reading order.
      word('CB-ALL', 105, 185),
      word('D1-', 105, 115),
      word('TH-213-', 105, 162),
      word('CSE2013-', 105, 138),
    ]));
    expect(shot.cells[1][1].lines, ['D1-', 'CSE2013-', 'TH-213-', 'CB-ALL']);
    expect(shot.cells[1][1].confidence, 0.4, reason: 'lowest character confidence');
  });

  test('two words on one line of a cell are joined left to right', () {
    final shot = readShot(0, lattice, OcrPage([word('ECS', 255, 150), word('CLUBS/', 201, 150)]));
    expect(shot.cells[1][2].lines, ['CLUBS/ ECS']);
  });

  test('text outside the grid is ignored; cut-off cells are flagged', () {
    final shot = readShot(0, lattice, OcrPage([word('VTOP', 50, 250), word('L5', 280, 150)]));
    expect([for (final r in shot.cells) for (final c in r) ...c.lines], ['L5']);
    expect(shot.cells[1][2].clipped, isTrue);
    expect(shot.cells[1][1].clipped, isFalse);
  });

  test('words without characters (other engines) go by their centre', () {
    final shot = readShot(0, lattice, OcrPage([const OcrWord('L31', OcrBox(110, 140, 140, 160))]));
    expect(shot.cells[1][1].lines, ['L31']);
  });

  test('OCR recordings (dumped on the phone) read back the same', () {
    final page = OcrPage([word('D1-', 105, 115), const OcrWord('L31', OcrBox(1, 2, 3, 4))]);
    final back = OcrPage.fromJson(jsonDecode(jsonEncode(page.toJson())));
    expect(jsonEncode(back.toJson()), jsonEncode(page.toJson()));
    expect(back.words.first.symbols.first.confidence, 0.4);
    expect(() => OcrPage.fromJson({'nope': 1}), throwsFormatException);
  });
}
