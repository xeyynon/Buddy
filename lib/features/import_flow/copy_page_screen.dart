import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../models/timetable.dart';
import '../import/text_importer.dart';
import 'import_platform.dart';
import 'import_screen.dart';

/// Route B: copy the VTOP Time Table page in the phone's browser, come back, paste.
///
/// When the student comes back to the app with this screen open, the clipboard
/// is read once by itself; "Paste copied page" does the same on demand.
class CopyPageScreen extends StatefulWidget {
  const CopyPageScreen({super.key});

  @override
  State<CopyPageScreen> createState() => _CopyPageScreenState();
}

class _CopyPageScreenState extends State<CopyPageScreen> with RevealsFailure {
  late final AppLifecycleListener _lifecycle;
  String? _error;
  String? _info;
  bool _busy = false;

  /// The last clipboard text read on return, so the same failed text is not
  /// reported again every time the student switches apps.
  String? _lastAutoText;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onResume: () {
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? false)) _paste(auto: true);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _openBrowser() async {
    final opened = await AppScope.of(context).platform.openVtopInBrowser();
    if (!opened && mounted) {
      setState(() => _info = 'Couldn\'t open the browser. Open your browser yourself and go to $vtopAddress.');
    }
  }

  Future<void> _paste({bool auto = false}) async {
    if (_busy) return;
    final state = AppScope.of(context);
    setState(() {
      _busy = true;
      if (!auto) _error = null;
      _info = null;
    });
    String? text;
    try {
      text = await state.platform.readClipboard();
    } on Object {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'The clipboard could not be read. Tap Paste copied page to try again.';
        });
      }
      return;
    }
    if (!mounted) return;
    if (text == null || text.trim().isEmpty) {
      setState(() {
        _busy = false;
        if (!auto) _error = 'The clipboard is empty. Copy the Time Table page first (steps below).';
      });
      return;
    }
    if (auto && text == _lastAutoText) {
      setState(() => _busy = false);
      return;
    }
    if (auto) _lastAutoText = text;
    final outcome = importFromText(text, layouts: state.layouts, source: ImportSource.copiedText);
    final failure = await showOutcome(context, outcome);
    if (mounted) {
      setState(() {
        _busy = false;
        _error = failure;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    revealFailure(_error);
    final c = AppColors.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Copy the page')),
      body: ListView(
        controller: failureScroll,
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
        children: [
          // A failure shows first, so it is on screen even at large text (U-07).
          if (_error != null) ...[
            Notice(_error!, tone: NoticeTone.failure, title: 'Couldn\'t read the timetable'),
            const SizedBox(height: Space.lg),
          ],
          if (_info != null) ...[Notice(_info!), const SizedBox(height: Space.lg)],
          Text('In your browser on this phone:', style: TextStyles.body1.copyWith(color: c.inkMuted)),
          const SizedBox(height: Space.md),
          StepList(steps: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Open $vtopAddress and log in.'),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: _openBrowser,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open VTOP in your browser'),
                  ),
                ),
              ],
            ),
            const Text('Go to Academics, then Time Table.'),
            const Text('Choose your semester.'),
            const Text('Long-press anywhere on the page, tap Select all, then Copy.'),
            const Text('Come back to this app. It reads the copied page by itself, or tap Paste copied page.'),
          ]),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.page),
          child: FilledButton.icon(
            onPressed: _busy ? null : _paste,
            icon: const Icon(Icons.content_paste),
            label: Text(_busy ? 'Reading…' : 'Paste copied page'),
          ),
        ),
      ),
    );
  }
}
