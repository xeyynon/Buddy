// The waiting test reminder (id 1) survives every kind of reminder sync, also
// after the app was closed and opened again (a new process: the service has
// forgotten it, only `fasd.reminderSetup.testSentAt` is left). Once its time
// has passed, no sync brings it back.
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/reminders/local_reminder_service.dart';
import 'package:timetable/features/reminders/reminder_plan.dart';
import 'package:timetable/features/reminders/reminder_service.dart';
import 'package:timetable/features/schedule/weekly_schedule.dart';

import '../../support/app_harness.dart';
import '../../support/import_helpers.dart';
import 'fake_notification_platform.dart';

void main() {
  late DateTime clock;
  late FakeNotificationPlatform fake;

  setUp(() {
    clock = thu1420.toUtc(); // Thu 17 Dec 2026, 08:50 UTC = 14:20 IST
    fake = FakeNotificationPlatform(() => clock);
  });

  /// One run of the app: a fresh AppState and a fresh service (nothing kept in
  /// memory) over the same notification system and the same stored data.
  Harness launch({Map<String, String>? stored}) =>
      Harness(stored: stored, clock: () => clock, reminders: LocalReminderService(fake, now: () => clock));

  Future<DateTime?> testAlarm() async => fake.pending[ReminderPlan.testId]?.at.toUtc();
  int classAlarms() => fake.pending.keys.where((id) => id != ReminderPlan.testId).length;

  Future<(Harness, DateTime)> sendTest() async {
    final h = launch();
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.state.start();
    expect(await h.state.sendTestReminder(), isTrue);
    final due = (await testAlarm())!;
    expect(due, DateTime.utc(2026, 12, 17, 8, 52));
    expect(fake.pending[ReminderPlan.testId]!.weekly, isFalse);
    return (h, due);
  }

  test('same run: settings change, resume, new timetable, pause → test still pending at the same time', () async {
    final (h, due) = await sendTest();
    final s = h.state;
    clock = clock.add(const Duration(seconds: 20));
    await s.updateSettings(const ReminderSettings(leadMinutes: 15));
    expect(await testAlarm(), due);
    await s.resumed();
    expect(await testAlarm(), due);
    await s.saveTimetable(timetableOf('AP2025264_winter_2025-26'));
    expect(await testAlarm(), due);
    await s.addPause(Pause(DateTime(2026, 12, 21), DateTime(2026, 12, 23)));
    expect(await testAlarm(), due);
    expect(classAlarms(), greaterThan(0));
  });

  test('closed and opened again within the 2 minutes: re-armed at the same time, then survives syncs', () async {
    final (first, due) = await sendTest();
    final classesBefore = classAlarms();
    expect(classesBefore, 19);

    clock = clock.add(const Duration(seconds: 40)); // swiped away, opened again
    final h = launch(stored: first.store.values);
    await h.state.start();
    expect(await testAlarm(), due);
    expect(classAlarms(), classesBefore);

    clock = clock.add(const Duration(seconds: 10));
    await h.state.updateSettings(const ReminderSettings(leadMinutes: 5));
    expect(await testAlarm(), due);
    await h.state.resumed();
    expect(await testAlarm(), due);
    await h.state.saveTimetable(timetableOf('AP2025264_winter_2025-26'));
    expect(await testAlarm(), due);
    expect(h.state.setup.testSentAt, isNotNull); // still waiting for the student's answer
  });

  test('after its time has passed, no sync (and no new launch) brings it back', () async {
    final (first, due) = await sendTest();
    clock = due.add(const Duration(seconds: 1));
    fake.fireDue(); // shown; the plugin drops a fired one-shot from its list
    expect(await testAlarm(), isNull);

    final s = first.state;
    await s.resumed();
    expect(await testAlarm(), isNull);
    await s.updateSettings(const ReminderSettings(leadMinutes: 15));
    expect(await testAlarm(), isNull);
    await s.saveTimetable(timetableOf('AP2025264_winter_2025-26'));
    expect(await testAlarm(), isNull);

    final h = launch(stored: first.store.values);
    await h.state.start();
    expect(await testAlarm(), isNull);
    expect(h.state.setup.testSentAt, isNotNull); // the question "Did it appear?" still stands
    expect(classAlarms(), greaterThan(0));
  });

  test('answered tests are not re-armed on the next launch', () async {
    final (first, _) = await sendTest();
    await first.state.confirmTestReceived();
    await fake.cancelAllPending(); // e.g. force-stopped: Android dropped every alarm
    final h = launch(stored: first.store.values);
    await h.state.start();
    expect(await testAlarm(), isNull);
    expect(classAlarms(), 19);
  });
}
