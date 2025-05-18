import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import 'phone_maker.dart';
import 'reminder_status.dart';

/// Why some phones stop reminders, Android's own battery answer for this app,
/// the battery-optimisation list, and the maker's steps on dontkillmyapp.com.
/// No per-brand menu paths are written here: they differ by model and version
/// and were not checked on phones.
class BatterySection extends StatefulWidget {
  const BatterySection({super.key, required this.state});

  final AppState state;

  @override
  State<BatterySection> createState() => _BatterySectionState();
}

class _BatterySectionState extends State<BatterySection> {
  bool _settingsFailed = false;
  bool _pageFailed = false;

  Future<void> _openSettings() async {
    final ok = await widget.state.openBatterySettings();
    if (mounted) setState(() => _settingsFailed = !ok);
  }

  Future<void> _openSteps(PhoneMaker? maker) async {
    final ok = await widget.state.openWebPage(maker?.stepsPage ?? dontKillMyAppHome);
    if (mounted) setState(() => _pageFailed = !ok);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final state = widget.state;
    final maker = state.phoneMaker;
    final unrestricted = state.batteryUnrestricted;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Some phones, such as Xiaomi, Samsung, OnePlus, Oppo, Vivo and Realme, stop apps in the '
          'background to save battery, and their reminders stop too.',
          style: TextStyles.body1.copyWith(color: c.ink),
        ),
        const SizedBox(height: Space.sm),
        // Measured on the S23 Ultra (2026-12-09): force-stop removes every
        // alarm; the next launch re-syncs them.
        Text(
          'If you close this app with "Force stop" or a cleaner app, reminders stop until you open it again.',
          style: TextStyles.body2.copyWith(color: c.inkMuted),
        ),
        if (unrestricted != null) ...[
          const SizedBox(height: Space.sm),
          Fact('Battery optimisation for this app', unrestricted ? 'off' : 'on'),
          if (!unrestricted)
            Notice('Android may stop this app in the background, and its reminders with it.',
                tone: NoticeTone.check),
        ],
        const SizedBox(height: Space.sm),
        Text(
          'In Android\'s list, find this app and turn battery optimisation off. The words differ between '
          'phones.',
          style: TextStyles.body2.copyWith(color: c.inkMuted),
        ),
        const SizedBox(height: Space.sm),
        OutlinedButton.icon(
          onPressed: _openSettings,
          icon: const Icon(Icons.battery_saver_outlined),
          label: const Text('Open battery settings'),
        ),
        if (_settingsFailed) ...[
          const SizedBox(height: Space.sm),
          const Notice('Android\'s battery settings could not be opened from here. Open Settings, then '
              'Battery, and look for battery optimisation.', tone: NoticeTone.failure),
        ],
        const SizedBox(height: Space.md),
        Text(
          maker == null
              ? 'Many phone makers add their own battery limits. dontkillmyapp.com collects the steps '
                  'for each maker.'
              : '${maker.name} phones add their own battery limits. dontkillmyapp.com collects the steps.',
          style: TextStyles.body2.copyWith(color: c.inkMuted),
        ),
        TextButton.icon(
          onPressed: () => _openSteps(maker),
          icon: const Icon(Icons.open_in_new),
          label: Text(maker == null ? 'Steps for your phone' : 'Steps for ${maker.name} phones'),
        ),
        if (_pageFailed)
          const Notice('Couldn\'t open the browser. Go to dontkillmyapp.com yourself.', tone: NoticeTone.failure),
      ],
    );
  }
}
