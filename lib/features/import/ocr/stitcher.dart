import '../../../models/class_session.dart';
import '../../../models/clock_time.dart';
import '../slot_template.dart';
import '../timetable_draft.dart';
import 'cell_text.dart';
import 'shot_reader.dart';
import 'table_detector.dart';

// Whole-grid coordinates used here:
// rows 0..3 = THEORY Start, THEORY End, LAB Start, LAB End; then for day d (grid
// order) THEORY = 4 + 2d, LAB = 5 + 2d. Columns -2 = day label, -1 = THEORY/LAB
// label, 0.. = the time columns (Lunch included), as in the expected.json files.

enum RowKind { theoryHeader, labHeader, theory, lab }

RowKind kindOfRow(int r) => r < 2
    ? RowKind.theoryHeader
    : r < 4
        ? RowKind.labHeader
        : (r - 4).isEven
            ? RowKind.theory
            : RowKind.lab;

SessionKind sessionKindOfRow(int r) => kindOfRow(r) == RowKind.theory ? SessionKind.theory : SessionKind.lab;

/// What one screenshot contributes to a whole-grid cell.
class Observation {
  const Observation(this.shot, this.cell, {this.row = -1});
  final int shot;
  final ShotCell cell;

  /// The cell's row in its own screenshot (-1 when unknown).
  final int row;
}

/// One whole-grid day cell after joining all screenshots.
class StitchedCell {
  StitchedCell(this.observations, {this.seenCutOff = false});
  final List<Observation> observations;

  /// Only cut-off views of this cell exist, but they settle it: not green, and
  /// showing the layout's own slot name (or blank where the layout has none).
  /// Set by [stitch], which knows the layout.
  final bool seenCutOff;

  Iterable<Observation> get _clear => observations.where((o) => !o.cell.clipped);

  /// Seen whole in at least one screenshot, read completely from a cut-off one,
  /// or settled by a cut-off view ([seenCutOff]).
  bool get covered => _clear.isNotEmpty || registeredReads.isNotEmpty || seenCutOff;

  /// Lime green where the cell was whole; when every view is cut off, in any of
  /// them (a cell's colour fills it, so part of it shows the colour; the real
  /// phone's THU row was cut off in every screenshot, bugs.md O-04).
  bool get green => _clear.isNotEmpty
      ? _clear.any((o) => o.cell.tone == CellTone.registered)
      : observations.any((o) => o.cell.tone == CellTone.registered);

  /// Complete `SLOT-COURSE-TYPE-VENUE-ALL` readings (a cut-off cell counts only
  /// when its whole text was still readable).
  List<RegisteredText> get registeredReads => [
        for (final o in observations)
          if (parseRegistered(o.cell.lines) case final r?) r,
      ];

  /// [registeredReads] from whole views only (cut-off views misread more:
  /// "CB" became "CR" where the bottom of the letters was cut, O-03).
  List<RegisteredText> get wholeRegisteredReads => [
        for (final o in _clear)
          if (parseRegistered(o.cell.lines) case final r?) r,
      ];

  /// Lowest character confidence, from whole views when there are any.
  double? get wholeMinConfidence {
    final from = _clear.isNotEmpty ? _clear : observations;
    double? c;
    for (final o in from) {
      final v = o.cell.confidence;
      if (v != null) c = c == null || v < c ? v : c;
    }
    return c;
  }

  /// Plain slot-name readings from whole cells.
  List<String> get tokenReads => [
        for (final o in _clear)
          if (observedSlot(o.cell) case final t?) t,
      ];

  double? get minConfidence {
    double? c;
    for (final o in observations) {
      final v = o.cell.confidence;
      if (v != null) c = c == null || v < c ? v : c;
    }
    return c;
  }
}

