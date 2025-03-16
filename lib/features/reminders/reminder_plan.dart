// Pure planning of class reminders: which notifications should be pending,
// when, with which id and text. No plugin, no platform, no clock of its own.
import 'dart:math' as math;

import '../../models/class_session.dart';
import '../../models/clock_time.dart';
import '../schedule/weekly_schedule.dart';
import 'reminder_service.dart';

/// One notification the plan wants pending.
class PlannedReminder {
  const PlannedReminder({
    required this.id,
    required this.at,
    required this.weekly,
    required this.title,
    required this.body,
  });

  /// Deterministic, 31-bit, unique within a plan, stable across syncs.
  final int id;

  /// First (or only) fire time, as an instant (UTC).
  final DateTime at;

  /// Repeats every week on the same campus weekday and time; else fires once.
  final bool weekly;
  final String title;
  final String body;

  @override
  String toString() => 'PlannedReminder($id ${at.toIso8601String()} ${weekly ? 'weekly' : 'once'} "$title" "$body")';
}

/// Strategy (see the lane report): a weekday with no paused date inside the
/// planning window gets one weekly repeat per class; a weekday with a paused
/// date gets one-shot reminders for each of its unpaused dates in the window.
/// The window is [lookAheadDays], stretched to [tailDays] past the end of any
/// pause that overlaps it, never longer than [maxWindowDays].
abstract final class ReminderPlan {
  static const lookAheadDays = 14;
  static const tailDays = 7;
  static const maxWindowDays = 120;

  /// Android allows about 500 pending alarms per app; keep well below it.
  static const maxAlarms = 400;

  /// Allow-while-idle alarms fire at most once per ~9 minutes per app, so
  /// classes starting less than this apart share one reminder.
  static const minGap = Duration(minutes: 9);

  /// Reserved for the "test reminder"; no class reminder uses it.
  static const testId = 1;

  static const _weeklyBase = 1 << 30;
  static const _oneShotBase = 16;
  /// One-shot ids repeat only after this many days; must exceed [maxWindowDays].
  static const dayCycle = 128;

  /// Weekly repeat id: from (weekday, start, slots). Range [2^30, 2^31).
  static int weeklyId(int weekday, ClockTime start, List<String> slots) =>
      _weeklyBase + (((weekday - 1) * 1440 + start.minutesOfDay) << 16) + (fnv1a(slots.join('+')) & 0xFFFF);

  /// One-shot id: from (campus date, start, slots). Range [16, 2^30).
  /// The date enters as its day number modulo 128; dates in one plan span at
  /// most [maxWindowDays] (< 128) days, so no two collide.
  static int oneShotId(DateTime campusDate, ClockTime start, List<String> slots) {
    final day = DateTime.utc(campusDate.year, campusDate.month, campusDate.day).difference(DateTime.utc(1970)).inDays;
    return _oneShotBase + (((day % dayCycle) * 1440 + start.minutesOfDay) << 12) + (fnv1a(slots.join('+')) & 0xFFF);
  }

