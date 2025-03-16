// CONTRACT (MD/decisions.md DEC-021). The import UI codes against this;
// lane/ocr implements it. Change it only through the manager.
import 'slot_template.dart';
import 'text_importer.dart';

/// Route A: turns one or more screenshots of the VTOP Time Table into a draft.
///
/// A phone usually needs several screenshots to cover the grid (8 on an S23
/// Ultra in landscape, MD/pain.md); the implementation joins them. The result is
/// the same [ImportOutcome] as route B/C, with `ImportSource.screenshots` and
/// OCR doubts mapped onto `Certainty` (confirmed / inferred / doubtful).
abstract interface class ScreenshotImporter {
  /// [imagePaths] are local image files in the order the student took them.
  /// Never throws: unreadable input comes back as [ImportFailed] with a reason.
  Future<ImportOutcome> importScreenshots(
    List<String> imagePaths, {
    required List<SlotTemplate> layouts,
  });
}

/// Used until screenshot reading is built in.
class UnavailableScreenshotImporter implements ScreenshotImporter {
  const UnavailableScreenshotImporter();

  @override
  Future<ImportOutcome> importScreenshots(List<String> imagePaths,
          {required List<SlotTemplate> layouts}) async =>
      const ImportFailed('Reading screenshots is not available in this version yet. '
          'Use "Copy the page" instead.');
}