/// The slot a cell shows (a registered cell's slot, or a plain slot name), or
/// null for blank / dashes / Lunch / unreadable.
String? observedSlot(ShotCell cell) {
  if (cell.isBlank) return null;
  final reg = parseRegistered(cell.lines);
  if (reg != null) return reg.slot;
  final t = cleanText(cell.text);
  if (t.isEmpty || isNoise(t) || isLunch(t)) return null;
  if (t.contains('-')) {
    // Part of a registered cell; its first piece is the slot when it looks like one.
    final first = t.split('-').first;
    return RegExp(r'^[A-Za-z€(]{1,4}\d{0,2}$').hasMatch(first) && cell.lines.length > 1 ? first : null;
  }
  return t.length <= 8 ? t : null;
}

/// The joined grid and how it was put together.
class StitchedGrid {
  StitchedGrid({
    required this.layout,
    required this.sameLayouts,
    required this.weekdays,
    required this.cols,
    required this.header,
    required this.cells,
    required this.notes,
    required this.placements,
    this.layoutDisagreements = const [],
  });

  /// The shipped layout the screenshots match (slot names in the same places),
  /// or null when none does.
  final SlotTemplate? layout;

  /// Every shipped layout with exactly that slot grid (e.g. Fall and Winter
  /// 2025-26 are identical).
  final List<SlotTemplate> sameLayouts;

  /// Days in grid order.
  final List<int> weekdays;
  final int cols;

  /// `header[row][col]` for the 4 class-time rows: every reading from whole
  /// cells (time text or "Lunch"); empty when not seen.
  final List<List<List<String>>> header;

  /// `cells[(row, col)]` for day rows (row >= 4), col >= 0.
  final Map<(int, int), StitchedCell> cells;

  /// Plain-words problems (screenshots that could not be placed, parts of the
  /// grid no screenshot shows).
  final List<String> notes;

  /// Where each screenshot landed: (rowOffset, colOffset), null if not placed.
  final List<(int, int)?> placements;

  /// Day cells where every whole reading shows a slot other than [layout]'s
  /// (as "TUE THEORY col 3: read X, layout Y"). Empty means the screenshots
  /// agree with the layout wherever they could be checked.
  final List<String> layoutDisagreements;

  int get rows => 4 + 2 * weekdays.length;
}

class _ShotInfo {
  _ShotInfo(this.grid);
  final ShotGrid grid;
  final List<RowKind?> rowKind = [];
  int? dayLabelCol;
  int? kindLabelCol;
  final Map<int, int> weekdayAt = {};
  int? lunchCol;

  // Per cell, computed once: slot shown, header time, Lunch, only dashes.
  late final slot = [for (final row in grid.cells) [for (final c in row) observedSlot(c)]];
  late final minutes = [for (final row in grid.cells) [for (final c in row) _minutes(c.text)]];
  late final lunch = [for (final row in grid.cells) [for (final c in row) isLunch(c.text)]];
  late final dashes = [for (final row in grid.cells) [for (final c in row) RegExp(r'^[-_.~\s]*$').hasMatch(c.text)]];

  bool get labelled => dayLabelCol != null || kindLabelCol != null;

  /// The first two columns are grey and empty in every day row: probably the
  /// label columns with their text missed by OCR. Placement may try that.
  bool maybeLabels = false;

  /// Column offset fixed by the label columns, if visible.
  int? get anchoredCol => dayLabelCol != null ? -2 - dayLabelCol! : (kindLabelCol != null ? -1 - kindLabelCol! : null);
}


