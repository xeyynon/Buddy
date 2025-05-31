// Route A end to end on the PC: real screenshots, the real grid detector,
// stitching and draft; only the OCR is synthetic (VTOP's own text placed in the
// cells the detector finds). Real ML Kit accuracy is measured on the phone by
// integration_test/ocr_accuracy_test.dart.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:timetable/features/import/ocr/ocr_engine.dart';
import 'package:timetable/features/import/ocr/ocr_screenshot_importer.dart';
import 'package:timetable/features/import/ocr/pixel_image.dart';
import 'package:timetable/features/import/ocr/table_detector.dart';
import 'package:timetable/features/import/ocr/tiler.dart';
import 'package:timetable/features/import/screenshot_importer.dart';
import 'package:timetable/features/import/text_importer.dart';
import 'package:timetable/features/import/timetable_draft.dart';
import 'package:timetable/models/class_session.dart';
import 'package:timetable/models/timetable.dart';

import '../../../support/grid_from_copy.dart';
import 'ocr_test_support.dart';

typedef Key = (int, SessionKind, int);
typedef Fields = (String, String, String, String, String);

Map<Key, Fields> byCell(TimetableDraft d) => {
      for (final s in d.sessions)
        (s.weekday, s.kind, s.column): (s.slot, s.courseCode, s.component, s.venue, '${s.time}'),
    };

TimetableDraft routeB(String folder) => (importFromText(text(folder), layouts: allLayouts) as ImportReady).draft;

Future<ImportOutcome> run(List<String> paths, SyntheticOcr ocr, {List layouts = const ['all']}) =>
    OcrScreenshotImporter(engine: () => ocr)
        .importScreenshots(paths, layouts: layouts.isEmpty ? const [] : allLayouts);

TimetableDraft ready(ImportOutcome r) {
  if (r is ImportFailed) fail(r.message);
  return (r as ImportReady).draft;
}

const winter = 'AP2025264_winter_2025-26';

