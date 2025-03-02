/// What one VTOP grid cell holds.
sealed class GridCell {
  const GridCell();
}

/// `-`, `--`, `___`, or blank: no slot at this position.
class EmptyCell extends GridCell {
  const EmptyCell();
}

class LunchCell extends GridCell {
  const LunchCell();
}

/// A slot the student has not registered, printed as its bare name: `TEE1`,
/// `L31`, `TAA` (summer terms), `CLUBS/ECS`.
class SlotCell extends GridCell {
  const SlotCell(this.slot);
  final String slot;
}

/// A registered class: `SLOT-COURSE-COMPONENT-VENUE-ALL`, e.g.
/// `A1-CSE2007-ETH-101-AB-2-ALL` or `L31-MGT1001-LO-ONL01015-ONL-ALL`.
/// The venue can contain hyphens, so the cell is read from both ends.
class RegisteredCell extends GridCell {
  const RegisteredCell({
    required this.slot,
    required this.courseCode,
    required this.component,
    required this.venue,
  });

  final String slot;
  final String courseCode;
  final String component;
  final String venue;
}

final _emptyMarker = RegExp(r'^[-_\s]*$');
final _courseCode = RegExp(r'^[A-Z]{3,4}\d{4}$');

/// Classifies one cell's text (whitespace and line breaks inside are ignored).
GridCell classifyCell(String raw) {
  final text = raw.replaceAll(RegExp(r'\s+'), '');
  if (_emptyMarker.hasMatch(text)) return const EmptyCell();
  if (text.toLowerCase() == 'lunch') return const LunchCell();
  final parts = text.split('-');
  // slot, course, component, venue (1+ parts), ALL
  if (parts.length >= 5 &&
      parts.last == 'ALL' &&
      _courseCode.hasMatch(parts[1]) &&
      parts[0].isNotEmpty &&
      parts[2].isNotEmpty) {
    final venueParts = parts.sublist(3, parts.length - 1);
    if (venueParts.every((p) => p.isNotEmpty)) {
      return RegisteredCell(
        slot: parts[0],
        courseCode: parts[1],
        component: parts[2],
        venue: venueParts.join('-'),
      );
    }
  }
  return SlotCell(text);
}
