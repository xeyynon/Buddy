// Renders a random (not the user's) timetable through the real screens, for a
// person to look at. Runs only with CAPTURE=1; writes PNGs to the folder in
// RANDOM_CAPTURE_DIR (default build/random_capture).
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/reminders/reminder_service.dart';

import 'support/app_harness.dart';
import 'support/grid_from_copy.dart';
import 'support/random_timetable.dart';

final _capture = Platform.environment['CAPTURE'] == '1';
final _dir = Platform.environment['RANDOM_CAPTURE_DIR'] ?? 'build/random_capture';
final _boundary = GlobalKey();

Future<void> _fonts() async {
  final root = Platform.environment['FLUTTER_ROOT'] ?? 'C:/src/flutter';
  final dir = '$root/bin/cache/artifacts/material_fonts';
  Future<ByteData> bytes(String f) async => ByteData.sublistView(await File('$dir/$f').readAsBytes());
  final roboto = FontLoader('Roboto');
  for (final f in ['roboto-regular.ttf', 'roboto-medium.ttf', 'roboto-bold.ttf']) {
    roboto.addFont(bytes(f));
  }
  await roboto.load();
  await (FontLoader('MaterialIcons')..addFont(bytes('materialicons-regular.otf'))).load();
}

Future<void> _shoot(WidgetTester tester, String name) async {
  await settle(tester);
  final boundary = _boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(_dir).createSync(recursive: true);
    File('$_dir/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

void main() {
  const seed = int.fromEnvironment('SEED', defaultValue: 7);
  // Real file reads must happen outside testWidgets' fake clock, or they never finish.
  setUpAll(() async {
    if (_capture) await _fonts();
  });
  testWidgets('capture a random timetable (seed $seed)', (tester) async {
    final rng = Random(seed);
    final folders = gridSemesters.keys.toList();
    final r = randomTimetable(folders[rng.nextInt(folders.length)], rng);
    // 10 minutes into its first lab block (or first class), in the week of 14 Dec 2026.
    final blocks = r.blocks;
    final b = blocks.firstWhere((b) => b.first.lab, orElse: () => blocks.first);
    final day = 14 + (weekdayOf[b.first.day]! - 1);
    final at = b.first.start + 10;
    final now = DateTime.utc(2026, 12, day, at ~/ 60, at % 60).subtract(const Duration(hours: 5, minutes: 30));
    File('$_dir/README.txt')
      ..createSync(recursive: true)
      ..writeAsStringSync('seed $seed, layout ${r.folder}, ${r.periods.length} periods, '
          'clock ${b.first.day} ${hhmm(at)} IST\n${r.text}');

    final h = Harness(clipboard: r.text, clock: () => now, reminders: const NoopReminderService());
    await h.pump(tester, wrap: (app) => RepaintBoundary(key: _boundary, child: app));
    await tapAndSettle(tester, find.text('Import timetable'));
    await tapAndSettle(tester, find.text('Copy the page'));
    await tapAndSettle(tester, find.text('Paste copied page'));
    await _shoot(tester, '1_review');
    await tapAndSettle(tester, find.text('Save timetable'));
    await _shoot(tester, '2_today');
    await tapAndSettle(tester, tab('Timetable'));
    await _shoot(tester, '3_timetable');
  }, skip: !_capture);
}
