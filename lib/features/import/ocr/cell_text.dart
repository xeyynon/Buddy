import '../timetable_draft.dart';

/// Reading OCR text of one grid cell and snapping it to the timetable's closed
/// vocabulary (MD/tried_and_failed.md TF-1: validate against the grid's own
/// slot names and the cell grammar, never a dictionary).
///
/// Letter/digit swaps are applied only where the grammar expects the other kind
/// of character (a digit inside `HH:MM` or a course number, a letter inside a
/// course prefix or a slot's letters). Any change makes the value [Certainty.inferred]
/// at best; a value that could only be guessed is [Certainty.doubtful].

/// A value read from OCR text, with how sure we are and why.
class Snapped {
  const Snapped(this.value, this.certainty, [this.note]);
  final String value;
  final Certainty certainty;
  final String? note;

  @override
  String toString() => 'Snapped($value, ${certainty.name}${note == null ? '' : ', $note'})';
}

/// Shapes OCR confuses with digits / letters on VTOP's sans-serif text.
const _asDigit = {
  'O': '0', 'o': '0', 'Q': '0', 'D': '0', 'U': '0', //
  'I': '1', 'l': '1', 'i': '1', '|': '1', '!': '1', 'L': '1', 'J': '1',
  'Z': '2', 'z': '2', 'S': '5', 's': '5', 'B': '8', 'G': '6', 'b': '6',
  'g': '9', 'q': '9', 'A': '4', 'T': '7',
};
const _asLetter = {
  '0': 'O', '1': 'I', '5': 'S', '8': 'B', '2': 'Z', '6': 'G', '4': 'A', '7': 'T',
  '€': 'C', '(': 'C', '¢': 'C', '£': 'E', r'$': 'S', '|': 'I',
};

/// Unicode dashes, bars, stray spaces: what OCR adds around VTOP cell text.
String cleanText(String raw) => raw
    .replaceAll(RegExp('[‐-―−﹘﹣－]'), '-')
    .replaceAll(RegExp(r'[\s ​-‍﻿]+'), '');

bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;
bool _isUpper(String c) => c.codeUnitAt(0) >= 65 && c.codeUnitAt(0) <= 90;

/// [read] equals [want] after only grammar-allowed swaps (case, letter/digit
/// look-alikes in the position's character class). Null if not.
bool _confusable(String read, String want) {
  if (read.length != want.length) return false;
  for (var i = 0; i < want.length; i++) {
    final r = read[i], w = want[i];
    if (r == w || r.toUpperCase() == w) continue;
    if (_isDigit(w) && _asDigit[r] == w) continue;
    if (_isUpper(w) && _asLetter[r] == w) continue;
    return false;
  }
  return true;
}

int _editDistance(String a, String b) {
  final prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    var diag = prev[0];
    prev[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final up = prev[j];
      prev[j] = [prev[j] + 1, prev[j - 1] + 1, diag + (a[i - 1] == b[j - 1] ? 0 : 1)]
          .reduce((x, y) => x < y ? x : y);
      diag = up;
    }
  }
  return prev[b.length];
}

/// A slot name: [expected] is what the semester layout has at this position
/// (null when unknown); [vocabulary] are the slot names of the grid.
/// Returns null when the text is no slot name at all.
Snapped? snapSlot(String raw, {String? expected, Set<String> vocabulary = const {}}) {
  final read = cleanText(raw);
  if (read.isEmpty || RegExp(r'^[-_.]+$').hasMatch(read)) return null;
  if (expected != null) {
    if (read == expected) return Snapped(expected, Certainty.confirmed);
    if (_confusable(read, expected)) {
      return Snapped(expected, Certainty.inferred, 'Slot read as "$read", corrected to $expected.');
    }
    if (vocabulary.contains(read) || _confusableIn(read, vocabulary) != null) {
      final other = vocabulary.contains(read) ? read : _confusableIn(read, vocabulary)!;
      return Snapped(expected, Certainty.doubtful,
          'The screenshot shows slot $other here, but this semester\'s layout has $expected.');
    }
    if (_editDistance(read, expected) <= 1 && read.length >= 2) {
      return Snapped(expected, Certainty.doubtful, 'Slot read as "$read"; taken as $expected from the layout.');
    }
    return null;
  }
  if (vocabulary.contains(read)) return Snapped(read, Certainty.confirmed);
  final hit = _confusableIn(read, vocabulary);
  if (hit != null) return Snapped(hit, Certainty.inferred, 'Slot read as "$read", corrected to $hit.');
  // No layout and not seen elsewhere: keep it only if it looks like a slot.
  final up = read.toUpperCase();
  if (RegExp(r'^[A-Z]{1,4}\d{0,2}$').hasMatch(up)) {
    return Snapped(up, up == read ? Certainty.confirmed : Certainty.inferred,
        up == read ? null : 'Slot read as "$read".');
  }
  return null;
}