  /// 32-bit FNV-1a over UTF-16 code units. Stable across runs and platforms
  /// (unlike String.hashCode).
  static int fnv1a(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h = ((h ^ c) * 0x01000193) & 0xFFFFFFFF;
    }
    return h;
  }

  /// Every reminder that should be pending at [now] (an instant), sorted by
  /// fire time. Empty when reminders are switched off.
  static List<PlannedReminder> build(WeeklySchedule schedule, ReminderSettings settings, DateTime now) {
    if (settings.leadMinutes < 0 || settings.leadMinutes > 120) {
      throw ArgumentError.value(settings.leadMinutes, 'leadMinutes', 'must be 0..120');
    }
    if (!settings.enabled) return const [];
    final lead = Duration(minutes: settings.leadMinutes);
    final campus = schedule.campus;
    final today = campus.dateOf(now);
    final dates = [
      for (var i = 0; i < windowDays(schedule.pauses, today); i++) DateTime.utc(today.year, today.month, today.day + i),
    ];
    final weekly = <PlannedReminder>[];
    final once = <PlannedReminder>[];
    for (var wd = DateTime.monday; wd <= DateTime.sunday; wd++) {
      final days = dates.where((d) => d.weekday == wd).toList();
      final paused = days.any(schedule.isPaused);
      for (final group in groupClose(schedule.sessionsOn(wd))) {
        final first = group.first;
        final title = titleOf(group);
        final body = bodyOf(group);
        if (!paused) {
          // First date whose reminder is still ahead (today's may have passed).
          final at = days
              .map((d) => campus.instantOf(d, first.start).subtract(lead))
              .firstWhere((t) => t.isAfter(now));
          weekly.add(PlannedReminder(
              id: weeklyId(wd, first.start, _slots(group)), at: at, weekly: true, title: title, body: body));
          continue;
        }
        for (final d in days) {
          if (schedule.isPaused(d)) continue;
          final at = campus.instantOf(d, first.start).subtract(lead);
          if (!at.isAfter(now)) continue; // the plugin rejects past one-shots
          once.add(PlannedReminder(
              id: oneShotId(d, first.start, _slots(group)), at: at, weekly: false, title: title, body: body));
        }
      }
    }
    final plan = [...weekly, ..._capOneShots(once, maxAlarms - weekly.length, campus.dateOf)]
      ..sort((a, b) => a.at.compareTo(b.at));
    final ids = <int>{};
    for (final r in plan) {
      if (!ids.add(r.id)) throw StateError('duplicate reminder id ${r.id}');
    }
    return plan;
  }

  /// Days in the planning window starting at [today]: [lookAheadDays], or up
  /// to [tailDays] past the end of every pause that overlaps the window.
  static int windowDays(List<Pause> pauses, DateTime today) {
    var days = lookAheadDays;
    for (var changed = true; changed;) {
      changed = false;
      for (final p in pauses) {
        final end = DateTime.utc(today.year, today.month, today.day + days); // exclusive
        if (p.from.isBefore(end) && !p.to.isBefore(today)) {
          final need = p.to.difference(today).inDays + 1 + tailDays;
          if (need > days) {
            days = need;
            changed = true;
          }
        }
      }
    }
    return math.min(days, maxWindowDays);
  }

  /// Splits one weekday's sessions (sorted by start) into groups whose starts
  /// are less than [minGap] apart; each group gets one reminder.
  static List<List<ClassSession>> groupClose(List<ClassSession> sessions) {
    final groups = <List<ClassSession>>[];
    for (final s in sessions) {
      final prev = groups.isEmpty ? null : groups.last.last;
      if (prev != null && s.start.minutesOfDay - prev.start.minutesOfDay < minGap.inMinutes) {
        groups.last.add(s);
      } else {
        groups.add([s]);
      }
    }
    return groups;
  }

  /// "CSE2007 Database Management Systems", or the code alone without a title.
  static String titleOf(List<ClassSession> group) {
    if (group.length > 1) return '${group.length} classes at ${group.first.start}';
    final s = group.first;
    final t = s.courseTitle?.trim() ?? '';
    return t.isEmpty ? s.courseCode : '${s.courseCode} $t';
  }

  /// "14:00 in 306-AB-2" (campus time, as VTOP prints it).
  static String bodyOf(List<ClassSession> group) {
    String one(ClassSession s) => s.venue.trim().isEmpty ? '${s.start}' : '${s.start} in ${s.venue.trim()}';
    if (group.length == 1) return one(group.first);
    return group.map((s) => '${s.courseCode} ${one(s)}').join('; ');
  }

  static List<String> _slots(List<ClassSession> group) => [for (final s in group) ...s.slots];

  /// Keeps the earliest one-shots that fit [room], dropping whole campus days
  /// from the far end (never a near class).
  static List<PlannedReminder> _capOneShots(
      List<PlannedReminder> once, int room, DateTime Function(DateTime) campusDateOf) {
    if (once.length <= room) return once;
    if (room <= 0) return const [];
    final sorted = [...once]..sort((a, b) => a.at.compareTo(b.at));
    final cutDay = campusDateOf(sorted[room].at);
    return [for (final r in sorted.take(room)) if (campusDateOf(r.at) != cutDay) r];
  }
}