_ShotInfo _analyse(ShotGrid g) {
  final info = _ShotInfo(g);
  for (var r = 0; r < g.rows; r++) {
    final tally = <RowKind, int>{};
    for (final c in g.cells[r]) {
      final k = switch (c.tone) {
        CellTone.theory => RowKind.theory,
        CellTone.lab => RowKind.lab,
        CellTone.theoryHeader => RowKind.theoryHeader,
        CellTone.labHeader => RowKind.labHeader,
        _ => null,
      };
      if (k != null) tally[k] = (tally[k] ?? 0) + 1;
    }
    RowKind? best;
    var n = 0, total = 0;
    tally.forEach((k, v) {
      total += v;
      if (v > n) {
        n = v;
        best = k;
      }
    });
    info.rowKind.add(total > 0 && n * 3 >= total * 2 ? best : null);
  }

  // Label columns: the first columns, by their text, else by being grey in
  // every row (Lunch is grey too, but it says so). THEORY / LAB name the header
  // block in the day-label column and the row in the next one.
  for (var c = 0; c < g.cols && c < 3; c++) {
    var dayVotes = 0, kindVotes = 0;
    for (var r = 0; r < g.rows; r++) {
      final t = cleanText(g.cells[r][c].text).toUpperCase();
      final header = info.rowKind[r] == RowKind.theoryHeader || info.rowKind[r] == RowKind.labHeader;
      final day = info.rowKind[r] == RowKind.theory || info.rowKind[r] == RowKind.lab;
      if (SlotTemplate.dayLabels.containsKey(t) || ((t == 'THEORY' || t == 'LAB') && header)) dayVotes++;
      if (t == 'START' || t == 'END' || ((t == 'THEORY' || t == 'LAB') && day)) kindVotes++;
    }
    if (dayVotes > kindVotes && info.dayLabelCol == null) info.dayLabelCol = c;
    if (kindVotes > dayVotes && info.kindLabelCol == null) info.kindLabelCol = c;
  }
  if (info.dayLabelCol != null && info.kindLabelCol == null && info.dayLabelCol! + 1 < g.cols) {
    info.kindLabelCol = info.dayLabelCol! + 1;
  }
  if (info.kindLabelCol != null && info.dayLabelCol == null && info.kindLabelCol! > 0) {
    info.dayLabelCol = info.kindLabelCol! - 1;
  }
  if (!info.labelled) {
    bool greyColumn(int c) =>
        g.rows > 0 &&
        Iterable.generate(g.rows).every((r) => g.cells[r][c].tone == CellTone.grey && !isLunch(g.cells[r][c].text)) &&
        Iterable.generate(g.rows).any((r) => info.rowKind[r] == RowKind.theoryHeader || info.rowKind[r] == RowKind.labHeader);
    if (g.cols > 1 && greyColumn(0) && greyColumn(1)) {
      info.dayLabelCol = 0;
      info.kindLabelCol = 1;
    }
  }
  if (!info.labelled && g.cols > 2) {
    final dayRows = [
      for (var r = 0; r < g.rows; r++)
        if (info.rowKind[r] == RowKind.theory || info.rowKind[r] == RowKind.lab) r,
    ];
    info.maybeLabels = dayRows.isNotEmpty &&
        dayRows.every((r) => [0, 1].every((c) => g.cells[r][c].tone == CellTone.grey && g.cells[r][c].isBlank));
  }
  if (info.dayLabelCol != null) {
    for (var r = 0; r < g.rows; r++) {
      final wd = SlotTemplate.dayLabels[cleanText(g.cells[r][info.dayLabelCol!].text).toUpperCase()];
      if (wd == null) continue;
      info.weekdayAt[r] = wd;
      // The day label cell spans its THEORY and LAB rows.
      if (info.rowKind[r] == RowKind.theory && r + 1 < g.rows && info.rowKind[r + 1] != RowKind.theory) {
        info.weekdayAt.putIfAbsent(r + 1, () => wd);
      }
      if (info.rowKind[r] == RowKind.lab && r > 0 && info.rowKind[r - 1] == RowKind.theory) {
        info.weekdayAt.putIfAbsent(r - 1, () => wd);
      }
    }
  }
  for (var c = 0; c < g.cols; c++) {
    if (c == info.dayLabelCol || c == info.kindLabelCol) continue;
    if (Iterable.generate(g.rows).any((r) => !g.cells[r][c].clipped && isLunch(g.cells[r][c].text))) {
      info.lunchCol = c;
      break;
    }
  }
  return info;
}

