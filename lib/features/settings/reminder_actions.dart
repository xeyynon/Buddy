import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';

/// "Allow notifications": Android's own question, then a re-check. If Android
/// still says no (it stops asking after two refusals and then shows nothing),
/// the button turns into a way to the app's notification settings, with the
/// reason in words. Used by the set-up sheet, the Today notice and Settings.
class AllowNotificationsButton extends StatefulWidget {
  const AllowNotificationsButton({super.key, this.primary = false});

  /// A filled button (the one main action of a sheet) or an outlined one.
  final bool primary;

  @override
  State<AllowNotificationsButton> createState() => _AllowNotificationsButtonState();
}

class _AllowNotificationsButtonState extends State<AllowNotificationsButton> {
  bool _busy = false;
  bool _refused = false;
  bool _settingsFailed = false;

  Future<void> _ask() async {
    if (_busy) return;
    setState(() => _busy = true);
    final allowed = await AppScope.of(context).allowNotifications();
    if (mounted) {
      setState(() {
        _busy = false;
        _refused = !allowed;
      });
    }
  }

  Future<void> _openSettings() async {
    final opened = await AppScope.of(context).openNotificationSettings();
    if (mounted) setState(() => _settingsFailed = !opened);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    if (!_refused) {
      final label = Text(_busy ? 'Asking…' : 'Allow notifications');
      const icon = Icon(Icons.notifications_active_outlined);
      return widget.primary
          ? FilledButton.icon(onPressed: _busy ? null : _ask, icon: icon, label: label)
          : OutlinedButton.icon(onPressed: _busy ? null : _ask, icon: icon, label: label);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Notifications are still blocked. If Android did not show a question, it has stopped '
          'asking: turn them on in Android\'s settings for this app.',
          style: TextStyles.body2.copyWith(color: c.ink),
        ),
        const SizedBox(height: Space.sm),
        OutlinedButton.icon(
          onPressed: _openSettings,
          icon: const Icon(Icons.open_in_new),
          label: const Text('Open notification settings'),
        ),
        if (_settingsFailed) ...[
          const SizedBox(height: Space.sm),
          const Notice('Android\'s settings could not be opened from here. Open Settings, then Apps, '
              'find this app and turn on Notifications.', tone: NoticeTone.failure),
        ],
      ],
    );
  }
}

/// "Allow on-time reminders": opens Android's "Alarms & reminders" setting for
/// this app. The app re-checks right away and again when the student comes back.
class AllowExactAlarmsButton extends StatefulWidget {
  const AllowExactAlarmsButton({super.key, this.primary = false});

  final bool primary;

  @override
  State<AllowExactAlarmsButton> createState() => _AllowExactAlarmsButtonState();
}

class _AllowExactAlarmsButtonState extends State<AllowExactAlarmsButton> {
  bool _busy = false;

  Future<void> _open() async {
    if (_busy) return;
    setState(() => _busy = true);
    await AppScope.of(context).allowExactAlarms();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final label = Text(_busy ? 'Opening…' : 'Allow on-time reminders');
    const icon = Icon(Icons.alarm_on_outlined);
    return widget.primary
        ? FilledButton.icon(onPressed: _busy ? null : _open, icon: icon, label: label)
        : OutlinedButton.icon(onPressed: _busy ? null : _open, icon: icon, label: label);
  }
}
