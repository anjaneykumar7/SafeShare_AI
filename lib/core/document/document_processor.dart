import 'dart:convert';
import 'dart:math' as math;

import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Rect, Size;
import 'package:pdfrx/pdfrx.dart';

import '../models/document.dart';

class ImportException implements Exception {
  const ImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// A page rendered to a clean PNG, optionally with an embedded text layer.
class PreparedPage {
  const PreparedPage({
    required this.index,
    required this.png,
    required this.width,
    required this.height,
    this.textLayer,
  });

  final int index;
  final Uint8List png;
  final int width;
  final int height;

  /// Words from a PDF's own text layer (with geometry), if it had one.
  final TokenizedPage? textLayer;
}

/// Identifies, validates and rasterises imported files. Everything happens
/// locally; originals are never modified.
class DocumentProcessor {
  const DocumentProcessor();

  static String extensionOf(String name) {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }

  /// Detects the document kind from magic bytes, falling back to extension.
  static DocumentKind? sniffKind(String name, Uint8List bytes) {
    bool starts(List<int> sig) =>
        bytes.length >= sig.length && List.generate(sig.length, (i) => bytes[i] == sig[i]).every((x) => x);
    if (starts([0x25, 0x50, 0x44, 0x46])) return DocumentKind.pdf; // %PDF
    if (starts([0x89, 0x50, 0x4E, 0x47]) || // PNG
        starts([0xFF, 0xD8, 0xFF]) || // JPEG
        starts([0x47, 0x49, 0x46]) || // GIF
        starts([0x42, 0x4D]) || // BMP
        (starts([0x52, 0x49, 0x46, 0x46]) && bytes.length > 12 && bytes[8] == 0x57)) {
      // RIFF....WEBP
      return DocumentKind.image;
    }
    final ext = extensionOf(name);
    if (ImportLimits.textExtensions.contains(ext)) return DocumentKind.text;
    if (ext == 'pdf') return DocumentKind.pdf;
    if (ImportLimits.imageExtensions.contains(ext)) return DocumentKind.image;
    return null;
  }

  static String mimeFor(DocumentKind kind, String name) {
    switch (kind) {
      case DocumentKind.pdf:
        return 'application/pdf';
      case DocumentKind.text:
        return 'text/plain';
      case DocumentKind.image:
        final ext = extensionOf(name);
        return switch (ext) {
          'jpg' || 'jpeg' => 'image/jpeg',
          'webp' => 'image/webp',
          'gif' => 'image/gif',
          'bmp' => 'image/bmp',
          _ => 'image/png',
        };
    }
  }

  /// Validates size/type and builds an [ImportedDocument].
  ImportedDocument fromBytes({
    required String id,
    required String name,
    required Uint8List bytes,
    required ImportSource source,
  }) {
    if (bytes.isEmpty) throw const ImportException('The selected file is empty.');
    final kind = sniffKind(name, bytes);
    if (kind == null) {
      throw const ImportException(
          'Unsupported file type. Use an image (PNG, JPEG, WebP), a PDF, or a text file.');
    }
    switch (kind) {
      case DocumentKind.image:
        if (bytes.length > ImportLimits.maxImageBytes) {
          throw const ImportException('Images must be 20 MB or smaller.');
        }
      case DocumentKind.pdf:
        if (bytes.length > ImportLimits.maxPdfBytes) {
          throw const ImportException('PDFs must be 20 MB or smaller.');
        }
      case DocumentKind.text:
        String text;
        try {
          text = const Utf8Decoder(allowMalformed: false).convert(bytes);
        } on FormatException {
          throw const ImportException('This text file is not valid UTF-8.');
        }
        return fromText(id: id, name: name, text: text, source: source);
    }
    return ImportedDocument(
      id: id,
      name: name,
      kind: kind,
      mimeType: mimeFor(kind, name),
      source: source,
      bytes: bytes,
    );
  }

  ImportedDocument fromText({
    required String id,
    required String name,
    required String text,
    required ImportSource source,
  }) {
    if (text.trim().isEmpty) throw const ImportException('There is no text to analyze.');
    if (text.length > ImportLimits.maxTextChars) {
      throw const ImportException('Text is too long (max 200,000 characters).');
    }
    return ImportedDocument(
      id: id,
      name: name,
      kind: DocumentKind.text,
      mimeType: 'text/plain',
      source: source,
      text: text,
    );
  }