class _Model {
  _Model(this.layout, this.weekdays, this.cols, this.lunch);
  final SlotTemplate? layout;
  final List<int> weekdays;
  final int? cols;
  int? lunch;
  int get rows => 4 + 2 * weekdays.length;
}

class _Candidate {
  _Candidate(this.ro, this.co, this.score, this.rowSupport, this.rowAgainst);
  final int ro, co;
  final double score;
  final Map<int, int> rowSupport;
  final Map<int, int> rowAgainst;
}

int? _minutes(String text) {
  final s = snapTime(text);
  if (s == null || s.value == 'Lunch') return null;
  return ClockTime.parse(s.value).minutesOfDay;
}

/// Scores placing [s] with its local (0,0) at whole-grid (ro, co); null if impossible.
_Candidate? _score(_ShotInfo s, int ro, int co, _Model m, Map<(int, int), List<Observation>> placed) {
  final g = s.grid;
  for (var r = 0; r < g.rows; r++) {
    final R = ro + r;
    if (R < 0 || R >= m.rows) return null;
    final k = s.rowKind[r];
    if (k != null && k != kindOfRow(R)) return null;
    final wd = s.weekdayAt[r];
    if (wd != null && (R < 4 || m.weekdays[(R - 4) ~/ 2] != wd)) return null;
  }
  for (var c = 0; c < g.cols; c++) {
    final C = co + c;
    if (C < -2 || (m.cols != null && C >= m.cols!)) return null;
    if (c == s.dayLabelCol && C != -2) return null;
    if (c == s.kindLabelCol && C != -1) return null;
    final unreadLabel = s.maybeLabels && co == -2 && c < 2;
    if (c != s.dayLabelCol && c != s.kindLabelCol && C < 0 && !unreadLabel) return null;
    if (c == s.lunchCol && m.lunch != null && C != m.lunch) return null;
  }
  var score = 0.0;
  final support = <int, int>{}, against = <int, int>{};
  void agree(int r, double w) {
    score += w;
    if (w > 0) support[r] = (support[r] ?? 0) + 1;
    if (w < 0) against[r] = (against[r] ?? 0) + 1;
  }

  final layout = m.layout;
  for (var r = 0; r < g.rows; r++) {
    final R = ro + r;
    if (s.weekdayAt[r] != null) score += 3;
    for (var c = 0; c < g.cols; c++) {
      final C = co + c;
      final cell = g.cells[r][c];
      if (C < 0) continue;
      if (cell.clipped) {
        // A cut-off cell supports a position only when it shows exactly the
        // layout's slot there (partial text never counts against). Without this
        // a row cut off in every screenshot was dropped (bugs.md O-01).
        final tok = s.slot[r][c];
        if (R >= 4 && layout != null && tok != null && cell.tone != CellTone.registered) {
          final e = layout.slotAt(m.weekdays[(R - 4) ~/ 2], sessionKindOfRow(R), C);
          if (e != null && cleanText(tok) == e) agree(r, 1);
        }
        continue;
      }
      if (cell.isBlank && R < 4) continue;
      final others = placed[(R, C)] ?? const <Observation>[];
      if (s.lunch[r][c]) {
        if (m.lunch != null) agree(r, C == m.lunch ? 2 : -3);
        continue;
      }
      if (R < 4) {
        final t = s.minutes[r][c];
        if (t == null) continue;
        if (layout != null) {
          final real = layout.timeAt(R < 2 ? SessionKind.theory : SessionKind.lab, C);
          if (real == null) {
            agree(r, -2);
          } else {
            final want = R.isEven ? real.start.minutesOfDay : real.end.minutesOfDay;
            agree(r, t - want >= 0 && t - want <= 1 ? 1 : -1);
          }
        }
        for (final o in others) {
          final t2 = _minutes(o.cell.text);
          if (t2 != null && !o.cell.clipped) agree(r, t2 == t ? 1 : -1);
        }
        continue;
      }
      final tok = s.slot[r][c];
      if (layout != null) {
        final e = layout.slotAt(m.weekdays[(R - 4) ~/ 2], sessionKindOfRow(R), C);
        if (tok != null) {
          final sn = e == null ? null : snapSlot(tok, expected: e);
          agree(r, switch (sn?.certainty) {
            Certainty.confirmed => 1,
            Certainty.inferred => 0.5,
            _ => -1,
          });
        } else if (s.dashes[r][c]) {
          score += e == null ? 0.25 : -0.25;
        }
      }
      if (tok != null) {
        for (final o in others) {
          if (o.cell.clipped) continue;
          final t2 = observedSlot(o.cell);
          if (t2 != null) agree(r, t2.toUpperCase() == tok.toUpperCase() ? 1 : -1);
        }
      }
    }
  }
  return _Candidate(ro, co, score, support, against);
}

