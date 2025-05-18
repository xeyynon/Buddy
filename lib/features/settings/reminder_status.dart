import 'package:flutter/material.dart';

import '../../app/app_state.dart';
import '../../app/format.dart';
import '../../app/tokens.dart';
import '../../app/widgets.dart';
import '../../core/storage/timetable_repository.dart';
import '../reminders/reminder_service.dart';
import 'reminder_actions.dart';

/// The headline of the reminder status: one state, in words, from the app's
/// own facts and the reminder service's report (U-04, U-15). Never "on time":
/// only a test reminder the student saw can show delivery.
({String text, NoticeTone? tone, bool importAction}) reminderHeadline(AppState state, ReminderHealth h) {
  final t = state.timetable;
  if (state.load is UnreadableTimetable) {
    return (
      text: 'Your saved timetable can\'t be read, so there is nothing to remind you about. Import it again.',
      tone: null,
      importAction: true,
    );
  }
  if (t == null) {
    return (text: 'Nothing to remind about yet. Import a timetable.', tone: null, importAction: true);
  }
  if (t.sessions.isEmpty) {
    return (
      text: '${t.semester} has no classes, so there is nothing to remind you about.',
      tone: null,
      importAction: false,
    );
  }
  if (!state.settings.enabled) return (text: 'Off. You switched reminders off.', tone: null, importAction: false);
  if (h.expected == 0) {
    return (
      text: state.pauses.isEmpty
          ? 'No reminders are scheduled right now.'
          : 'No reminders are scheduled right now. Your breaks under Holidays and exams may cover the '
              'coming days.',
      tone: null,
      importAction: false,
    );
  }
  if (!h.notificationsAllowed) {
    return (text: 'Reminders can\'t appear: notifications are blocked.', tone: NoticeTone.failure, importAction: false);
  }
  if (!h.exactAlarmsAllowed) return (text: 'Reminders may be late.', tone: NoticeTone.check, importAction: false);
  if (h.pending < h.expected) {
    return (text: 'Some reminders are missing.', tone: NoticeTone.check, importAction: false);
  }
  return (text: 'Reminders are scheduled.', tone: null, importAction: false);
}

/// Exactly what is known about reminders, each fact with the action that
/// changes it. Read from the service's report and the app's own records.
class ReminderStatus extends StatelessWidget {
  const ReminderStatus({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final h = state.health;
    if (h == null) {
      return state.reminderProblem != null
          ? Notice(state.reminderProblem!, tone: NoticeTone.failure)
          : Text('Checking…', style: TextStyles.body1.copyWith(color: c.inkMuted));
    }
    final head = reminderHeadline(state, h);
    final hasClasses = state.timetable?.sessions.isNotEmpty ?? false;
    final last = state.lastSync;
    return SurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (head.tone == null)
            Text(head.text, style: TextStyles.title3.copyWith(color: c.ink))
          else
            Notice('', title: head.text, tone: head.tone!),
          const SizedBox(height: Space.xs),
          if (head.importAction) ...[
            const SizedBox(height: Space.sm),
            OutlinedButton(
              onPressed: () => state.selectTab(AppTab.import),
              child: const Text('Import timetable'),
            ),
          ],
          if (state.reminderProblem != null) ...[
            const SizedBox(height: Space.sm),
            Notice(state.reminderProblem!, tone: NoticeTone.failure),
          ],
          if (hasClasses && state.settings.enabled && h.expected > 0)
            Fact('Scheduled', '${h.pending} of ${h.expected} reminders'),
          const SizedBox(height: Space.sm),
          Fact('Notifications', h.notificationsAllowed ? 'allowed' : 'blocked'),
          if (!h.notificationsAllowed) ...[
            const SizedBox(height: Space.xs),
            const AllowNotificationsButton(),
          ],
          const SizedBox(height: Space.sm),
          Fact('Alarms & reminders', h.exactAlarmsAllowed ? 'allowed' : 'not allowed'),
          Text('Android\'s setting that lets reminders ring on time instead of being held back.',
              style: TextStyles.body2.copyWith(color: c.inkMuted)),
          if (!h.exactAlarmsAllowed) ...[
            const SizedBox(height: Space.xs),
            const AllowExactAlarmsButton(),
          ],
          const SizedBox(height: Space.sm),
          if (last == null)
            const Fact('Last updated', 'not yet')
          else ...[
            Fact('Last updated',
                '${formatDateWithYear(state.campus.dateOf(last.at))}, ${formatClock(state.campus.wallClock(last.at))}'),
            // What was synced; the count is in "Scheduled" above, from the same report.
            if (last.semester != null && last.reminders > 0)
              Text(
                'For ${last.semester}, ${last.leadMinutes} minutes before each class',
                style: TextStyles.body2.copyWith(color: c.inkMuted),
              ),
          ],
          const SizedBox(height: Space.lg),
          _TestReminder(state: state, notificationsAllowed: h.notificationsAllowed),
        ],
      ),
    );
  }
}