  /// Renders the document into pages. Images are normalised (orientation,
  /// size, metadata stripped); PDFs are rasterised and their text layer read.
  Future<List<PreparedPage>> preparePages(
    ImportedDocument doc, {
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    switch (doc.kind) {
      case DocumentKind.text:
        return const [];
      case DocumentKind.image:
        final normalized = await compute(_normalize, doc.bytes!);
        onProgress?.call(1);
        return [
          PreparedPage(index: 0, png: normalized.png, width: normalized.width, height: normalized.height),
        ];
      case DocumentKind.pdf:
        return _preparePdf(doc, onProgress: onProgress, isCancelled: isCancelled);
    }
  }

  Future<List<PreparedPage>> _preparePdf(
    ImportedDocument doc, {
    void Function(double progress)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final PdfDocument pdf;
    try {
      // Copy: on the web the buffer may be transferred to a worker.
      pdf = await PdfDocument.openData(
        Uint8List.fromList(doc.bytes!),
        sourceName: 'shareless-${doc.id}',
        firstAttemptByEmptyPassword: true,
      );
    } on PdfPasswordException {
      throw const ImportException('Password-protected PDFs are not supported yet.');
    } catch (e) {
      throw ImportException('This PDF could not be opened ($e).');
    }
    try {
      final pages = pdf.pages;
      if (pages.isEmpty) throw const ImportException('This PDF has no pages.');
      if (pages.length > ImportLimits.maxPdfPages) {
        throw const ImportException('PDFs are limited to 20 pages in this version.');
      }
      final out = <PreparedPage>[];
      for (var i = 0; i < pages.length; i++) {
        if (isCancelled?.call() ?? false) break;
        final page = pages[i];
        // ~170 DPI, longest side capped at 2000 px.
        final scale = math.min(170 / 72, 2000 / math.max(page.width, page.height));
        final w = (page.width * scale).round();
        final h = (page.height * scale).round();
        final image = await page.render(
          fullWidth: w.toDouble(),
          fullHeight: h.toDouble(),
          backgroundColor: 0xFFFFFFFF,
        );
        if (image == null) throw ImportException('Page ${i + 1} could not be rendered.');
        final png = pngFromBgra(image.pixels, image.width, image.height);
        final iw = image.width;
        final ih = image.height;
        image.dispose();
        TokenizedPage? layer;
        try {
          final text = await page.loadStructuredText();
          layer = _tokensFromPdfText(text, page, i, iw.toDouble(), ih.toDouble());
        } catch (_) {
          layer = null;
        }
        out.add(PreparedPage(index: i, png: png, width: iw, height: ih, textLayer: layer));
        onProgress?.call((i + 1) / pages.length);
      }
      return out;
    } finally {
      await pdf.dispose();
    }
  }

  TokenizedPage? _tokensFromPdfText(PdfPageText text, PdfPage page, int pageIndex, double w, double h) {
    final full = text.fullText;
    if (full.trim().isEmpty || text.charRects.length != full.length) return null;
    final size = Size(w, h);
    final tokens = <OcrToken>[];
    var line = 0;
    double? lineCenter;
    double? lineHeight;
    var cursor = 0;
    for (final m in RegExp(r'\S+').allMatches(full)) {
      Rect? box;
      for (var c = m.start; c < m.end; c++) {
        final r = text.charRects[c];
        if (r.isEmpty) continue;
        final rr = r.toRect(page: page, scaledPageSize: size);
        box = box == null ? rr : box.expandToInclude(rr);
      }
      if (box == null) continue;
      final newline = full.substring(cursor, m.start).contains('\n');
      final center = box.center.dy;
      if (lineCenter != null &&
          (newline || (center - lineCenter).abs() > (lineHeight ?? box.height) * 0.6)) {
        line++;
      }
      lineCenter = center;
      lineHeight = box.height;
      cursor = m.end;
      tokens.add(OcrToken(
        id: 't_${tokens.length}',
        text: m.group(0)!,
        box: TextBox(box.left, box.top, box.right, box.bottom),
        lineIndex: line,
        pageIndex: pageIndex,
      ));
    }
    if (tokens.length < 2) return null;
    return TokenizedPage.fromTokens(tokens, pageIndex: pageIndex, width: w, height: h);
  }
}

NormalizedImage _normalize(Uint8List bytes) {
  try {
    return normalizeImage(bytes);
  } on DocumentFormatException catch (e) {
    throw ImportException(e.message);
  }
}

/// Burns redactions for one page (top-level so it can run in an isolate).
Uint8List burnPage(BurnRequest r) => burnRedactions(r.png, r.rects, format: r.format);

class BurnRequest {
  const BurnRequest(this.png, this.rects, {this.format = ImageExportFormat.png});
  final Uint8List png;
  final List<RedactionRect> rects;
  final ImageExportFormat format;
}