void main() {
  final phoneTruthMap = {for (var i = 0; i < 8; i++) phoneShots[i]: phoneTruth[i]};

  group('8 real phone screenshots (S23 Ultra, Winter 2025-26)', () {
    late TimetableDraft d;
    setUpAll(() async {
      d = ready(await run(phoneShots, SyntheticOcr(gridFromCopyFile(copyOf(winter)), phoneTruthMap)));
    });

    test('every class the screenshots show matches route B (copied text) exactly', () {
      final b = byCell(routeB(winter));
      final a = byCell(d);
      // The 8 shots never show TUE 08:00-10:50 (shot 2 starts at 10:01, a sliver
      // of the 10:00 column only): A1 and B1 on Tuesday are missing.
      final notShown = {(DateTime.tuesday, SessionKind.theory, 1), (DateTime.tuesday, SessionKind.theory, 3)};
      expect(b.keys.toSet().containsAll(notShown), isTrue);
      expect(a.keys.toSet(), b.keys.toSet().difference(notShown));
      for (final k in a.keys) {
        expect(a[k], b[k], reason: '$k');
      }
      expect(d.sessions.length, 20);
      expect(d.source, ImportSource.screenshots);
    });

    test('the missing part is named for the student, with its slots', () {
      expect(d.notes.where((n) => n.contains('No screenshot shows TUE THEORY 08:00-10:50 (slots TFF1, A1, B1)')),
          hasLength(1));
    });

    test('LAB End row is cut off in shot 1: times from the identical known layouts, confirmed per column', () {
      // Per column (bugs.md O-02): a class's time is confirmed where the
      // screenshots show that column's Start and End and they equal the layout
      // (here every class: shot 1 cuts LAB End, but shot 2 shows it for the
      // 18:00 labs); nothing is doubtful.
      expect(d.sessions.every((s) => s.certainty[DraftField.time] == Certainty.confirmed), isTrue,
          reason: d.sessions.where((s) => s.certainty[DraftField.time] != Certainty.confirmed).join('\n'));
      expect(d.notes.any((n) => n.contains('Fall Semester 2025-26 / Winter Semester 2025-26')), isTrue);
      // Two shipped semesters have this exact grid: the semester is left to the student.
      expect(d.semesterId, isNull);
      expect(d.semesterName, isNull);
    });

    test('clean synthetic text: every class cell is confirmed (only the time is inferred)', () {
      expect(d.sessions.every((s) => s.certainty[DraftField.cell] == Certainty.confirmed), isTrue,
          reason: d.sessions.where((s) => s.certainty[DraftField.cell] != Certainty.confirmed).join('\n'));
    });

    test('order of the screenshots does not matter', () async {
      final shuffled = [for (final i in [7, 2, 5, 0, 3, 6, 1, 4]) phoneShots[i]];
      final d2 = ready(await run(shuffled, SyntheticOcr(gridFromCopyFile(copyOf(winter)), phoneTruthMap)));
      expect(byCell(d2), byCell(d));
    });
  });

  test('misreads are corrected only where the grammar allows, and never confirmed', () async {
    // "C" read as "€" in slot names, "S" as "s" in STS, "0" as "O" in a time.
    String mangle(String t) {
      if (t.startsWith('C1-')) return t.replaceFirst('C1-', '€1-');
      if (t.contains('STS4006')) return t.replaceFirst('STS4006', 'STs4006');
      return t == '12:00' ? '12:O0' : t;
    }

    final d = ready(await run(phoneShots,
        SyntheticOcr(gridFromCopyFile(copyOf(winter)), phoneTruthMap, mangle: mangle)));
    expect(byCell(d), byCell(ready(await run(phoneShots, SyntheticOcr(gridFromCopyFile(copyOf(winter)), phoneTruthMap)))));
    final c1 = d.sessions.where((s) => s.slot == 'C1');
    final sts = d.sessions.where((s) => s.courseCode == 'STS4006');
    expect(c1, isNotEmpty);
    expect(sts, isNotEmpty);
    for (final s in [...c1, ...sts]) {
      expect(s.certainty[DraftField.cell], isNot(Certainty.confirmed), reason: '$s');
      expect(s.notes.any((n) => n.contains('€1') || n.contains('STs4006')), isTrue, reason: '$s');
    }
  });

  group('whole-grid desktop screenshot (semester 4)', () {
    const png = 'test/fixtures/screenshots/sem4_layoutA.png';
    const folder = 'AP2024254_winter_2024-25';
    SyntheticOcr ocr() => SyntheticOcr(gridFromCopyFile(copyOf(folder)), {png: (0, -2)});

    test('same classes and times as route B; times read from the image, confirmed', () async {
      final d = ready(await run([png], ocr()));
      expect(byCell(d), byCell(routeB(folder)));
      expect(d.sessions.every((s) => s.certainty[DraftField.time] == Certainty.confirmed), isTrue);
      expect(d.notes.any((n) => n.contains('No screenshot shows')), isFalse);
    });

    test('also without any known layout (a new semester): times from the image', () async {
      final d = ready(await run([png], ocr(), layouts: const []));
      expect(byCell(d), byCell(routeB(folder)));
      expect(d.notes.any((n) => n.contains('matches no semester layout')), isTrue);
    });

    test('a green cell whose text cannot be read is listed, not dropped silently', () async {
      final o = SyntheticOcr(gridFromCopyFile(copyOf(folder)), {png: (0, -2)},
          mangle: (t) => t.startsWith('L43-') ? '#~#' : t);
      final d = ready(await run([png], o));
      expect(d.sessions.any((s) => s.slot == 'L43'), isFalse);
      expect(d.notes.any((n) => n.contains('could not be read') && n.contains('L43')), isTrue);
    });

    test('an impossible header time is not used; the layout fills in, flagged', () async {
      final o = SyntheticOcr(gridFromCopyFile(copyOf(folder)), {png: (0, -2)},
          mangle: (t) => t == '14:00' ? '44:00' : t);
      final d = ready(await run([png], o));
      final l43 = d.sessions.singleWhere((s) => s.slot == 'L43');
      expect(l43.time.toString(), '14:00-14:50');
      expect(l43.certainty[DraftField.time], Certainty.inferred);
    });
  });

  test('one slot differs from the known layout: layout times are not passed off as exact', () async {
    const png = 'test/fixtures/screenshots/sem4_layoutA.png';
    // Header unreadable (forces layout times) and TUE THEORY 08:00 shows TG1, not TEE1.
    final o = SyntheticOcr(gridFromCopyFile(copyOf('AP2024254_winter_2024-25')), {png: (0, -2)},
        mangle: (t) => t == '14:00' ? '44:00' : (t == 'TEE1' ? 'TG1' : t));
    final d = ready(await run([png], o));
    // Classes in the misread 14:00 column cannot be checked against the
    // screenshot: doubtful. Columns whose own header matches the layout are not.
    final at14 = d.sessions.where((s) => s.time?.start.toString() == '14:00');
    expect(at14, isNotEmpty);
    expect(at14.every((s) => s.certainty[DraftField.time] == Certainty.doubtful), isTrue);
    expect(d.sessions.where((s) => s.time?.start.toString() != '14:00').every((s) => s.certainty[DraftField.time] != Certainty.doubtful),
        isTrue);
    expect(d.notes.any((n) => n.contains('1 cell(s) differ')), isTrue);
    expect(d.notes.any((n) => n.contains('shows TG1, the layout has TEE1')), isTrue);
  });

  group('fails with a reason instead of guessing', () {
    test('no screenshots', () async {
      expect(await run([], SyntheticOcr(gridFromCopyFile(copyOf(winter)), {})), isA<ImportFailed>());
    });
    test('a page screenshot without the grid', () async {
      const p = 'test/fixtures/vtop/AP2023243_fall_2023-24/screenshot.png';
      final r = await run([p], SyntheticOcr(gridFromCopyFile(copyOf(winter)), {}));
      expect((r as ImportFailed).message, contains('No timetable grid'));
    });
    test('a file that is not an image', () async {
      final r = await run(['pubspec.yaml'], SyntheticOcr(gridFromCopyFile(copyOf(winter)), {}));
      expect((r as ImportFailed).message, contains('could not be opened'));
    });
    test('only right-hand shots and no known layout: nothing can be placed', () async {
      final right = [phoneShots[3], phoneShots[5]];
      final r = await run(right, SyntheticOcr(gridFromCopyFile(copyOf(winter)), phoneTruthMap), layouts: const []);
      expect(r, isA<ImportFailed>());
    });
    test('the OCR engine crashes: no exception escapes', () async {
      final r = await OcrScreenshotImporter(engine: _Crashing.new)
          .importScreenshots([phoneShots[0]], layouts: allLayouts);
      expect(r, isA<ImportFailed>());
    });
  });

  // The recordings are the user's own data and are not in git: without them
  // this group skips (like recorded_ocr_test.dart) instead of failing.
  const recording = 'test/fixtures/ocr_recordings/ocr_sem4_layoutA_sem4_layoutA.png.json';
  group('small text read in tiles (bugs.md O-09)', () {
    // First read: the REAL ML Kit recording of sem4 (S23 Ultra, 2026-12-09):
    // 13 px text, 31 of 110 header / class cells read. Tile reads: VTOP's own
    // text (as SyntheticOcr places it) moved into each tile's scaled pixels.
    const png = 'test/fixtures/screenshots/sem4_layoutA.png';
    const folder = 'AP2024254_winter_2024-25';
    late Directory root;
    late OcrPage firstRead;
    late List<Tile> plan;
    late OcrPage truth;
    setUp(() async {
      root = Directory.systemTemp.createTempSync('importer_tiles_');
      firstRead = OcrPage.fromJson(jsonDecode(File(recording).readAsStringSync()));
      final image = await const UiImageLoader().load(png);
      final lattice = detectTable(image)!;
      plan = planTiles(image, lattice, measureRead(firstRead, lattice).scale);
      truth = await SyntheticOcr(gridFromCopyFile(copyOf(folder)), {png: (0, -2)}).read(png);
    });
    tearDown(() => root.deleteSync(recursive: true));

    test('sem4: one whole read, then one read per tile; the draft equals route B; temp files gone', () async {
      final engine = _TilingTruth(png, firstRead, truth, plan);
      final d = ready(await OcrScreenshotImporter(engine: () => engine, tempRoot: root)
          .importScreenshots([png], layouts: allLayouts));
      expect(plan.length, greaterThan(1));
      expect(engine.paths.first, png);
      expect([for (final p in engine.paths.skip(1)) p.split('/').last],
          [for (var i = 0; i < plan.length; i++) 'sem4_layoutA.png.t$i.png']);
      // Text in the tile margins is read twice; a duplicate would corrupt cells.
      expect(byCell(d), byCell(routeB(folder)));
      expect(root.listSync(), isEmpty);
    });

    test('an engine error in a tile is the usual ImportFailed, and the tiles are deleted', () async {
      final engine = _TilingTruth(png, firstRead, truth, plan, failTile: 2);
      final r = await OcrScreenshotImporter(engine: () => engine, tempRoot: root)
          .importScreenshots([png], layouts: allLayouts);
      expect((r as ImportFailed).message, contains('could not be read'));
      expect(engine.paths, hasLength(4));
      expect(root.listSync(), isEmpty);
    });

    test('large-text phone shots: exactly one read per screenshot, nothing written', () async {
      final ocr = _Counting(SyntheticOcr(gridFromCopyFile(copyOf(winter)), phoneTruthMap));
      ready(await OcrScreenshotImporter(engine: () => ocr, tempRoot: root)
          .importScreenshots(phoneShots, layouts: allLayouts));
      expect(ocr.paths, phoneShots);
      expect(root.listSync(), isEmpty);
    });
  }, skip: File(recording).existsSync() ? false : 'ML Kit recordings not present (user data, not in git)');

  test('ScreenshotImporter contract', () {
    expect(OcrScreenshotImporter(), isA<ScreenshotImporter>());
  });
}

