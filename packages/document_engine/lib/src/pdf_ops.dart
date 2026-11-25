import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// A rendered page image (already redacted) and its size in pixels.
class PageImage {
  const PageImage(this.png, this.width, this.height);

  final Uint8List png;
  final int width;
  final int height;
}

/// Builds a brand-new PDF in which every page is a single image.
///
/// The output has no text layer, no annotations, no attachments, no outline
/// and no document information dictionary, so content removed by redaction
/// cannot be recovered by selecting or extracting text. Trade-off: larger
/// files and no selectable text.
Future<Uint8List> buildRasterPdf(List<PageImage> pages, {double dpi = 150}) async {
  if (pages.isEmpty) throw ArgumentError('At least one page is required.');
  // No title/author/creator/producer → no /Info dictionary is written.
  final doc = pw.Document();
  for (final page in pages) {
    final widthPt = page.width / dpi * 72;
    final heightPt = page.height / dpi * 72;
    final image = pw.MemoryImage(page.png);
    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat(widthPt, heightPt, marginAll: 0),
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(image, fit: pw.BoxFit.fill, width: widthPt, height: heightPt),
      ),
    );
  }
  return doc.save();
}

/// Builds a simple text PDF from already-sanitized text (used for pasted text
/// exports). Only sanitized text may be passed in.
Future<Uint8List> buildSanitizedTextPdf(String sanitizedText, {String? heading}) async {
  final doc = pw.Document();
  final paragraphs = sanitizedText.split('\n');
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => [
        if (heading != null)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 16),
            child: pw.Text(heading, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
          ),
        for (final p in paragraphs)
          pw.Padding(
            padding: const pw.EdgeInsets.only(bottom: 4),
            child: pw.Text(_latinSafe(p), style: const pw.TextStyle(fontSize: 11)),
          ),
      ],
    ),
  );
  return doc.save();
}

/// The built-in PDF font only covers Latin-1; replace other characters so
/// export never fails (e.g. the rupee sign becomes "INR ").
String _latinSafe(String s) {
  final b = StringBuffer();
  for (final r in s.runes) {
    if (r == 0x20B9) {
      b.write('INR ');
    } else if (r == 0x2022) {
      b.write('*');
    } else if (r == 0x2013 || r == 0x2014) {
      b.write('-');
    } else if (r == 0x2018 || r == 0x2019) {
      b.write("'");
    } else if (r == 0x201C || r == 0x201D) {
      b.write('"');
    } else if (r < 256) {
      b.writeCharCode(r);
    } else {
      b.write('?');
    }
  }
  return b.toString();
}
