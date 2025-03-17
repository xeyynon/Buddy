import '../../../models/class_session.dart';
import '../../../models/time_range.dart';
import '../../../models/timetable.dart';
import '../raw_grid.dart';
import '../slot_template.dart';
import '../text_importer.dart';
import '../timetable_draft.dart';
import 'cell_text.dart';
import 'stitcher.dart';

/// Turns a stitched screenshot grid into the same reviewable draft as route B
/// (MD/decisions.md DEC-017): nothing is saved, every doubt is a [Certainty]
/// with a plain-words note, whole-import problems are notes.
///
/// Times come from the screenshots' own class-time rows when every cell of
/// those rows was read (DEC-003); otherwise from the known layout(s) with
/// exactly this slot grid, marked inferred. Screenshots carry no class numbers,
/// so the semester is left for the review screen to ask.
ImportOutcome draftFromStitched(StitchedGrid g, {List<String> extraNotes = const []}) {
  final notes = <String>[...extraNotes, ...g.notes];
  if (g.weekdays.isEmpty || g.cols == 0 || g.cells.values.every((c) => !c.covered)) {
    return ImportFailed('No timetable days could be read from the screenshots. Take them on the '
        'VTOP Time Table page with the day names (TUE, WED, ...) visible in at least one of them.');
  }
  final layout = g.layout;
  // Times of a known layout, only if every layout with this slot grid agrees.
  final known = layout != null && g.sameLayouts.every((t) => t.timeDifferences(layout).isEmpty) ? layout : null;
  final knownName = known == null
      ? 'known'
      : g.sameLayouts.map((t) => t.semester ?? t.semesterId ?? 'known').toSet().join(' / ');

  // Header: one value per cell when all whole readings agree.
  final header = [
    for (final row in g.header)
      [
        for (final readings in row) _agree([for (final r in readings) snapTime(r)].whereType<Snapped>().toList()),
      ],
  ];
  final complete = header.every((row) => row.every((v) => v != null));

  SlotTemplate? own;
  if (complete) {
    try {
      own = SlotTemplate.fromRawGrid(_rawGrid(g, header));
    } on TemplateException {
      // The screenshots' own times are inconsistent; fall back to a known layout.
    }
  }
  final SlotTemplate times;
  var timesInferred = false;
  if (own != null) {
    times = own;
  } else if (known != null) {
    times = known;
    timesInferred = true;
    final differ = g.layoutDisagreements;
    // (The TemplateException text, e.g. "Weekday 5 ...", is for developers; never shown, O-05.)
    notes.add('Some class times could not be read from the screenshots, so they were taken from the '
        '$knownName timetable, which has the same slots'
        '${differ.isEmpty ? ' wherever the screenshots could be checked' : ' except: ${differ.join('; ')}'}. '
        'Check the times marked below.');
  } else {
    return ImportFailed(layout != null
        ? 'The class times could not be read from the screenshots, and more than one known semester '
            'has this grid with different times. Include the THEORY and LAB Start / End rows at the top '
            'of the grid in a screenshot.'
        : 'The class times could not be read from the screenshots. Include the THEORY and LAB Start / End rows '
            'at the top of the grid in a screenshot, or use "Copy the page" instead.');
  }

  final vocabulary = layout?.vocabulary ??
      {
        for (final c in g.cells.values) ...[
          ...c.tokenReads.map((t) => cleanText(t)),
          ...c.registeredReads.map((r) => cleanText(r.slot)),
        ],
      };
  final seenCourses = <String, int>{};
  for (final c in g.cells.values) {
    final codes = {for (final r in c.registeredReads) cleanText(r.course)};
    for (final code in codes) {
      seenCourses[code] = (seenCourses[code] ?? 0) + 1;
    }
  }

  // How many cells show each (course, room), from whole views.
  final roomVotes = <(String, String), int>{};
  for (final c in g.cells.values) {
    for (final r in c.wholeRegisteredReads.toSet()) {
      final k = (cleanText(r.course), cleanText(r.venue));
      roomVotes[k] = (roomVotes[k] ?? 0) + 1;
    }
  }

  final sessions = <DraftSession>[];
  final unreadable = <String>[];
  final keys = g.cells.keys.toList()..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  for (final key in keys) {
    final (row, col) = key;
    final cell = g.cells[key]!;
    final weekday = g.weekdays[(row - 4) ~/ 2];
    final kind = sessionKindOfRow(row);
    final day = dayName(weekday);
    final where = '$day ${kind == SessionKind.theory ? 'THEORY' : 'LAB'}, ${_when(times.timeAt(kind, col), col)}';
    final expected = layout?.slotAt(weekday, kind, col);
    // Whole views first: cut-off views misread more (bugs.md O-03).
    final whole = cell.wholeRegisteredReads;
    final reads = whole.isNotEmpty ? whole : cell.registeredReads;
    if (reads.isEmpty) {
      if (cell.green) {
        unreadable.add('$where${expected == null ? '' : ' (slot $expected)'}');
      }
      continue;
    }
    final counts = <RegisteredText, int>{};
    for (final r in reads) {
      counts[r] = (counts[r] ?? 0) + 1;
    }
    final top = counts.values.reduce((a, b) => a > b ? a : b);
    final leaders = [for (final e in counts.entries) if (e.value == top) e.key];
    // A tie is broken by the room the same course shows in other cells.
    final reg = leaders.length == 1
        ? leaders.single
        : (leaders.toList()..sort((a, b) => (roomVotes[(cleanText(b.course), cleanText(b.venue))] ?? 0)
                .compareTo(roomVotes[(cleanText(a.course), cleanText(a.venue))] ?? 0)))
            .first;
    final settledByOthers = leaders.length > 1 &&
        (roomVotes[(cleanText(reg.course), cleanText(reg.venue))] ?? 0) >
            (roomVotes[(cleanText(leaders.firstWhere((l) => l != reg).course), cleanText(leaders.firstWhere((l) => l != reg).venue))] ?? 0);

    final slot = snapSlot(reg.slot, expected: expected, vocabulary: vocabulary) ??
        Snapped(expected ?? reg.slot, Certainty.doubtful,
            'Slot read as "${reg.slot}"${expected == null ? '' : '; this position is $expected in the layout'}.');
    final course = snapCourse(reg.course, seen: seenCourses) ??
        Snapped(cleanText(reg.course), Certainty.doubtful, 'Course read as "${reg.course}".');
    final component = snapComponent(reg.component) ??
        Snapped(cleanText(reg.component), Certainty.doubtful, 'Class type read as "${reg.component}".');
    final venue = snapVenue(reg.venue) ?? Snapped(cleanText(reg.venue), Certainty.doubtful, 'Room read as "${reg.venue}".');

    final s = DraftSession(
      dayLabel: day,
      weekday: weekday,
      kind: kind,
      column: col,
      slot: slot.value,
      courseCode: course.value,
      component: component.value,
      venue: venue.value,
      time: times.timeAt(kind, col),
    );
    for (final f in [slot, course, component, venue]) {
      if (f.certainty != Certainty.confirmed) s.mark(DraftField.cell, f.certainty, f.note ?? 'Check this class.');
    }
    if (layout != null && expected == null) {
      s.mark(DraftField.cell, Certainty.doubtful, 'The known layout has no slot at this position.');
    }
    if (counts.length > 1 && whole.isEmpty) {
      // Only cut-off views, and they differ.
      s.mark(DraftField.cell, settledByOthers ? Certainty.inferred : Certainty.doubtful,
          'The screenshots disagree about this cell: ${counts.keys.map((r) => r.canonical).join(' / ')}'
          '${settledByOthers ? '; took ${reg.venue}, the room this course shows in other cells' : ''}.');
    } else if (counts.length > 1) {
      s.mark(DraftField.cell, Certainty.doubtful,
          'The screenshots disagree about this cell: ${counts.keys.map((r) => r.canonical).join(' / ')}.');
    }
    if (!cell.green) {
      s.mark(DraftField.cell, Certainty.doubtful, 'This cell is not highlighted green in the screenshots.');
    }
    // Low character confidence matters only where nothing else backs the read:
    // ~5% of characters score below [lowConfidence] on real phone screenshots
    // (11,096 characters, 2026-12-09), so almost every cell has one. A cell whose
    // slot is the layout's, course appears in other cells, type is known and room
    // matches another cell of the course cannot be a misread of those values.
    final corroborated = slot.certainty == Certainty.confirmed &&
        expected != null &&
        slot.value == expected &&
        course.certainty == Certainty.confirmed &&
        (seenCourses[course.value] ?? 0) >= 2 &&
        component.certainty == Certainty.confirmed &&
        venue.certainty == Certainty.confirmed &&
        (roomVotes[(course.value, venue.value)] ?? 0) >= 2;
    final conf = cell.wholeMinConfidence;
    if (conf != null && conf < lowConfidence && !corroborated) {
      s.mark(DraftField.cell, Certainty.doubtful, 'The text reader was unsure about this cell.');
    }
    final rowConflict = componentRowConflict(kind, component.value);
    if (rowConflict != null) s.mark(DraftField.cell, Certainty.doubtful, rowConflict);

    _markTime(s, col, kind, header, own: own, known: known, timesInferred: timesInferred, knownName: knownName);
    if (timesInferred && g.layoutDisagreements.isNotEmpty && !_headerConfirms(header, kind, col, known!)) {
      s.mark(DraftField.time, Certainty.doubtful,
          'This time comes from the $knownName timetable, and your screenshots differ from it in '
          '${g.layoutDisagreements.length} place(s), so it may be a different semester.');
    }
    sessions.add(s);
  }

  // Rooms have no closed list: cross-check the cells of one course and type.
  final byCourse = <(String, String), List<DraftSession>>{};
  for (final s in sessions) {
    (byCourse[(s.courseCode, s.component)] ??= []).add(s);
  }
  for (final group in byCourse.values) {
    final counts = <String, int>{};
    for (final s in group) {
      counts[s.venue] = (counts[s.venue] ?? 0) + 1;
    }
    final top = counts.entries.reduce((a, b) => a.value >= b.value ? a : b);
    for (final s in group) {
      if (group.length == 1) {
        s.mark(DraftField.cell, Certainty.inferred, 'Only one cell shows the room ${s.venue}; check it.');
      } else if (counts.length > 1) {
        s.mark(DraftField.cell, Certainty.doubtful,
            'Cells of ${s.courseCode} ${s.component} show different rooms: ${counts.keys.join(', ')}.');
      } else if (top.value < group.length) {
        s.mark(DraftField.cell, Certainty.doubtful, 'Check the room ${s.venue}.');
      }
    }
  }

  if (unreadable.isNotEmpty) {
    notes.add('These cells are classes in the screenshots but their text could not be read, so they are '
        'not in the list: ${unreadable.join('; ')}. Add them by hand or take a clearer screenshot.');
  }
  final missing = _missingParts(g, times);
  if (missing.isNotEmpty) {
    notes.add('No screenshot shows ${missing.join('; ')}. Any classes there are missing; '
        'take another screenshot of that part of the grid.');
  }
  if (sessions.isEmpty && unreadable.isEmpty) {
    return ImportFailed('No classes (green cells) were found in the screenshots. '
        '${missing.isEmpty ? '' : 'Part of the grid is missing from the screenshots. '}'
        'Check that they show your Time Table grid.');
  }
  notes.add('Screenshots show course codes, not course names.');
  notes.add(layout == null
      ? 'The screenshots do not show the semester, and the grid matches no semester layout the app knows.'
      : 'The screenshots do not show the semester. The grid '
          '${g.layoutDisagreements.isEmpty ? 'matches' : 'mostly matches (${g.layoutDisagreements.length} cell(s) differ)'} the layout of '
          '${g.sameLayouts.map((t) => t.semester ?? t.semesterId ?? 'a known semester').join(' and ')}.');

  return ImportReady(TimetableDraft(
    source: ImportSource.screenshots,
    sessions: sessions,
    withoutClasses: const [],
    notes: notes,
    layout: times,
    matchedSemesters: {for (final t in g.sameLayouts) if (t.semester case final name?) name}.toList(),
  ));
}

