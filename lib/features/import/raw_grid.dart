/// The VTOP Time Table grid as plain text cells, before any interpretation.
///
/// Every import route produces this: the copied-text / page-HTML parser (routes B
/// and C) and the screenshot reader (route A). Header rows hold one entry per
/// grid column as printed, e.g. `08:00`, `09:01`, `Lunch`.
class RawGrid {
  RawGrid({
    required List<String> theoryStart,
    required List<String> theoryEnd,
    required List<String> labStart,
    required List<String> labEnd,
    required List<RawDay> days,
  })  : theoryStart = List.unmodifiable(theoryStart),
        theoryEnd = List.unmodifiable(theoryEnd),
        labStart = List.unmodifiable(labStart),
        labEnd = List.unmodifiable(labEnd),
        days = List.unmodifiable(days);

  final List<String> theoryStart;
  final List<String> theoryEnd;
  final List<String> labStart;
  final List<String> labEnd;
  final List<RawDay> days;

  /// False when the four class-time rows were not in the input.
  bool get hasHeader => theoryStart.isNotEmpty;
}

/// One day of the grid: its label as printed (`TUE`) and the THEORY and LAB rows.
class RawDay {
  RawDay(this.label, List<String> theory, List<String> lab)
      : theory = List.unmodifiable(theory),
        lab = List.unmodifiable(lab);

  final String label;
  final List<String> theory;
  final List<String> lab;
}
