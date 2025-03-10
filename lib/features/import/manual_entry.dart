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
