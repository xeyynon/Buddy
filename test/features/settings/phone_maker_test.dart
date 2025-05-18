import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/core/storage/key_value_store.dart';
import 'package:timetable/features/settings/phone_maker.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';

void main() {
  test('Android\'s Build.MANUFACTURER values map to the maker\'s page (pages checked 2026-12-09)', () {
    const expected = {
      'Xiaomi': 'https://dontkillmyapp.com/xiaomi',
      'samsung': 'https://dontkillmyapp.com/samsung',
      'OnePlus': 'https://dontkillmyapp.com/oneplus',
      'OPPO': 'https://dontkillmyapp.com/oppo',
      'vivo': 'https://dontkillmyapp.com/vivo',
      'realme': 'https://dontkillmyapp.com/realme',
      'HUAWEI': 'https://dontkillmyapp.com/huawei',
      'Google': 'https://dontkillmyapp.com/google',
      'motorola': 'https://dontkillmyapp.com/motorola',
      ' Redmi ': 'https://dontkillmyapp.com/xiaomi',
    };
    for (final e in expected.entries) {
      expect(phoneMakerOf(e.key)?.stepsPage.toString(), e.value, reason: e.key);
    }
    expect(phoneMakerOf('samsung')!.name, 'Samsung');
  });

  test('an unknown or unread maker gives no maker (the general page is used)', () {
    for (final m in [null, '', 'Fairphone', 'Nothing', 'unknown']) {
      expect(phoneMakerOf(m), isNull, reason: '$m');
    }
    expect(dontKillMyAppHome.toString(), 'https://dontkillmyapp.com/');
  });

  test('set-up answers round-trip; damaged data reads as "not done"', () async {
    final kv = InMemoryKeyValueStore();
    final store = ReminderSettingsStore(kv);
    expect((await store.loadSetup()).offered, isFalse);
    await store.saveSetup(ReminderSetup(
        offered: true, testReceivedAt: DateTime.utc(2026, 12, 17, 8, 50)));
    expect(kv.values[ReminderSettingsStore.setupKey],
        '{"offered":true,"testReceivedAt":"2026-12-17T08:50:00.000Z"}');
    final back = await store.loadSetup();
    expect((back.offered, back.testSentAt, back.testReceivedAt), (true, null, DateTime.utc(2026, 12, 17, 8, 50)));

    for (final bad in ['{not json', '[]', '{"offered":"yes","testSentAt":5}']) {
      kv.values[ReminderSettingsStore.setupKey] = bad;
      final s = await store.loadSetup();
      expect((s.offered, s.testSentAt, s.testReceivedAt), (false, null, null), reason: bad);
    }
  });
}
