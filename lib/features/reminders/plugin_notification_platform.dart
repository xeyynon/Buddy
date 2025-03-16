// The only file that talks to flutter_local_notifications (MD/rules.md R-2).
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'notification_platform.dart';

/// Small icon for reminders. Kept from R8 shrinking by res/raw/keep.xml.
const reminderIcon = '@mipmap/ic_launcher';

/// Android channel for class reminders.
const reminderChannelId = 'class_reminders';
const reminderChannelName = 'Class reminders';

/// Exact when allowed; otherwise inexact (Android may delay up to ~1 hour).
/// Both fire while the phone is idle (Doze).
AndroidScheduleMode scheduleModeFor({required bool exact}) =>
    exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle;

/// Weekly repeats match weekday and time (never a daily repeat: bug B-01).
DateTimeComponents? repeatFor({required bool weekly}) => weekly ? DateTimeComponents.dayOfWeekAndTime : null;

class PluginNotificationPlatform implements NotificationPlatform {
  PluginNotificationPlatform([FlutterLocalNotificationsPlugin? plugin])
      : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      reminderChannelId,
      reminderChannelName,
      channelDescription: 'A reminder before each class starts',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      icon: reminderIcon,
    ),
  );

  @override
  Future<void> initialize() async {
    await _plugin.initialize(settings: const InitializationSettings(android: AndroidInitializationSettings(reminderIcon)));
  }

  @override
  Future<bool> notificationsAllowed() async => await _android?.areNotificationsEnabled() ?? false;

  @override
  Future<bool> exactAlarmsAllowed() async => await _android?.canScheduleExactNotifications() ?? false;

  @override
  Future<bool> requestNotifications() async =>
      await _android?.requestNotificationsPermission() ?? await notificationsAllowed();

  @override
  Future<bool> requestExactAlarms() async =>
      await _android?.requestExactAlarmsPermission() ?? await exactAlarmsAllowed();

  @override
  Future<void> schedule({
    required int id,
    required tz.TZDateTime at,
    required bool weekly,
    required bool exact,
    required String title,
    required String body,
  }) async {
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: at,
        notificationDetails: _details,
        androidScheduleMode: scheduleModeFor(exact: exact),
        title: title,
        body: body,
        matchDateTimeComponents: repeatFor(weekly: weekly),
      );
    } on PlatformException catch (e) {
      if (e.code == 'exact_alarms_not_permitted') throw const ExactAlarmsDenied();
      rethrow;
    } on ArgumentError catch (e) {
      // The plugin's own "Must be a date in the future" check, by its clock.
      if (!weekly && e.name == 'scheduledDate') throw const ReminderInPast();
      rethrow;
    }
  }

  @override
  Future<Set<int>> pendingIds() async => {for (final p in await _plugin.pendingNotificationRequests()) p.id};

  @override
  Future<void> cancelAllPending() => _plugin.cancelAllPendingNotifications();
}