/// [read] is probably an OCR misreading of [expected]: one character off, a
/// dropped last character ("L4" for "L49"), or E and F swapped (VTOP's font;
/// "TEE1" for "TFF1" on the real phone and in sem2, 2026-12-09).
bool slotNearMiss(String read, String expected) {
  final r = cleanText(read).toUpperCase();
  if (r.length < 2) return false;
  String ef(String x) => x.replaceAll('E', 'F');
  return _editDistance(r, expected) <= 1 || ef(r) == ef(expected);
}

/// The single vocabulary word [read] can be corrected to, else null.
String? _confusableIn(String read, Iterable<String> vocabulary) {
  final hits = {for (final v in vocabulary) if (_confusable(read, v)) v};
  return hits.length == 1 ? hits.first : null;
}

final _courseCode = RegExp(r'^[A-Z]{3,4}\d{4}$');

/// A course code like `CSE2007`. [seen] counts exact readings of each code in
/// the whole grid (other cells cross-check this one).
Snapped? snapCourse(String raw, {Map<String, int> seen = const {}}) {
  final read = cleanText(raw);
  String? fixed;
  if (_courseCode.hasMatch(read)) {
    fixed = read;
  } else {
    for (final letters in [3, 4]) {
      if (read.length != letters + 4) continue;
      final b = StringBuffer();
      var ok = true;
      for (var i = 0; i < read.length && ok; i++) {
        final c = read[i];
        if (i < letters) {
          final up = _isUpper(c) ? c : (_isUpper(c.toUpperCase()) ? c.toUpperCase() : _asLetter[c]);
          ok = up != null;
          b.write(up ?? '');
        } else {
          final d = _isDigit(c) ? c : _asDigit[c];
          ok = d != null;
          b.write(d ?? '');
        }
      }
      final candidate = b.toString();
      // A letter made from a digit in the prefix ("2" -> "Z") must be backed by
      // a code with that prefix elsewhere in the grid.
      final prefixSwapped = read.substring(0, letters).toUpperCase() != candidate.substring(0, letters);
      final prefixSeen = seen.keys.any((k) => k.startsWith(candidate.substring(0, letters)));
      if (ok && _courseCode.hasMatch(candidate) && (!prefixSwapped || prefixSeen)) {
        fixed = candidate;
        break;
      }
    }
  }
  if (fixed == null) return null;
  if (fixed == read) {
    // Read exactly; doubt it only if no other cell shows it and a code seen in
    // several cells is one character away (CSE2003 and CSE2013 can both exist).
    final rival = seen.entries
        .where((e) =>
            (seen[fixed] ?? 0) <= 1 && e.key != fixed && e.value >= 2 && _editDistance(e.key, fixed!) == 1)
        .map((e) => e.key)
        .firstOrNull;
    return rival == null
        ? Snapped(fixed, Certainty.confirmed)
        : Snapped(fixed, Certainty.doubtful, 'Course read as $fixed; other cells show $rival.');
  }
  return (seen[fixed] ?? 0) > 0
      ? Snapped(fixed, Certainty.inferred, 'Course read as "$read", corrected to $fixed (seen in other cells).')
      : Snapped(fixed, Certainty.doubtful, 'Course read as "$read"; $fixed is a guess.');
}

/// Component codes printed in VTOP grids (verified on 226 cells, DEC-017).
const knownComponents = {'TH', 'ETH', 'ELA', 'LO'};

Snapped? snapComponent(String raw) {
  final read = cleanText(raw);
  if (read.isEmpty) return null;
  if (knownComponents.contains(read)) return Snapped(read, Certainty.confirmed);
  final hit = _confusableIn(read, knownComponents);
  if (hit != null) return Snapped(hit, Certainty.inferred, 'Type read as "$read", corrected to $hit.');
  final near = [for (final k in knownComponents) if (_editDistance(read.toUpperCase(), k) == 1) k];
  if (near.length == 1) {
    return Snapped(near.first, Certainty.doubtful, 'Type read as "$read"; maybe ${near.first}.');
  }
  return RegExp(r'^[A-Z]{2,4}$').hasMatch(read)
      ? Snapped(read, Certainty.doubtful, 'Unknown class type "$read".')
      : null;
}

final _venue = RegExp(r'^[A-Z0-9]+(-[A-Z0-9]+)*$');

