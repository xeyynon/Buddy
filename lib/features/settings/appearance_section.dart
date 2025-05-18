import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';

/// Colour theme and light / dark choice (user request 2026-12-09). Only the
/// accent colour changes; each theme has a light and a dark version that pass
/// the same contrast checks as the default (test/app/ui_guard_test.dart).
class AppearanceSection extends StatelessWidget {
  const AppearanceSection({super.key, required this.state});
  final AppState state;

  static const _modes = [
    (ThemeMode.system, 'Same as the phone'),
    (ThemeMode.light, 'Light'),
    (ThemeMode.dark, 'Dark'),
  ];

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final brightness = Theme.of(context).brightness;
    return SurfaceCard(
      padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Colour', style: TextStyles.title3.copyWith(color: c.ink)),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (final a in AppAccent.values)
                _AccentChoice(
                  accent: a,
                  colors: AppColors.forAccent(a, brightness),
                  selected: state.accent == a,
                  onTap: () => state.setAppearance(accent: a),
                ),
            ],
          ),
          const SizedBox(height: Space.lg),
          Text('Light or dark', style: TextStyles.title3.copyWith(color: c.ink)),
          RadioGroup<ThemeMode>(
            groupValue: state.themeMode,
            onChanged: (m) {
              if (m != null) state.setAppearance(mode: m);
            },
            child: ListTileTheme(
              data: const ListTileThemeData(horizontalTitleGap: Space.xs, minLeadingWidth: 0),
              child: Column(
                children: [
                  for (final (mode, label) in _modes)
                    RadioListTile<ThemeMode>(
                      value: mode,
                      contentPadding: EdgeInsets.zero,
                      title: Text(label, style: TextStyles.body1.copyWith(color: c.ink)),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One colour: a swatch of the theme's accent with its name under it. The
/// chosen one has a check mark and an ink ring (not colour alone).
class _AccentChoice extends StatelessWidget {
  const _AccentChoice({required this.accent, required this.colors, required this.selected, required this.onTap});
  final AppAccent accent;
  final AppColors colors;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      label: '${accent.label} colour',
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.control),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 64, minHeight: Sizes.touch),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.xs, horizontal: Space.xs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: selected ? Border.all(color: c.ink, width: 2) : null,
                  ),
                  child: DecoratedBox(
                    decoration: BoxDecoration(shape: BoxShape.circle, color: colors.accent),
                    child: selected ? Icon(Icons.check, size: 20, color: colors.onAccent) : null,
                  ),
                ),
                const SizedBox(height: Space.xs),
                Text(accent.label,
                    style: TextStyles.caption.copyWith(
                        color: selected ? c.ink : c.inkMuted, fontWeight: selected ? FontWeight.w600 : null)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
