import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/models/clock_time.dart';

void main() {
  group('ClockTime.parse', () {
    test('reads VTOP header times', () {
      expect(ClockTime.parse('08:00'), const ClockTime(8, 0));
      expect(ClockTime.parse('19:30'), const ClockTime(19, 30));
      expect(ClockTime.parse('09:01'), const ClockTime(9, 1));
      expect(ClockTime.parse(' 8:50 '), const ClockTime(8, 50));
    });

    for (final bad in ['', 'Lunch', '24:00', '12:60', '8.50', '0850', '12:5', '-1:00', '12:00 PM']) {
      test('rejects "$bad"', () {
        expect(() => ClockTime.parse(bad), throwsFormatException);
      });
    }
  });

  test('toString is always HH:MM', () {
    expect(const ClockTime(8, 0).toString(), '08:00');
    expect(const ClockTime(18, 5).toString(), '18:05');
  });

  test('minutesOfDay, ordering and equality', () {
    expect(const ClockTime(8, 50).minutesOfDay, 530);
    expect(const ClockTime(0, 0).minutesOfDay, 0);
    expect(const ClockTime(23, 59).minutesOfDay, 1439);
    expect(const ClockTime(8, 50).isBefore(const ClockTime(9, 0)), isTrue);
    expect(const ClockTime(9, 0).isBefore(const ClockTime(9, 0)), isFalse);
    final sorted = [const ClockTime(14, 0), const ClockTime(8, 0), const ClockTime(9, 50)]..sort();
    expect(sorted, [const ClockTime(8, 0), const ClockTime(9, 50), const ClockTime(14, 0)]);
    expect(const ClockTime(8, 0), isNot(const ClockTime(8, 1)));
  });
}