/// Finds where [s] sits in the whole grid. Null when no position is clearly best.
_Candidate? _place(_ShotInfo s, _Model m, Map<(int, int), List<Observation>> placed) {
  final g = s.grid;
  final maxCols = m.cols ?? 60;
  final cos = s.anchoredCol != null
      ? [s.anchoredCol!]
      : [if (s.maybeLabels) -2, for (var co = 0; co + g.cols <= maxCols; co++) co];
  final cands = <_Candidate>[];
  for (var ro = -g.rows; ro < m.rows; ro++) {
    for (final co in cos) {
      final c = _score(s, ro, co, m, placed);
      if (c != null) cands.add(c);
    }
  }
  if (cands.isEmpty) return null;
  cands.sort((a, b) => b.score.compareTo(a.score));
  final best = cands.first;
  final anchored = s.anchoredCol != null && s.weekdayAt.isNotEmpty;
  final headerOnly = s.anchoredCol != null && s.rowKind.every((k) => k == RowKind.theoryHeader || k == RowKind.labHeader);
  if (cands.length == 1 && (anchored || headerOnly)) return best;
  final margin = cands.length > 1 ? best.score - cands[1].score : best.score;
  return best.score >= 3 && margin >= 2 ? best : null;
}

String dayName(int weekday) =>
    SlotTemplate.dayLabels.entries.firstWhere((e) => e.value == weekday).key;

String _fullDay(int weekday) =>
    const ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'][weekday - 1];

/// Exact slot matches a cut-off screenshot row needs before its other cells count.
const _settledRow = 3;

class _Run {
  _Run(this.model);
  final _Model model;
  final placed = <(int, int), List<Observation>>{};
  final placements = <int, _Candidate>{};
  final droppedRows = <(int, int)>[]; // (shot, local row)
  double total = 0;
  int matches = 0, mismatches = 0;
}

_Run _runPlacement(List<_ShotInfo> shots, _Model m) {
  final run = _Run(m);
  while (true) {
    _Candidate? best;
    _ShotInfo? bestShot;
    for (final s in shots) {
      if (run.placements.containsKey(s.grid.index)) continue;
      final c = _place(s, m, run.placed);
      if (c != null && (best == null || c.score > best.score)) {
        best = c;
        bestShot = s;
      }
    }
    if (best == null) break;
    final s = bestShot!;
    run.placements[s.grid.index] = best;
    run.total += best.score;
    for (var r = 0; r < s.grid.rows; r++) {
      final R = best.ro + r;
      // A day row without its own day label must be backed by at least two
      // matching cells (layout or other screenshots), else its day is a guess.
      // (A screenshot with a day label is anchored: all its rows are known.)
      if (R >= 4 && s.weekdayAt.isEmpty) {
        final pro = best.rowSupport[r] ?? 0, con = best.rowAgainst[r] ?? 0;
        if (pro < 2 || con >= pro) {
          if (s.grid.cells[r].any((c) => !c.clipped && !c.isBlank)) run.droppedRows.add((s.grid.index, r));
          continue;
        }
      }
      run.matches += best.rowSupport[r] ?? 0;
      run.mismatches += best.rowAgainst[r] ?? 0;
      for (var c = 0; c < s.grid.cols; c++) {
        final C = best.co + c;
        if (C < 0) continue;
        (run.placed[(R, C)] ??= []).add(Observation(s.grid.index, s.grid.cells[r][c], row: r));
        if (m.lunch == null && !s.grid.cells[r][c].clipped && isLunch(s.grid.cells[r][c].text)) m.lunch = C;
      }
    }
  }
  return run;
}

