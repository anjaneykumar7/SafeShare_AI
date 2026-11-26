import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:document_engine/document_engine.dart';
import 'package:image/image.dart' as img;
import 'package:test/test.dart';

Uint8List jpegWithExif() {
  final image = img.Image(width: 120, height: 80);
  img.fill(image, color: img.ColorRgb8(200, 220, 255));
  img.fillRect(image, x1: 20, y1: 20, x2: 100, y2: 40, color: img.ColorRgb8(10, 10, 10));
  image.exif.imageIfd['Make'] = 'SyntheticCam';
  image.exif.imageIfd['Model'] = 'TestModel';
  image.exif.gpsIfd['GPSLatitudeRef'] = 'N';
  return img.encodeJpg(image);
}

/// Inflates every Flate stream in a PDF so tests can inspect page content.
String inflateAllStreams(Uint8List pdf) {
  final raw = latin1.decode(pdf);
  final out = StringBuffer(raw);
  final re = RegExp(r'stream\r?\n');
  for (final m in re.allMatches(raw)) {
    final end = raw.indexOf('endstream', m.end);
    if (end < 0) continue;
    final bytes = pdf.sublist(m.end, end);
    try {
      out.write(latin1.decode(ZLibCodec().decode(bytes), allowInvalid: true));
    } catch (_) {
      // Not deflated (e.g. image data); ignore.
    }
  }
  return out.toString();
}

void main() {
  test('fixture really carries EXIF', () {
    expect(hasExif(jpegWithExif()), isTrue);
  });

  test('normalizeImage strips EXIF and outputs PNG', () {
    final n = normalizeImage(jpegWithExif());
    expect(hasExif(n.png), isFalse);
    expect(n.png.sublist(1, 4), utf8.encode('PNG'));
    expect((n.width, n.height), (120, 80));
  });

  test('normalizeImage downsizes large images', () {
    final big = img.encodePng(img.Image(width: 4000, height: 1000));
    final n = normalizeImage(big, maxDimension: 2000);
    expect(n.width, 2000);
    expect(n.downscaled, isTrue);
  });

  test('upscaleForOcr enlarges small pages only', () {
    final small = img.encodePng(img.Image(width: 800, height: 1000));
    final up = upscaleForOcr(small);
    expect(up.factor, 2.4);
    expect(imageSize(up.png), (1920, 2400));
    final large = img.encodePng(img.Image(width: 2000, height: 2600));
    expect(upscaleForOcr(large).factor, 1);
    expect(upscaleForOcr(small, factor: 1.5).factor, 1.5);
  });

  test('only small text is enlarged for OCR', () {
    expect(medianWordHeight([9, 22, 10, 8, 0]), 10);
    // 22 px words (a normal screenshot) are read as they are.
    expect(ocrScaleFor(22, 1640), 1);
    // 9 px words on a small photo are enlarged, up to 2.5x.
    expect(ocrScaleFor(9, 1000), 2.4444444444444446);
    expect(ocrScaleFor(4, 1000), 2.5);
    // Never beyond 3000 px on the longest side.
    expect(ocrScaleFor(9, 2000), 1.5);
    expect(ocrScaleFor(0, 1000), 1);
  });

  test('burnRedactions overwrites pixels and strips metadata', () {
    final src = jpegWithExif();
    final out = burnRedactions(src, const [RedactionRect(10, 10, 60, 50)]);
    expect(hasExif(out), isFalse);
    expect(averageLuminance(out, 12, 12, 58, 48), lessThan(1));
    // Area outside the box is untouched (light background).
    expect(averageLuminance(out, 70, 50, 110, 75), greaterThan(150));
  });

  test('whiteout and JPEG export', () {
    final out = burnRedactions(jpegWithExif(), const [
      RedactionRect(20, 20, 100, 40, style: RedactionStyle.whiteout),
    ], format: ImageExportFormat.jpeg);
    expect(hasExif(out), isFalse);
    expect(averageLuminance(out, 24, 24, 96, 36), greaterThan(240));
  });

  test('raster PDF has no text layer and no info dictionary', () async {
    final page = burnRedactions(jpegWithExif(), const [RedactionRect(10, 10, 60, 50)]);
    final pdf = await buildRasterPdf([PageImage(page, 120, 80), PageImage(page, 120, 80)]);
    expect(latin1.decode(pdf.sublist(0, 5)), '%PDF-');
    final content = inflateAllStreams(pdf);
    expect(content.contains(RegExp(r'\bBT\b')), isFalse, reason: 'no text objects');
    expect(content.contains('/Font'), isFalse);
    expect(content.contains('/Info'), isFalse);
    expect(content.contains('/Producer'), isFalse);
    expect(content.contains('/Annots'), isFalse);
    expect(content.contains('/EmbeddedFiles'), isFalse);
    expect(RegExp(r'/Type\s*/Page\b').allMatches(content).length, 2);
  });

  test('sanitized text PDF contains placeholders, not values', () async {
    final pdf = await buildSanitizedTextPdf('Bill to [NAME_1], total ₹12,500');
    final content = inflateAllStreams(pdf);
    expect(content.contains('NAME_1'), isTrue);
    expect(content.contains('/Info'), isFalse);
  });
}
