// Replays REAL ML Kit output recorded on the user's phone (S23 Ultra, 2026-12-09,
// integration_test/ocr_accuracy_test.dart) through the whole route-A pipeline on
// the PC: same images (pixel grid + green detection), same recognised text.
// The answer for each set is independent of the OCR path (route-B parse of the
// VTOP copy, or a hand-transcribed expected.json).
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/ocr_screenshot_importer.dart';
import 'package:timetable/features/import/slot_template.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/models/class_session.dart';

import 'ocr_test_support.dart';

const rec = 'test/fixtures/ocr_recordings';
const fx = 'test/fixtures';

/// Serves the recording made for each image path.
class RecordedOcr implements OcrEngine {
  RecordedOcr(this.setName);
  final String setName;

  @override
  Future<OcrPage> read(String imagePath) async {
    final f = File('$rec/ocr_${setName}_${imagePath.split('/').last}.json');
    return OcrPage.fromJson(jsonDecode(f.readAsStringSync()));
  }

  @override
  Future<void> close() async {}
}

typedef Cell = (int, SessionKind, int);
typedef Answer = (String, String, String, String, String);

Map<Cell, Answer> answerOf(TimetableDraft d) => {
      for (final s in d.sessions)
        (s.weekday, s.kind, s.column): (s.slot, s.courseCode, s.component, s.venue, '${s.time}'),
    };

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

class RecSet {
  const RecSet(this.name, this.images, {this.copyText, this.expectedJson});
  final String name;
  final List<String> images;
  final String? copyText;
  final String? expectedJson;
}

const phone = 'phone_screenshots/AP2025264_s23ultra_landscape';
const winterCopy = 'vtop/AP2025264_winter_2025-26/ctrlA_selection.txt';
final recSets = [
  RecSet('phone_s23ultra_landscape_8_shots', [for (var i = 1; i <= 8; i++) '$phone/shot_$i.png'],
      copyText: winterCopy),
  RecSet('phone_s23ultra_landscape_10_shots',
      [for (var i = 1; i <= 10; i++) '${phone}_10shots/fasd_test_winter2526_${'$i'.padLeft(2, '0')}.png'],
      copyText: winterCopy),
  for (final s in ['sem1_layoutD', 'sem2_layoutB', 'sem3_layoutC', 'sem4_layoutA'])
    RecSet(s, ['screenshots/$s.png'], expectedJson: 'screenshots/$s.expected.json'),
  const RecSet('classmate_phone_jpg', ['screenshots/classmate_layoutA_phone.jpg'],
      expectedJson: 'screenshots/classmate_layoutA.expected.json'),
  const RecSet('classmate_phone_pageheader_jpg', ['screenshots/classmate_layoutA_phone_pageheader.jpg'],
      expectedJson: 'screenshots/classmate_layoutA.expected.json'),
  const RecSet('desktop_winter_2025-26', ['vtop/AP2025264_winter_2025-26/screenshot.png'], copyText: winterCopy),
];

Future<(Map<Cell, Answer>, ImportOutcome)> run(RecSet s) async {
  final Map<Cell, Answer> want;
  if (s.copyText != null) {
    final r = importFromText(File('$fx/${s.copyText}').readAsStringSync(), layouts: allLayouts);
    want = answerOf((r as ImportReady).draft);
  } else {
    want = answerFromJson('$fx/${s.expectedJson}');
  }
  final out = await OcrScreenshotImporter(engine: () => RecordedOcr(s.name))
      .importScreenshots([for (final i in s.images) '$fx/$i'], layouts: allLayouts);
  return (want, out);
}