/// A room like `101-AB-2` or `G17-CB`. Rooms have no closed list, so only the
/// grammar is checked here; the importer cross-checks cells of one course.
Snapped? snapVenue(String raw) {
  final read = cleanText(raw);
  if (read.isEmpty) return null;
  if (_venue.hasMatch(read)) return Snapped(read, Certainty.confirmed);
  final up = read.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
  if (up.isNotEmpty && _venue.hasMatch(up)) {
    return Snapped(up, Certainty.doubtful, 'Room read as "$read".');
  }
  return null;
}

final _time = RegExp(r'^(\d{2}):(\d{2})$');

/// A header time `HH:MM` (or `Lunch`). Rejects impossible clock values such as
/// "44:00" (TF-1) instead of guessing.
Snapped? snapTime(String raw) {
  final read = cleanText(raw);
  if (read.isEmpty) return null;
  final whole = _snapTime(read);
  if (whole != null) return whole;
  // A grid line read as a character at the edge ("|13:30", real phone 2026-12-09).
  final trimmed = stripEdgeMarks(read);
  if (trimmed == read || trimmed.isEmpty) return null;
  final t = _snapTime(trimmed);
  if (t == null) return null;
  return t.value == 'Lunch' ? t : Snapped(t.value, Certainty.inferred, 'Time read as "$read".');
}

/// Removes grid-line look-alikes OCR adds at the start or end of a cell's text.
String stripEdgeMarks(String text) => text.replaceAll(RegExp(r'^[|!¦\[\]:;.,]+|[|!¦\[\]:;.,]+$'), '');

Snapped? _snapTime(String read) {
  if (isLunch(read)) return const Snapped('Lunch', Certainty.confirmed);
  var t = read.replaceAll(RegExp(r'[.;,]'), ':');
  if (!t.contains(':') && t.length == 4) t = '${t.substring(0, 2)}:${t.substring(2)}';
  final b = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    b.write(c == ':' || _isDigit(c) ? c : (_asDigit[c] ?? '?'));
  }
  final m = _time.firstMatch(b.toString());
  if (m == null) return null;
  final h = int.parse(m[1]!), min = int.parse(m[2]!);
  if (h > 23 || min > 59) return null;
  final v = b.toString();
  return v == read ? Snapped(v, Certainty.confirmed) : Snapped(v, Certainty.inferred, 'Time read as "$read".');
}

/// "Lunch" and the ways OCR has mangled it (TF-1 saw "tunes").
bool isLunch(String raw) {
  final t = cleanText(raw).toLowerCase();
  bool word(String s) => s == 'lunch' || RegExp(r'^[l1it|]?un[cd<(][hn]$').hasMatch(s);
  // "|Lunch": the grid line beside the cell read as a bar (real phone, 2026-12-09).
  return word(t) || word(stripEdgeMarks(t));
}

/// True when the text has no letter or digit (a lone "!" or "|" is a grid
/// line or speck, not a slot name).
bool isNoise(String text) => !RegExp(r'[A-Za-z0-9]').hasMatch(text);

/// A registered cell `SLOT-COURSE-COMPONENT-VENUE-ALL`, field by field as read.
class RegisteredText {
  const RegisteredText(this.slot, this.course, this.component, this.venue);
  final String slot, course, component, venue;

  String get canonical => '$slot-$course-$component-$venue-ALL';

  @override
  bool operator ==(Object other) => other is RegisteredText && other.canonical == canonical;
  @override
  int get hashCode => canonical.hashCode;
  @override
  String toString() => canonical;
}

/// Splits the text of a registered cell. [lines] are the cell's text lines top
/// to bottom: VTOP wraps these cells only after a hyphen, so a line that does not
/// end in one lost it to OCR and gets it back. Null unless the whole grammar is
/// there (so a cell cut off at a screenshot edge is never half-read).
RegisteredText? parseRegistered(List<String> lines) {
  final b = StringBuffer();
  for (final raw in lines) {
    final l = cleanText(raw).replaceAll(RegExp(r'[._~]'), '-');
    if (l.isEmpty) continue;
    final s = b.toString();
    if (s.isNotEmpty && !s.endsWith('-') && !l.startsWith('-')) b.write('-');
    b.write(l);
  }
  final parts = b.toString().split('-');
  while (parts.isNotEmpty && parts.last.isEmpty) {
    parts.removeLast();
  }
  if (parts.length < 5 || parts.any((p) => p.isEmpty)) return null;
  final last = parts.last.toUpperCase();
  if (last != 'ALL' && !_confusable(parts.last, 'ALL') && last.replaceAll(RegExp('[1I|]'), 'L') != 'ALL') {
    return null;
  }
  if (snapCourse(parts[1]) == null) return null;
  return RegisteredText(parts[0], parts[1], parts[2], parts.sublist(3, parts.length - 1).join('-'));
}
