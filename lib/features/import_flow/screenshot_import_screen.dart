import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import 'import_screen.dart';

/// Route A: pick screenshots of the Time Table, read them, then review.
class ScreenshotImportScreen extends StatefulWidget {
  const ScreenshotImportScreen({super.key});

  @override
  State<ScreenshotImportScreen> createState() => _ScreenshotImportScreenState();
}

class _ScreenshotImportScreenState extends State<ScreenshotImportScreen> with RevealsFailure {
  final List<String> _paths = [];
  bool _reading = false;
  String? _error;

  Future<void> _pick() async {
    final state = AppScope.of(context);
    List<String> picked;
    try {
      picked = await state.platform.pickImages();
    } on Object {
      if (mounted) setState(() => _error = 'The photo picker could not open. Try again.');
      return;
    }
    if (!mounted || picked.isEmpty) return;
    setState(() {
      _error = null;
      for (final p in picked) {
        if (!_paths.contains(p)) _paths.add(p);
      }
    });
  }

  Future<void> _read() async {
    final state = AppScope.of(context);
    setState(() {
      _reading = true;
      _error = null;
    });
    final outcome = await state.screenshots.importScreenshots(List.of(_paths), layouts: state.layouts);
    if (!mounted) return;
    setState(() => _reading = false);
    final failure = await showOutcome(context, outcome);
    if (mounted) setState(() => _error = failure);
  }

  @override
  Widget build(BuildContext context) {
    revealFailure(_error);
    final c = AppColors.of(context);
    final n = _paths.length;
    return Scaffold(
      appBar: AppBar(title: const Text('Screenshots')),
      body: ListView(
        controller: failureScroll,
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
        children: [
          // A failure shows first, so it is on screen even at large text (U-07).
          if (_error != null) ...[
            Notice(_error!, tone: NoticeTone.failure, title: 'Couldn\'t read the screenshots'),
            const SizedBox(height: Space.lg),
          ],
          StepList(steps: [
            const Text('In your browser, open VTOP, go to Academics, then Time Table, and choose your semester.'),
            const Text('Turn the phone sideways.'),
            const Text('Take screenshots that together show the whole grid: the time rows at the top '
                'and every day.'),
            const Text('Come back here and pick them, in the order you took them.'),
          ]),
          SectionHeading('Chosen screenshots', trailing: n == 0 ? null : '$n'),
          if (n == 0)
            Text('None yet', style: TextStyles.body1.copyWith(color: c.inkMuted))
          else
            SurfaceCard(
              padding: const EdgeInsets.symmetric(vertical: Space.xs),
              child: Column(
                children: [
                  for (final (i, p) in _paths.indexed)
                    Padding(
                      padding: const EdgeInsets.only(left: Space.lg),
                      child: Row(
                        children: [
                          // The picker hands over temporary copies named like
                          // "104416.png", meaningless to the student (bugs.md
                          // O-06): show the picture and its place in the order.
                          _Thumb(path: p),
                          const SizedBox(width: Space.md),
                          Expanded(
                            child: Text('Screenshot ${i + 1}',
                                style: TextStyles.body2.copyWith(color: c.ink),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis),
                          ),
                          IconButton(
                            tooltip: 'Remove screenshot ${i + 1}',
                            onPressed: _reading ? null : () => setState(() => _paths.removeAt(i)),
                            icon: const Icon(Icons.close),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          const SizedBox(height: Space.md),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: OutlinedButton.icon(
              onPressed: _reading ? null : _pick,
              icon: const Icon(Icons.add_photo_alternate_outlined),
              label: Text(n == 0 ? 'Choose screenshots' : 'Add more'),
            ),
          ),
          if (_reading) ...[
            const SizedBox(height: Space.xl),
            Row(
              children: [
                const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text('Reading ${n == 1 ? '1 screenshot' : '$n screenshots'}…',
                        style: TextStyles.body1.copyWith(color: c.ink)),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.page),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (n == 0) ...[
                Text('Choose at least one screenshot to read.',
                    style: TextStyles.body2.copyWith(color: c.inkMuted)),
                const SizedBox(height: Space.sm),
              ],
              FilledButton(
                onPressed: n == 0 || _reading ? null : _read,
                child: Text(_reading ? 'Reading…' : 'Read screenshots'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small preview of a picked screenshot (none on the web, where picked files
/// have no local path; a plain icon if the file can't be shown).
class _Thumb extends StatelessWidget {
  const _Thumb({required this.path});
  final String path;

  static const _w = 64.0, _h = 36.0;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final fallback = SizedBox(width: _w, height: _h, child: Icon(Icons.image_outlined, color: c.inkMuted));
    if (kIsWeb) return fallback;
    return ExcludeSemantics(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(Radii.control / 2),
        child: Image.file(
          File(path),
          width: _w,
          height: _h,
          fit: BoxFit.cover,
          cacheWidth: (_w * MediaQuery.devicePixelRatioOf(context)).round(),
          errorBuilder: (context, error, stack) => fallback,
        ),
      ),
    );
  }
}
