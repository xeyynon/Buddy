// The Today line when reminders are degraded (DEC-020, U-01), and the first-save
// set-up sheet that asks for permissions once (no nagging).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/widgets.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';
import 'package:timetable/features/settings/reminder_setup_sheet.dart';

import '../../../support/app_harness.dart';
import '../../../support/fixture_variants.dart';
import '../../../support/grid_from_copy.dart';
import '../../../support/import_helpers.dart';

ReminderHealth report({bool notifications = true, bool exact = true, int expected = 18, int pending = 18}) =>
    ReminderHealth(
      notificationsAllowed: notifications,
      exactAlarmsAllowed: exact,
      mode: ReminderMode.inexact,
      expected: expected,
      pending: pending,
    );

Future<Harness> openToday(WidgetTester tester, FakeReminderService reminders) async {
  final h = Harness(reminders: reminders);
  await h.seed(timetableOf('AP2024254_winter_2024-25'));
  await h.pump(tester, size: const Size(390, 1600));
  return h;
}

/// [label] inside the set-up sheet (the Today notice behind it has the same buttons).
Finder inSheet(String label) =>
    find.descendant(of: find.byType(ReminderSetupSheet), matching: find.text(label));

/// Saves the Winter 2024-25 copy through the real review flow.
Future<void> importAndSave(WidgetTester tester) async {
  await tapAndSettle(tester, tab('Import'));
  await tapAndSettle(tester, find.text('Copy the page'));
  await tapAndSettle(tester, find.text('Paste copied page'));
  await tapAndSettle(tester, find.text('Save timetable'));
}

void main() {
  group('Today notice', () {
    testWidgets('healthy reminders: no notice', (tester) async {
      await openToday(tester, FakeReminderService(report: report()));
      expect(find.textContaining('Reminders may'), findsNothing);
      expect(find.textContaining('Reminders can'), findsNothing);
    });

    testWidgets('exact alarms denied: "may be late" in words, fixed from the notice', (tester) async {
      final reminders = FakeReminderService(report: report(exact: false));
      await openToday(tester, reminders);
      expect(find.text('Reminders may be late'), findsOneWidget);
      final notice = tester.widget<Notice>(find.ancestor(of: find.text('Reminders may be late'), matching: find.byType(Notice)));
      expect(notice.tone, NoticeTone.check); // a flag and words, not a tinted banner
      await tapAndSettle(tester, find.text('Allow on-time reminders'));
      expect(reminders.exactAlarmRequests, 1);
      expect(find.text('Reminders may be late'), findsNothing);
    });

    testWidgets('notifications blocked: "can\'t appear", fixed by Allow notifications', (tester) async {
      final reminders = FakeReminderService(report: report(notifications: false));
      await openToday(tester, reminders);
      expect(find.text('Reminders can\'t appear'), findsOneWidget);
      await tapAndSettle(tester, find.text('Allow notifications'));
      expect(reminders.notificationRequests, 1);
      expect(find.text('Reminders can\'t appear'), findsNothing);
    });

    testWidgets('fewer scheduled than expected: says how many, leads to Settings', (tester) async {
      await openToday(tester, FakeReminderService(report: report(pending: 11)));
      expect(find.text('Only 11 of 18 reminders are scheduled.'), findsOneWidget);
      await tapAndSettle(tester, find.text('See reminder status'));
      expect(find.text('Some reminders are missing.'), findsOneWidget);
    });

    testWidgets('a dismissed set-up does not hide the notice', (tester) async {
      final h = Harness(
        reminders: FakeReminderService(report: report(exact: false)),
        stored: {ReminderSettingsStore.setupKey: '{"offered":true}'},
      );
      await h.seed(timetableOf('AP2024254_winter_2024-25'));
      await h.pump(tester);
      expect(find.text('Reminders may be late'), findsOneWidget);
    });

    testWidgets('reminders switched off: no notice (the student chose it)', (tester) async {
      final h = Harness(
        reminders: FakeReminderService(report: report(exact: false)),
        stored: {ReminderSettingsStore.storageKey: '{"enabled":false,"leadMinutes":10}'},
      );
      await h.seed(timetableOf('AP2024254_winter_2024-25'));
      await h.pump(tester);
      expect(find.text('Reminders may be late'), findsNothing);
    });
  });

  group('first save asks once (U-01)', () {
    testWidgets('both permissions missing: benefit, then notifications, then Alarms & reminders', (tester) async {
      final reminders = FakeReminderService(report: report(notifications: false, exact: false));
      final h = Harness(reminders: reminders, clipboard: text(winter2425));
      await h.pump(tester);
      await importAndSave(tester);

      expect(find.text('Get a reminder before each class'), findsOneWidget);
      expect(find.text('The app can remind you 10 minutes before each class starts, with the room.'), findsOneWidget);
      expect((await ReminderSettingsStore(h.store).loadSetup()).offered, isTrue);
      await tapAndSettle(tester, inSheet('Allow notifications'));
      expect(reminders.notificationRequests, 1);
      expect(find.textContaining('One more step: allow on-time reminders.'), findsOneWidget);
      await tapAndSettle(tester, inSheet('Allow on-time reminders'));
      expect(reminders.exactAlarmRequests, 1);
      expect(find.textContaining('Notifications and Alarms & reminders are allowed.'), findsOneWidget);
      await tapAndSettle(tester, inSheet('Done'));
      expect(find.text('Get a reminder before each class'), findsNothing);
      expect(find.text('Reminders may be late'), findsNothing);
    });

    testWidgets('"Not now" is remembered: the next save does not ask again', (tester) async {
      final reminders = FakeReminderService(report: report(exact: false));
      final h = Harness(reminders: reminders, clipboard: text(winter2425));
      await h.pump(tester);
      await importAndSave(tester);
      expect(find.textContaining('One more step'), findsOneWidget);
      await tapAndSettle(tester, find.text('Not now'));
      expect(find.text('Get a reminder before each class'), findsNothing);
      expect(reminders.exactAlarmRequests, 0);
      // The honest line stays on Today.
      expect(find.text('Reminders may be late'), findsOneWidget);

      await importAndSave(tester);
      expect(find.text('Get a reminder before each class'), findsNothing);
      expect((await ReminderSettingsStore(h.store).loadSetup()).offered, isTrue);
    });

    testWidgets('everything already allowed: no sheet at all', (tester) async {
      final h = Harness(reminders: FakeReminderService(report: report()), clipboard: text(winter2425));
      await h.pump(tester);
      await importAndSave(tester);
      expect(find.text('Timetable saved'), findsOneWidget);
      expect(find.text('Get a reminder before each class'), findsNothing);
      expect((await ReminderSettingsStore(h.store).loadSetup()).offered, isFalse);
    });

    testWidgets('a semester with no classes does not ask (nothing to remind)', (tester) async {
      final h = Harness(
          reminders: FakeReminderService(report: report(notifications: false, expected: 0, pending: 0)),
          clipboard: text('AP2026275_winter_2026-27'));
      await h.pump(tester);
      await tapAndSettle(tester, tab('Import'));
      await tapAndSettle(tester, find.text('Copy the page'));
      await tapAndSettle(tester, find.text('Paste copied page'));
      await tapAndSettle(tester, find.text('Winter Semester 2026-27'));
      await tapAndSettle(tester, find.text('Save timetable'));
      expect(find.text('No classes this semester'), findsOneWidget);
      expect(find.text('Get a reminder before each class'), findsNothing);
    });
  });
}