/// Whole-image read -> [first]; tile `t<i>` -> the words of [truth] whose centre
/// lies in tile i's source rectangle, in that tile's scaled pixels.
class _TilingTruth implements OcrEngine {
  _TilingTruth(this.source, this.first, this.truth, this.plan, {this.failTile});
  final String source;
  final OcrPage first;
  final OcrPage truth;
  final List<Tile> plan;
  final int? failTile;
  final paths = <String>[];

  @override
  Future<OcrPage> read(String imagePath) async {
    paths.add(imagePath);
    if (imagePath == source) return first;
    expect(File(imagePath).existsSync(), isTrue);
    final i = int.parse(RegExp(r'\.t(\d+)\.png$').firstMatch(imagePath)!.group(1)!);
    if (i == failTile) throw StateError('native crash');
    final t = plan[i];
    double x(double v) => (v - t.srcLeft) * t.scaleX;
    double y(double v) => (v - t.srcTop) * t.scaleY;
    return OcrPage([
      for (final w in truth.words)
        if (w.box.centerX >= t.srcLeft &&
            w.box.centerX < t.srcRight &&
            w.box.centerY >= t.srcTop &&
            w.box.centerY < t.srcBottom)
          OcrWord(w.text, OcrBox(x(w.box.left), y(w.box.top), x(w.box.right), y(w.box.bottom))),
    ]);
  }

  @override
  Future<void> close() async {}
}

class _Counting implements OcrEngine {
  _Counting(this.inner);
  final OcrEngine inner;
  final paths = <String>[];
  @override
  Future<OcrPage> read(String imagePath) {
    paths.add(imagePath);
    return inner.read(imagePath);
  }

  @override
  Future<void> close() => inner.close();
}

class _Crashing implements OcrEngine {
  @override
  Future<OcrPage> read(String imagePath) => throw StateError('native crash');
  @override
  Future<void> close() async {}
}
