import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/app/app.dart';

import '../support/app_harness.dart';

Offset titleTopLeftJustAfterPush(WidgetTester tester) => tester.getTopLeft(
    find.descendant(of: find.byType(AppBar), matching: find.text('Copy the page')));

void main() {
  testWidgets('reduced motion: a pushed page is in place on its first frame (UI-70)', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final h = Harness();
    await h.pump(tester);
    await tapAndSettle(tester, tab('Import'));
    await tester.tap(find.text('Copy the page'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final first = titleTopLeftJustAfterPush(tester);
    await settle(tester);
    expect(titleTopLeftJustAfterPush(tester), first);
    final theme = Theme.of(tester.element(find.byType(HomeShell, skipOffstage: false)));
    expect(theme.pageTransitionsTheme.builders[TargetPlatform.android].runtimeType.toString(), '_NoTransition');
  });

  testWidgets('normal motion: the page moves in (so the test above can fail)', (tester) async {
    final h = Harness();
    await h.pump(tester);
    await tapAndSettle(tester, tab('Import'));
    await tester.tap(find.text('Copy the page'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    final first = titleTopLeftJustAfterPush(tester);
    await settle(tester);
    expect(titleTopLeftJustAfterPush(tester), isNot(first));
  });
}
