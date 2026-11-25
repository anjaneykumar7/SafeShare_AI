import 'dart:convert';
import 'dart:typed_data';

import 'package:document_engine/document_engine.dart';
import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models/document.dart';
import '../scanning/scan_session_state.dart';

enum ExportFormat {
  png('PNG', 'Lossless image'),
  jpeg('JPEG', 'Smaller image'),
  pdf('PDF', 'Rebuilt, image-only PDF'),
  text('Text', 'Sanitized text (.txt)');

  const ExportFormat(this.label, this.description);
  final String label;
  final String description;
}

class ExportArtifact {
  const ExportArtifact(this.bytes, this.fileName, this.mimeType);
  final Uint8List bytes;
  final String fileName;
  final String mimeType;
}

/// A finished export. Contains only redacted / sanitized bytes.
class ExportResult {
  const ExportResult({
    required this.files,
    required this.format,
    required this.verified,
    required this.redactions,
    required this.documentName,
    required this.documentKind,
    required this.checks,
  });

  final List<ExportArtifact> files;
  final ExportFormat format;
  final bool verified;
  final int redactions;
  final String documentName;
  final String documentKind;

  /// Human-readable list of what was verified for this output.
  final List<String> checks;

  int get totalBytes => files.fold(0, (s, f) => s + f.bytes.length);
}

abstract final class ExportService {
  static List<ExportFormat> formatsFor(DocumentKind kind) => switch (kind) {
        DocumentKind.image => const [ExportFormat.png, ExportFormat.jpeg, ExportFormat.pdf, ExportFormat.text],
        DocumentKind.pdf => const [ExportFormat.pdf, ExportFormat.png, ExportFormat.text],
        DocumentKind.text => const [ExportFormat.text, ExportFormat.pdf],
      };

  static Future<ExportResult> build(ScanSessionState s, ExportFormat format) async {
    final doc = s.document!;
    final out = s.output!;
    final base = '${doc.baseName.replaceAll(RegExp(r'[^\w\-. ]'), '_')}_redacted';
    final files = <ExportArtifact>[];
    final checks = <String>[
      'Original file left unchanged on this device',
      '${out.redactionCount} redaction${out.redactionCount == 1 ? '' : 's'} applied',
    ];
    switch (format) {
      case ExportFormat.png:
        for (var i = 0; i < out.pages.length; i++) {
          final suffix = out.pages.length > 1 ? '_p${i + 1}' : '';
          files.add(ExportArtifact(out.pages[i].png, '$base$suffix.png', 'image/png'));
        }
        checks.add('Redactions burned into pixels');
        checks.add('EXIF, ICC and text metadata removed');
      case ExportFormat.jpeg:
        for (var i = 0; i < out.pages.length; i++) {
          final suffix = out.pages.length > 1 ? '_p${i + 1}' : '';
          files.add(ExportArtifact(reencode(out.pages[i].png, ImageExportFormat.jpeg, jpegQuality: 90),
              '$base$suffix.jpg', 'image/jpeg'));
        }
        checks.add('Redactions burned into pixels');
        checks.add('EXIF metadata removed');
      case ExportFormat.pdf:
        if (doc.kind == DocumentKind.text) {
          files.add(ExportArtifact(await buildSanitizedTextPdf(out.sanitizedText), '$base.pdf', 'application/pdf'));
          checks.add('PDF built from sanitized text only');
        } else {
          files.add(ExportArtifact(await buildRasterPdf(out.pages), '$base.pdf', 'application/pdf'));
          checks.add('New PDF rebuilt from redacted page images');
          checks.add('No text layer, attachments, annotations or document metadata');
        }
      case ExportFormat.text:
        files.add(ExportArtifact(Uint8List.fromList(utf8.encode(out.sanitizedText)), '$base.txt', 'text/plain'));
        checks.add('Sensitive values replaced with placeholders');
    }
    if (out.verified) {
      checks.add(out.pixelScanPerformed
          ? 'Residual scan passed (sanitized text + OCR of redacted pixels)'
          : 'Residual scan of sanitized text passed');
    }
    return ExportResult(
      files: files,
      format: format,
      verified: out.verified,
      redactions: out.redactionCount,
      documentName: doc.name,
      documentKind: doc.kind.label,
      checks: checks,
    );
  }

  /// Opens the native share sheet (Web Share API or download on the web).
  static Future<bool> share(ExportResult r) async {
    final result = await SharePlus.instance.share(ShareParams(
      files: [for (final f in r.files) XFile.fromData(f.bytes, mimeType: f.mimeType, name: f.fileName)],
      fileNameOverrides: [for (final f in r.files) f.fileName],
      title: 'Redacted with SafeShare AI',
    ));
    return result.status != ShareResultStatus.unavailable;
  }

  /// Saves via the system "save as" dialog (download on the web).
  static Future<bool> save(ExportResult r) async {
    var saved = false;
    for (final f in r.files) {
      final uri = await FilePicker.saveFile(fileName: f.fileName, bytes: f.bytes, mimeType: f.mimeType);
      saved = saved || uri != null;
    }
    return saved;
  }
}
