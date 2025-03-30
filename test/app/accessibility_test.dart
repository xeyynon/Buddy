// Flutter's own accessibility guidelines on rendered screens, both themes:
// 48 dp tap targets (Android), labelled tap targets, and text contrast as
// drawn (the token test only proves the token pairs).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/widgets.dart';

import 'package:timetable/features/reminders/reminder_service.dart';

import '../support/app_harness.dart';
import '../support/fixture_variants.dart';
import '../support/grid_from_copy.dart';
import '../support/import_helpers.dart';

Future<void> meetsAll(WidgetTester tester, String where) async {
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline), reason: '$where tap targets');
  await expectLater(tester, meetsGuideline(labeledTapTargetGuideline), reason: '$where labels');
  await expectLater(tester, meetsGuideline(textContrastGuideline), reason: '$where text contrast');
}

void main() {
  for (final theme in [ThemeMode.light, ThemeMode.dark]) {
    testWidgets('tabs meet the guidelines (${theme.name})', (tester) async {
      final handle = tester.ensureSemantics();
      final h = Harness();
      await h.seed(timetableOf(winter2425));
      await h.pump(tester, theme: theme);
      await meetsAll(tester, 'Today');
      for (final t in ['Timetable', 'Import', 'Settings']) {
        await tapAndSettle(tester, tab(t));
        await meetsAll(tester, t);
      }
      handle.dispose();
    });

    testWidgets('empty state, import routes and review meet the guidelines (${theme.name})', (tester) async {
      final handle = tester.ensureSemantics();
      final h = Harness(clipboard: copyWithWrongLabEnd());
      await h.pump(tester, theme: theme);
      await meetsAll(tester, 'empty Today');
      await tapAndSettle(tester, tab('Import'));
      for (final route in ['Screenshots', 'Open VTOP in the app']) {
        await tapAndSettle(tester, find.text(route));
        await meetsAll(tester, route);
        await tester.pageBack();
        await settle(tester);
      }
      await tapAndSettle(tester, find.text('Copy the page'));
      await meetsAll(tester, 'Copy the page');
      await tapAndSettle(tester, find.text('Paste copied page'));
      await meetsAll(tester, 'Review');
      await scrollToFind(tester, find.textContaining('The copy says 16:00-16:45'));
      await meetsAll(tester, 'Review, flagged rows');
      handle.dispose();
    });

    testWidgets('degraded reminders: Today notice, Settings and the set-up sheet meet the guidelines (${theme.name})',
        (tester) async {
      final handle = tester.ensureSemantics();
      const degraded = ReminderHealth(
          notificationsAllowed: false, exactAlarmsAllowed: false, mode: ReminderMode.off, expected: 18, pending: 0);
      final h = Harness(reminders: FakeReminderService(report: degraded), clipboard: text(winter2425))
        ..device.manufacturer = 'Xiaomi'
        ..device.batteryUnrestricted = false;
      await h.pump(tester, theme: theme);
      await tapAndSettle(tester, tab('Import'));
      await tapAndSettle(tester, find.text('Copy the page'));
      await tapAndSettle(tester, find.text('Paste copied page'));
      await tapAndSettle(tester, find.text('Save timetable'));
      expect(find.text('Get a reminder before each class'), findsOneWidget);
      await meetsAll(tester, 'set-up sheet');
      await tapAndSettle(tester, find.text('Not now'));
      await meetsAll(tester, 'Today with the reminder notice');
      await tapAndSettle(tester, tab('Settings'));
      await meetsAll(tester, 'Settings, degraded');
      handle.dispose();
    });
  }

  testWidgets('TalkBack hears a class in words: "to" for the dash, room, slots, and Done/Now (U-13, U-14)',
      (tester) async {
    final handle = tester.ensureSemantics();
    final h = Harness();
    await h.seed(timetableOf(winter2425));
    await h.pump(tester, size: const Size(390, 2400));
    String labelOf(String visible) =>
        tester.getSemantics(find.ancestor(of: find.text(visible), matching: find.byType(SessionRow)).first).label;
    expect(labelOf('08:00–08:50'),
        'Done. 08:00 to 08:50. CSE1005, Software Engineering. room 217-CB. Theory. slot TF1');
    expect(labelOf('14:00–15:40'),
        'Now. 14:00 to 15:40. CSE2007, Database Management Systems. room 306-AB-2. Lab. slots L43 and L44');
    handle.dispose();
  });
}
