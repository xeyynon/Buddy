// Runs only on a phone: ML Kit is an Android/iOS platform channel, so it is not
// called by `flutter test`. Everything else in route A is plain Dart.
import 'dart:ui' show Rect;

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart' as mlkit;

import 'ocr_engine.dart';

/// [OcrEngine] backed by Google ML Kit text recognition v2 (Latin model,
/// bundled with the app, on-device; MD/decisions.md DEC-007).
class MlKitOcrEngine implements OcrEngine {
  MlKitOcrEngine() : _recognizer = mlkit.TextRecognizer(script: mlkit.TextRecognitionScript.latin);

  final mlkit.TextRecognizer _recognizer;

  @override
  Future<OcrPage> read(String imagePath) async {
    final result = await _recognizer.processImage(mlkit.InputImage.fromFilePath(imagePath));
    OcrBox box(Rect r) => OcrBox(r.left, r.top, r.right, r.bottom);
    return OcrPage([
      for (final block in result.blocks)
        for (final line in block.lines)
          for (final e in line.elements)
            OcrWord(
              e.text,
              box(e.boundingBox),
              confidence: e.confidence,
              symbols: [
                for (final s in e.symbols) OcrSymbol(s.text, box(s.boundingBox), confidence: s.confidence),
              ],
            ),
    ]);
  }

  @override
  Future<void> close() => _recognizer.close();
}
