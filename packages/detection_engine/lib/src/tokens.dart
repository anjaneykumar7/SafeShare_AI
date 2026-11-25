/// Axis-aligned box in page pixel coordinates (origin top-left).
class TextBox {
  const TextBox(this.left, this.top, this.right, this.bottom);

  final double left;
  final double top;
  final double right;
  final double bottom;

  double get width => right - left;
  double get height => bottom - top;
  double get area => width <= 0 || height <= 0 ? 0 : width * height;
  bool get isEmpty => area == 0;

  TextBox union(TextBox other) => TextBox(
        left < other.left ? left : other.left,
        top < other.top ? top : other.top,
        right > other.right ? right : other.right,
        bottom > other.bottom ? bottom : other.bottom,
      );

  TextBox inflate(double delta) =>
      TextBox(left - delta, top - delta, right + delta, bottom + delta);

  TextBox clamp(double maxWidth, double maxHeight) => TextBox(
        left.clamp(0, maxWidth).toDouble(),
        top.clamp(0, maxHeight).toDouble(),
        right.clamp(0, maxWidth).toDouble(),
        bottom.clamp(0, maxHeight).toDouble(),
      );

  /// Area of the intersection with [other].
  double intersectionArea(TextBox other) {
    final l = left > other.left ? left : other.left;
    final t = top > other.top ? top : other.top;
    final r = right < other.right ? right : other.right;
    final b = bottom < other.bottom ? bottom : other.bottom;
    if (r <= l || b <= t) return 0;
    return (r - l) * (b - t);
  }

  Map<String, double> toJson() => {'l': left, 't': top, 'r': right, 'b': bottom};

  @override
  bool operator ==(Object other) =>
      other is TextBox &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom;

  @override
  int get hashCode => Object.hash(left, top, right, bottom);

  @override
  String toString() =>
      'TextBox(${left.toStringAsFixed(1)}, ${top.toStringAsFixed(1)}, ${right.toStringAsFixed(1)}, ${bottom.toStringAsFixed(1)})';
}

/// A recognised word with a stable ID (`t_12`) and its location.
class OcrToken {
  const OcrToken({
    required this.id,
    required this.text,
    required this.box,
    required this.lineIndex,
    this.pageIndex = 0,
  });

  final String id;
  final String text;
  final TextBox box;

  /// Tokens with the same line index are joined with a space; a change of
  /// line inserts a newline.
  final int lineIndex;
  final int pageIndex;
}

/// Text assembled from OCR tokens, with an exact mapping from character
/// offsets back to token IDs and bounding boxes.
class TokenizedPage {
  TokenizedPage._(this.pageIndex, this.text, this.tokens, this._starts, this._ends, this.width,
      this.height);

  /// Builds page text from tokens in reading order.
  factory TokenizedPage.fromTokens(
    List<OcrToken> tokens, {
    int pageIndex = 0,
    double width = 0,
    double height = 0,
  }) {
    final buffer = StringBuffer();
    final starts = <int>[];
    final ends = <int>[];
    int? lastLine;
    for (final t in tokens) {
      if (lastLine != null) buffer.write(t.lineIndex == lastLine ? ' ' : '\n');
      starts.add(buffer.length);
      buffer.write(t.text);
      ends.add(buffer.length);
      lastLine = t.lineIndex;
    }
    return TokenizedPage._(pageIndex, buffer.toString(), List.unmodifiable(tokens), starts, ends,
        width, height);
  }

  /// Splits plain text into word tokens (no geometry). Used for pasted text so
  /// on-device AI can reference token IDs the same way as for OCR output.
  factory TokenizedPage.fromPlainText(String text, {int pageIndex = 0}) {
    final tokens = <OcrToken>[];
    final starts = <int>[];
    final ends = <int>[];
    var line = 0;
    var cursor = 0;
    for (final m in RegExp(r'\S+').allMatches(text)) {
      line += '\n'.allMatches(text.substring(cursor, m.start)).length;
      cursor = m.start;
      tokens.add(OcrToken(
        id: 't_${tokens.length}',
        text: m.group(0)!,
        box: const TextBox(0, 0, 0, 0),
        lineIndex: line,
        pageIndex: pageIndex,
      ));
      starts.add(m.start);
      ends.add(m.end);
    }
    return TokenizedPage._(pageIndex, text, List.unmodifiable(tokens), starts, ends, 0, 0);
  }

