import 'package:flutter/material.dart';

import '../core/storage/timetable_repository.dart';
import '../features/schedule/weekly_schedule.dart';
import '../models/timetable.dart';
import 'app_state.dart';
import 'widgets.dart';

/// Shows the loading, empty and unreadable states shared by Today and
/// Timetable, and calls [builder] only when a timetable with classes is saved.
class TimetableGate extends StatelessWidget {
  const TimetableGate({super.key, required this.builder});

  final Widget Function(BuildContext context, Timetable timetable, WeeklySchedule week) builder;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    void goToImport() => state.selectTab(AppTab.import);
    final importButton = FilledButton(onPressed: goToImport, child: const Text('Import timetable'));
    return switch (state.load) {
      null => const DelayedLoader(label: 'Loading your timetable'),
      NoTimetable() => EmptyState(
          title: 'No timetable yet',
          message: 'Import your VTOP timetable to see your classes here.',
          action: importButton,
        ),
      UnreadableTimetable(reason: UnreadableReason.corrupt) => EmptyState(
          tone: NoticeTone.failure,
          title: 'Your saved timetable can\'t be read',
          message: 'The saved data is damaged. Import your timetable again to replace it.',
          action: importButton,
        ),
      UnreadableTimetable(reason: UnreadableReason.newerVersion) => EmptyState(
          tone: NoticeTone.failure,
          title: 'Saved by a newer version of the app',
          message: 'This version can\'t read it. Update the app, or import your timetable again '
              'to replace it.',
          action: importButton,
        ),
      LoadedTimetable(:final timetable) when timetable.sessions.isEmpty => EmptyState(
          title: 'No classes this semester',
          message: '${timetable.semester} has no scheduled classes, so there is nothing to show '
              'or remind you about. If you saved the wrong semester, import the right one.',
          action: importButton,
        ),
      LoadedTimetable(:final timetable) => builder(context, timetable, state.schedule!),
    };
  }
}
