import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/format.dart';
import '../../app/timetable_gate.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../models/timetable.dart';
import '../schedule/weekly_schedule.dart';

/// The saved week, one section per day that has classes. Days come from the
/// timetable itself (TUE–SAT or MON–SAT, R-4), never from a fixed list.
class TimetableScreen extends StatelessWidget {
  const TimetableScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Timetable')),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) => TimetableGate(
          builder: (context, timetable, week) => _Week(timetable: timetable, week: week, state: state),
        ),
      ),
    );
  }
}

class _Week extends StatelessWidget {
  const _Week({required this.timetable, required this.week, required this.state});

  final Timetable timetable;
  final WeeklySchedule week;
  final AppState state;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final days = {for (final s in week.sessions) s.weekday}.toList()..sort();
    final imported = state.campus.dateOf(timetable.importedAt);
    final today = state.campus.dateOf(state.clock());
    return ListView(
      padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
      children: [
        Text(timetable.semester, style: TextStyles.title3.copyWith(color: c.ink)),
        Text(
          'Imported ${formatDateWithYear(imported)} from ${sourceLabel(timetable.source)}',
          style: TextStyles.body2.copyWith(color: c.inkMuted),
        ),
        for (final day in days) ...[
          SectionHeading(
            weekdayName(day),
            // Where this week stands (U-17); a break day is not marked as a class day.
            status: day == today.weekday ? (week.isPaused(today) ? 'Today, on a break' : 'Today') : null,
            trailing: classCount(week.sessionsOn(day).length),
          ),
          SurfaceCard(
            padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.xs),
            // Spacing separates the rows; no hairline under each (UI-19).
            child: Column(
              children: [
                for (final s in week.sessionsOn(day)) SessionRow(session: s),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
