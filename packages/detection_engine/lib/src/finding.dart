import 'categories.dart';

/// Where a finding came from. Reported honestly in the UI.
enum DetectionSource {
  /// Regular expression, optionally confirmed by a checksum.
  rule('Pattern rule'),

  /// Deterministic keyword/context heuristic (e.g. text after "Bill To").
  contextRule('Context rule'),

  /// On-device language model, validated against source tokens.
  onDeviceAi('On-device AI'),

  /// Drawn or selected by the user.
  manual('Manual'),

  /// On-device face or barcode detection on the page image.
  visual('Visual detection');

  const DetectionSource(this.label);
  final String label;

  String get wireName => switch (this) {
        DetectionSource.rule => 'rule',
        DetectionSource.contextRule => 'context_rule',
        DetectionSource.onDeviceAi => 'on_device_ai',
        DetectionSource.manual => 'manual',
        DetectionSource.visual => 'visual',
      };
}

/// A sensitive span in a piece of text.
///
/// [start] and [end] are UTF-16 offsets into the text that was scanned
/// (`end` exclusive). [value] is the matched source text. It is kept in memory
/// only and never persisted or logged.
class Finding {
  const Finding({
    required this.id,
    required this.category,
    required this.severity,
    required this.confidence,
    required this.start,
    required this.end,
    required this.value,
    required this.source,
    this.pageIndex = 0,
    this.checksumVerified = false,
    this.reason,
  });

  final String id;
  final SensitiveCategory category;
  final Severity severity;

  /// Heuristic confidence estimate in [0, 1]. Not a calibrated probability.
  final double confidence;
  final int start;
  final int end;
  final String value;
  final DetectionSource source;
  final int pageIndex;
  final bool checksumVerified;

  /// Short human-readable explanation of why this was flagged.
  final String? reason;

  int get length => end - start;

  bool overlaps(Finding other) =>
      pageIndex == other.pageIndex && start < other.end && other.start < end;

  Finding copyWith({
    String? id,
    SensitiveCategory? category,
    Severity? severity,
    double? confidence,
    int? start,
    int? end,
    String? value,
    DetectionSource? source,
    int? pageIndex,
    bool? checksumVerified,
    String? reason,
  }) {
    return Finding(
      id: id ?? this.id,
      category: category ?? this.category,
      severity: severity ?? this.severity,
      confidence: confidence ?? this.confidence,
      start: start ?? this.start,
      end: end ?? this.end,
      value: value ?? this.value,
      source: source ?? this.source,
      pageIndex: pageIndex ?? this.pageIndex,
      checksumVerified: checksumVerified ?? this.checksumVerified,
      reason: reason ?? this.reason,
    );
  }

  /// Masked preview such as `ra••••@••••.com` for display in lists.
  String get maskedValue => maskValue(value);

  @override
  String toString() =>
      'Finding(${category.wireName}, p$pageIndex [$start,$end), ${severity.name}, '
      '${confidence.toStringAsFixed(2)}, ${source.wireName})';
}

/// Masks the middle of a value so lists never show full sensitive values.
String maskValue(String value) {
  final v = value.trim();
  if (v.length <= 4) return '•' * v.length;
  final keep = v.length <= 8 ? 1 : 2;
  final buffer = StringBuffer();
  for (var i = 0; i < v.length; i++) {
    final ch = v[i];
    final edge = i < keep || i >= v.length - keep;
    if (edge || ch == ' ' || ch == '@' || ch == '.' || ch == '-' || ch == '\n') {
      buffer.write(ch);
    } else {
      buffer.write('•');
    }
  }
  return buffer.toString();
}
