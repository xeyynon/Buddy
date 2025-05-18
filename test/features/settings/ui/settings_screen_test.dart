import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/core/storage/timetable_repository.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';

import '../../../support/app_harness.dart';
import '../../../support/import_helpers.dart';

/// The value shown after "[label]:" in a fact line.
Finder factValue(String label, String value) => find.descendant(
    of: find.ancestor(of: find.text('$label:'), matching: find.byWidgetPredicate((w) => w is Wrap)).first,
    matching: find.text(value));

const tall = Size(390, 2400);

ReminderHealth report({
  bool notifications = true,
  bool exact = true,
  int expected = 18,
  int pending = 18,
  DateTime? lastSync,
}) =>
    ReminderHealth(
      notificationsAllowed: notifications,
      exactAlarmsAllowed: exact,
      mode: !notifications ? ReminderMode.off : (exact ? ReminderMode.exact : ReminderMode.inexact),
      expected: expected,
      pending: pending,
      lastSync: lastSync,
    );

Future<Harness> openSettings(WidgetTester tester, {FakeReminderService? reminders, bool seed = true, FakeDevice? device}) async {
  final h = Harness(reminders: reminders, device: device);
  if (seed) await h.seed(timetableOf('AP2024254_winter_2024-25'));
  await h.pump(tester, size: tall);
  await tapAndSettle(tester, tab('Settings'));
  return h;
}

