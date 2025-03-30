import '../models/class_session.dart';
import '../models/clock_time.dart';
import '../models/timetable.dart';

/// Plain-English names; days shown are always taken from the data (R-4).
const _weekdays = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
const _months = [
  'January', 'February', 'March', 'April', 'May', 'June', //
  'July', 'August', 'September', 'October', 'November', 'December',
];

/// 1 (Mon) .. 7 (Sun) → "Monday" .. "Sunday".
String weekdayName(int weekday) => _weekdays[weekday - 1];

/// A campus calendar date → "Thursday 17 December".
String formatDate(DateTime campusDate) =>
    '${weekdayName(campusDate.weekday)} ${campusDate.day} ${_months[campusDate.month - 1]}';

/// "Thursday 17 December 2026".
String formatDateWithYear(DateTime date) => '${formatDate(date)} ${date.year}';

/// "14:00–15:40", 24-hour like VTOP prints it.
String formatRange(ClockTime start, ClockTime end) => '$start–$end';

/// Whole minutes from [now] to [target], counted the way the phone's clock
/// reads (both truncated to the minute): 14:20:40 → 16:00 is 100 minutes.
int minutesUntil(DateTime now, DateTime target) {
  int floorMinutes(DateTime t) => t.toUtc().millisecondsSinceEpoch ~/ 60000;
  return floorMinutes(target) - floorMinutes(now);
}

/// "under a minute", "25 min", "2 h", "1 h 40 min", "1 day 3 h".
String formatMinutes(int minutes) {
  if (minutes < 1) return 'under a minute';
  final days = minutes ~/ (24 * 60);
  final hours = (minutes % (24 * 60)) ~/ 60;
  final mins = minutes % 60;
  if (days > 0) {
    final d = days == 1 ? '1 day' : '$days days';
    return hours == 0 ? d : '$d $hours h';
  }
  if (hours == 0) return '$mins min';
  return mins == 0 ? '$hours h' : '$hours h $mins min';
}

String kindLabel(SessionKind kind) => switch (kind) {
      SessionKind.theory => 'Theory',
      SessionKind.lab => 'Lab',
    };

String sourceLabel(ImportSource source) => switch (source) {
      ImportSource.copiedText => 'copied VTOP page',
      ImportSource.screenshots => 'screenshots',
      ImportSource.vtopInApp => 'VTOP in the app',
      ImportSource.manual => 'typed in',
    };

/// "1 class", "22 classes" (merged blocks, as Today and Timetable show them).
String classCount(int n) => n == 1 ? '1 class' : '$n classes';

/// "1 period", "22 periods" (one per VTOP grid cell, as Review lists them, U-05).
String periodCount(int n) => n == 1 ? '1 period' : '$n periods';

/// A wall-clock time → "14:05".
String formatClock(DateTime wall) =>
    '${wall.hour.toString().padLeft(2, '0')}:${wall.minute.toString().padLeft(2, '0')}';

/// For screen readers: "14:00 to 15:40" (TalkBack reads an en dash badly, U-13).
String spokenRange(ClockTime start, ClockTime end) => '$start to $end';

/// For screen readers: "slot A1", "slots L43 and L44".
String spokenSlots(List<String> slots) => switch (slots.length) {
      0 => '',
      1 => 'slot ${slots.single}',
      _ => 'slots ${slots.sublist(0, slots.length - 1).join(', ')} and ${slots.last}',
    };
