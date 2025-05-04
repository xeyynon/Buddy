import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../models/timetable.dart';
import '../import/text_importer.dart';
import 'import_screen.dart';

/// Route C: VTOP inside the app. The student logs in on VTOP's own page; the
/// app reads the Time Table page text and opens the review screen.
class VtopRouteScreen extends StatefulWidget {
  const VtopRouteScreen({super.key});

  @override
  State<VtopRouteScreen> createState() => _VtopRouteScreenState();
}

class _VtopRouteScreenState extends State<VtopRouteScreen> with RevealsFailure {
  String? _error;
  bool _busy = false;

  Future<void> _open() async {
    final state = AppScope.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final text = await state.platform.openVtopInApp(context);
    if (!mounted) return;
    if (text == null) {
      // The student backed out; nothing to report.
      setState(() => _busy = false);
      return;
    }
    final outcome = importFromText(text, layouts: state.layouts, source: ImportSource.vtopInApp);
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
    return Scaffold(
      appBar: AppBar(title: const Text('Open VTOP in the app')),
      body: ListView(
        controller: failureScroll,
        padding: const EdgeInsets.fromLTRB(Space.page, 0, Space.page, Space.xl),
        children: [
          // A failure shows first, so it is on screen even at large text (U-07).
          if (_error != null) ...[
            Notice(_error!, tone: NoticeTone.failure, title: 'Couldn\'t read the timetable'),
            const SizedBox(height: Space.lg),
          ],
          // The password note lives once, on the VTOP screen itself (U-16).
          StepList(steps: [
            const Text('Tap Open VTOP and log in with your own VTOP account.'),
            const Text('Go to Academics, then Time Table, and choose your semester.'),
            const Text('The app reads the timetable from the page and shows it for you to check.'),
          ]),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(Space.page),
          child: FilledButton(
            onPressed: _busy ? null : _open,
            child: Text(_busy ? 'Reading…' : 'Open VTOP'),
          ),
        ),
      ),
    );
  }
}
