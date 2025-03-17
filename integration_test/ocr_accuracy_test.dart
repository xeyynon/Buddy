// ON-DEVICE accuracy check for route A (screenshot OCR with real ML Kit).
// ML Kit runs only on a phone, so this is the only place real OCR accuracy is
// measured. Nothing here asserts a target rate: it measures and reports.
// Last run 2026-12-09 on the user's S23 Ultra (results: MD/tasks.md, bugs.md O-09;
// raw ML Kit output in test/fixtures/ocr_recordings/, replayed on the PC by
// test/features/import/ocr/recorded_ocr_test.dart).
//
// DO NOT use `flutter drive` or `flutter test integration_test/...` on a phone
// that holds real app data: flutter_tools UNINSTALLS the app when the run ends
// (it wiped a saved timetable and its reminders on 2026-12-09, MD/pain.md).
// Run it as a normal debug APK instead (`install -r` keeps the app's data;
// replace the package id if it changed, DEC-008). From Git Bash set
// MSYS_NO_PATHCONV=1 so /data/... paths are not rewritten:
//
//   flutter build apk --debug -t integration_test/ocr_accuracy_test.dart
//     --dart-define=OCR_FIXTURES_DIR=/data/user/0/com.example.flutter_catalog/files/ocr
//   adb install -r build/app/outputs/flutter-apk/app-debug.apk
//   adb push test/fixtures/phone_screenshots test/fixtures/vtop test/fixtures/screenshots /data/local/tmp/fasd_fixtures/
//   adb shell run-as com.example.flutter_catalog mkdir -p files/ocr
//   adb shell run-as com.example.flutter_catalog cp -r /data/local/tmp/fasd_fixtures/. files/ocr/
//   adb logcat -c; adb shell am start -n com.example.flutter_catalog/com.example.flutter_catalog.MainActivity
//   adb logcat -d -s flutter:I        (one "OCR <set>: n/m exact" line per set)
//   adb exec-out run-as com.example.flutter_catalog tar -C files/ocr/results -cf - . > ocr_results.tar
//
// Afterwards reinstall the real app build with `adb install -r`, and delete
// files/ocr and /data/local/tmp/fasd_fixtures (they hold the user's timetable).

import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:timetable/features/import/ocr/mlkit_ocr_engine.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/ocr_screenshot_importer.dart';
import 'package:timetable/features/import/seed_templates.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/models/class_session.dart';

const fixturesDir = String.fromEnvironment('OCR_FIXTURES_DIR');

/// One expected class: (weekday, kind, column) -> (slot, course, type, room, time).
typedef Cell = (int, SessionKind, int);
typedef Answer = (String, String, String, String, String);

/// An image set and where its correct answer comes from.
class FixtureSet {
  const FixtureSet(this.name, this.images, {this.expectedJson, this.copyText, this.note});
  final String name;

  /// Known limits of the fixture itself.
  final String? note;
  final List<String> images;

  /// Hand-transcribed answer (`test/fixtures/screenshots/*.expected.json`).
  final String? expectedJson;

  /// VTOP copy text; its route-B draft is the answer (verified against VTOP HTML).
  final String? copyText;
}

const phone = 'phone_screenshots/AP2025264_s23ultra_landscape';
final sets = [
  FixtureSet('phone_s23ultra_landscape_8_shots', [for (var i = 1; i <= 8; i++) '$phone/shot_$i.png'],
      copyText: 'vtop/AP2025264_winter_2025-26/ctrlA_selection.txt',
      note: 'The 8 shots never show TUE 08:00-10:50, so TUE A1 and B1 cannot be found: '
          'best possible 20 of 22 exact.'),
  FixtureSet('phone_s23ultra_landscape_10_shots',
      [for (var i = 1; i <= 10; i++) '${phone}_10shots/fasd_test_winter2526_${'$i'.padLeft(2, '0')}.png'],
      copyText: 'vtop/AP2025264_winter_2025-26/ctrlA_selection.txt',
      note: 'Real phone test 2026-12-09: 10 overlapping shots covering the whole grid; '
          'the app showed 22/22 but a false "THU THEORY not shown" note (bugs.md O-01).'),
  for (final s in ['sem1_layoutD', 'sem2_layoutB', 'sem3_layoutC', 'sem4_layoutA'])
    FixtureSet(s, ['screenshots/$s.png'], expectedJson: 'screenshots/$s.expected.json'),
  const FixtureSet('classmate_phone_jpg', ['screenshots/classmate_layoutA_phone.jpg'],
      expectedJson: 'screenshots/classmate_layoutA.expected.json'),
  const FixtureSet('classmate_phone_pageheader_jpg', ['screenshots/classmate_layoutA_phone_pageheader.jpg'],
      expectedJson: 'screenshots/classmate_layoutA.expected.json'),
  const FixtureSet('desktop_winter_2025-26', ['vtop/AP2025264_winter_2025-26/screenshot.png'],
      copyText: 'vtop/AP2025264_winter_2025-26/ctrlA_selection.txt'),
];

/// Wraps ML Kit and keeps every page it read, for the raw dump.
class RecordingEngine implements OcrEngine {
  RecordingEngine(this.inner);
  final OcrEngine inner;
  final pages = <String, OcrPage>{};

  @override
  Future<OcrPage> read(String imagePath) async => pages[imagePath] = await inner.read(imagePath);

  @override
  Future<void> close() => inner.close();
}

