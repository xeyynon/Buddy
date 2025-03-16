// Source-reading guards for the Android side of reminders (bugs B-01, B-05,
// B-06, B-07) and project rule R-2.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/reminders/plugin_notification_platform.dart';

void main() {
  final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();

  test('B-05: plugin receivers use the real class names, no ".receivers." package', () {
    expect(manifest, isNot(contains('flutterlocalnotifications.receivers.')));
    expect(manifest, contains('android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"'));
  });

  test('B-06: boot receiver re-arms reminders after reboot and app update', () {
    final boot = RegExp(
            r'<receiver[^>]*com\.dexterous\.flutterlocalnotifications\.ScheduledNotificationBootReceiver[^>]*>(.*?)</receiver>',
            dotAll: true)
        .firstMatch(manifest);
    expect(boot, isNotNull, reason: 'ScheduledNotificationBootReceiver missing');
    for (final action in [
      'android.intent.action.BOOT_COMPLETED',
      'android.intent.action.MY_PACKAGE_REPLACED',
      'android.intent.action.QUICKBOOT_POWERON',
      'com.htc.intent.action.QUICKBOOT_POWERON',
    ]) {
      expect(boot!.group(1), contains('<action android:name="$action"'), reason: action);
    }
  });

  test('B-07 / DEC-020: Play-safe permissions only', () {
    for (final p in ['RECEIVE_BOOT_COMPLETED', 'POST_NOTIFICATIONS', 'SCHEDULE_EXACT_ALARM']) {
      expect(manifest, contains('<uses-permission android:name="android.permission.$p"/>'), reason: p);
    }
    expect(manifest, isNot(contains('USE_EXACT_ALARM')));
    expect(manifest, isNot(contains('FOREGROUND_SERVICE')));
  });

  test('keep.xml keeps exactly the icon the reminders use', () {
    final keep = File('android/app/src/main/res/raw/keep.xml');
    expect(keep.existsSync(), isTrue);
    expect(reminderIcon, '@mipmap/ic_launcher');
    expect(keep.readAsStringSync(), contains('tools:keep="$reminderIcon"'));
  });

  List<String> dartFiles(String dir) => [
        for (final f in Directory(dir).listSync(recursive: true))
          if (f is File && f.path.endsWith('.dart')) f.path.replaceAll('\\', '/'),
      ];

  test('R-2: in the reminders feature only the plugin adapter names the plugin class', () {
    final hits = [
      for (final f in dartFiles('lib/features')) if (File(f).readAsStringSync().contains('FlutterLocalNotificationsPlugin')) f,
    ];
    expect(hits, ['lib/features/reminders/plugin_notification_platform.dart']);
  });

  test('B-01: no daily repeat in the reminders feature', () {
    final daily = RegExp(r'DateTimeComponents\.time\b');
    for (final f in dartFiles('lib/features/reminders')) {
      expect(daily.hasMatch(File(f).readAsStringSync()), isFalse, reason: f);
    }
  });
}
