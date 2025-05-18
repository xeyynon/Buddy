import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import 'reminder_actions.dart';

/// Shown once, after the first save, when reminders still need a permission
/// (U-01). Benefit first, then Android's question, then "Alarms & reminders".
/// "Not now" closes it for good; Settings keeps the same buttons.
Future<void> showReminderSetupSheet(BuildContext context) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => const ReminderSetupSheet(),
    );

class ReminderSetupSheet extends StatelessWidget {
  const ReminderSetupSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors.of(context);
    return ListenableBuilder(
      listenable: state,
      builder: (context, _) {
        final h = state.health;
        final lead = state.settings.leadMinutes;
        final done = h != null && h.notificationsAllowed && h.exactAlarmsAllowed;
        final body = TextStyles.body1.copyWith(color: c.ink);
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text('Get a reminder before each class', style: TextStyles.title2.copyWith(color: c.ink)),
              ),
              const SizedBox(height: Space.sm),
              Text('The app can remind you $lead minutes before each class starts, with the room.', style: body),
              const SizedBox(height: Space.lg),
              if (h == null)
                Text('Checking reminder permissions…', style: body.copyWith(color: c.inkMuted))
              else if (!h.notificationsAllowed) ...[
                Text('First, Android asks whether this app may show notifications.', style: body),
                const SizedBox(height: Space.md),
                const AllowNotificationsButton(primary: true),
              ] else if (!h.exactAlarmsAllowed) ...[
                Text('Notifications are allowed.', style: body),
                const SizedBox(height: Space.sm),
                Text(
                  'One more step: allow on-time reminders. Without Android\'s "Alarms & reminders" '
                  'setting, Android may hold reminders back and they can arrive late.',
                  style: body,
                ),
                const SizedBox(height: Space.md),
                const AllowExactAlarmsButton(primary: true),
              ] else ...[
                Text(
                  'Notifications and Alarms & reminders are allowed. To see a reminder arrive on this '
                  'phone, send a test reminder from Settings.',
                  style: body,
                ),
                const SizedBox(height: Space.md),
                FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Done')),
              ],
              if (!done) ...[
                const SizedBox(height: Space.sm),
                TextButton(onPressed: () => Navigator.pop(context), child: const Text('Not now')),
                Text('You can do this later in Settings.',
                    textAlign: TextAlign.center, style: TextStyles.body2.copyWith(color: c.inkMuted)),
              ],
            ],
          ),
        );
      },
    );
  }
}