Map<Cell, Answer> answerFromJson(String path) {
  final j = jsonDecode(File(path).readAsStringSync()) as Map;
  return {
    for (final s in (j['sessions'] as List).cast<Map>())
      (SlotTemplate.dayLabels[s['day']]!, s['row'] == 'LAB' ? SessionKind.lab : SessionKind.theory, s['col'] as int): (
        s['slot'] as String,
        s['course'] as String,
        s['component'] as String,
        s['venue'] as String,
        '${s['start']}-${s['end']}',
      ),
  };
}

Map<Cell, Answer> answerOf(TimetableDraft d) => {
      for (final s in d.sessions)
        (s.weekday, s.kind, s.column): (s.slot, s.courseCode, s.component, s.venue, '${s.time}'),
    };

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  test('route A accuracy on the fixture screenshots (real ML Kit)', () async {
    if (fixturesDir.isEmpty || !Directory(fixturesDir).existsSync()) {
      // Loud skip: no fixtures pushed, nothing was measured.
      // ignore: avoid_print
      print('OCR ACCURACY NOT MEASURED: pass --dart-define=OCR_FIXTURES_DIR=<dir with pushed '
          'test/fixtures> (see the header of this file).');
      markTestSkipped('OCR_FIXTURES_DIR not set or missing');
      return;
    }
    final layouts = await SeedTemplates.load(rootBundle);
    final outDir = Directory('$fixturesDir/results')..createSync(recursive: true);
    final rawOcr = <String, Object?>{};
    final report = <String, Object?>{
      'measuredAt': DateTime.now().toUtc().toIso8601String(),
      'note': 'exact = slot, course, type, room and time all equal for that (day, row, column)',
      'sets': <Object?>[],
    };

    for (final set in sets) {
      final images = [for (final i in set.images) '$fixturesDir/$i'];
      if (images.any((p) => !File(p).existsSync())) {
        (report['sets'] as List).add({'name': set.name, 'skipped': 'images missing'});
        continue;
      }
      final Map<Cell, Answer> want;
      if (set.copyText != null) {
        final r = importFromText(File('$fixturesDir/${set.copyText}').readAsStringSync(), layouts: layouts);
        want = answerOf((r as ImportReady).draft);
      } else {
        want = answerFromJson('$fixturesDir/${set.expectedJson}');
      }

      final engine = RecordingEngine(MlKitOcrEngine());
      final watch = Stopwatch()..start();
      final outcome = await OcrScreenshotImporter(engine: () => engine).importScreenshots(images, layouts: layouts);
      final ms = watch.elapsedMilliseconds;
      for (final e in engine.pages.entries) {
        final name = e.key.split('/').last;
        File('${outDir.path}/ocr_${set.name}_$name.json').writeAsStringSync(jsonEncode(e.value.toJson()));
        rawOcr['${set.name}/$name'] = e.value.toJson();
      }

      final entry = <String, Object?>{
        'name': set.name,
        if (set.note != null) 'fixtureNote': set.note,
        'images': set.images.length,
        'ms': ms,
        'expected': want.length,
      };
      if (outcome is ImportFailed) {
        entry['failed'] = outcome.message;
        entry['exact'] = 0;
        entry['exactRate'] = 0.0;
      } else {
        final draft = (outcome as ImportReady).draft;
        final got = answerOf(draft);
        var exact = 0;
        final fieldHits = List.filled(5, 0);
        final wrong = <String>[];
        final confirmedWrong = <String>[];
        for (final e in want.entries) {
          final g = got[e.key];
          if (g == null) continue;
          final w = e.value;
          final hits = [g.$1 == w.$1, g.$2 == w.$2, g.$3 == w.$3, g.$4 == w.$4, g.$5 == w.$5];
          for (var i = 0; i < 5; i++) {
            if (hits[i]) fieldHits[i]++;
          }
          if (hits.every((h) => h)) {
            exact++;
          } else {
            wrong.add('${e.key}: got $g, want $w');
            final s = draft.sessions.firstWhere((s) => (s.weekday, s.kind, s.column) == e.key);
            if (!s.needsReview) confirmedWrong.add('${e.key}');
          }
        }
        entry.addAll({
          'exact': exact,
          'exactRate': want.isEmpty ? null : exact / want.length,
          'missing': want.keys.where((k) => !got.containsKey(k)).length,
          'extra': got.keys.where((k) => !want.containsKey(k)).length,
          'fieldMatches': {
            'slot': fieldHits[0],
            'course': fieldHits[1],
            'component': fieldHits[2],
            'venue': fieldHits[3],
            'time': fieldHits[4],
          },
          'sessionsNeedingReview': draft.toReview.length,
          // The dangerous kind: wrong but shown as fully confirmed.
          'wrongButConfirmed': confirmedWrong,
          'wrong': wrong,
          'notes': draft.notes,
          'certainty': {
            for (final c in Certainty.values)
              c.name: draft.sessions.where((s) => s.certainty[DraftField.cell] == c).length,
          },
        });
      }
      (report['sets'] as List).add(entry);
      // ignore: avoid_print
      print('OCR ${set.name}: ${entry['exact']}/${want.length} exact, ${ms}ms'
          '${entry['failed'] != null ? ' FAILED: ${entry['failed']}' : ''}');
    }

    File('${outDir.path}/accuracy.json').writeAsStringSync(const JsonEncoder.withIndent('  ').convert(report));
    binding.reportData = {...report, 'rawOcr': rawOcr};
  }, timeout: const Timeout(Duration(minutes: 10)));
}
