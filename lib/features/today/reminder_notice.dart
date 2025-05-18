import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../settings/reminder_actions.dart';

/// The Today line when reminders are degraded (DEC-020, U-01): words with a
/// shape (no tinted banner) and one button that fixes the cause. It stays
/// while the cause is true; dismissing the set-up sheet does not hide it.
class ReminderNotice extends StatelessWidget {
  const ReminderNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // Its own listener: Today builds it as a const widget.
    return ListenableBuilder(listenable: state, builder: (context, _) => _build(context, state));
  }

  Widget _build(BuildContext context, AppState state) {
    final h = state.health;
    if (h == null || !h.degraded || !state.settings.enabled) return const SizedBox.shrink();
    final (NoticeTone tone, String title, String text, Widget fix) = !h.notificationsAllowed
        ? (
            NoticeTone.failure,
            'Reminders can\'t appear',
            'Notifications are blocked for this app.',
            const AllowNotificationsButton(),
          )
        : !h.exactAlarmsAllowed
            ? (
                NoticeTone.check,
                'Reminders may be late',
                'Android\'s "Alarms & reminders" is off for this app.',
                const AllowExactAlarmsButton(),
              )
            : (
                NoticeTone.check,
                'Reminders may be missing',
                'Only ${h.pending} of ${h.expected} reminders are scheduled.',
                OutlinedButton.icon(
                  onPressed: () => state.selectTab(AppTab.settings),
                  icon: const Icon(Icons.settings_outlined),
                  label: const Text('See reminder status'),
                ),
              );
    return Padding(
      padding: const EdgeInsets.only(top: Space.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Notice(text, tone: tone, title: title),
          const SizedBox(height: Space.sm),
          Align(alignment: AlignmentDirectional.centerStart, child: fix),
        ],
      ),
    );
  }
}
