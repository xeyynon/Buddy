import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Decoded image pixels, RGBA, row by row.
class PixelImage {
  PixelImage(this.width, this.height, this.rgba) {
    if (rgba.length != width * height * 4) {
      throw ArgumentError('rgba has ${rgba.length} bytes, expected ${width * height * 4}');
    }
  }

  final int width;
  final int height;
  final Uint8List rgba;

  int r(int x, int y) => rgba[(y * width + x) * 4];
  int g(int x, int y) => rgba[(y * width + x) * 4 + 1];
  int b(int x, int y) => rgba[(y * width + x) * 4 + 2];
}

/// Decodes an image file. Behind an interface so tests can hand in pixels.
abstract interface class ImageLoader {
  Future<PixelImage> load(String path);
}

/// Decodes PNG / JPEG with Flutter's own codec (dart:ui): no extra package,
/// works on the phone and in `flutter test` (call from `test()`, not
/// `testWidgets`, whose fake clock can stall the codec).
class UiImageLoader implements ImageLoader {
  const UiImageLoader();

  @override
  Future<PixelImage> load(String path) async {
    final bytes = await File(path).readAsBytes();
    final codec = await ui.instantiateImageCodec(bytes);
    try {
      final frame = await codec.getNextFrame();
      final image = frame.image;
      try {
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        if (data == null) throw const FormatException('image could not be decoded');
        return PixelImage(image.width, image.height, data.buffer.asUint8List());
      } finally {
        image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }
}
