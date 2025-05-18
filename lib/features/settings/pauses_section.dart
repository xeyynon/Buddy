import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/format.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../schedule/weekly_schedule.dart';

/// Holidays and exams: date ranges with no classes. Today, Timetable's
/// "today" mark and reminders all skip them (U-18).
class PausesSection extends StatelessWidget {
  const PausesSection({super.key, required this.state});

  final AppState state;

  static String describe(Pause p) => p.from == p.to
      ? formatDateWithYear(p.from)
      : '${formatDateWithYear(p.from)} to ${formatDateWithYear(p.to)}';

  Future<void> _add(BuildContext context) async {
    final today = state.campus.dateOf(state.clock());
    final day = DateTime(today.year, today.month, today.day);
    final first = DateTime(day.year - 1, day.month, day.day);
    final last = DateTime(day.year + 1, day.month, day.day);
    // Two plain date dialogs, not the range picker: its header overflows a
    // 320 dp phone even at normal text size (Flutter's own layout).
    final from = await showDatePicker(
      context: context,
      firstDate: first,
      lastDate: last,
      initialDate: day,
      currentDate: day,
      helpText: 'First day of the break',
    );
    if (from == null || !context.mounted) return;
    final to = await showDatePicker(
      context: context,
      firstDate: from,
      lastDate: last,
      initialDate: from,
      currentDate: day,
      helpText: 'Last day of the break',
    );
    if (to == null) return;
    // The dialogs answer in local midnight; a break is a campus calendar date.
    final pause = Pause(DateTime.utc(from.year, from.month, from.day), DateTime.utc(to.year, to.month, to.day));
    await state.addPause(pause);
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('Break added: ${describe(pause)}')));
    }
  }

  Future<void> _remove(BuildContext context, Pause pause) async {
    final messenger = ScaffoldMessenger.of(context);
    await state.removePause(pause);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('Break removed: ${describe(pause)}'),
        action: SnackBarAction(label: 'Undo', onPressed: () => state.addPause(pause)),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final today = state.campus.dateOf(state.clock());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('No classes and no reminders on these dates.', style: TextStyles.body1.copyWith(color: c.ink)),
        const SizedBox(height: Space.xs),
        // The known limit of scheduled reminders around a break (DEC-022), in one line.
        Text(
          'Open the app at least once in the two weeks before a break and once during it, so reminders '
          'skip the break and start again after it.',
          style: TextStyles.body2.copyWith(color: c.inkMuted),
        ),
        const SizedBox(height: Space.md),
        if (state.pauses.isEmpty)
          Text('No breaks added', style: TextStyles.body1.copyWith(color: c.inkMuted))
        else
          SurfaceCard(
            padding: const EdgeInsets.symmetric(vertical: Space.xs),
            child: Column(
              children: [
                for (final p in state.pauses)
                  Padding(
                    padding: const EdgeInsets.only(left: Space.lg),
                    child: Row(
                      children: [
                        Expanded(
                          child: MergeSemantics(
                            child: Wrap(
                              spacing: Space.sm,
                              children: [
                                Text(describe(p), style: TextStyles.body1.copyWith(color: c.ink)),
                                if (p.to.isBefore(today))
                                  Text('Ended', style: TextStyles.body2.copyWith(color: c.inkMuted))
                                else if (p.covers(today))
                                  Text('Now',
                                      style: TextStyles.body2.copyWith(color: c.accent, fontWeight: FontWeight.w600)),
                              ],
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Remove the break ${describe(p)}',
                          onPressed: () => _remove(context, p),
                          icon: const Icon(Icons.close),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Space.md),
        OutlinedButton.icon(
          onPressed: () => _add(context),
          icon: const Icon(Icons.event_busy_outlined),
          label: const Text('Add a break'),
        ),
      ],
    );
  }
}
