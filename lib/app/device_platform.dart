import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

/// The phone features Settings uses for reminder reliability, as plain
/// functions so widget tests can replace each one. The Android side is the
/// `fasd/device` channel in MainActivity.kt; no extra package.
class DevicePlatform {
  const DevicePlatform({
    this.manufacturer = _manufacturer,
    this.batteryUnrestricted = _batteryUnrestricted,
    this.openBatterySettings = _openBatterySettings,
    this.openNotificationSettings = _openNotificationSettings,
    this.openWebPage = _openWebPage,
  });

  /// Android's Build.MANUFACTURER, or null if it could not be read.
  final Future<String?> Function() manufacturer;

  /// True when Android does not limit this app's battery use; null if unknown.
  final Future<bool?> Function() batteryUnrestricted;

  /// Opens Android's battery-optimisation list (not the one-app request
  /// dialog, which Play restricts). False if no screen could open.
  final Future<bool> Function() openBatterySettings;

  /// Opens this app's notification settings. False if no screen could open.
  final Future<bool> Function() openNotificationSettings;

  /// Opens a web page in the phone's browser. False if it could not.
  final Future<bool> Function(Uri page) openWebPage;
}

const _channel = MethodChannel('fasd/device');

/// Null when the channel is missing (not Android, or tests) or fails.
Future<T?> _call<T>(String method) async {
  try {
    return await _channel.invokeMethod<T>(method);
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

Future<String?> _manufacturer() => _call<String>('manufacturer');

Future<bool?> _batteryUnrestricted() => _call<bool>('batteryUnrestricted');

Future<bool> _openBatterySettings() async => await _call<bool>('openBatterySettings') ?? false;

Future<bool> _openNotificationSettings() async => await _call<bool>('openNotificationSettings') ?? false;

Future<bool> _openWebPage(Uri page) async {
  try {
    return await launchUrl(page, mode: LaunchMode.externalApplication);
  } on PlatformException {
    return false;
  }
}
