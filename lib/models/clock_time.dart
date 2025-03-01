/// A wall-clock time of day (no date, no time zone), e.g. 08:50.
///
/// VTOP prints times as `HH:MM` in 24-hour form; this is how they are stored too.
class ClockTime implements Comparable<ClockTime> {
  const ClockTime(this.hour, this.minute)
      : assert(hour >= 0 && hour < 24),
        assert(minute >= 0 && minute < 60);

  final int hour;
  final int minute;

  static final _pattern = RegExp(r'^(\d{1,2}):(\d{2})$');

  /// Parses `H:MM` or `HH:MM` (00:00..23:59). Throws [FormatException] otherwise.
  factory ClockTime.parse(String text) {
    final m = _pattern.firstMatch(text.trim());
    if (m == null) throw FormatException('Not a time (HH:MM)', text);
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h > 23 || min > 59) throw FormatException('Time out of range', text);
    return ClockTime(h, min);
  }

  /// Minutes since midnight, 0..1439.
  int get minutesOfDay => hour * 60 + minute;

  @override
  int compareTo(ClockTime other) => minutesOfDay.compareTo(other.minutesOfDay);

  bool isBefore(ClockTime other) => minutesOfDay < other.minutesOfDay;

  @override
  bool operator ==(Object other) =>
      other is ClockTime && other.hour == hour && other.minute == minute;

  @override
  int get hashCode => minutesOfDay;

  /// Always two-digit `HH:MM`, the stored form.
  @override
  String toString() =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
}
