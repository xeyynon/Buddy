import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/vtop/vtop_import_screen.dart';
import 'package:timetable/features/vtop/vtop_page.dart';
import 'package:webview_flutter_platform_interface/webview_flutter_platform_interface.dart';

import 'fake_webview_platform.dart';

String pageText(String folder) => File('test/fixtures/vtop/$folder/page_text.txt').readAsStringSync();

/// What probeJs returns for a page (before Android's JSON quoting, which the
/// fake adds).
String probe({
  String path = '/vtop/content',
  bool grid = false,
  bool semester = false,
  bool menu = false,
  String? text,
  String host = 'vtop.vitap.ac.in',
}) =>
    jsonEncode({
      'host': host,
      'path': path,
      'secure': true,
      'grid': grid,
      'semester': semester,
      'menu': menu,
      'text': text,
    });

void main() {
  late FakeWebViewPlatform platform;
  final grid = pageText('AP2024254_winter_2024-25');
  final noGrid = pageText('AP2026275_winter_2026-27');

  setUp(() {
    platform = FakeWebViewPlatform();
    WebViewPlatform.instance = platform;
  });

  /// Pushes the screen from a host page; returns a getter for the pop result.
  Future<({bool popped, String? result}) Function()> openScreen(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    ThemeMode themeMode = ThemeMode.light,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var popped = false;
    String? result;
    await tester.pumpWidget(MaterialApp(
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      themeMode: themeMode,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await VtopImportScreen.open(context);
                popped = true;
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump(); // push
    await tester.pump(const Duration(milliseconds: 400)); // route animation
    return () => (popped: popped, result: result);
  }

  /// Lets the screen's 1-second page check run and the UI rebuild.
  Future<void> nextCheck(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  final importFinder = find.byKey(const ValueKey('vtop-import'));
  FilledButton importButton(WidgetTester tester) => tester.widget<FilledButton>(importFinder);
  String importLabel(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: importFinder, matching: find.byType(Text))).data!;

  testWidgets('opens VTOP logged out: session cleared first, then the VTOP start page', (tester) async {
    await openScreen(tester);
    expect(platform.log, [
      'clearCookies',
      'clearCache',
      'clearLocalStorage',
      'setJavaScriptMode unrestricted',
      'setNavigationDelegate',
      'loadRequest https://vtop.vitap.ac.in/vtop/content',
    ]);
    expect(find.text('Log in yourself. The app reads only the Time Table page, never your password, '
        'and logs you out of VTOP here when you leave.'), findsOneWidget);
    expect(find.text('Opening VTOP…'), findsOneWidget);
    // One name for this route everywhere (U-16).
    expect(find.widgetWithText(AppBar, 'Open VTOP in the app'), findsOneWidget);
    expect(find.text('Import from VTOP'), findsNothing);
    expect(importButton(tester).onPressed, isNull);
  });

  testWidgets('login page: told to log in, Import and Go to Time Table off', (tester) async {
    await openScreen(tester);
    platform.onScript = (_) => probe(path: '/vtop/login');
    await nextCheck(tester);
    expect(find.text('Log in with your own VTOP account, then open Time Table under Academics.'), findsOneWidget);
    // The password promise is said once on the screen, not again in the login status (U-16).
    expect(find.textContaining('password'), findsOneWidget);
    expect(importButton(tester).onPressed, isNull);
    expect(importLabel(tester), 'Open your Time Table to import');
    expect(find.text('Go to Time Table'), findsNothing);
  });

  testWidgets('Time Table grid showing: Import pops with the exact page text, after logging out', (tester) async {
    final state = await openScreen(tester);
    platform.onScript = (_) => probe(grid: true, semester: true, menu: true, text: grid);
    await nextCheck(tester);
    expect(
        find.text('Timetable found: 22 class periods, TUE to SAT. '
            'Import it to check everything before it is saved.'),
        findsOneWidget);
    expect(importButton(tester).onPressed, isNotNull);

    platform.log.clear();
    await tester.tap(find.text('Import this timetable'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state().popped, isTrue);
    expect(state().result, grid);
    expect(platform.log, ['clearCookies', 'clearCache', 'clearLocalStorage']);
  });

  testWidgets('semester changed to one without a grid before the tap: no pop, says why', (tester) async {
    final state = await openScreen(tester);
    platform.onScript = (_) => probe(grid: true, semester: true, menu: true, text: grid);
    await nextCheck(tester);
    expect(importButton(tester).onPressed, isNotNull);

    platform.onScript = (_) => probe(semester: true, menu: true, text: noGrid);
    await tester.tap(find.text('Import this timetable'));
    await tester.pump();
    await tester.pump();
    expect(state().popped, isFalse);
    expect(find.textContaining('VTOP shows no class timetable for this semester'), findsOneWidget);
    expect(importButton(tester).onPressed, isNull);
    expect(platform.log.where((l) => l == 'clearCookies').length, 1, reason: 'only the clear on opening');
  });

  testWidgets('after a refused Import, page checks keep running (grid comes back → Import on again)', (tester) async {
    await openScreen(tester);
    platform.onScript = (_) => probe(grid: true, semester: true, menu: true, text: grid);
    await nextCheck(tester);
    expect(importButton(tester).onPressed, isNotNull);

    // The Import read is slow; a page-check tick falls inside it.
    final hold = platform.hold = Completer<void>();
    await tester.tap(find.text('Import this timetable'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    platform.onScript = (_) => probe(semester: true, menu: true, text: noGrid);
    platform.hold = null;
    hold.complete();
    await tester.pump();
    await tester.pump();
    expect(importButton(tester).onPressed, isNull);

    // The student switches back to a semester with a grid (AJAX: no page event).
    platform.onScript = (_) => probe(grid: true, semester: true, menu: true, text: grid);
    await nextCheck(tester);
    await nextCheck(tester);
    expect(importButton(tester).onPressed, isNotNull);
  });

  testWidgets('logged in elsewhere: Go to Time Table runs the menu-click script', (tester) async {
    await openScreen(tester);
    platform.onScript = (js) => js == goToTimetableJs ? 'clicked' : probe(menu: true);
    await nextCheck(tester);
    expect(find.text('Open Time Table under Academics, or tap Go to Time Table.'), findsOneWidget);
    await tester.tap(find.text('Go to Time Table'));
    await tester.pump();
    expect(platform.controller.scripts, contains(goToTimetableJs));
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('links to other sites are blocked and say so; VTOP links load', (tester) async {
    await openScreen(tester);
    final nav = platform.delegate.onNavigationRequest!;
    // Snack bars show on every Scaffold under the messenger; look only at this screen.
    Finder onScreen(String text) => find.descendant(of: find.byType(VtopImportScreen), matching: find.text(text));

    expect(await nav(const NavigationRequest(url: 'https://vtop.vitap.ac.in/vtop/login', isMainFrame: true)),
        NavigationDecision.navigate);
    await tester.pump();
    expect(find.byType(SnackBar), findsNothing);

    expect(await nav(const NavigationRequest(url: 'https://example.com/x', isMainFrame: true)),
        NavigationDecision.prevent);
    await tester.pump();
    expect(onScreen('That link goes to example.com, outside VTOP, so it was not opened here.'), findsOneWidget);

    expect(await nav(const NavigationRequest(url: 'http://vtop.vitap.ac.in/vtop/content', isMainFrame: true)),
        NavigationDecision.prevent);
    await tester.pump(const Duration(seconds: 1));
    expect(onScreen('That link is not a secure (https) VTOP page, so it was not opened here.'), findsOneWidget);

    // A blocked sub-frame (ads, embeds) is dropped silently.
    expect(await nav(const NavigationRequest(url: 'https://ads.example/frame', isMainFrame: false)),
        NavigationDecision.prevent);
    expect(platform.log.where((l) => l.startsWith('loadRequest')).length, 1, reason: 'only the start page');
  });

  testWidgets('an off-site page that slipped through turns Import off and offers Back to VTOP', (tester) async {
    await openScreen(tester);
    platform.onScript = (_) => probe(grid: true, semester: true, menu: true, text: grid);
    await nextCheck(tester);
    expect(importButton(tester).onPressed, isNotNull);

    platform.onScript = (_) => probe(host: 'example.com');
    platform.delegate.onUrlChange!(const UrlChange(url: 'https://example.com/'));
    await tester.pump();
    expect(importButton(tester).onPressed, isNull);
    platform.log.clear();
    await tester.tap(find.text('Back to VTOP'));
    await tester.pump();
    expect(platform.log, ['loadRequest https://vtop.vitap.ac.in/vtop/content']);
  });

  testWidgets('system back goes back inside VTOP first, then leaves logged out with no result', (tester) async {
    final state = await openScreen(tester);
    platform.controller.canGoBackValue = true;
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(platform.log.last, 'goBack');
    expect(state().popped, isFalse);

    platform.controller.canGoBackValue = false;
    platform.log.clear();
    await tester.binding.handlePopRoute();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state().popped, isTrue);
    expect(state().result, isNull);
    expect(platform.log, ['clearCookies', 'clearCache', 'clearLocalStorage']);
  });

  testWidgets('close button leaves logged out with no result', (tester) async {
    final state = await openScreen(tester);
    platform.log.clear();
    await tester.tap(find.byTooltip('Close and log out of VTOP here'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(state().popped, isTrue);
    expect(state().result, isNull);
    expect(platform.log, ['clearCookies', 'clearCache', 'clearLocalStorage']);
  });

  testWidgets('main page fails to load: plain cause + Load VTOP again; sub-resource errors ignored', (tester) async {
    await openScreen(tester);
    final onError = platform.delegate.onWebResourceError!;
    onError(const WebResourceError(errorCode: -2, description: 'net::ERR_NAME_NOT_RESOLVED', isForMainFrame: false));
    await tester.pump();
    expect(find.text('Load VTOP again'), findsNothing);

    onError(const WebResourceError(errorCode: -2, description: 'net::ERR_NAME_NOT_RESOLVED', isForMainFrame: true));
    await tester.pump();
    expect(
        find.text('VTOP did not load. Your connection may be off, or VTOP may be down. '
            'Check your connection, then load it again.'),
        findsOneWidget);
    expect(find.textContaining('net::'), findsNothing, reason: 'no raw error codes (UI-150, UI-180)');
    platform.log.clear();
    await tester.tap(find.text('Load VTOP again'));
    await tester.pump();
    expect(platform.log, ['reload']);
    expect(find.text('Load VTOP again'), findsNothing);
  });

  testWidgets('disabled Import says why, per state (UI-148)', (tester) async {
    await openScreen(tester);
    expect(importLabel(tester), 'Open your Time Table to import');
    final top = grid.substring(0, grid.indexOf('Note:'));
    for (final (script, label) in [
      (probe(menu: true), 'Open your Time Table to import'),
      (probe(semester: true, menu: true, text: top), 'Choose a semester to import'),
      (probe(semester: true, menu: true, text: noGrid), 'No classes to import'),
      (
        probe(grid: true, semester: true, menu: true, text: grid.substring(0, grid.indexOf('FRI\tTHEORY') + 20)),
        'Timetable not readable yet'
      ),
      (probe(grid: true, semester: true, menu: true, text: grid), 'Import this timetable'),
    ]) {
      platform.onScript = (_) => script;
      await nextCheck(tester);
      expect(importLabel(tester), label);
      expect(importButton(tester).onPressed == null, label != 'Import this timetable', reason: label);
    }
  });

  for (final (name, script) in [
    ('other page (two buttons)', probe(menu: true)),
    ('grid found (Import on)', probe(grid: true, semester: true, menu: true, text: grid)),
  ]) {
    testWidgets('a11y guidelines, $name: 48 dp targets, labels, text contrast (UI-73, UI-76)', (tester) async {
      await openScreen(tester);
      platform.onScript = (_) => script;
      await nextCheck(tester);
      await tester.pump(const Duration(milliseconds: 500)); // button colour transition ends
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      await expectLater(tester, meetsGuideline(textContrastGuideline));
      expect(tester.getSize(importFinder).height, greaterThanOrEqualTo(52), reason: 'primary action 52-56 dp');
    });
  }

  testWidgets('a blocked-link notice floats above the bottom bar, not over Import (UI-106)', (tester) async {
    await openScreen(tester);
    platform.delegate.onNavigationRequest!(const NavigationRequest(url: 'https://example.com/', isMainFrame: true));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 750)); // snack bar entrance
    final snack = tester.getRect(find.descendant(of: find.byType(VtopImportScreen), matching: find.byType(SnackBar)));
    expect(snack.bottom, lessThanOrEqualTo(tester.getRect(importFinder).top));
  });

  testWidgets('reduced motion: no looping indeterminate progress bar (UI-70)', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) =>
          MediaQuery(data: MediaQuery.of(context).copyWith(disableAnimations: true), child: child!),
      home: const VtopImportScreen(),
    ));
    await tester.pump();
    final bar = tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator));
    expect(bar.value, isNotNull);
  });

  test('no colour literals in the VTOP feature: theme roles only (UI-28)', () {
    final literal = RegExp(r'Color\(|Colors\.|0x[0-9A-Fa-f]{6,8}|Color\.from');
    for (final f in Directory('lib/features/vtop').listSync().whereType<File>()) {
      final hits = [
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (literal.hasMatch(line)) '${f.path}:${i + 1}: $line',
      ];
      expect(hits, isEmpty);
    }
  });

  test('no typed arrow glyphs or emoji in the VTOP copy (UI-17, UI-180)', () {
    final glyph = RegExp(r'[←→↑↓⇒➜➔]|[\u{1F300}-\u{1FAFF}]', unicode: true);
    for (final f in Directory('lib/features/vtop').listSync().whereType<File>()) {
      final hits = [
        for (final (i, line) in f.readAsLinesSync().indexed)
          if (!line.trimLeft().startsWith('//') && glyph.hasMatch(line)) '${f.path}:${i + 1}: $line',
      ];
      expect(hits, isEmpty);
    }
  });

  group('no overflow: 390 and 320 dp, text 1.0–2.0x, light and dark (UI-72)', () {
    for (final size in const [Size(390, 844), Size(320, 640)]) {
      for (final scale in const [1.0, 1.3, 2.0]) {
        for (final mode in const [ThemeMode.light, ThemeMode.dark]) {
          testWidgets('${size.width.toInt()} dp, text ${scale}x, ${mode.name}', (tester) async {
            await openScreen(tester, size: size, textScale: scale, themeMode: mode);
            platform.onScript = (_) => probe(menu: true); // two buttons + a long message
            await nextCheck(tester);
            expect(find.text('Go to Time Table'), findsOneWidget);
            expect(tester.takeException(), isNull);
            platform.onScript = (_) => probe(path: '/vtop/login');
            await nextCheck(tester);
            expect(tester.takeException(), isNull);
            // The longest message now that the login one is short (U-16).
            platform.onScript = (_) => probe(semester: true, menu: true, text: noGrid);
            await nextCheck(tester);
            expect(find.textContaining('VTOP shows no class timetable for this semester'), findsOneWidget);
            expect(tester.takeException(), isNull);
          });
        }
      }
    }
  });
}
