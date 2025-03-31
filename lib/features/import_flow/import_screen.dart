import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../import/text_importer.dart';
import '../review/review_screen.dart';
import 'copy_page_screen.dart';
import 'screenshot_import_screen.dart';
import 'vtop_route_screen.dart';

/// The Import tab: three ways in (DEC-011), all ending on the review screen.
class ImportScreen extends StatelessWidget {
  const ImportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final c = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Import')),
      body: ListenableBuilder(
        listenable: state,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
          children: [
            Text(
              'Bring in your timetable from VTOP. You check every class before anything is saved.',
              style: TextStyles.body1.copyWith(color: c.ink),
            ),
            if (state.timetable != null) ...[
              const SizedBox(height: Space.md),
              Notice('Saving a new import replaces ${state.timetable!.semester}.'),
            ],
            const SizedBox(height: Space.xl),
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: Space.xs),
              child: Column(
                children: [
                  // Each route says what it needs and how sure its result is (U-11).
                  _RouteTile(
                    icon: Icons.content_paste,
                    title: 'Copy the page',
                    subtitle: 'Copy the Time Table page in your browser on this phone and paste it here. '
                        'Uses the page\'s own text, so times and rooms come through as VTOP prints them.',
                    onTap: () => _push(context, const CopyPageScreen()),
                  ),
                  _RouteTile(
                    icon: Icons.image_outlined,
                    title: 'Screenshots',
                    subtitle: 'Take several screenshots of the Time Table grid, phone sideways, and pick '
                        'them here. The app reads the text in the pictures and can misread it, so check '
                        'every class.',
                    onTap: () => _push(context, const ScreenshotImportScreen()),
                  ),
                  _RouteTile(
                    icon: Icons.language,
                    title: 'Open VTOP in the app',
                    subtitle: 'Log in to VTOP inside this app, open the Time Table, and the app reads the page.',
                    onTap: () => _push(context, const VtopRouteScreen()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static void _push(BuildContext context, Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
}

class _RouteTile extends StatelessWidget {
  const _RouteTile({required this.icon, required this.title, required this.subtitle, required this.onTap});

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Sizes.touch),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(child: Icon(icon, color: c.ink)),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyles.title3.copyWith(color: c.ink)),
                    Text(subtitle, style: TextStyles.body2.copyWith(color: c.inkMuted)),
                  ],
                ),
              ),
              ExcludeSemantics(child: Icon(Icons.chevron_right, color: c.inkMuted)),
            ],
          ),
        ),
      ),
    );
  }
}

/// The routes show a failure first in their list; this scrolls it into view
/// when it appears, so it is never below the fold at large text (U-07).
mixin RevealsFailure<T extends StatefulWidget> on State<T> {
  final failureScroll = ScrollController();
  String? _revealed;

  /// Call from build with the failure being shown (or null).
  void revealFailure(String? failure) {
    if (failure == null || failure == _revealed) {
      _revealed = failure;
      return;
    }
    _revealed = failure;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && failureScroll.hasClients) failureScroll.jumpTo(0);
    });
  }

  @override
  void dispose() {
    failureScroll.dispose();
    super.dispose();
  }
}

/// Shared by the routes: open the review screen, or return the failure text.
Future<String?> showOutcome(BuildContext context, ImportOutcome outcome) async {
  switch (outcome) {
    case ImportFailed(:final message):
      return message;
    case ImportReady(:final draft):
      await ReviewScreen.open(context, draft);
      return null;
  }
}

/// Numbered instructions. Numbers are plain text: these are real steps.
class StepList extends StatelessWidget {
  const StepList({super.key, required this.steps});

  final List<Widget> steps;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (i, step) in steps.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.md),
            child: MergeSemantics(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    // Number column grows with the text so "1." never touches the step.
                    width: MediaQuery.textScalerOf(context).scale(28),
                    child: Text('${i + 1}.', style: TextStyles.figure.copyWith(color: c.inkMuted)),
                  ),
                  Expanded(
                    child: DefaultTextStyle.merge(
                      style: TextStyles.body1.copyWith(color: c.ink),
                      child: step,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
