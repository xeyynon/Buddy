import 'raw_grid.dart';

/// Why pasted text could not be read as a VTOP Time Table grid.
enum GridParseError {
  /// No `THEORY Start` header and no day rows: probably not the Time Table page.
  noGrid,

  /// Day rows are there but the four header rows (with the class times) are not.
  missingHeader,

  /// A header row is shorter than the others, or holds something that is not a
  /// time or "Lunch".
  badHeader,

  /// The header is there but no day rows follow it.
  noDays,

  /// A day row does not have the expected number of cells.
  rowLength,

  /// The text stops in the middle of the grid.
  truncated,
}

sealed class GridParseResult {
  const GridParseResult();
}

class GridParsed extends GridParseResult {
  const GridParsed(this.grid, this.warnings);
  final RawGrid grid;

  /// Things a person may want to know, e.g. that the text held the grid twice.
  final List<String> warnings;
}

class GridParseFailure extends GridParseResult {
  const GridParseFailure(this.error, this.message);
  final GridParseError error;

  /// Plain words for the student, saying what to do.
  final String message;
}

const _dayLabels = {'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'SUN'};
final _headerValue = RegExp(r'^(\d{1,2}:\d{2}|Lunch)$');
final _invisible = RegExp('[​-‍﻿⁠]');
final _onlyDashes = RegExp(r'^[-_]+$');

/// Reads the VTOP Time Table grid out of copied page text (route B) or the page
/// text read inside the app (route C). Both have the same grid lines (verified on
/// 8 semesters, 2026-12-09).
///
/// Works on whitespace-separated tokens, so tabs turned into spaces, joined or
/// re-wrapped lines, CRLF and non-breaking spaces do not matter. Grid cells never
/// contain spaces. Never throws.
///
/// With [allowMissingHeader], text that has the day rows but not the four
/// class-time rows still parses: the grid then has empty header rows
/// ([RawGrid.hasHeader] is false) and a warning says so. The importer uses this
/// to fill the times from a known layout.
GridParseResult parseGridText(String text, {bool allowMissingHeader = false}) {
  final tokens = _tokens(text);
  final warnings = <String>[];

  final starts = <int>[
    for (var i = 0; i + 1 < tokens.length; i++)
      if (tokens[i] == 'THEORY' && tokens[i + 1] == 'Start') i,
  ];
  if (starts.isEmpty) {
    final hasDays = [
      for (var i = 0; i + 1 < tokens.length; i++)
        if (_dayLabels.contains(tokens[i]) && tokens[i + 1] == 'THEORY') i,
    ].isNotEmpty;
    if (hasDays && allowMissingHeader) {
      final d0 = [
        for (var i = 0; i + 1 < tokens.length; i++)
          if (_dayLabels.contains(tokens[i]) && tokens[i + 1] == 'THEORY') i,
      ].first;
      var n = 0;
      while (d0 + 2 + n < tokens.length && tokens[d0 + 2 + n] != 'LAB') {
        n++;
      }
      final read = _readDays(tokens, d0, n);
      if (read.$2 != null) return read.$2!;
      return GridParsed(
        RawGrid(theoryStart: const [], theoryEnd: const [], labStart: const [], labEnd: const [],
            days: read.$1),
        [
          'The class-time rows (THEORY / LAB Start and End) were not in the copied text.',
        ],
      );
    }
    return hasDays
        ? const GridParseFailure(GridParseError.missingHeader,
            'The class times at the top of the grid are missing. Select the whole page '
            '(Select all) so the THEORY / LAB Start and End rows are included.')
        : const GridParseFailure(GridParseError.noGrid,
            'No timetable grid found. Open VTOP → Academics → Time Table, choose the '
            'semester, then Select all and Copy the page.');
  }
  if (starts.length > 1) {
    warnings.add('The text contains the timetable grid ${starts.length} times; the first one was used.');
  }

  var p = starts.first + 2;
  List<String>? until(String stop) {
    final out = <String>[];
    while (p < tokens.length && tokens[p] != stop) {
      out.add(tokens[p++]);
    }
    if (p >= tokens.length) return null;
    p++; // skip the stop token
    return out;
  }

  final theoryStart = until('End');
  final theoryEnd = theoryStart == null ? null : until('LAB');
  if (theoryStart == null || theoryEnd == null || p >= tokens.length || tokens[p] != 'Start') {
    return const GridParseFailure(GridParseError.truncated,
        'The copied text stops inside the class-time rows. Select all and copy again.');
  }
  p++;
  final labStart = until('End');
  final n = theoryStart.length;
  if (labStart == null || p + n > tokens.length) {
    return const GridParseFailure(GridParseError.truncated,
        'The copied text stops inside the class-time rows. Select all and copy again.');
  }
  final labEnd = tokens.sublist(p, p + n);
  p += n;

  for (final (name, row) in [
    ('THEORY Start', theoryStart),
    ('THEORY End', theoryEnd),
    ('LAB Start', labStart),
    ('LAB End', labEnd),
  ]) {
    if (row.length != n || n == 0) {
      return GridParseFailure(GridParseError.badHeader,
          'The $name row has ${row.length} entries but THEORY Start has $n.');
    }
    final odd = row.where((v) => !_headerValue.hasMatch(v));
    if (odd.isNotEmpty) {
      return GridParseFailure(GridParseError.badHeader,
          'The $name row contains "${odd.first}", which is not a time or "Lunch".');
    }
  }

  final read = _readDays(tokens, p, n);
  if (read.$2 != null) return read.$2!;
  final days = read.$1;
  if (days.isEmpty) {
    return const GridParseFailure(GridParseError.noDays,
        'The class times were found but no day rows (TUE, WED, ...). Select all and copy again.');
  }
  return GridParsed(
    RawGrid(
      theoryStart: theoryStart,
      theoryEnd: theoryEnd,
      labStart: labStart,
      labEnd: labEnd,
      days: days,
    ),
    warnings,
  );
}

/// Reads `DAY THEORY <n cells> LAB <n cells>` groups from [p] on.
(List<RawDay>, GridParseFailure?) _readDays(List<String> tokens, int p, int n) {
  final days = <RawDay>[];
  while (p + 1 < tokens.length && _dayLabels.contains(tokens[p]) && tokens[p + 1] == 'THEORY') {
    final label = tokens[p];
    p += 2;
    if (p + n > tokens.length) {
      return (days, GridParseFailure(GridParseError.truncated,
          'The copied text stops inside the $label THEORY row. Select all and copy again.'));
    }
    final theory = tokens.sublist(p, p + n);
    p += n;
    if (p >= tokens.length) {
      return (days, GridParseFailure(GridParseError.truncated,
          'The copied text stops before the $label LAB row. Select all and copy again.'));
    }
    if (tokens[p] != 'LAB') {
      return (days, GridParseFailure(GridParseError.rowLength,
          'The $label THEORY row does not have $n cells. The copy may be damaged; '
          'copy the page again.'));
    }
    p++;
    if (p + n > tokens.length) {
      return (days, GridParseFailure(GridParseError.truncated,
          'The copied text stops inside the $label LAB row. Select all and copy again.'));
    }
    final lab = tokens.sublist(p, p + n);
    p += n;
    if (lab.contains('THEORY') || lab.any(_dayLabels.contains)) {
      return (days, GridParseFailure(GridParseError.rowLength,
          'The $label LAB row does not have $n cells. The copy may be damaged; '
          'copy the page again.'));
    }
    days.add(RawDay(label, theory, lab));
  }
  return (days, null);
}

/// Whitespace tokens, with cells that a line wrap split in two joined again
/// (`A1-CSE2007-` + `ETH-101-AB-2-ALL`, or `...-AB` + `-2-ALL`).
List<String> _tokens(String text) {
  final raw = text
      .replaceAll(_invisible, '')
      .replaceAll(' ', ' ')
      .split(RegExp(r'\s+'))
      .where((t) => t.isNotEmpty)
      .toList();
  final out = <String>[];
  for (final t in raw) {
    final prev = out.isEmpty ? null : out.last;
    final prevOpen = prev != null && prev.endsWith('-') && !_onlyDashes.hasMatch(prev);
    final continues = t.startsWith('-') && !_onlyDashes.hasMatch(t) && prev != null;
    if (prevOpen || continues) {
      out[out.length - 1] = prev + t;
    } else {
      out.add(t);
    }
  }
  return out;
}
