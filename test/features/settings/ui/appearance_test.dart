import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/tokens.dart';
import 'package:timetable/features/settings/reminder_settings_store.dart';

import '../../../support/app_harness.dart';

Future<void> scrollToAppearance(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.text('Light or dark'), 200,
      scrollable: find.byType(Scrollable).last);
  await settle(tester);
}

void main() {
  testWidgets('pick a colour and dark: the theme changes, is saved, and comes back next time', (tester) async {
    final h = Harness();
    await h.pump(tester, theme: null);
    await tapAndSettle(tester, tab('Settings'));
    await scrollToAppearance(tester);

    for (final a in AppAccent.values) {
      expect(find.bySemanticsLabel('${a.label} colour'), findsOneWidget);
    }
    BuildContext ctx() => tester.element(find.text('Light or dark'));
    expect(Theme.of(ctx()).colorScheme.primary, AppColors.forAccent(AppAccent.ink, Brightness.light).accent);

    await tapAndSettle(tester, find.text('Teal'));
    expect(Theme.of(ctx()).colorScheme.primary, AppColors.forAccent(AppAccent.teal, Brightness.light).accent);
    // The chosen colour is marked by more than its colour (a check mark).
    expect(find.byIcon(Icons.check), findsWidgets);

    await tapAndSettle(tester, find.text('Dark'));
    expect(Theme.of(ctx()).brightness, Brightness.dark);
    expect(Theme.of(ctx()).colorScheme.primary, AppColors.forAccent(AppAccent.teal, Brightness.dark).accent);
    expect(h.store.values[ReminderSettingsStore.appearanceKey], '{"accent":"teal","mode":"dark"}');

    // Next start reads the choice before the first frame.
    final again = Harness(stored: Map.of(h.store.values));
    await again.pump(tester, theme: null);
    expect(again.state.accent, AppAccent.teal);
    expect(again.state.themeMode, ThemeMode.dark);
    expect(Theme.of(tester.element(find.byType(Scaffold).first)).brightness, Brightness.dark);
  });

  testWidgets('a damaged saved choice falls back to the default', (tester) async {
    final h = Harness(stored: {ReminderSettingsStore.appearanceKey: 'not json'});
    await h.pump(tester, theme: null);
    expect(h.state.accent, AppAccent.ink);
    expect(h.state.themeMode, ThemeMode.system);
  });
}