void main() {
  // The recordings are tracked; the 10 phone shots may not be (user's data).
  final available = Directory(rec).existsSync() &&
      recSets.every((s) => s.images.every((i) => File('$fx/$i').existsSync()));
  final skip = available ? false : 'recordings or fixture images missing';

  Future<TimetableDraft> draftOf(String name) async {
    final (_, out) = await run(recSets.firstWhere((s) => s.name == name));
    expect(out, isA<ImportReady>(), reason: name);
    return (out as ImportReady).draft;
  }

  test('no set has a wrong class shown as confirmed', () async {
    for (final s in recSets) {
      final (want, out) = await run(s);
      if (out is! ImportReady) continue;
      for (final x in out.draft.sessions) {
        final key = (x.weekday, x.kind, x.column);
        final ok = want[key] == (x.slot, x.courseCode, x.component, x.venue, '${x.time}');
        if (!ok) expect(x.needsReview, isTrue, reason: '${s.name} $key wrong but confirmed');
      }
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('O-01..O-04: 10 phone shots give 22/22, no false "not shown" note, few checks', () async {
    final d = await draftOf('phone_s23ultra_landscape_10_shots');
    final (want, _) = await run(recSets[1]);
    expect(answerOf(d), want);
    expect(d.notes.where((n) => n.startsWith('No screenshot shows')), isEmpty);
    expect(d.notes.where((n) => n.contains('Lunch') || n.contains('Weekday') || n.contains('column')), isEmpty);
    expect(d.notes.where((n) => n.contains('class times could not be read')), isEmpty,
        reason: 'the screenshots show every header time ("|Lunch" is Lunch)');
    expect(d.toReview.length, lessThanOrEqualTo(2));
    // The draft carries the grid its times came from (for 'Add a class').
    expect(d.layout, isNotNull);
    // THU classes are green although every view of the row is cut off (O-04).
    expect(d.sessions.where((x) => x.weekday == DateTime.thursday && x.notes.any((n) => n.contains('green'))), isEmpty);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('8 phone shots still report exactly the TUE morning gap', () async {
    final d = await draftOf('phone_s23ultra_landscape_8_shots');
    final gap = d.notes.where((n) => n.startsWith('No screenshot shows')).toList();
    expect(gap, hasLength(1));
    expect(gap.single, contains('TUE THEORY 08:00-10:50'));
    expect(gap.single, isNot(contains('WED')));
    expect(gap.single, isNot(contains('THU')));
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('sem2: one misread header time no longer doubts every class', () async {
    final d = await draftOf('sem2_layoutB');
    expect(d.sessions, hasLength(26));
    expect(d.toReview.length, lessThanOrEqualTo(3));
    // E/F and dropped-digit misreads are not "differences" from the layout (O-03).
    expect(d.notes.where((n) => n.contains('shows TEE1') || n.contains('shows L4,') || n.contains('shows F1,')), isEmpty);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('O-09: whole-grid screenshots read in tiles give every class exactly (real ML Kit, 2026-12-09)', () async {
    for (final name in ['sem4_layoutA', 'classmate_phone_jpg', 'classmate_phone_pageheader_jpg', 'desktop_winter_2025-26']) {
      final s = recSets.firstWhere((x) => x.name == name);
      final (want, out) = await run(s);
      expect(out, isA<ImportReady>(), reason: name);
      expect(answerOf((out as ImportReady).draft), want, reason: name);
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('sem3: the misread room stays flagged', () async {
    final d = await draftOf('sem3_layoutC');
    final l31 = d.sessions.firstWhere((x) => x.slot == 'L31');
    expect(l31.needsReview, isTrue);
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));

  test('report: real ML Kit recordings through the pipeline', () async {
    for (final s in recSets) {
      final (want, out) = await run(s);
      if (out is ImportFailed) {
        // ignore: avoid_print
        print('${s.name}: FAILED ${out.message}');
        continue;
      }
      final d = (out as ImportReady).draft;
      final got = answerOf(d);
      final exact = want.entries.where((e) => got[e.key] == e.value).length;
      // ignore: avoid_print
      print('${s.name}: $exact/${want.length} exact, extra ${got.keys.where((k) => !want.containsKey(k)).length}, '
          'review ${d.toReview.length}');
      for (final x in d.toReview) {
        // ignore: avoid_print
        print('   CHECK ${x.dayLabel} ${x.slot} ${x.courseCode}: ${x.certainty.values.isEmpty ? '' : ''}${x.notes.join(' | ')}');
      }
      for (final n in d.notes) {
        // ignore: avoid_print
        print('   NOTE $n');
      }
    }
  }, skip: skip, timeout: const Timeout(Duration(minutes: 3)));
}