void main() {
  group('reminder status says only what is known (U-04, U-15)', () {
    testWidgets('with the no-op service: none scheduled, both permissions missing, never "on time"', (tester) async {
      final h = Harness(reminders: const NoopReminderService());
      await h.seed(timetableOf('AP2024254_winter_2024-25'));
      await h.pump(tester, size: tall);
      await tapAndSettle(tester, tab('Settings'));
      expect(find.text('No reminders are scheduled right now.'), findsOneWidget);
      expect(factValue('Notifications', 'blocked'), findsOneWidget);
      expect(factValue('Alarms & reminders', 'not allowed'), findsOneWidget);
      expect(factValue('Last updated', 'not yet'), findsOneWidget);
      expect(find.text('Scheduled:'), findsNothing); // 0 of 0 is not a count worth showing
      expect(find.text('On, on time'), findsNothing);
      expect(find.textContaining('Reminders are on time'), findsNothing);
    });

    testWidgets('nothing imported: says so and leads to Import', (tester) async {
      await openSettings(tester, seed: false);
      expect(find.text('Nothing to remind about yet. Import a timetable.'), findsOneWidget);
      await tapAndSettle(tester, find.widgetWithText(OutlinedButton, 'Import timetable'));
      expect(find.text('Copy the page'), findsOneWidget);
    });

    testWidgets('all allowed: "scheduled", the count, what was synced, and not tested yet', (tester) async {
      await openSettings(tester,
          reminders: FakeReminderService(report: report(lastSync: DateTime.utc(2026, 12, 17, 8, 50))));
      expect(find.text('Reminders are scheduled.'), findsOneWidget);
      expect(factValue('Scheduled', '18 of 18 reminders'), findsOneWidget);
      expect(factValue('Notifications', 'allowed'), findsOneWidget);
      expect(factValue('Alarms & reminders', 'allowed'), findsOneWidget);
      expect(factValue('Last updated', 'Thursday 17 December 2026, 14:20'), findsOneWidget); // 08:50 UTC = 14:20 IST
      expect(find.text('For Winter Semester 2024-25, 10 minutes before each class'), findsOneWidget);
      expect(find.text('Not tested yet. A test shows whether reminders reach you on this phone.'), findsOneWidget);
      expect(find.text('Allow notifications'), findsNothing);
      expect(find.text('Allow on-time reminders'), findsNothing);
    });

    testWidgets('fewer pending than expected is reported as missing, with both numbers', (tester) async {
      await openSettings(tester, reminders: FakeReminderService(report: report(pending: 12)));
      expect(find.text('Some reminders are missing.'), findsOneWidget);
      expect(factValue('Scheduled', '12 of 18 reminders'), findsOneWidget);
    });
  });

  group('permissions from Settings (U-01)', () {
    testWidgets('exact alarms denied: "may be late", then Allow on-time reminders asks and re-checks',
        (tester) async {
      final reminders = FakeReminderService(report: report(exact: false));
      await openSettings(tester, reminders: reminders);
      expect(find.text('Reminders may be late.'), findsOneWidget);
      expect(factValue('Alarms & reminders', 'not allowed'), findsOneWidget);
      final syncsBefore = reminders.syncs.length;

      await tapAndSettle(tester, find.text('Allow on-time reminders'));
      expect(reminders.exactAlarmRequests, 1);
      expect(reminders.syncs.length, syncsBefore + 1); // re-synced right after, not only on resume
      expect(factValue('Alarms & reminders', 'allowed'), findsOneWidget);
      expect(find.text('Reminders are scheduled.'), findsOneWidget);
      expect(find.text('Allow on-time reminders'), findsNothing);
    });

    testWidgets('notifications granted: blocked → allowed', (tester) async {
      final reminders = FakeReminderService(report: report(notifications: false));
      await openSettings(tester, reminders: reminders);
      expect(find.text('Reminders can\'t appear: notifications are blocked.'), findsOneWidget);
      await tapAndSettle(tester, find.text('Allow notifications'));
      expect(reminders.notificationRequests, 1);
      expect(factValue('Notifications', 'allowed'), findsOneWidget);
    });

    testWidgets('notifications refused (no prompt any more): explains and opens Android\'s settings',
        (tester) async {
      final reminders = FakeReminderService(report: report(notifications: false), grantNotifications: false);
      final device = FakeDevice();
      await openSettings(tester, reminders: reminders, device: device);
      await tapAndSettle(tester, find.text('Allow notifications'));
      expect(reminders.notificationRequests, 1);
      expect(factValue('Notifications', 'blocked'), findsOneWidget);
      expect(find.textContaining('If Android did not show a question, it has stopped asking'), findsOneWidget);

      await tapAndSettle(tester, find.text('Open notification settings'));
      expect(device.notificationSettingsOpened, 1);
      expect(find.textContaining('could not be opened from here'), findsNothing);

      device.opens = false;
      await tapAndSettle(tester, find.text('Open notification settings'));
      expect(find.text('Android\'s settings could not be opened from here. Open Settings, then Apps, '
          'find this app and turn on Notifications.'), findsOneWidget);
    });
  });

  group('test reminder (U-04)', () {
    testWidgets('send, then "I got it" is stored and dated; never "on time"', (tester) async {
      final reminders = FakeReminderService(report: report());
      final h = await openSettings(tester, reminders: reminders);
      await tapAndSettle(tester, find.text('Send a test reminder'));
      expect(reminders.testReminders, [const Duration(minutes: 2)]);
      expect(
          find.text('Sent. It should appear at about 14:22 campus time. You can use other apps while you wait.'),
          findsOneWidget);
      expect(find.textContaining('swipe'), findsNothing);
      expect((await ReminderSettingsStore(h.store).loadSetup()).testSentAt, thu1420.toUtc());

      await tapAndSettle(tester, find.text('I got it'));
      expect(find.text('Test reminder received on Thursday 17 December 2026.'), findsOneWidget);
      expect(find.text('Send another test reminder'), findsOneWidget);
      final stored = await ReminderSettingsStore(h.store).loadSetup();
      expect((stored.testReceivedAt, stored.testSentAt), (thu1420.toUtc(), null));
      expect(find.textContaining('on time.'), findsNothing);
    });

    testWidgets('"It didn\'t come" clears any earlier "received" and points to the battery steps', (tester) async {
      final h = Harness(
        reminders: FakeReminderService(report: report()),
        stored: {
          ReminderSettingsStore.setupKey:
              '{"offered":true,"testReceivedAt":"2026-12-01T05:00:00.000Z","testSentAt":"2026-12-17T08:49:00.000Z"}',
        },
      );
      await h.seed(timetableOf('AP2024254_winter_2024-25'));
      await h.pump(tester, size: tall);
      await tapAndSettle(tester, tab('Settings'));
      // A test is waiting for an answer: 08:49 UTC + 2 min = 14:21 IST.
      expect(find.textContaining('at about 14:21 campus time'), findsOneWidget);
      await tapAndSettle(tester, find.text('It didn\'t come'));
      expect(find.text('The test reminder did not reach you. Check the battery steps below, then send another.'),
          findsOneWidget);
      expect(find.textContaining('Test reminder received'), findsNothing);
      expect((await ReminderSettingsStore(h.store).loadSetup()).testReceivedAt, isNull);
    });

    testWidgets('a test sent long ago asks in the past tense, with its date', (tester) async {
      final h = Harness(
        reminders: FakeReminderService(report: report()),
        stored: {ReminderSettingsStore.setupKey: '{"offered":true,"testSentAt":"2026-12-16T03:30:00.000Z"}'},
      );
      await h.seed(timetableOf('AP2024254_winter_2024-25'));
      await h.pump(tester, size: tall);
      await tapAndSettle(tester, tab('Settings'));
      // 03:30 UTC + 2 min = 09:02 IST on Wednesday 16 December; the clock is Thursday 14:20.
      expect(find.text('A test reminder was due at about 09:02 on Wednesday 16 December. Did it appear?'),
          findsOneWidget);
      expect(find.textContaining('It should appear'), findsNothing);
    });

    testWidgets('with notifications blocked the test is off, with the reason beside it', (tester) async {
      final reminders = FakeReminderService(report: report(notifications: false));
      await openSettings(tester, reminders: reminders);
      final send = find.widgetWithText(OutlinedButton, 'Send a test reminder');
      await scrollToFind(tester, send);
      expect(tester.widget<OutlinedButton>(send).onPressed, isNull);
      expect(find.text('Allow notifications first; a test can\'t appear while they are blocked.'), findsOneWidget);
    });

    testWidgets('a refused test says so in plain words, no exception text', (tester) async {
      final reminders = FakeReminderService(report: report(), failTest: true);
      await openSettings(tester, reminders: reminders);
      await tapAndSettle(tester, find.text('Send a test reminder'));
      await scrollToFind(tester, find.textContaining('The test reminder could not be set.'));
      expect(find.text('The test reminder could not be set. Check that notifications are allowed, then try again.'),
          findsOneWidget);
      expect(find.textContaining('plugin said no'), findsNothing);
      expect(find.textContaining('StateError'), findsNothing);
    });
  });

  group('battery and phone maker', () {
    testWidgets('a known maker gets its own steps page; the battery list opens', (tester) async {
      final device = FakeDevice()
        ..manufacturer = 'samsung'
        ..batteryUnrestricted = false;
      await openSettings(tester, device: device);
      expect(factValue('Battery optimisation for this app', 'on'), findsOneWidget);
      // Force-stop removes every alarm (measured on the S23 Ultra); said once, plainly.
      expect(
          find.text('If you close this app with "Force stop" or a cleaner app, reminders stop until you open it '
              'again.'),
          findsOneWidget);
      await tapAndSettle(tester, find.text('Open battery settings'));
      expect(device.batterySettingsOpened, 1);
      await tapAndSettle(tester, find.text('Steps for Samsung phones'));
      expect(device.webPages, [Uri.parse('https://dontkillmyapp.com/samsung')]);
    });

    testWidgets('an unknown maker gets the general page; nothing is guessed', (tester) async {
      final device = FakeDevice()..manufacturer = 'Fairphone';
      await openSettings(tester, device: device);
      expect(find.text('Battery optimisation for this app:'), findsNothing); // unknown: not shown
      await tapAndSettle(tester, find.text('Steps for your phone'));
      expect(device.webPages, [Uri.parse('https://dontkillmyapp.com/')]);
      device.opens = false;
      await tapAndSettle(tester, find.text('Open battery settings'));
      expect(find.textContaining('battery settings could not be opened from here'), findsOneWidget);
    });
  });

  testWidgets('switching reminders off is stored and passed to the service', (tester) async {
    final reminders = FakeReminderService();
    final h = await openSettings(tester, reminders: reminders);
    await tapAndSettle(tester, find.byType(Switch));
    expect(reminders.syncs.last.$2.enabled, isFalse);
    expect(reminders.syncs.last.$1.sessions, isNotEmpty);
    expect((await ReminderSettingsStore(h.store).load()).enabled, isFalse);
    expect(find.text('Off. You switched reminders off.'), findsOneWidget);

    await tapAndSettle(tester, find.byType(Switch));
    await tapAndSettle(tester, find.text('10 minutes before'));
    await tapAndSettle(tester, find.text('15 minutes before').last);
    expect(reminders.syncs.last.$2, const ReminderSettings(enabled: true, leadMinutes: 15));
    expect((await ReminderSettingsStore(h.store).load()).leadMinutes, 15);
  });

  testWidgets('delete saved timetable: asks first, cancels reminders, then removes it', (tester) async {
    final reminders = FakeReminderService();
    final h = await openSettings(tester, reminders: reminders);

    await tapAndSettle(tester, find.text('Delete saved timetable'));
    await tapAndSettle(tester, find.text('Keep it'));
    expect(h.store.values.containsKey(TimetableRepository.storageKey), isTrue);
    expect(reminders.cancelAllCalls, 0);

    await tapAndSettle(tester, find.text('Delete saved timetable'));
    await tapAndSettle(tester, find.text('Delete'));
    expect(reminders.cancelAllCalls, 1);
    expect(h.store.values.containsKey(TimetableRepository.storageKey), isFalse);
    expect(reminders.syncs.last.$1.sessions, isEmpty);
    expect(find.text('Nothing saved'), findsOneWidget);
    expect(find.text('Nothing to remind about yet. Import a timetable.'), findsOneWidget);
    await tapAndSettle(tester, tab('Today'));
    expect(find.text('No timetable yet'), findsOneWidget);
  });
}
