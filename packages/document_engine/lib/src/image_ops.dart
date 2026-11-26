import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// How a redaction region is rendered. Both styles are *secure* because the
/// underlying pixels are overwritten before encoding. Blur/pixelation are
/// intentionally not offered: they are cosmetic and can be reversible.
enum RedactionStyle { blackout, whiteout }

/// A rectangle in image pixel coordinates.
class RedactionRect {
  const RedactionRect(this.left, this.top, this.right, this.bottom,
      {this.style = RedactionStyle.blackout});

  final double left;
  final double top;
  final double right;
  final double bottom;
  final RedactionStyle style;
}

/// A decoded, orientation-corrected, metadata-free PNG.
class NormalizedImage {
  const NormalizedImage(this.png, this.width, this.height, {required this.downscaled});

  final Uint8List png;
  final int width;
  final int height;

  /// True if the original was larger than the processing limit.
  final bool downscaled;
}

class DocumentFormatException implements Exception {
  const DocumentFormatException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Export encodings for images.
enum ImageExportFormat { png, jpeg }

/// Removes EXIF, ICC, and PNG text chunks from a decoded image in place.
void stripMetadata(img.Image image) {
  image.exif = img.ExifData();
  image.iccProfile = null;
  image.textData = null;
}

/// Decodes [bytes] (PNG, JPEG, WebP, GIF, BMP, TIFF), applies the EXIF
/// orientation, downsizes to [maxDimension], strips metadata and re-encodes
/// as PNG. The original bytes are never modified.
NormalizedImage normalizeImage(Uint8List bytes, {int maxDimension = 2600}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const DocumentFormatException('This file is not a supported image.');
  }
  var image = img.bakeOrientation(decoded);
  var downscaled = false;
  final longest = image.width > image.height ? image.width : image.height;
  if (longest > maxDimension) {
    downscaled = true;
    image = image.width >= image.height
        ? img.copyResize(image, width: maxDimension, interpolation: img.Interpolation.average)
        : img.copyResize(image, height: maxDimension, interpolation: img.Interpolation.average);
  }
  stripMetadata(image);
  return NormalizedImage(img.encodePng(image, level: 4), image.width, image.height,
      downscaled: downscaled);
}

/// A page image enlarged for text recognition and the factor used.
class OcrImage {
  const OcrImage(this.png, this.factor);
  final Uint8List png;

  /// Multiply OCR boxes by `1 / factor` to map them back to the page.
  final double factor;
}

/// Words shorter than this (in pixels) are too small for reliable OCR.
const smallTextHeight = 14.0;

/// Median height of recognised words, used to decide whether to enlarge.
double medianWordHeight(Iterable<double> heights) {
  final h = heights.where((v) => v > 0).toList()..sort();
  return h.isEmpty ? 0 : h[h.length ~/ 2];
}

/// How much to enlarge a page whose words are [wordHeight] pixels tall so
/// they reach about 22 px, which OCR engines read well. Returns 1 when the
/// text is already large enough: enlarging normal-sized text can make an
/// engine skip whole lines.
double ocrScaleFor(double wordHeight, int longestSide, {double maxFactor = 2.5, int maxSide = 3000}) {
  if (wordHeight <= 0 || wordHeight >= smallTextHeight || longestSide <= 0) return 1;
  var f = 22 / wordHeight;
  if (f > maxFactor) f = maxFactor;
  final cap = maxSide / longestSide;
  if (f > cap) f = cap;
  return f < 1.3 ? 1 : f;
}

