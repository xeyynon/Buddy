// The real start-up order (main.dart): the app is shown first, then
// AppState.start() loads settings and the timetable.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';

import '../support/app_harness.dart';
import '../support/import_helpers.dart';

double loaderOpacity(WidgetTester tester) => tester
    .widget<AnimatedOpacity>(find.ancestor(
        of: find.text('Loading your timetable'), matching: find.byType(AnimatedOpacity)))
    .opacity;

void main() {
  testWidgets('loader waits 180 ms, then content and saved settings appear after start', (tester) async {
    final h = Harness(stored: {
      ReminderSettingsStore.storageKey: jsonEncode({'enabled': false, 'leadMinutes': 15}),
    });
    await h.seed(timetableOf('AP2024254_winter_2024-25'));
    await h.pump(tester, startFirst: false, size: const Size(390, 1400));

    // Quick loads never flash a spinner (UI-64).
    await tester.pump(const Duration(milliseconds: 100));
    expect(loaderOpacity(tester), 0);
    await tester.pump(const Duration(milliseconds: 100));
    expect(loaderOpacity(tester), 1);

    await h.state.start();
    await settle(tester);
    expect(find.text('Loading your timetable'), findsNothing);
    expect(find.text('306-AB-2'), findsOneWidget);

    await tapAndSettle(tester, tab('Settings'));
    expect(find.text('15 minutes before'), findsOneWidget);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    expect(find.text('Off. You switched reminders off.'), findsOneWidget);
  });
}
