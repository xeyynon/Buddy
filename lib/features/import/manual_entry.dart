import '../../models/class_session.dart';
import 'slot_template.dart';
import 'timetable_draft.dart';

/// A class typed in by the student in one line, e.g.
/// `A1+TA1 CSE2007 101-AB-2 Database Management Systems`
/// (slots, course code, room, then an optional title).
class ManualEntry {
  ManualEntry({
    required List<String> slots,
    required this.courseCode,
    required this.venue,
    this.title,
  }) : slots = List.unmodifiable(slots);

  final List<String> slots;
  final String courseCode;
  final String venue;
  final String? title;
}

sealed class ManualEntryResult {
  const ManualEntryResult();
}

class ManualEntryOk extends ManualEntryResult {
  const ManualEntryOk(this.entry);
  final ManualEntry entry;
}

class ManualEntryError extends ManualEntryResult {
  const ManualEntryError(this.message);
  final String message;
}

// Same shapes as the VTOP course list ("A1+TA1", "CSE2007", "101-AB-2").
final _slot = RegExp(r'^[A-Z]+\d*$');
final _course = RegExp(r'^[A-Z]{3,4}\d{4}$');
final _venue = RegExp(r'^[A-Z0-9]+(-[A-Z0-9]+)*$');

/// Parses one manual-entry line. Slots may be joined with `+` or `,`; letters
/// are made upper case; a VTOP-style ` - ` between slots and room is allowed.
ManualEntryResult parseManualEntry(String line) {
  final tokens = line.trim().split(RegExp(r'\s+')).where((t) => t.isNotEmpty && t != '-').toList();
  if (tokens.length < 3) {
    return const ManualEntryError(
        'Type the slots, course code and room, e.g. "A1+TA1 CSE2007 101-AB-2".');
  }
  final slots = tokens[0].toUpperCase().split(RegExp('[+,]')).where((s) => s.isNotEmpty).toList();
  if (slots.isEmpty || !slots.every(_slot.hasMatch)) {
    return ManualEntryError('"${tokens[0]}" is not a slot list. Slots look like A1+TA1 or L43+L44.');
  }
  if (slots.toSet().length != slots.length) {
    return ManualEntryError('"${tokens[0]}" names the same slot twice.');
  }
  final code = tokens[1].toUpperCase();
  if (!_course.hasMatch(code)) {
    return ManualEntryError('"${tokens[1]}" is not a course code. Course codes look like CSE2007.');
  }
  final venue = tokens[2].toUpperCase();
  if (!_venue.hasMatch(venue)) {
    return ManualEntryError('"${tokens[2]}" is not a room. Rooms look like 101-AB-2 or G17-CB.');
  }
  final title = tokens.length > 3 ? tokens.sublist(3).join(' ') : null;
  return ManualEntryOk(ManualEntry(slots: slots, courseCode: code, venue: venue, title: title));
}

sealed class ManualSessionsResult {
  const ManualSessionsResult();
}

class ManualSessionsOk extends ManualSessionsResult {
  const ManualSessionsOk(this.sessions);
  final List<DraftSession> sessions;
}

class ManualSessionsError extends ManualSessionsResult {
  const ManualSessionsError(this.message);
  final String message;
}

/// Turns a typed class into one draft class per grid position of its slots in
/// [layout] (e.g. `A1+TA1` gives every A1 and TA1 period of the week).
///
/// Times come from [layout]. They count as confirmed only when [layout] is the
/// same semester as the import ([semesterId]); otherwise they are marked
/// inferred, with a note naming the semester. Every slot must be in [layout]:
/// an unknown slot is an error, never silently skipped. The component (TH, ELA,
/// ...) is not typed in, so it is left empty; theory or lab comes from the row
/// the slot sits in.
ManualSessionsResult sessionsFromManualEntry(ManualEntry entry, SlotTemplate layout,
    {String? semesterId}) {
  // Plain words (no "layout", bugs.md O-05): a shipped semester by its name; an
  // unnamed grid is the import's own (Review's "Class times from: This import").
  final named = layout.semester;
  final missing = [for (final s in entry.slots) if (layout.positionsOf(s).isEmpty) s];
  if (missing.isNotEmpty) {
    return ManualSessionsError('${missing.join(', ')} ${missing.length == 1 ? 'is' : 'are'} not '
        'a slot in ${named == null ? "this semester's timetable" : 'the $named timetable'}. Check the '
        'slots on VTOP, or pick another semester in "Class times from".');
  }
  final sameSemester = layout.semesterId != null && layout.semesterId == semesterId;
  final labels = {for (final e in SlotTemplate.dayLabels.entries) e.value: e.key};
  final out = <DraftSession>[];
  final seen = <(int, SessionKind, String)>{};
  for (final slot in entry.slots) {
    for (final p in layout.positionsOf(slot)) {
      final time = layout.timeAt(p.kind, p.column);
      // A slot shown in two columns of the same period is one class.
      if (!seen.add((p.weekday, p.kind, '${time ?? p.column}'))) continue;
      final s = DraftSession(
        dayLabel: labels[p.weekday]!,
        weekday: p.weekday,
        kind: p.kind,
        column: p.column,
        slot: slot,
        courseCode: entry.courseCode,
        component: '',
        venue: entry.venue,
        time: time,
        title: entry.title,
      );
      if (!sameSemester) {
        s.mark(DraftField.time, Certainty.inferred,
            named == null
                ? 'Time taken from the class times in this import. Check it against VTOP.'
                : 'Time taken from the $named timetable, which you chose. Check it against VTOP.');
      }
      out.add(s);
    }
  }
  return ManualSessionsOk(out);
}