/// Below this character confidence (when the engine reports one) an
/// uncorroborated cell is doubtful. Measured 2026-12-09 on real ML Kit output:
/// 5% of characters are below 0.48, 10% below 0.62, median 0.85.
const lowConfidence = 0.5;

Snapped? _agree(List<Snapped> reads) {
  if (reads.isEmpty) return null;
  final values = {for (final r in reads) r.value};
  if (values.length != 1) return null;
  return reads.firstWhere((r) => r.certainty == Certainty.confirmed, orElse: () => reads.first);
}

RawGrid _rawGrid(StitchedGrid g, List<List<Snapped?>> header) {
  String text(int row, int col) {
    final c = g.cells[(row, col)];
    if (c == null) return '-';
    final reg = c.registeredReads;
    if (reg.isNotEmpty) return reg.first.canonical;
    final t = c.tokenReads;
    return t.isNotEmpty ? cleanText(t.first) : '-';
  }

  return RawGrid(
    theoryStart: [for (final v in header[0]) v!.value],
    theoryEnd: [for (final v in header[1]) v!.value],
    labStart: [for (final v in header[2]) v!.value],
    labEnd: [for (final v in header[3]) v!.value],
    days: [
      for (var d = 0; d < g.weekdays.length; d++)
        RawDay(dayName(g.weekdays[d]), [for (var c = 0; c < g.cols; c++) text(4 + 2 * d, c)],
            [for (var c = 0; c < g.cols; c++) text(5 + 2 * d, c)]),
    ],
  );
}

