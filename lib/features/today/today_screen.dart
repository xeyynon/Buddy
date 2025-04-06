import 'dart:async';

import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/format.dart';
import '../../app/timetable_gate.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../models/timetable.dart';
import '../schedule/weekly_schedule.dart';
import 'reminder_notice.dart';

/// The current class, the next one with a countdown, and the day's list.
/// All times are campus time (IST), whatever the phone's time zone.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  /// How often the countdown text refreshes.
  static const refresh = Duration(seconds: 20);

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  // Redraws the countdown only. It schedules nothing: reminders belong to the
  // reminder service (MD/rules.md R-2, B-03).
  Timer? _redraw;

  @override
  void initState() {
    super.initState();
    _redraw = Timer.periodic(TodayScreen.refresh, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _redraw?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Today')),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) => TimetableGate(
          builder: (context, timetable, week) => _TodayBody(
            timetable: timetable,
            week: week,
            now: state.clock(),
            state: state,
          ),
        ),
      ),
    );
  }
}

class _TodayBody extends StatelessWidget {
  const _TodayBody({required this.timetable, required this.week, required this.now, required this.state});

  final Timetable timetable;
  final WeeklySchedule week;
  final DateTime now;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final cal = state.campus;
    final today = cal.dateOf(now);
    final current = week.current(now);
    final next = week.next(now);
    final todays = week.today(now);
    final wall = cal.wallClock(now);
    final phoneElsewhere = now.toLocal().timeZoneOffset != cal.offset;
    final pause = week.pauses.where((p) => p.covers(today)).firstOrNull;

    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
      children: [
        Text(formatDate(today), style: TextStyles.title3.copyWith(color: c.ink)),
        Text(
          '${formatClock(wall)} campus time · ${timetable.semester}',
          style: TextStyles.body2.copyWith(color: c.inkMuted),
        ),
        const ReminderNotice(),
        if (phoneElsewhere) ...[
          const SizedBox(height: Space.sm),
          const Notice('Your phone is set to another time zone. Class times here are campus time (IST).'),
        ],
        if (pause != null) ...[
          const SizedBox(height: Space.sm),
          Notice('No classes today: it is in your break from ${formatDate(pause.from)} to '
              '${formatDate(pause.to)} (Settings, Holidays and exams).'),
        ],
        const SectionHeading('Now'),
        if (current == null)
          Text('No class right now', style: TextStyles.body1.copyWith(color: c.inkMuted))
        else
          _ClassCard(
            occurrence: current,
            hero: true,
            when: 'Ends in ${formatMinutes(minutesUntil(now, current.end))}',
          ),
        const SectionHeading('Next'),
        if (next == null)
          Text('No upcoming classes found', style: TextStyles.body1.copyWith(color: c.inkMuted))
        else
          _ClassCard(
            occurrence: next,
            hero: current == null,
            when: cal.dateOf(next.start) == today
                ? 'Starts in ${formatMinutes(minutesUntil(now, next.start))}'
                : _laterDay(cal.dateOf(next.start), today),
          ),
        // The day's name, not a third "Today" under the title and the tab (U-18).
        SectionHeading(weekdayName(today.weekday), trailing: todays.isEmpty ? null : classCount(todays.length)),
        if (todays.isEmpty)
          Text(pause != null ? 'No classes on a break day' : 'No classes today',
              style: TextStyles.body1.copyWith(color: c.inkMuted))
        else
          SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
            // Spacing separates the rows; no hairline under each (UI-19).
            child: Column(
              children: [
                for (final o in todays)
                  SessionRow(
                    session: o.session,
                    status: o == current ? 'Now' : (!now.isBefore(o.end) ? 'Done' : null),
                    muted: !now.isBefore(o.end),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  static String _laterDay(DateTime date, DateTime today) {
    final days = date.difference(today).inDays;
    return days == 1 ? 'Tomorrow, ${formatDate(date)}' : formatDate(date);
  }
}

/// One class occurrence: room and time first (what a student needs at a glance).
class _ClassCard extends StatelessWidget {
  const _ClassCard({required this.occurrence, required this.when, required this.hero});

  final ClassOccurrence occurrence;
  final String when;

  /// The one standout card on the screen (UI-26).
  final bool hero;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = occurrence.session;
    final spoken = [
      'Room ${s.venue}',
      s.courseTitle == null ? s.courseCode : '${s.courseCode}, ${s.courseTitle}',
      spokenRange(s.start, s.end),
      kindLabel(s.kind),
      spokenSlots(s.slots),
      when,
    ].join('. ');
    return Semantics(
      container: true,
      label: spoken,
      excludeSemantics: true,
      child: SurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.venue, style: (hero ? TextStyles.hero : TextStyles.title2).copyWith(color: c.ink)),
            const SizedBox(height: Space.xs),
            Text(
              s.courseTitle == null ? s.courseCode : '${s.courseCode} · ${s.courseTitle}',
              style: TextStyles.title3.copyWith(color: c.ink),
            ),
            const SizedBox(height: Space.sm),
            Text(formatRange(s.start, s.end),
                style: (hero ? TextStyles.figureLarge : TextStyles.figure).copyWith(color: c.ink)),
            Text('${kindLabel(s.kind)} · ${s.slots.join('+')}',
                style: TextStyles.body2.copyWith(color: c.inkMuted)),
            const SizedBox(height: Space.sm),
            Text(when, style: TextStyles.figure.copyWith(color: c.ink, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
