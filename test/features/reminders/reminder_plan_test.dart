// Expected values are hand-written: instants from the IST class times minus the
// lead, ids from an independent Python FNV-1a (published vectors checked below).
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/reminders/reminder_plan.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/schedule/weekly_schedule.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/clock_time.dart';

import '../../support/import_helpers.dart';

/// Campus (IST) wall-clock time as an instant.
DateTime ist(int y, int m, int d, int h, int min) =>
    DateTime.utc(y, m, d, h, min).subtract(const Duration(hours: 5, minutes: 30));

ClassSession cls(int weekday, String start, String slot, String code, {String venue = 'R1', String? title}) {
  final s = ClockTime.parse(start);
  return ClassSession(
      weekday: weekday,
      start: s,
      end: ClockTime(s.hour, s.minute + 50 > 59 ? 59 : s.minute + 50),
      kind: SessionKind.theory,
      slots: [slot],
      courseCode: code,
      component: 'TH',
      venue: venue,
      courseTitle: title);
}

String brief(PlannedReminder r) => '${r.weekly ? 'W' : '1'} ${r.at.toIso8601String()} ${r.title} | ${r.body}';

void main() {
  const on = ReminderSettings(); // enabled, lead 10
  final sessions = timetableOf('AP2024254_winter_2024-25').sessions;
  final week = WeeklySchedule(sessions);
  final wed = ist(2026, 12, 9, 12, 0); // Wed 9 Dec 2026, 12:00 IST

  test('FNV-1a matches the published test vectors', () {
    expect(ReminderPlan.fnv1a(''), 0x811c9dc5);
    expect(ReminderPlan.fnv1a('a'), 0xe40c292c);
    expect(ReminderPlan.fnv1a('foobar'), 0xbf9cf968);
  });

  test('ids are fixed numbers from (weekday or date, start, slots), never 0 or the test id', () {
    expect(ReminderPlan.weeklyId(DateTime.thursday, const ClockTime(14, 0), ['L43', 'L44']), 1411915021);
    expect(ReminderPlan.oneShotId(DateTime.utc(2026, 12, 10), const ClockTime(14, 0), ['L43', 'L44']), 363236637);
  });

  test('one-shot ids: the 128-day cycle is longer than any plan window, so dates never share an id', () {
    expect(ReminderPlan.dayCycle, greaterThan(ReminderPlan.maxWindowDays));
    final ids = {
      for (var d = 0; d < ReminderPlan.maxWindowDays; d++)
        ReminderPlan.oneShotId(DateTime.utc(2026, 12, 9 + d), const ClockTime(14, 0), ['L43', 'L44']),
    };
    expect(ids.length, ReminderPlan.maxWindowDays);
    expect(ReminderPlan.oneShotId(DateTime.utc(2026, 12, 10), const ClockTime(14, 0), ['L43', 'L44']),
        ReminderPlan.oneShotId(DateTime.utc(2027, 4, 17), const ClockTime(14, 0), ['L43', 'L44'])); // 128 days on
  });

  group('real week (Winter 2024-25, 19 classes)', () {
    final plan = ReminderPlan.build(week, on, wed);

    test('one weekly reminder per class, ids unique and 31-bit', () {
      expect(plan.length, 19);
      expect(plan.every((r) => r.weekly), isTrue);
      expect(plan.map((r) => r.id).toSet().length, 19);
      expect(plan.every((r) => r.id >= 1 << 30 && r.id < 1 << 31), isTrue);
    });

    test('ids are stable across syncs (a week later, a new import of the same grid)', () {
      final later = ReminderPlan.build(WeeklySchedule(timetableOf('AP2024254_winter_2024-25').sessions), on,
          ist(2026, 12, 16, 7, 0));
      expect(later.map((r) => r.id).toSet(), plan.map((r) => r.id).toSet());
    });

    test('Thu L43+L44 merged lab: one reminder Thu 13:50 IST, none at 14:40', () {
      final lab = plan.where((r) => r.id == 1411915021).toList();
      expect(lab.map(brief), ['W 2026-12-10T08:20:00.000Z CSE2007 Database Management Systems | 14:00 in 306-AB-2']);
      expect('${lab.single.title} — ${lab.single.body}', 'CSE2007 Database Management Systems — 14:00 in 306-AB-2');
      expect(plan.where((r) => r.at == DateTime.utc(2026, 12, 10, 9, 10)), isEmpty); // 14:40 IST
    });

    test('each class is reminded on its own weekday; today\'s past ones start next week', () {
      expect(plan.take(7).map(brief), [
        'W 2026-12-10T02:20:00.000Z CSE1005 Software Engineering | 08:00 in 217-CB', // Thu 07:50 IST
        'W 2026-12-10T03:20:00.000Z MAT1011 Applied Statistics | 09:00 in 322-CB',
        'W 2026-12-10T04:20:00.000Z ECE2002 Computer Organization and Architecture | 10:00 in 323-CB',
        'W 2026-12-10T05:20:00.000Z CSE2007 Database Management Systems | 11:00 in 101-AB-2',
        'W 2026-12-10T08:20:00.000Z CSE2007 Database Management Systems | 14:00 in 306-AB-2',
        'W 2026-12-10T10:20:00.000Z MAT1011 Applied Statistics | 16:00 in 301-CB',
        'W 2026-12-11T03:20:00.000Z STS2009 Arithmetic Problem Solving Skills | 09:00 in 307-CB', // Fri
      ]);
      // Wednesday's 12:00 class was reminded at 11:50 today, so it is next Wednesday.
      expect(plan.last.at, DateTime.utc(2026, 12, 16, 6, 20));
      expect(plan.last.title, 'STS2009 Arithmetic Problem Solving Skills');
    });
  });

  test('lead time shifts the reminder', () {
    PlannedReminder lab(int lead) =>
        ReminderPlan.build(week, ReminderSettings(leadMinutes: lead), wed).firstWhere((r) => r.id == 1411915021);
    expect(lab(0).at, DateTime.utc(2026, 12, 10, 8, 30)); // 14:00 IST
    expect(lab(30).at, DateTime.utc(2026, 12, 10, 8, 0)); // 13:30 IST
  });

  test('switched off: nothing planned; bad lead time rejected', () {
    expect(ReminderPlan.build(week, const ReminderSettings(enabled: false), wed), isEmpty);
    expect(() => ReminderPlan.build(week, const ReminderSettings(leadMinutes: 121), wed), throwsArgumentError);
    expect(() => ReminderPlan.build(week, const ReminderSettings(leadMinutes: -1), wed), throwsArgumentError);
  });

  group('pauses', () {
    test('a one-day holiday: that weekday gets one-shots that skip it; others stay weekly', () {
      final holiday = WeeklySchedule(sessions, pauses: [Pause(DateTime(2026, 12, 11), DateTime(2026, 12, 11))]);
      final plan = ReminderPlan.build(holiday, on, wed);
      expect(plan.where((r) => r.weekly).length, 16);
      expect(plan.where((r) => !r.weekly).map(brief), [
        '1 2026-12-18T03:20:00.000Z STS2009 Arithmetic Problem Solving Skills | 09:00 in 307-CB',
        '1 2026-12-18T05:20:00.000Z CSE1005 Software Engineering | 11:00 in 217-CB',
        '1 2026-12-18T10:20:00.000Z CSE1005 Software Engineering | 16:00 in 114-AB-2',
      ]);
    });

    test('an exam week: nothing inside it, reminders resume after it without reopening the app', () {
      final exams = WeeklySchedule(sessions, pauses: [Pause(DateTime(2026, 12, 14), DateTime(2026, 12, 19))]);
      final plan = ReminderPlan.build(exams, on, wed);
      // Window 9..26 Dec. Thu/Fri/Sat: 10-12 and 24-26 Dec; Tue 22, Wed 23 Dec.
      expect(plan.length, 31);
      expect(plan.any((r) => r.weekly), isFalse);
      final inside = plan.where((r) => r.at.isAfter(ist(2026, 12, 14, 0, 0)) && r.at.isBefore(ist(2026, 12, 20, 0, 0)));
      expect(inside, isEmpty);
      expect(plan.firstWhere((r) => r.at.isAfter(ist(2026, 12, 20, 0, 0))).at, DateTime.utc(2026, 12, 22, 3, 20));
      expect(plan.last.at, DateTime.utc(2026, 12, 26, 6, 20)); // Sat 26 Dec 12:00 class
    });

    test('window: 14 days, or 7 days past a pause that overlaps it, at most 120', () {
      final today = DateTime.utc(2026, 12, 9);
      expect(ReminderPlan.windowDays([], today), 14);
      expect(ReminderPlan.windowDays([Pause(DateTime(2026, 12, 23), DateTime(2026, 12, 30))], today), 14);
      expect(ReminderPlan.windowDays([Pause(DateTime(2026, 12, 14), DateTime(2026, 12, 19))], today), 18);
      expect(ReminderPlan.windowDays([Pause(DateTime(2026, 12, 10), DateTime(2027, 6, 1))], today), 120);
    });
  });

  group('Android limits', () {
    test('classes starting under 9 minutes apart share one reminder; 9 minutes apart do not', () {
      final s = WeeklySchedule([
        cls(DateTime.tuesday, '09:00', 'X1', 'AAA1001', venue: 'R1'),
        cls(DateTime.tuesday, '09:05', 'Y1', 'BBB1002', venue: 'R2'),
        cls(DateTime.tuesday, '09:14', 'Z1', 'CCC1003', venue: 'R3'),
      ]);
      expect(ReminderPlan.build(s, on, wed).map(brief), [
        'W 2026-12-15T03:20:00.000Z 2 classes at 09:00 | AAA1001 09:00 in R1; BBB1002 09:05 in R2',
        'W 2026-12-15T03:34:00.000Z CCC1003 | 09:14 in R3',
      ]);
    });

    test('never more than 400 alarms; whole far days are dropped, near ones kept', () {
      // 13 classes a day, every day; one-day holidays every 6th day chain the window to 120 days.
      final busy = [
        for (var wd = 1; wd <= 7; wd++)
          for (var h = 8; h <= 20; h++) cls(wd, '${h.toString().padLeft(2, '0')}:00', 'S$wd-$h', 'C$wd$h'),
      ];
      final pauses = [
        for (var d = 5; d < 120; d += 6) Pause(DateTime.utc(2026, 12, 9 + d), DateTime.utc(2026, 12, 9 + d)),
      ];
      final plan = ReminderPlan.build(WeeklySchedule(busy, pauses: pauses), on, ist(2026, 12, 9, 6, 0));
      // 30 whole unpaused days x 13 = 390; the 31st day (14 Jan 2027) would cross 400.
      expect(plan.length, 390);
      expect(plan.first.at, DateTime.utc(2026, 12, 9, 2, 20)); // today 07:50 IST
      expect(plan.last.at, DateTime.utc(2027, 1, 12, 14, 20)); // 12 Jan 2027 19:50 IST
      expect(plan.map((r) => r.id).toSet().length, 390);
    });
  });
}