void _markTime(DraftSession s, int col, SessionKind kind, List<List<Snapped?>> header,
    {required SlotTemplate? own, required SlotTemplate? known, required bool timesInferred, required String knownName}) {
  final rows = kind == SessionKind.theory ? [0, 1] : [2, 3];
  if (timesInferred) {
    // Per column: a start and end read in the screenshots that equal the
    // layout confirm this time (one bad header cell no longer doubts every class).
    if (!_headerConfirms(header, kind, col, known!)) {
      s.mark(DraftField.time, Certainty.inferred, 'Time not readable in the screenshots; taken from the $knownName timetable.');
    }
    // Header cells that were read but disagree with the layout.
    final real = known.timeAt(kind, col);
    for (final r in rows) {
      final v = header[r][col];
      if (v == null || real == null || v.value == 'Lunch') continue;
      final want = r.isEven ? real.start : real.end;
      final got = _min(v.value);
      if (got - want.minutesOfDay < 0 || got - want.minutesOfDay > 1) {
        s.mark(DraftField.time, Certainty.doubtful, 'The screenshot shows ${v.value} for this column, but the layout says $real.');
      }
    }
    return;
  }
  for (final r in rows) {
    final v = header[r][col];
    if (v != null && v.certainty != Certainty.confirmed) {
      s.mark(DraftField.time, v.certainty, v.note ?? 'Check the time.');
    }
  }
  if (known != null && own != null) {
    final mine = own.timeAt(kind, col), theirs = known.timeAt(kind, col);
    if (mine != theirs) {
      s.mark(DraftField.time, Certainty.doubtful, 'The screenshots say $mine but the $knownName layout says $theirs.');
    }
  }
}

