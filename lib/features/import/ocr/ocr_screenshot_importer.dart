import 'dart:io';

import '../screenshot_importer.dart';
import '../slot_template.dart';
import '../text_importer.dart';
import 'mlkit_ocr_engine.dart';
import 'ocr_draft.dart';
import 'ocr_engine.dart';
import 'pixel_image.dart';
import 'shot_reader.dart';
import 'stitcher.dart';
import 'table_detector.dart';
import 'tiler.dart';

/// Route A (MD/decisions.md DEC-011): screenshots of the VTOP Time Table ->
/// reviewable draft.
///
/// Per screenshot: find the ruled grid and the green cells in the pixels
/// ([detectTable], plain Dart), read the text ([OcrEngine], ML Kit on the phone),
/// put each character into its cell ([readShot]). Then join the screenshots
/// ([stitch]) and build the draft ([draftFromStitched]).
///
/// When the first read shows small text with most cells missed (whole-grid
/// screenshots, bugs.md O-09), the grid is read again in upscaled tiles
/// ([readTiled]); the tile reads replace the first read.
class OcrScreenshotImporter implements ScreenshotImporter {
  OcrScreenshotImporter({
    OcrEngine Function()? engine,
    this.loader = const UiImageLoader(),
    this.tempRoot,
  }) : _engine = engine ?? MlKitOcrEngine.new;

  final OcrEngine Function() _engine;
  final ImageLoader loader;

  /// Where tile PNGs are written (and deleted again); the OS temp folder when
  /// null. Tests point it at their own folder to check the cleanup.
  final Directory? tempRoot;

  @override
  Future<ImportOutcome> importScreenshots(List<String> imagePaths, {required List<SlotTemplate> layouts}) async {
    if (imagePaths.isEmpty) return const ImportFailed('Pick at least one screenshot of your Time Table.');
    OcrEngine? engine;
    try {
      engine = _engine();
      final shots = <ShotGrid>[];
      final notes = <String>[];
      for (var i = 0; i < imagePaths.length; i++) {
        final PixelImage image;
        try {
          image = await loader.load(imagePaths[i]);
        } on Object {
          return ImportFailed('Screenshot ${i + 1} could not be opened as an image. Pick it again.');
        }
        final lattice = detectTable(image);
        if (lattice == null) {
          notes.add('Screenshot ${i + 1} shows no timetable grid, so it was skipped.');
          continue;
        }
        var page = await engine.read(imagePaths[i]);
        // Small text that ML Kit mostly missed (bugs.md O-09): read the grid
        // again in upscaled tiles. Large-text phone shots never qualify and
        // keep this single read.
        final quality = measureRead(page, lattice);
        if (quality.needsTiling) {
          page = await readTiled(engine, imagePaths[i], image, lattice, quality.scale, tempRoot: tempRoot);
        }
        shots.add(readShot(i, lattice, page));
      }
      if (shots.isEmpty) {
        return const ImportFailed('No timetable grid was found in the screenshots. Open VTOP → '
            'Time Table, pick the semester, turn the phone sideways and take the screenshots there.');
      }
      return draftFromStitched(stitch(shots, layouts: layouts), extraNotes: notes);
    } on Object {
      return const ImportFailed('The screenshots could not be read. Try again, or use "Copy the page" instead.');
    } finally {
      try {
        await engine?.close();
      } on Object {
        // Closing a recogniser that failed to start is not the student's problem.
      }
    }
  }
}