/// "Send a test reminder", then the student's own answer. Only that answer
/// unlocks "received" wording; it is dated, never "on time".
class _TestReminder extends StatefulWidget {
  const _TestReminder({required this.state, required this.notificationsAllowed});

  final AppState state;
  final bool notificationsAllowed;

  @override
  State<_TestReminder> createState() => _TestReminderState();
}

class _TestReminderState extends State<_TestReminder> {
  bool _busy = false;
  bool _missed = false;

  Future<void> _send() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _missed = false;
    });
    await widget.state.sendTestReminder();
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final state = widget.state;
    final setup = state.setup;
    final sent = setup.testSentAt;
    final received = setup.testReceivedAt;
    final body = TextStyles.body2.copyWith(color: c.ink);
    final children = <Widget>[
      Semantics(header: true, child: Text('Test reminder', style: TextStyles.title3.copyWith(color: c.ink))),
    ];
    if (sent != null) {
      final dueAt = sent.add(AppState.testDelay);
      final due = formatClock(state.campus.wallClock(dueAt));
      // A waiting test survives reminder updates and reopening the app
      // (AppState re-arms it from testSentAt). "Force stop" still removes it;
      // the battery section says so for all reminders.
      final waiting = state.clock().isBefore(dueAt);
      children.addAll([
        Text(
          waiting
              ? 'Sent. It should appear at about $due campus time. You can use other apps while you wait.'
              : 'A test reminder was due at about $due on ${formatDate(state.campus.dateOf(dueAt))}. Did it '
                  'appear?',
          style: body,
        ),
        const SizedBox(height: Space.sm),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            OutlinedButton(onPressed: state.confirmTestReceived, child: const Text('I got it')),
            OutlinedButton(
              onPressed: () async {
                await state.testNotReceived();
                if (mounted) setState(() => _missed = true);
              },
              child: const Text('It didn\'t come'),
            ),
          ],
        ),
      ]);
    } else {
      if (received != null) {
        children.add(Text('Test reminder received on ${formatDateWithYear(state.campus.dateOf(received))}.',
            style: body));
      } else if (_missed) {
        children.add(const Notice(
            'The test reminder did not reach you. Check the battery steps below, then send another.',
            tone: NoticeTone.check));
      } else {
        children.add(Text('Not tested yet. A test shows whether reminders reach you on this phone.',
            style: TextStyles.body2.copyWith(color: c.inkMuted)));
      }
      children.addAll([
        const SizedBox(height: Space.sm),
        OutlinedButton.icon(
          onPressed: widget.notificationsAllowed && !_busy ? _send : null,
          icon: const Icon(Icons.notifications_outlined),
          label: Text(received == null ? 'Send a test reminder' : 'Send another test reminder'),
        ),
        if (!widget.notificationsAllowed)
          Text('Allow notifications first; a test can\'t appear while they are blocked.',
              style: TextStyles.body2.copyWith(color: c.inkMuted)),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: children);
  }
}

/// "Label: value" on one line that wraps at large text.
class Fact extends StatelessWidget {
  const Fact(this.label, this.value, {super.key});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: Wrap(
          spacing: Space.sm,
          children: [
            Text('$label:', style: TextStyles.body2.copyWith(color: c.inkMuted)),
            Text(value, style: TextStyles.body2.copyWith(color: c.ink, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }
}
