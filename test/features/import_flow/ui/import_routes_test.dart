import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/models/timetable.dart';

import '../../../support/app_harness.dart';
import '../../../support/grid_from_copy.dart';
import '../../../support/import_helpers.dart';

const winter2425 = 'AP2024254_winter_2024-25';

Future<void> openRoute(WidgetTester tester, Harness h, String route) async {
  await h.pump(tester);
  await tapAndSettle(tester, tab('Import'));
  await tapAndSettle(tester, find.text(route));
}

Future<void> comeBackToApp(WidgetTester tester) async {
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
  await tester.pump();
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
  tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
  await settle(tester);
}

void main() {
  group('B: copy the page', () {
    testWidgets('coming back to the app reads the clipboard by itself', (tester) async {
      final h = Harness();
      await openRoute(tester, h, 'Copy the page');
      expect(find.text('Long-press anywhere on the page, tap Select all, then Copy.'), findsOneWidget);

      // Away in Chrome: the student copies the page, then returns.
      h.clipboard = text(winter2425);
      await comeBackToApp(tester);
      expect(find.text('Review'), findsOneWidget);
      expect(find.text('22 periods read from copied VTOP page'), findsOneWidget);
    });

    testWidgets('returning with an empty clipboard stays quiet; Paste explains', (tester) async {
      final h = Harness();
      await openRoute(tester, h, 'Copy the page');
      await comeBackToApp(tester);
      expect(find.text('Couldn\'t read the timetable'), findsNothing);
      await tapAndSettle(tester, find.text('Paste copied page'));
      expect(find.text('The clipboard is empty. Copy the Time Table page first (steps below).'), findsOneWidget);
    });

    testWidgets('a copy without a timetable shows the importer\'s own words', (tester) async {
      final h = Harness(clipboard: 'Hello from WhatsApp');
      await openRoute(tester, h, 'Copy the page');
      await tapAndSettle(tester, find.text('Paste copied page'));
      final expected = importFromText('Hello from WhatsApp', layouts: seedLayouts) as ImportFailed;
      expect(find.text('Couldn\'t read the timetable'), findsOneWidget);
      expect(find.text(expected.message), findsOneWidget);
      expect(find.text('Review'), findsNothing);
    });

    testWidgets('if the browser cannot open, say where to go instead', (tester) async {
      final h = Harness()..browserOpens = false;
      await openRoute(tester, h, 'Copy the page');
      await tapAndSettle(tester, find.text('Open VTOP in your browser'));
      expect(find.text('Couldn\'t open the browser. Open your browser yourself and go to vtop.vitap.ac.in.'),
          findsOneWidget);
    });
  });

  group('C: VTOP in the app', () {
    testWidgets('page text from the in-app screen goes to review, marked as from the app', (tester) async {
      final h = Harness()..vtopText = text(winter2425);
      await openRoute(tester, h, 'Open VTOP in the app');
      await tapAndSettle(tester, find.text('Open VTOP'));
      expect(find.text('22 periods read from VTOP in the app'), findsOneWidget);
    });

    testWidgets('backing out of VTOP is a quiet no-op', (tester) async {
      final h = Harness();
      await openRoute(tester, h, 'Open VTOP in the app');
      await tapAndSettle(tester, find.text('Open VTOP'));
      expect(find.text('Review'), findsNothing);
      expect(find.text('Couldn\'t read the timetable'), findsNothing);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Open VTOP')).onPressed, isNotNull);
    });
  });

  group('A: screenshots', () {
    testWidgets('pick, list in order, remove one; Read is blocked until one is chosen', (tester) async {
      final h = Harness()..picked = ['/sdcard/Pictures/Screenshot_1.jpg', '/sdcard/Pictures/Screenshot_2.jpg'];
      await openRoute(tester, h, 'Screenshots');
      expect(find.text('Choose at least one screenshot to read.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Read screenshots')).onPressed,
          isNull);

      await tapAndSettle(tester, find.text('Choose screenshots'));
      // Numbered in the picked order, not by the picker's temporary file names (O-06).
      expect(find.text('Screenshot 1'), findsOneWidget);
      expect(find.text('Screenshot 2'), findsOneWidget);
      expect(find.textContaining('.jpg'), findsNothing);
      expect(tester.getTopLeft(find.text('Screenshot 1')).dy, lessThan(tester.getTopLeft(find.text('Screenshot 2')).dy));

      await tapAndSettle(tester, find.byTooltip('Remove screenshot 1'));
      expect(find.text('Screenshot 2'), findsNothing);
      expect(find.text('Screenshot 1'), findsOneWidget);
    });

    testWidgets('while reading: progress in words, buttons locked; then review', (tester) async {
      final draft = (importFromText(text(winter2425), layouts: seedLayouts, source: ImportSource.screenshots)
              as ImportReady)
          .draft;
      final reader = SlowScreenshotImporter();
      final h = Harness(screenshots: reader)..picked = ['/a/1.png', '/a/2.png'];
      await openRoute(tester, h, 'Screenshots');
      await tapAndSettle(tester, find.text('Choose screenshots'));
      await tapAndSettle(tester, find.text('Read screenshots'));
      expect(find.text('Reading 2 screenshots…'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Reading…')).onPressed, isNull);
      expect(tester.widget<OutlinedButton>(find.byType(OutlinedButton)).onPressed, isNull);
      reader.finish(ImportReady(draft));
      await settle(tester);
      expect(find.text('22 periods read from screenshots'), findsOneWidget);
    });

    testWidgets('with reading not built in, the importer\'s message is shown', (tester) async {
      final h = Harness()..picked = ['/sdcard/Pictures/Screenshot_1.jpg'];
      await openRoute(tester, h, 'Screenshots');
      await tapAndSettle(tester, find.text('Choose screenshots'));
      await tapAndSettle(tester, find.text('Read screenshots'));
      expect(find.text('Couldn\'t read the screenshots'), findsOneWidget);
      expect(
          find.text('Reading screenshots is not available in this version yet. Use "Copy the page" instead.'),
          findsOneWidget);
    });

    testWidgets('a successful read goes to the same review screen, paths in order', (tester) async {
      final draft = (importFromText(text(winter2425), layouts: seedLayouts, source: ImportSource.screenshots)
              as ImportReady)
          .draft;
      final reader = FakeScreenshotImporter(ImportReady(draft));
      final h = Harness(screenshots: reader)..picked = ['/a/1.png', '/a/2.png', '/a/3.png'];
      await openRoute(tester, h, 'Screenshots');
      await tapAndSettle(tester, find.text('Choose screenshots'));
      await tapAndSettle(tester, find.text('Read screenshots'));
      expect(reader.calls.single, ['/a/1.png', '/a/2.png', '/a/3.png']);
      expect(find.text('22 periods read from screenshots'), findsOneWidget);
    });
  });

  testWidgets('with a timetable saved, Import says a new one replaces it', (tester) async {
    final h = Harness();
    await h.seed(timetableOf(winter2425));
    await h.pump(tester);
    await tapAndSettle(tester, tab('Import'));
    expect(find.text('Saving a new import replaces Winter Semester 2024-25.'), findsOneWidget);
  });
}