  final int pageIndex;
  final String text;
  final List<OcrToken> tokens;
  final List<int> _starts;
  final List<int> _ends;
  final double width;
  final double height;

  bool get hasGeometry => tokens.any((t) => !t.box.isEmpty);

  int tokenStart(int i) => _starts[i];
  int tokenEnd(int i) => _ends[i];

  late final Map<String, int> _indexById = {
    for (var i = 0; i < tokens.length; i++) tokens[i].id: i,
  };

  bool hasTokenId(String id) => _indexById.containsKey(id);

  int? indexOfToken(String id) => _indexById[id];

  /// Indices of tokens overlapping the character range [start, end).
  List<int> tokenIndicesInRange(int start, int end) {
    final result = <int>[];
    for (var i = 0; i < tokens.length; i++) {
      if (_starts[i] < end && start < _ends[i]) result.add(i);
    }
    return result;
  }

  List<String> tokenIdsInRange(int start, int end) =>
      [for (final i in tokenIndicesInRange(start, end)) tokens[i].id];

  /// Character range covered by [ids], or null if any ID is unknown.
  (int, int)? rangeForTokenIds(Iterable<String> ids) {
    int? s;
    int? e;
    for (final id in ids) {
      final i = _indexById[id];
      if (i == null) return null;
      s = s == null || _starts[i] < s ? _starts[i] : s;
      e = e == null || _ends[i] > e ? _ends[i] : e;
    }
    if (s == null || e == null) return null;
    return (s, e);
  }

  /// Bounding boxes covering the character range, one per visual line,
  /// inflated by [padding] pixels and clamped to the page.
  List<TextBox> boxesForRange(int start, int end, {double padding = 3}) {
    final byLine = <int, TextBox>{};
    for (final i in tokenIndicesInRange(start, end)) {
      final t = tokens[i];
      if (t.box.isEmpty) continue;
      byLine[t.lineIndex] = byLine[t.lineIndex]?.union(t.box) ?? t.box;
    }
    return [
      for (final b in byLine.values)
        width > 0 && height > 0 ? b.inflate(padding).clamp(width, height) : b.inflate(padding),
    ];
  }

  /// Indices of tokens whose box is mostly (>= [threshold]) covered by any of
  /// [regions]. Used to derive the sanitized text of a redacted image.
  Set<int> tokensCoveredBy(List<TextBox> regions, {double threshold = 0.4}) {
    final covered = <int>{};
    for (var i = 0; i < tokens.length; i++) {
      final box = tokens[i].box;
      if (box.isEmpty) continue;
      for (final r in regions) {
        if (box.intersectionArea(r) >= box.area * threshold) {
          covered.add(i);
          break;
        }
      }
    }
    return covered;
  }
}

/// Splits OCR lines where consecutive words are separated by a large
/// horizontal gap (multi-column layouts such as "Bill To:      Date: ...").
/// Line indices are renumbered; token order and IDs are preserved.
List<OcrToken> splitLinesAtGaps(List<OcrToken> tokens, {double factor = 2.2}) {
  final out = <OcrToken>[];
  var line = -1;
  OcrToken? prev;
  for (final t in tokens) {
    var newLine = prev == null || t.lineIndex != prev.lineIndex;
    if (!newLine && !t.box.isEmpty && !prev.box.isEmpty) {
      final h = t.box.height > prev.box.height ? t.box.height : prev.box.height;
      final gap = t.box.left - prev.box.right;
      if (gap > factor * h || gap < -h) newLine = true;
    }
    if (newLine) line++;
    out.add(OcrToken(id: t.id, text: t.text, box: t.box, lineIndex: line, pageIndex: t.pageIndex));
    prev = t;
  }
  return out;
}
