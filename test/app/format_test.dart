import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/format.dart';

void main() {
  test('minutes are counted the way the phone clock reads them', () {
    final now = DateTime.parse('2026-12-17T14:20:40+05:30');
    expect(minutesUntil(now, DateTime.parse('2026-12-17T16:00:00+05:30')), 100);
    expect(minutesUntil(now, DateTime.parse('2026-12-17T14:21:00+05:30')), 1);
    expect(minutesUntil(now, DateTime.parse('2026-12-17T14:20:59+05:30')), 0);
  });

  test('durations in plain words', () {
    expect(formatMinutes(0), 'under a minute');
    expect(formatMinutes(-3), 'under a minute');
    expect(formatMinutes(1), '1 min');
    expect(formatMinutes(59), '59 min');
    expect(formatMinutes(60), '1 h');
    expect(formatMinutes(100), '1 h 40 min');
    expect(formatMinutes(24 * 60), '1 day');
    expect(formatMinutes(24 * 60 + 61), '1 day 1 h');
    expect(formatMinutes(3 * 24 * 60 + 5 * 60), '3 days 5 h');
  });

  test('dates and counts', () {
    expect(formatDate(DateTime.utc(2026, 12, 17)), 'Thursday 17 December');
    expect(formatDateWithYear(DateTime.utc(2027, 1, 4)), 'Monday 4 January 2027');
    expect(classCount(1), '1 class');
    expect(classCount(0), '0 classes');
    expect(classCount(22), '22 classes');
  });
}
