import 'clock_time.dart';

/// A start–end span within one day, start strictly before end.
class TimeRange {
  TimeRange(this.start, this.end) {
    if (!start.isBefore(end)) {
      throw ArgumentError('start $start must be before end $end');
    }
  }

  final ClockTime start;
  final ClockTime end;

  @override
  bool operator ==(Object other) =>
      other is TimeRange && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);

  @override
  String toString() => '$start-$end';
}
