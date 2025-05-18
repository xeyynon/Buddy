package com.example.flutter_catalog

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// Hosts the app. The `fasd/device` channel serves Settings' reminder
/// reliability section (lib/app/device_platform.dart): the phone maker, whether
/// battery limits apply, and two Android settings screens. It never asks for
/// REQUEST_IGNORE_BATTERY_OPTIMIZATIONS (Play restricts it); it only opens the
/// list where the student can change it.
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fasd/device").setMethodCallHandler { call, result ->
            when (call.method) {
                "manufacturer" -> result.success(Build.MANUFACTURER)
                "batteryUnrestricted" -> {
                    val power = getSystemService(POWER_SERVICE) as? PowerManager
                    result.success(power?.isIgnoringBatteryOptimizations(packageName))
                }
                "openBatterySettings" -> result.success(
                    open(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)) ||
                        open(Intent(Settings.ACTION_SETTINGS))
                )
                "openNotificationSettings" -> {
                    val appNotifications = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                    } else {
                        null
                    }
                    val appDetails = Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.fromParts("package", packageName, null)
                    )
                    result.success((appNotifications != null && open(appNotifications)) || open(appDetails))
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun open(intent: Intent): Boolean = try {
        startActivity(intent)
        true
    } catch (e: ActivityNotFoundException) {
        false
    } catch (e: SecurityException) {
        false
    }
}
