import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

class NextClassPage extends StatefulWidget {
  const NextClassPage({super.key});

  @override
  _NextClassPageState createState() => _NextClassPageState();
}

class _NextClassPageState extends State<NextClassPage> {
  Map<String, dynamic>? _timetableData;
  String _day = "";
  String _time = "";
  List<Map<String, String>> _upcomingClasses = [];
  Timer? _timer;
  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    _initializeNotifications();
    _loadTimetable();
    _updateTime();
    _timer =
        Timer.periodic(const Duration(minutes: 1), (timer) => _updateTime());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _initializeNotifications() async {
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('Asia/Kolkata')); // Set timezone

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings('@mipmap/ic_launcher');

    const InitializationSettings initializationSettings =
        InitializationSettings(android: initializationSettingsAndroid);

    await _notificationsPlugin.initialize(settings: initializationSettings);
  }

  Future<void> _loadTimetable() async {
    try {
      final String jsonString =
          await rootBundle.loadString('assets/files/final_timetables4.json');
      final Map<String, dynamic> jsonData = json.decode(jsonString);

      if (mounted) {
        setState(() {
          _timetableData = jsonData;
          _updateUpcomingClasses();
        });

        // ✅ Debugging: Check if lab slots are present
        debugPrint("Timetable Loaded Successfully");
        debugPrint("Sample Data: ${jsonData.keys.take(10).toList()}");
      }
    } catch (e) {
      debugPrint("Error loading timetable: $e");
    }
  }

  void _updateTime() {
    if (!mounted) return;
    final now = DateTime.now();
    final weekdays = [
      "Monday",
      "Tuesday",
      "Wednesday",
      "Thursday",
      "Friday",
      "Saturday",
      "Sunday"
    ];
    setState(() {
      _day = weekdays[now.weekday - 1];
      _time = DateFormat('HH:mm').format(now);
    });
    _updateUpcomingClasses();
  }

  void _updateUpcomingClasses() {
    if (_timetableData == null || !_timetableData!.containsKey(_day)) return;

    List<Map<String, String>> upcoming = [];

    // ✅ Fetch both Theory and Lab schedules
    final todayTheory = _timetableData![_day]["Theory"] ?? {};
    final todayLab = _timetableData![_day]["Lab"] ?? {};

    // ✅ Process Theory Slots
    todayTheory.forEach((slot, details) {
      if (details["subject"] != "Free" &&
          details["time"].isNotEmpty &&
          details["time"][0].compareTo(_time) > 0) {
        upcoming.add({
          "slot": slot,
          "subject": details["subject"],
          "location": details["location"],
          "time": "${details["time"][0]} - ${details["time"][1]}"
        });

        _scheduleNotification(
            details["time"][0], details["subject"], details["location"]);
      }
    });

    // ✅ Process Lab Slots
    todayLab.forEach((slot, details) {
      if (details["subject"] != "Free" &&
          details["time"].isNotEmpty &&
          details["time"][0].compareTo(_time) > 0) {
        upcoming.add({
          "slot": slot,
          "subject": details["subject"],
          "location": details["location"],
          "time": "${details["time"][0]} - ${details["time"][1]}"
        });

        _scheduleNotification(
            details["time"][0], details["subject"], details["location"]);
      }
    });

    // ✅ Sort by time (Theory + Lab)
    upcoming.sort((a, b) => a["time"]!.compareTo(b["time"]!));

    // ✅ Debugging: Print upcoming classes to verify Lab slots
    debugPrint("Upcoming Classes: $upcoming");

    if (mounted) {
      setState(() => _upcomingClasses = upcoming);
    }
  }

  void _scheduleNotification(
      String classStartTime, String subject, String location) {
    final now = DateTime.now();
    final classTime = DateFormat('HH:mm').parse(classStartTime);
    final classDateTime = DateTime(
        now.year, now.month, now.day, classTime.hour, classTime.minute);

    final notificationTime =
        classDateTime.subtract(const Duration(minutes: 10));

    // ✅ Ensure the notification is in the future
    if (notificationTime.isAfter(now)) {
      debugPrint(
          "🔔 Scheduling notification for $subject at $notificationTime");

      // Chunk 1: only ported to the v23 API. The scheduling bugs B-01..B-03
      // (daily repeat, colliding IDs, widget-driven scheduling) are fixed in chunk 8.
      _notificationsPlugin.zonedSchedule(
        id: classDateTime.millisecondsSinceEpoch % 100000,
        title: "Upcoming Class Reminder",
        body: "Your class \"$subject\" starts at $classStartTime in $location.",
        scheduledDate: tz.TZDateTime.from(notificationTime, tz.local),
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails(
            'class_reminder',
            'Class Notifications',
            importance: Importance.high,
            priority: Priority.high,
          ),
        ),
        matchDateTimeComponents:
            DateTimeComponents.time, // Ensures daily matching
        androidScheduleMode:
            AndroidScheduleMode.exactAllowWhileIdle, // Exact timing
      );
    } else {
      debugPrint("⏳ Skipped scheduling for past time: $notificationTime");
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _timetableData == null
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    "Today: $_day",
                    style: const TextStyle(
                        fontSize: 22, fontWeight: FontWeight.bold),
                  ),
                  ElevatedButton(
                    onPressed: () {
                      DateTime now = DateTime.now();
                      DateTime testTime = now.add(Duration(minutes: 1));
                      String formattedTestTime =
                          DateFormat('HH:mm').format(testTime);
                      _scheduleNotification(
                          formattedTestTime, "Manual Test", "Room 101");
                      debugPrint(
                          "🚀 Manually triggered notification for $formattedTestTime");
                    },
                    child: Text("Send Test Notification"),
                  ),
                  const SizedBox(height: 16),
                  _upcomingClasses.isEmpty
                      ? const Center(
                          child: Text("No more classes today!",
                              style: TextStyle(fontSize: 16)))
                      : Expanded(
                          child: ListView.builder(
                            itemCount: _upcomingClasses.length,
                            itemBuilder: (context, index) {
                              var classData = _upcomingClasses[index];
                              return Card(
                                elevation: 4,
                                shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10)),
                                child: ListTile(
                                  title: Text(
                                    "Slot: ${classData["slot"]}",
                                    style: const TextStyle(
                                        fontWeight: FontWeight.bold),
                                  ),
                                  subtitle: Text(
                                    "${classData["subject"]}\nTime: ${classData["time"]}\nLocation: ${classData["location"]}",
                                    style: const TextStyle(fontSize: 14),
                                  ),
                                  isThreeLine: true,
                                ),
                              );
                            },
                          ),
                        ),
                ],
              ),
            ),
    );
  }
}
