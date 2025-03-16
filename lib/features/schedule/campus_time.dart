import '../../models/clock_time.dart';

/// Wall-clock time on campus (VIT-AP, India Standard Time).
///
/// IST is a fixed UTC+05:30 with no daylight saving, so conversion is plain
/// arithmetic and does not depend on the phone's own time zone setting: a
/// student travelling abroad still sees class times as printed by VTOP.
class CampusTime {
  const CampusTime([this.offset = const Duration(hours: 5, minutes: 30)]);

  final Duration offset;

  /// The campus wall-clock date and time of [instant], as a UTC-flagged
  /// DateTime whose fields read as campus time (only use its fields).
  DateTime wallClock(DateTime instant) => instant.toUtc().add(offset);

  /// The instant (UTC) at which campus clocks show [time] on the campus [date]
  /// (only the year/month/day of [date] are used).
  DateTime instantOf(DateTime date, ClockTime time) =>
      DateTime.utc(date.year, date.month, date.day, time.hour, time.minute).subtract(offset);

  /// The campus calendar date of [instant] (time fields zero).
  DateTime dateOf(DateTime instant) {
    final w = wallClock(instant);
    return DateTime.utc(w.year, w.month, w.day);
  }
}
