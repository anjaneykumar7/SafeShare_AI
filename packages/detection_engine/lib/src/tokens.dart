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

/// Separator between two OCR words on the same line: normally a space, but
/// nothing when the words touch at an "@". OCR engines (ML Kit on Android)
/// can split "rahul.sharma@example.com" into "rahul.sharma" and
/// "@example.com"; a space between them would hide the address from the
/// email and UPI detectors. Words without geometry keep their space.
String _sameLineSeparator(OcrToken prev, OcrToken next) {
  if (!prev.text.endsWith('@') && !next.text.startsWith('@')) return ' ';
  if (prev.box.isEmpty || next.box.isEmpty) return ' ';
  final height = prev.box.height > next.box.height ? prev.box.height : next.box.height;
  return next.box.left - prev.box.right <= height * 0.5 ? '' : ' ';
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
    OcrToken? last;
    for (final t in tokens) {
      if (last != null) buffer.write(t.lineIndex == last.lineIndex ? _sameLineSeparator(last, t) : '\n');
      starts.add(buffer.length);
      buffer.write(t.text);
      ends.add(buffer.length);
      last = t;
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

/// A second reading of an OCR page, row by row.
///
/// OCR engines group words into blocks. On a form or a table the label
/// column and the value column often come back as two separate blocks, so in
/// the page text "Name" is far from the name it labels. This rebuilds the
/// page from the word boxes instead: OCR lines that sit side by side on the
/// same row are joined left to right ("Name : Lakshmi Desai"), one row per
/// line. Character offsets map back to the page's tokens.
class RowReading {
  RowReading._(this.text, this._order, this._starts, this._ends);

  final String text;

  /// Page token index of each token in [text], in reading order.
  final List<int> _order;
  final List<int> _starts;
  final List<int> _ends;

  /// Null when the page has no word boxes, or no row holds two or more
  /// side-by-side pieces of text (the page's own reading already covers it).
  static RowReading? of(TokenizedPage page) {
    final tokens = page.tokens;
    if (tokens.isEmpty || !page.hasGeometry) return null;

    // 1. Pieces: runs of tokens on one OCR line.
    final pieces = <_Piece>[];
    for (var i = 0; i < tokens.length; i++) {
      final t = tokens[i];
      final last = pieces.isEmpty ? null : pieces.last;
      if (last != null && tokens[last.tokens.last].lineIndex == t.lineIndex) {
        last.add(i, t.box);
      } else {
        pieces.add(_Piece(i, t.box));
      }
    }
    final placed = pieces.where((p) => p.box != null).toList()
      ..sort((a, b) => a.centerY.compareTo(b.centerY));

    // 2. Rows. A piece joins a row when it overlaps, vertically, the row's
    // piece nearest to it by at least half a line, and sits beside (not
    // above or below) every piece already in the row. Comparing with the
    // nearest piece lets a row follow a slightly tilted photo.
    final rows = <List<_Piece>>[];
    for (final p in placed) {
      List<_Piece>? best;
      var bestScore = 0.0;
      for (var r = rows.length - 1; r >= 0 && r >= rows.length - 12; r--) {
        final row = rows[r];
        if (row.any((m) => _xOverlap(m.box!, p.box!) > 0.2 * _min(m.box!.width, p.box!.width))) continue;
        var near = row.first;
        for (final m in row) {
          if (_xGap(m.box!, p.box!) < _xGap(near.box!, p.box!)) near = m;
        }
        final h = _min(near.box!.height, p.box!.height);
        if (h <= 0) continue;
        final score = _yOverlap(near.box!, p.box!) / h;
        if (score >= 0.5 && score > bestScore) {
          best = row;
          bestScore = score;
        }
      }
      if (best != null) {
        best.add(p);
      } else {
        rows.add([p]);
      }
    }
    if (!rows.any((r) => r.length > 1)) return null;

    // 3. Text: rows top to bottom, pieces left to right. Side-by-side pieces
    // are joined with " : " so label rules read "Name : Lakshmi Desai".
    final buffer = StringBuffer();
    final order = <int>[];
    final starts = <int>[];
    final ends = <int>[];
    for (final row in rows) {
      if (buffer.isNotEmpty) buffer.write('\n');
      row.sort((a, b) => a.box!.left.compareTo(b.box!.left));
      for (var j = 0; j < row.length; j++) {
        if (j > 0) {
          final prev = tokens[row[j - 1].tokens.last].text;
          final next = tokens[row[j].tokens.first].text;
          final labelled = RegExp(r'[:\-–]$').hasMatch(prev) || RegExp(r'^[:\-–]').hasMatch(next);
          buffer.write(labelled ? ' ' : ' : ');
        }
        for (var k = 0; k < row[j].tokens.length; k++) {
          final i = row[j].tokens[k];
          if (k > 0) buffer.write(_sameLineSeparator(tokens[row[j].tokens[k - 1]], tokens[i]));
          order.add(i);
          starts.add(buffer.length);
          buffer.write(tokens[i].text);
          ends.add(buffer.length);
        }
      }
    }
    return RowReading._(buffer.toString(), order, starts, ends);
  }

  /// Ranges of [page]'s text covering the characters [start, end) of [text].
  /// Tokens next to each other in the page text form one range.
  List<(int, int)> toPageRanges(TokenizedPage page, int start, int end) {
    final hits = <(int, int, int)>[];
    for (var k = 0; k < _order.length; k++) {
      if (_starts[k] >= end || _ends[k] <= start) continue;
      final i = _order[k];
      final s = page.tokenStart(i) + (start > _starts[k] ? start - _starts[k] : 0);
      final e = page.tokenEnd(i) - (_ends[k] > end ? _ends[k] - end : 0);
      if (e > s) hits.add((i, s, e));
    }
    hits.sort((a, b) => a.$1.compareTo(b.$1));
    final out = <(int, int)>[];
    for (var j = 0; j < hits.length; j++) {
      if (j > 0 && hits[j].$1 == hits[j - 1].$1 + 1) {
        out[out.length - 1] = (out.last.$1, hits[j].$3);
      } else {
        out.add((hits[j].$2, hits[j].$3));
      }
    }
    return out;
  }

  static double _min(double a, double b) => a < b ? a : b;
  static double _max(double a, double b) => a > b ? a : b;
  static double _xOverlap(TextBox a, TextBox b) => _min(a.right, b.right) - _max(a.left, b.left);
  static double _yOverlap(TextBox a, TextBox b) => _min(a.bottom, b.bottom) - _max(a.top, b.top);
  static double _xGap(TextBox a, TextBox b) {
    final g = _max(a.left, b.left) - _min(a.right, b.right);
    return g < 0 ? 0 : g;
  }
}

/// Tokens of one OCR line and the box around them.
class _Piece {
  _Piece(int token, TextBox box) {
    add(token, box);
  }

  final tokens = <int>[];
  TextBox? box;

  void add(int token, TextBox b) {
    tokens.add(token);
    if (b.isEmpty) return;
    box = box == null ? b : box!.union(b);
  }

  double get centerY => (box!.top + box!.bottom) / 2;
}