/// Small print (e.g. a phone photo of a letter) is often only a few pixels
/// tall and gets misread. Enlarges the page by [factor], or, without one,
/// pages whose longest side is below [target] by up to [maxFactor]. Only used
/// for recognition, never exported.
OcrImage upscaleForOcr(Uint8List png, {double? factor, int target = 2400, double maxFactor = 2.5}) {
  final decoded = img.decodeImage(png);
  if (decoded == null) return OcrImage(png, 1);
  final longest = decoded.width > decoded.height ? decoded.width : decoded.height;
  var f = factor ?? target / longest;
  if (f > maxFactor) f = maxFactor;
  if (f < 1.3) return OcrImage(png, 1);
  final resized = img.copyResize(
    decoded,
    width: (decoded.width * f).round(),
    height: (decoded.height * f).round(),
    interpolation: img.Interpolation.cubic,
  );
  stripMetadata(resized);
  return OcrImage(img.encodePng(resized, level: 1), f);
}

/// Wraps raw BGRA pixels (e.g. a rendered PDF page) into a metadata-free PNG.
Uint8List pngFromBgra(Uint8List bgra, int width, int height) {
  final image = img.Image.fromBytes(
    width: width,
    height: height,
    bytes: bgra.buffer,
    bytesOffset: bgra.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.bgra,
  );
  stripMetadata(image);
  return img.encodePng(image, level: 4);
}

/// Burns opaque rectangles into the pixels and returns a new, metadata-free
/// image. Pixels under each rectangle are overwritten, so the removed content
/// cannot be recovered from the output.
Uint8List burnRedactions(
  Uint8List imageBytes,
  List<RedactionRect> rects, {
  ImageExportFormat format = ImageExportFormat.png,
  int jpegQuality = 92,
}) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw const DocumentFormatException('Could not decode the page image.');
  }
  // Work on a fresh RGB(A) copy so palette images can take arbitrary colours.
  final image = decoded.convert(numChannels: decoded.numChannels < 3 ? 3 : decoded.numChannels);
  for (final r in rects) {
    final x1 = r.left.floor().clamp(0, image.width - 1);
    final y1 = r.top.floor().clamp(0, image.height - 1);
    final x2 = r.right.ceil().clamp(0, image.width - 1);
    final y2 = r.bottom.ceil().clamp(0, image.height - 1);
    if (x2 <= x1 || y2 <= y1) continue;
    final color = r.style == RedactionStyle.blackout
        ? img.ColorRgba8(0, 0, 0, 255)
        : img.ColorRgba8(255, 255, 255, 255);
    img.fillRect(image, x1: x1, y1: y1, x2: x2, y2: y2, color: color, alphaBlend: false);
  }
  stripMetadata(image);
  return encodeImage(image, format, jpegQuality: jpegQuality);
}

/// Re-encodes [imageBytes] in [format] with all metadata removed.
Uint8List reencode(Uint8List imageBytes, ImageExportFormat format, {int jpegQuality = 92}) {
  final decoded = img.decodeImage(imageBytes);
  if (decoded == null) {
    throw const DocumentFormatException('Could not decode the image.');
  }
  stripMetadata(decoded);
  return encodeImage(decoded, format, jpegQuality: jpegQuality);
}

Uint8List encodeImage(img.Image image, ImageExportFormat format, {int jpegQuality = 92}) {
  switch (format) {
    case ImageExportFormat.png:
      return img.encodePng(image, level: 6);
    case ImageExportFormat.jpeg:
      final rgb = image.numChannels == 4 ? image.convert(numChannels: 3) : image;
      stripMetadata(rgb);
      return img.encodeJpg(rgb, quality: jpegQuality);
  }
}

/// Reads image dimensions without keeping the decoded image.
(int, int)? imageSize(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  return (decoded.width, decoded.height);
}

/// True when the encoded image carries EXIF data (used by tests and the
/// export verification step).
bool hasExif(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return false;
  return !decoded.exif.isEmpty;
}

/// Average luminance (0-255) of a rectangle; used by tests to verify burns.
double averageLuminance(Uint8List bytes, int x1, int y1, int x2, int y2) {
  final decoded = img.decodeImage(bytes)!;
  var sum = 0.0;
  var n = 0;
  for (var y = y1; y < y2; y++) {
    for (var x = x1; x < x2; x++) {
      final p = decoded.getPixel(x, y);
      sum += 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}