/// The screenshots' own start and end for this column were read and equal [known]'s.
bool _headerConfirms(List<List<Snapped?>> header, SessionKind kind, int col, SlotTemplate known) {
  final real = known.timeAt(kind, col);
  if (real == null || col >= header[0].length) return false;
  final rows = kind == SessionKind.theory ? [0, 1] : [2, 3];
  for (final r in rows) {
    final v = header[r][col];
    if (v == null || v.value == 'Lunch') return false;
    final want = (r.isEven ? real.start : real.end).minutesOfDay;
    final got = _min(v.value);
    if (got - want < 0 || got - want > 1) return false;
  }
  return true;
}

int _min(String hhmm) => int.parse(hhmm.substring(0, 2)) * 60 + int.parse(hhmm.substring(3, 5));

String _when(TimeRange? t, int col) => t == null ? 'column ${col + 1}' : t.toString();

/// Day rows / columns no screenshot showed, in plain words.
List<String> _missingParts(StitchedGrid g, SlotTemplate times) {
  final out = <String>[];
  for (var row = 4; row < g.rows; row++) {
    final weekday = g.weekdays[(row - 4) ~/ 2];
    final kind = sessionKindOfRow(row);
    final cols = [
      for (var c = 0; c < g.cols; c++)
        if (!(g.cells[(row, c)]?.covered ?? false) && times.timeAt(kind, c) != null) c,
    ];
    if (cols.isEmpty) continue;
    final slots = [
      for (final c in cols)
        if (g.layout?.slotAt(weekday, kind, c) case final s?) s,
    ];
    final first = times.timeAt(kind, cols.first), last = times.timeAt(kind, cols.last);
    final span = first != null && last != null ? '${first.start}-${last.end}' : 'some columns';
    out.add('${dayName(weekday)} ${kind == SessionKind.theory ? 'THEORY' : 'LAB'} $span'
        '${slots.isEmpty ? '' : ' (slots ${slots.join(', ')})'}');
  }
  return out;
}
