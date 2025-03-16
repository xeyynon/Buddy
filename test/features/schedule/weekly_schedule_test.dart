import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/schedule/campus_time.dart';
import 'package:timetable/features/schedule/weekly_schedule.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/clock_time.dart';

import '../../support/import_helpers.dart';

/// Campus (IST) wall-clock time as an instant.
DateTime ist(int m, int d, int h, int min) =>
    DateTime.utc(2026, m, d, h, min).subtract(const Duration(hours: 5, minutes: 30));

String show(ClassOccurrence? o) {
  if (o == null) return 'none';
  final w = const CampusTime().wallClock(o.start);
  final s = o.session;
  return '${w.month}-${w.day} ${s.start}-${s.end} ${s.slots.join('+')} ${s.courseCode}';
}

void main() {
  test('calendar anchor: 9 Dec 2026 is a Wednesday', () {
    expect(DateTime.utc(2026, 12, 9).weekday, DateTime.wednesday);
  });

  group('semester 4 (Winter 2024-25)', () {
    final week = WeeklySchedule(timetableOf('AP2024254_winter_2024-25').sessions);

    test('22 cells become 19 classes: back-to-back labs merge', () {
      expect(week.sessions.length, 19);
      expect(week.sessionsOn(DateTime.thursday).map((s) => '${s.start}-${s.end} ${s.slots.join('+')} ${s.courseCode}'), [
        '08:00-08:50 TF1 CSE1005',
        '09:00-09:50 TC1 MAT1011',
        '10:00-10:50 TD1 ECE2002',
        '11:00-11:50 TA1 CSE2007',
        '14:00-15:40 L43+L44 CSE2007',
        '16:00-17:40 L45+L46 MAT1011',
      ]);
      expect(week.sessionsOn(DateTime.monday), isEmpty);
      expect(week.sessionsOn(DateTime.sunday), isEmpty);
    });

    test('after Saturday\'s last class, next is Tuesday\'s first', () {
      final now = ist(12, 12, 13, 0); // Sat 12 Dec, 13:00
      expect(week.current(now), isNull);
      expect(show(week.next(now)), '12-15 09:00-09:50 A1 CSE2007');
      expect(week.upcoming(now, limit: 4).map(show), [
        '12-15 09:00-09:50 A1 CSE2007',
        '12-15 10:00-10:50 B1 STS2009',
        '12-15 11:00-11:50 C1 MAT1011',
        '12-15 12:00-12:50 D1 ECE2002',
      ]);
    });

    test('during a merged lab: now and next are both right', () {
      final now = ist(12, 17, 14, 20); // Thu 17 Dec, 14:20
      expect(show(week.current(now)), '12-17 14:00-15:40 L43+L44 CSE2007');
      expect(show(week.next(now)), '12-17 16:00-17:40 L45+L46 MAT1011');
    });

    test('at the exact start a class is current; at the exact end it is over', () {
      expect(show(week.current(ist(12, 17, 16, 0))), '12-17 16:00-17:40 L45+L46 MAT1011');
      expect(show(week.next(ist(12, 17, 16, 0))), '12-18 09:00-09:50 TB1 STS2009');
      expect(week.current(ist(12, 17, 15, 40)), isNull);
      expect(show(week.next(ist(12, 17, 15, 40))), '12-17 16:00-17:40 L45+L46 MAT1011');
    });

    test('a day with no classes (Monday)', () {
      final now = ist(12, 14, 10, 0);
      expect(week.today(now), isEmpty);
      expect(show(week.next(now)), '12-15 09:00-09:50 A1 CSE2007');
    });

    test('the same instant gives the same answer however it was written', () {
      final a = DateTime.parse('2026-12-17T14:20:00+05:30');
      final b = DateTime.parse('2026-12-17T08:50:00Z');
      expect(show(week.current(a)), show(week.current(b)));
      expect(show(week.current(a)), '12-17 14:00-15:40 L43+L44 CSE2007');
    });

    test('a pause skips those dates', () {
      final paused = WeeklySchedule(timetableOf('AP2024254_winter_2024-25').sessions,
          pauses: [Pause(DateTime(2026, 12, 15), DateTime(2026, 12, 16))]);
      final now = ist(12, 12, 13, 0);
      expect(show(paused.next(now)), '12-17 08:00-08:50 TF1 CSE1005');
      expect(paused.today(ist(12, 15, 10, 0)), isEmpty);
      expect(paused.current(ist(12, 15, 9, 10)), isNull);
    });

    test('a long pause is skipped too (e.g. a 6-week vacation)', () {
      final paused = WeeklySchedule(timetableOf('AP2024254_winter_2024-25').sessions,
          pauses: [Pause(DateTime(2026, 12, 13), DateTime(2027, 1, 24))]);
      expect(show(paused.next(ist(12, 12, 13, 0))), '1-26 09:00-09:50 A1 CSE2007');
    });
  });

  test('semester 2: labs with a gap stay two sessions; back-to-back ones merge', () {
    final week = WeeklySchedule(timetableOf('AP2023247_winter_2023-24').sessions);
    final fri = week.sessionsOn(DateTime.friday).where((s) => s.kind == SessionKind.lab);
    expect(fri.map((s) => '${s.start}-${s.end} ${s.slots.join('+')}'), ['08:50-09:40 L20', '10:00-10:50 L21']);
    final tue = week.sessionsOn(DateTime.tuesday).where((s) => s.kind == SessionKind.lab);
    expect(tue.map((s) => '${s.start}-${s.end} ${s.slots.join('+')} ${s.courseCode}'),
        ['10:50-11:40 L4 CSE2005', '12:00-12:50 L5 CSE2005', '18:00-19:30 L35+L36 CHY1009']);
  });

  test('summer term: Monday classes exist; TAA and TAA1 (10-minute gap) stay separate', () {
    final week = WeeklySchedule(timetableOf('AP2025266_summer_2025-26').sessions);
    expect(week.sessionsOn(DateTime.monday).take(2).map((s) => '${s.start}-${s.end} ${s.slots.single} ${s.courseCode}'),
        ['09:00-09:50 TAA STS2008', '10:00-10:50 TAA1 STS2008']);
  });

  test('no classes at all', () {
    final week = WeeklySchedule(const []);
    expect(week.next(ist(12, 9, 10, 0)), isNull);
    expect(week.upcoming(ist(12, 9, 10, 0)), isEmpty);
    expect(week.current(ist(12, 9, 10, 0)), isNull);
  });

  group('mergeBackToBack only merges the same class', () {
    ClassSession s(String start, String end, {String code = 'CSE2007', String venue = '306-AB-2', String slot = 'L43'}) =>
        ClassSession(
          weekday: DateTime.thursday,
          start: ClockTime.parse(start),
          end: ClockTime.parse(end),
          kind: SessionKind.lab,
          slots: [slot],
          courseCode: code,
          component: 'ELA',
          venue: venue,
        );
    test('different course or room stays separate', () {
      expect(mergeBackToBack([s('14:00', '14:50'), s('14:50', '15:40', code: 'MAT1011')]).length, 2);
      expect(mergeBackToBack([s('14:00', '14:50'), s('14:50', '15:40', venue: '301-CB')]).length, 2);
    });
    test('three back-to-back periods become one block, in any input order', () {
      final m = mergeBackToBack([
        s('15:40', '16:30', slot: 'L45'),
        s('14:00', '14:50', slot: 'L43'),
        s('14:50', '15:40', slot: 'L44'),
      ]);
      expect(m.single.slots, ['L43', 'L44', 'L45']);
      expect('${m.single.start}-${m.single.end}', '14:00-16:30');
    });
  });

  test('a pause cannot end before it starts', () {
    expect(() => Pause(DateTime(2026, 12, 16), DateTime(2026, 12, 15)), throwsArgumentError);
  });
}
