import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../core/storage/timetable_repository.dart';
import 'appearance_section.dart';
import 'battery_section.dart';
import 'pauses_section.dart';
import 'reminder_status.dart';

/// Reminder switch and lead time, what is true about reminders on this phone
/// (with the action that fixes each part), breaks, battery steps, and clearing
/// the saved timetable (chunk 17); colour theme and light / dark.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  static const leadChoices = [5, 10, 15, 20, 30];

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) {
          final s = state.settings;
          final leads = {...leadChoices, s.leadMinutes}.toList()..sort();
          return ListView(
            padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
            children: [
              const SectionHeading('Reminders'),
              SurfaceCard(
                padding: const EdgeInsets.symmetric(vertical: Space.xs),
                child: Column(
                  children: [
                    SwitchListTile(
                      title: Text('Remind me before each class', style: TextStyles.body1.copyWith(color: c.ink)),
                      value: s.enabled,
                      onChanged: (v) => state.updateSettings(s.copyWith(enabled: v)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(Space.lg, Space.sm, Space.lg, Space.lg),
                      child: DropdownButtonFormField<int>(
                        // Keyed by the value: settings load after the first build.
                        key: ValueKey(s.leadMinutes),
                        initialValue: s.leadMinutes,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'How early'),
                        style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: c.ink),
                        items: [
                          for (final m in leads)
                            DropdownMenuItem(value: m, child: Text('$m minutes before')),
                        ],
                        onChanged: s.enabled
                            ? (m) => state.updateSettings(s.copyWith(leadMinutes: m))
                            : null,
                      ),
                    ),
                  ],
                ),
              ),
              const SectionHeading('Reminder status'),
              ReminderStatus(state: state),
              const SectionHeading('Holidays and exams'),
              PausesSection(state: state),
              const SectionHeading('Battery and phone maker'),
              BatterySection(state: state),
              const SectionHeading('Appearance'),
              AppearanceSection(state: state),
              const SectionHeading('Saved timetable'),
              _ClearData(state: state),
            ],
          );
        },
      ),
    );
  }
}

class _ClearData extends StatelessWidget {
  const _ClearData({required this.state});

  final AppState state;

  Future<void> _confirm(BuildContext context) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete saved timetable?'),
        content: const Text('This removes your timetable from this phone and cancels all class '
            'reminders. You can import it again from VTOP.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppColors.of(context).errorInk),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes != true) return;
    await state.clearTimetable();
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved timetable deleted')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final load = state.load;
    final described = switch (load) {
      LoadedTimetable(:final timetable) => timetable.semester,
      UnreadableTimetable() => 'Saved data that can\'t be read',
      NoTimetable() => null,
      null => null,
    };
    if (described == null) {
      return Text(load == null ? 'Checking…' : 'Nothing saved',
          style: TextStyles.body1.copyWith(color: c.inkMuted));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(described, style: TextStyles.body1.copyWith(color: c.ink)),
        const SizedBox(height: Space.sm),
        OutlinedButton(
          onPressed: () => _confirm(context),
          style: OutlinedButton.styleFrom(foregroundColor: c.errorInk),
          child: const Text('Delete saved timetable'),
        ),
      ],
    );
  }
}
