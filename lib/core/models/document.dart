import 'dart:typed_data';

import 'package:detection_engine/detection_engine.dart';

enum DocumentKind {
  image('Image'),
  pdf('PDF'),
  text('Text');

  const DocumentKind(this.label);
  final String label;
}

enum ImportSource {
  gallery('Gallery'),
  camera('Camera'),
  file('Files'),
  paste('Pasted text'),
  sample('Sample'),
  shared('Shared from an app');

  const ImportSource(this.label);
  final String label;
}

/// Limits from PRD §13 (MVP).
abstract final class ImportLimits {
  static const maxImageBytes = 20 * 1024 * 1024;
  static const maxPdfBytes = 20 * 1024 * 1024;
  static const maxPdfPages = 20;
  static const maxTextChars = 200000;
  static const imageExtensions = {'png', 'jpg', 'jpeg', 'webp', 'gif', 'bmp'};
  static const textExtensions = {'txt', 'log', 'json', 'env', 'csv', 'md', 'yaml', 'yml', 'xml', 'ini', 'conf'};
}

/// The user's original input. Kept in memory only; never modified, never
/// uploaded, never written to history.
class ImportedDocument {
  ImportedDocument({
    required this.id,
    required this.name,
    required this.kind,
    required this.mimeType,
    required this.source,
    this.bytes,
    this.text,
    DateTime? importedAt,
  }) : importedAt = importedAt ?? DateTime.now();

  final String id;
  final String name;
  final DocumentKind kind;
  final String mimeType;
  final ImportSource source;
  final Uint8List? bytes;
  final String? text;
  final DateTime importedAt;

  int get sizeBytes => bytes?.length ?? (text?.length ?? 0);

  String get baseName {
    final dot = name.lastIndexOf('.');
    return dot > 0 ? name.substring(0, dot) : name;
  }
}

/// Where a page's text came from.
enum TextSource {
  ocr('On-device OCR'),
  pdfTextLayer('PDF text layer'),
  plain('Pasted text'),
  none('No text recognised');

  const TextSource(this.label);
  final String label;
}

/// A page rendered to a metadata-free PNG plus its recognised text.
class PageData {
  const PageData({
    required this.index,
    required this.png,
    required this.width,
    required this.height,
    required this.text,
    required this.textSource,
  });

  final int index;
  final Uint8List png;
  final int width;
  final int height;
  final TokenizedPage text;
  final TextSource textSource;

  PageData copyWith({Uint8List? png, int? width, int? height, TokenizedPage? text, TextSource? textSource}) {
    return PageData(
      index: index,
      png: png ?? this.png,
      width: width ?? this.width,
      height: height ?? this.height,
      text: text ?? this.text,
      textSource: textSource ?? this.textSource,
    );
  }
}

/// A user-drawn redaction rectangle in page pixel coordinates.
class ManualRegion {
  const ManualRegion({required this.id, required this.pageIndex, required this.rect});

  final String id;
  final int pageIndex;
  final TextBox rect;
}
