// Draft rules for route A on hand-built screenshot grids.
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/ocr_draft.dart';
import 'package:timetable/features/import/ocr/shot_reader.dart';
import 'package:timetable/features/import/ocr/stitcher.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import/timetable_draft.dart';

import '../../../support/grid_from_copy.dart';
import 'ocr_test_support.dart';

final sem4 = gridFromCopyFile(copyOf('AP2024254_winter_2024-25'));

/// [shot] with the text of whole-grid cell (row, col) replaced (top-left of the
/// shot is at whole-grid (ro, co)).
ShotGrid edit(ShotGrid shot, int ro, int co, int row, int col, String text) => ShotGrid(shot.index, [
      for (var r = 0; r < shot.rows; r++)
        [
          for (var c = 0; c < shot.cols; c++)
            r + ro == row && c + co == col
                ? ShotCell(lines: text.split('\n'), tone: shot.cells[r][c].tone, clipped: false)
                : shot.cells[r][c],
        ],
    ]);

TimetableDraft draftOf(List<ShotGrid> shots) {
  final r = draftFromStitched(stitch(shots, layouts: allLayouts));
  if (r is ImportFailed) fail(r.message);
  return (r as ImportReady).draft;
}

void main() {
  final left = sliceShot(0, sem4, fromRow: 0, toRow: 13, fromCol: -2, toCol: 12);
  final right = sliceShot(1, sem4, fromRow: 0, toRow: 13, fromCol: 8, toCol: 21);

  test('two screenshots disagreeing about an overlapping cell: doubtful, both readings shown', () {
    // THU LAB col 11 (L43-CSE2007-ELA-306-AB-2-ALL) is in both shots.
    final r2 = edit(right, 0, 8, 9, 11, 'L43-\nCSE2007-\nELA-308-\nAB-2-ALL');
    final d = draftOf([left, r2]);
    final l43 = d.sessions.singleWhere((s) => s.slot == 'L43');
    expect(l43.certainty[DraftField.cell], Certainty.doubtful);
    expect(l43.notes.join(), contains('disagree'));
  });

  test('a registered-looking text in a cell that is not green is doubtful', () {
    final l2 = ShotGrid(0, [
      for (var r = 0; r < left.rows; r++)
        [
          for (var c = 0; c < left.cols; c++)
            r == 4 && c == 3 // TUE THEORY col 1 (A1-CSE2007...)
                ? ShotCell(lines: left.cells[r][c].lines, tone: right.cells[0][0].tone, clipped: false)
                : left.cells[r][c],
        ],
    ]);
    final d = draftOf([l2, right]);
    final a1 = d.sessions.firstWhere((s) => s.slot == 'A1' && s.weekday == DateTime.tuesday);
    expect(a1.certainty[DraftField.cell], Certainty.doubtful);
    expect(a1.notes.join(), contains('not highlighted green'));
  });

  test('a theory code in a LAB row is doubtful (shared rule with route B)', () {
    final r2 = edit(right, 0, 8, 9, 11, 'L43-\nCSE2007-\nETH-306-\nAB-2-ALL');
    final d = draftOf([edit(left, 0, -2, 9, 11, 'L43-\nCSE2007-\nETH-306-\nAB-2-ALL'), r2]);
    final l43 = d.sessions.singleWhere((s) => s.slot == 'L43');
    expect(l43.notes.join(), contains('ETH is a theory code'));
  });

  test('rooms are cross-checked between cells of one course', () {
    // TUE A1 CSE2007 ETH room misread in the only screenshot showing it.
    final d = draftOf([edit(left, 0, -2, 4, 1, 'A1-\nCSE2007-\nETH-107-\nAB-2-ALL'), right]);
    final a1 = d.sessions.firstWhere((s) => s.slot == 'A1' && s.weekday == DateTime.tuesday);
    expect(a1.certainty[DraftField.cell], Certainty.doubtful);
    expect(a1.notes.join(), contains('different rooms'));
  });

  test('whole grid read cleanly: nothing to review except course names / semester notes', () {
    final d = draftOf([left, right]);
    expect(d.sessions, hasLength(22));
    expect(d.toReview, isEmpty);
    expect(d.notes, hasLength(2));
  });

  test('the draft carries the names of the known semesters with the same grid, for Review to offer (O-07)', () {
    final d = draftOf([left, right]);
    // Shipped semester names only (assets/templates/vitap/index.json), never ids, each once.
    final shipped = {for (final t in allLayouts) t.semester};
    expect(d.matchedSemesters, contains('Winter Semester 2024-25'));
    expect(d.matchedSemesters.every(shipped.contains), isTrue, reason: '${d.matchedSemesters}');
    expect(d.matchedSemesters.toSet(), hasLength(d.matchedSemesters.length));
    expect(d.matchedSemesters.where((n) => n.contains('AP20')), isEmpty);
    // The same semesters the whole-import note names.
    expect(d.notes.last, endsWith('${d.matchedSemesters.join(' and ')}.'));
    // Suggestions only: the semester stays unnamed until the student picks.
    expect(d.semesterName, isNull);
  });

  test('Winter 2025-26 screenshots: Fall and Winter 2025-26 share the grid, both offered (O-07, real phone run)', () {
    final sem6 = gridFromCopyFile(copyOf('AP2025264_winter_2025-26'));
    final d = draftOf([
      sliceShot(0, sem6, fromRow: 0, toRow: 13, fromCol: -2, toCol: 12),
      sliceShot(1, sem6, fromRow: 0, toRow: 13, fromCol: 8, toCol: sem6.theoryStart.length - 1),
    ]);
    // On the phone the note said: "... the layout of Fall Semester 2025-26 and Winter Semester 2025-26".
    expect(d.matchedSemesters, ['Fall Semester 2025-26', 'Winter Semester 2025-26']);
  });
}
