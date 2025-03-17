/// What a text recogniser returns for one image, independent of the engine.
///
/// The screenshot importer only sees these plain types, so everything after the
/// OCR call (grid, stitching, snapping, draft) runs and is tested on a PC with
/// recorded or synthetic results. ML Kit itself runs only on a phone
/// (mlkit_ocr_engine.dart).
library;

/// An axis-aligned box in image pixels.
class OcrBox {
  const OcrBox(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerX => (left + right) / 2;
  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;

  List<double> toJson() => [left, top, right, bottom];

  static OcrBox fromJson(Object? json) {
    if (json is! List || json.length != 4 || json.any((v) => v is! num)) {
      throw const FormatException('box must be [left, top, right, bottom]');
    }
    final v = json.cast<num>();
    return OcrBox(v[0].toDouble(), v[1].toDouble(), v[2].toDouble(), v[3].toDouble());
  }

  @override
  String toString() => 'OcrBox($left,$top,$right,$bottom)';
}

/// One character with its box (ML Kit "symbol").
class OcrSymbol {
  const OcrSymbol(this.text, this.box, {this.confidence});
  final String text;
  final OcrBox box;

  /// 0..1 when the engine reports it, else null.
  final double? confidence;
}

/// One word (ML Kit "element"): text without spaces, its box, and, when the
/// engine gives them, its characters with their own boxes.
class OcrWord {
  const OcrWord(this.text, this.box, {this.confidence, this.symbols = const []});
  final String text;
  final OcrBox box;
  final double? confidence;
  final List<OcrSymbol> symbols;

  Map<String, Object?> toJson() => {
        't': text,
        'b': box.toJson(),
        if (confidence != null) 'c': confidence,
        if (symbols.isNotEmpty)
          's': [
            for (final s in symbols)
              {'t': s.text, 'b': s.box.toJson(), if (s.confidence != null) 'c': s.confidence},
          ],
      };

  static OcrWord fromJson(Object? json) {
    if (json is! Map || json['t'] is! String) throw const FormatException('word needs "t"');
    final symbols = json['s'];
    return OcrWord(
      json['t'] as String,
      OcrBox.fromJson(json['b']),
      confidence: (json['c'] as num?)?.toDouble(),
      symbols: [
        if (symbols is List)
          for (final s in symbols)
            if (s is Map && s['t'] is String)
              OcrSymbol(s['t'] as String, OcrBox.fromJson(s['b']),
                  confidence: (s['c'] as num?)?.toDouble()),
      ],
    );
  }
}

/// All words found in one image, in the engine's order.
class OcrPage {
  OcrPage(List<OcrWord> words) : words = List.unmodifiable(words);
  final List<OcrWord> words;

  Map<String, Object?> toJson() => {'words': [for (final w in words) w.toJson()]};

  /// Reads a recording made by [toJson] (e.g. dumped by the on-device test).
  static OcrPage fromJson(Object? json) {
    if (json is! Map || json['words'] is! List) throw const FormatException('no "words" list');
    return OcrPage([for (final w in json['words'] as List) OcrWord.fromJson(w)]);
  }
}

/// Reads the text in an image file. Implementations may throw; the importer
/// turns any error into an [ImportFailed] with a plain reason.
abstract interface class OcrEngine {
  Future<OcrPage> read(String imagePath);

  /// Frees native resources (no-op for fakes).
  Future<void> close();
}
