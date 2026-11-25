import 'categories.dart';
import 'finding.dart';

/// A character range of the source text to remove, with the tag used in its
/// placeholder (e.g. `EMAIL`), and a key that groups identical values so the
/// same value always maps to the same placeholder number.
class RedactionRange {
  const RedactionRange(this.start, this.end, this.tag, {this.valueKey});

  final int start;
  final int end;
  final String tag;
  final String? valueKey;
}

/// Result of sanitizing text. Contains no removed values.
class SanitizedText {
  const SanitizedText(this.text, this.placeholders);

  /// The text with sensitive values replaced by placeholders.
  final String text;

  /// Placeholder -> tag, e.g. `[EMAIL_1]` -> `EMAIL`.
  final Map<String, String> placeholders;

  int get replacementCount => placeholders.length;
}

/// Replaces sensitive spans with stable placeholders such as `[EMAIL_1]`.
///
/// Removed values never appear in the output. Overlapping ranges are merged.
SanitizedText sanitizeRanges(String text, List<RedactionRange> ranges) {
  if (ranges.isEmpty) return SanitizedText(text, const {});
  final sorted = [...ranges]..sort((a, b) => a.start.compareTo(b.start));
  final merged = <RedactionRange>[];
  for (final r in sorted) {
    if (r.end <= r.start) continue;
    if (merged.isNotEmpty && r.start < merged.last.end) {
      final last = merged.removeLast();
      merged.add(RedactionRange(
        last.start,
        r.end > last.end ? r.end : last.end,
        last.tag,
        valueKey: last.valueKey,
      ));
    } else {
      merged.add(r);
    }
  }
  final counters = <String, int>{};
  final assigned = <String, String>{};
  final placeholders = <String, String>{};
  final out = StringBuffer();
  var cursor = 0;
  for (final r in merged) {
    final s = r.start.clamp(0, text.length);
    final e = r.end.clamp(0, text.length);
    out.write(text.substring(cursor, s));
    final key = '${r.tag}\u0000${r.valueKey ?? text.substring(s, e).replaceAll(RegExp(r'\s+'), ' ').toLowerCase()}';
    final placeholder = assigned.putIfAbsent(key, () {
      final n = (counters[r.tag] ?? 0) + 1;
      counters[r.tag] = n;
      return '[${r.tag}_$n]';
    });
    placeholders[placeholder] = r.tag;
    out.write(placeholder);
    cursor = e;
  }
  out.write(text.substring(cursor));
  return SanitizedText(out.toString(), placeholders);
}

/// Convenience wrapper: sanitizes [findings] in [text] using category tags.
SanitizedText sanitizeFindings(String text, Iterable<Finding> findings) {
  return sanitizeRanges(text, [
    for (final f in findings) RedactionRange(f.start, f.end, f.category.placeholderTag),
  ]);
}

/// Matches placeholders produced by the sanitizer, e.g. `[EMAIL_2]`.
final RegExp placeholderPattern = RegExp(r'\[[A-Z_]+_\d+\]|\[REDACTED(?:_\d+)?\]');

/// Removes placeholders before a residual scan so they are not mistaken for data.
String stripPlaceholders(String text) => text.replaceAll(placeholderPattern, ' ');

/// Tag used for manual redactions that have no category.
const String manualRedactionTag = 'REDACTED';

/// Tag for a category, exposed for UI and payload builders.
String tagFor(SensitiveCategory? category) => category?.placeholderTag ?? manualRedactionTag;