bool sameSlotGrid(SlotTemplate a, SlotTemplate b) {
  if (a.columns.length != b.columns.length || a.days.length != b.days.length) return false;
  for (var i = 0; i < a.days.length; i++) {
    if (a.days[i].weekday != b.days[i].weekday) return false;
    for (var c = 0; c < a.columns.length; c++) {
      if (a.days[i].theory[c] != b.days[i].theory[c] || a.days[i].lab[c] != b.days[i].lab[c]) return false;
    }
  }
  return true;
}

int? _lunchOf(SlotTemplate t) {
  for (var i = 0; i < t.columns.length; i++) {
    if (t.columns[i].isLunch) return i;
  }
  return null;
}

/// Joins screenshots into one grid. Uses a shipped layout to place screenshots
/// that show no day / THEORY / LAB labels (matched by the slot names they show,
/// never by a fixed day list or slot formula), else only labels and overlaps.
StitchedGrid stitch(List<ShotGrid> shots, {required List<SlotTemplate> layouts}) {
  final infos = [for (final s in shots) _analyse(s)];

  // Try every known layout; keep the one the screenshots agree with best.
  _Run? best;
  for (final t in layouts) {
    final run = _runPlacement(infos, _Model(t, t.weekdays, t.columns.length, _lunchOf(t)));
    final seen = run.matches + run.mismatches;
    if (run.matches < 6 || run.matches < 0.85 * seen) continue;
    if (best == null || run.total > best.total) best = run;
  }
  if (best == null) {
    final days = {for (final s in infos) ...s.weekdayAt.values}.toList()..sort();
    best = _runPlacement(infos, _Model(null, days, null, null));
  }
  final run = best;
  final m = run.model;
  final layout = m.layout;

  var cols = m.cols ?? 0;
  if (layout == null) {
    for (final s in infos) {
      final p = run.placements[s.grid.index];
      if (p == null) continue;
      final lastClipped = s.grid.cols > 0 && s.grid.cells.every((row) => row.last.clipped);
      if (!lastClipped) cols = cols > p.co + s.grid.cols ? cols : p.co + s.grid.cols;
    }
  }

  final notes = <String>[];
  for (final s in infos) {
    if (!run.placements.containsKey(s.grid.index)) {
      notes.add('Screenshot ${s.grid.index + 1} could not be matched to a place in the timetable, '
          'so nothing was read from it.');
    }
  }
  final dropped = <int>{for (final (shot, _) in run.droppedRows) shot};
  for (final shot in dropped) {
    notes.add('Some rows of screenshot ${shot + 1} could not be matched to a day, so they were not used.');
  }

  final header = [
    for (var r = 0; r < 4; r++)
      [
        for (var c = 0; c < cols; c++)
          [
            for (final o in run.placed[(r, c)] ?? const <Observation>[])
              if (!o.cell.clipped && !o.cell.isBlank) cleanText(o.cell.text),
          ],
      ],
  ];
  // Cut-off views that still settle a cell (bugs.md O-01): in a cut-off
  // screenshot row where at least [_settledRow] cells show exactly the layout's
  // slot names, a non-green cell showing its own slot, or blank where the layout
  // has none, is seen. Partial text, or a green cell without its full text, is not.
  final exactInRow = <(int, int), int>{}; // (shot, local row) -> exact slot matches
  String? expectedAt(int r, int c) =>
      layout?.slotAt(m.weekdays[(r - 4) ~/ 2], sessionKindOfRow(r), c);
  if (layout != null) {
    for (var r = 4; r < m.rows; r++) {
      for (var c = 0; c < cols; c++) {
        for (final o in run.placed[(r, c)] ?? const <Observation>[]) {
          final tok = observedSlot(o.cell);
          if (o.cell.clipped && tok != null && cleanText(tok) == expectedAt(r, c)) {
            exactInRow[(o.shot, o.row)] = (exactInRow[(o.shot, o.row)] ?? 0) + 1;
          }
        }
      }
    }
  }
  bool settles(Observation o, String? expected) {
    if (!o.cell.clipped || o.cell.tone == CellTone.registered) return false;
    if ((exactInRow[(o.shot, o.row)] ?? 0) < _settledRow) return false;
    final tok = observedSlot(o.cell);
    if (tok == null) return o.cell.isBlank || isLunch(o.cell.text) ? expected == null : false;
    return cleanText(tok) == expected;
  }

  final cells = <(int, int), StitchedCell>{
    for (var r = 4; r < m.rows; r++)
      for (var c = 0; c < cols; c++)
        (r, c): () {
          final obs = run.placed[(r, c)] ?? const <Observation>[];
          final e = expectedAt(r, c);
          return StitchedCell(obs,
              seenCutOff: layout != null &&
                  obs.isNotEmpty &&
                  obs.every((o) => o.cell.clipped && o.cell.tone != CellTone.registered) &&
                  obs.any((o) => settles(o, e)));
        }(),
  };

  // Only a different real slot name is a disagreement; OCR near-misses (TEF1 for
  // TFF1) and specks ("!") are not (bugs.md O-03).
  final disagreements = <String>[];
  if (layout != null) {
    final vocabulary = layout.vocabulary;
    for (final MapEntry(key: (r, c), value: cell) in cells.entries) {
      final reads = [...cell.tokenReads, ...cell.registeredReads.map((x) => x.slot)];
      if (reads.isEmpty) continue;
      final weekday = m.weekdays[(r - 4) ~/ 2];
      final kind = sessionKindOfRow(r);
      final e = layout.slotAt(weekday, kind, c);
      final others = {
        for (final t in reads)
          if (snapSlot(t, vocabulary: vocabulary) case final sn?
              when sn.certainty != Certainty.doubtful && vocabulary.contains(sn.value) && sn.value != e)
            sn.value,
      };
      final agrees = e != null &&
          reads.any((t) => switch (snapSlot(t, expected: e)?.certainty) {
                Certainty.confirmed || Certainty.inferred => true,
                _ => false,
              });
      final nearMiss = e != null && reads.any((t) => slotNearMiss(t, e));
      if (others.isNotEmpty && !agrees && !nearMiss) {
        final time = layout.timeAt(kind, c);
        disagreements.add('${_fullDay(weekday)} ${kind == SessionKind.theory ? 'theory' : 'lab'} '
            '${time ?? 'column ${c + 1}'}: the screenshot shows ${others.join('/')}, '
            '${e == null ? 'where the layout has no slot' : 'the layout has $e'}');
      }
    }
  }

  return StitchedGrid(
    layoutDisagreements: disagreements,
    layout: layout,
    sameLayouts: layout == null ? const [] : [for (final t in layouts) if (sameSlotGrid(t, layout)) t],
    weekdays: m.weekdays,
    cols: cols,
    header: header,
    cells: cells,
    notes: notes,
    placements: [
      for (final s in shots)
        if (run.placements[s.index] case final p?) (p.ro, p.co) else null,
    ],
  );
}
