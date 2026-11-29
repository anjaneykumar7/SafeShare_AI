import 'package:detection_engine/detection_engine.dart';

import 'ai_models.dart';

/// Deterministic, offline summarizer used when no on-device language model is
/// available. It only extracts what is literally present in sanitized text.
class RulesSummarizer {
  const RulesSummarizer();

  static final _amount = RegExp(
    r'(?:₹|rs\.?|inr|\$|usd|eur|€|£)\s?\d[\d,]*(?:\.\d{1,2})?|\d[\d,]*(?:\.\d{1,2})?\s?(?:inr|rs|rupees|usd|eur)\b',
    caseSensitive: false,
  );
  static const _months =
      r'(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';
  static final _date = RegExp(
    '(?<![\\d])(?:\\d{1,2}[/\\-.]\\d{1,2}[/\\-.](?:19|20)?\\d{2}|(?:19|20)\\d{2}-\\d{2}-\\d{2}|\\d{1,2}(?:st|nd|rd|th)?\\s+$_months\\.?,?\\s+(?:19|20)\\d{2}|$_months\\.?\\s+\\d{1,2}(?:st|nd|rd|th)?,?\\s+(?:19|20)\\d{2})(?![\\d])',
    caseSensitive: false,
  );
  static final _action = RegExp(
    r'\b(?:please|kindly|must|should|required|due|deadline|before|by|pay|submit|sign|renew|update|bring|contact|reply|call|attach|complete|follow[- ]up|remember)\b',
    caseSensitive: false,
  );
  static final _reference = RegExp(r'\b(?:INV|ORD|REF|PO|TXN|BILL)[-/ ]?[A-Z0-9][A-Z0-9\-/]{2,}\b');

  static const _types = <String, List<String>>{
    'Invoice': ['invoice', 'bill to', 'gst', 'qty', 'amount due', 'subtotal', 'total'],
    'Bank statement': ['statement', 'closing balance', 'opening balance', 'debit', 'credit', 'transaction'],
    'Medical record': ['patient', 'diagnosis', 'prescribed', 'hospital', 'doctor', 'dr.', 'discharge', 'follow-up',
      'treatment', 'clinic', 'dosage', 'medicine', 'uhid', 'symptoms'],
    'Legal document': ['court', 'petition', 'plaintiff', 'defendant', 'hereby', 'agreement', 'clause', 'case no'],
    'Identity document': ['government of india', 'date of birth', 'aadhaar', 'passport', 'licence', 'license', 'election commission', 'voter', 'epic', 'abha', 'ayushman'],
    'Developer log': ['error', 'debug', 'info', 'warn', 'exception', 'api', 'stack', '=', 'http'],
    'Email': ['from:', 'to:', 'subject:', 'regards', 'dear'],
    'Chat conversation': [' am', ' pm', 'you:', 'me:', 'sent', 'reply'],
    'Receipt': ['receipt', 'paid', 'payment received', 'thank you for'],
  };

  AiSummary summarize(String sanitizedText) {
    final text = sanitizedText.trim();
    final lower = text.toLowerCase();
    final lines = text
        .split('\n')
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty && !l.startsWith('--- Page'))
        .toList();

    // Document type by keyword score.
    var bestType = 'Document';
    var bestScore = 1;
    _types.forEach((type, words) {
      final score = words.where(lower.contains).length;
      if (score > bestScore) {
        bestScore = score;
        bestType = type;
      }
    });

    final facts = <KeyFact>[];
    final seenFacts = <String>{};
    void addFact(String label, String value) {
      final key = '$label|$value'.toLowerCase();
      if (seenFacts.add(key) && facts.length < 8) facts.add(KeyFact(label, value));
    }

    String? total;
    for (var li = 0; li < lines.length; li++) {
      final line = lines[li];
      final m = _amount.firstMatch(line);
      if (m == null) continue;
      // Multi-column OCR may put the label on a preceding line.
      final label = _labelBefore(line, m.start) ?? _labelFromPrevious(lines, li) ?? 'Amount';
      final value = m.group(0)!.trim();
      if (RegExp(r'total|amount due|balance|net payable|grand', caseSensitive: false).hasMatch(label)) {
        total ??= value;
        addFact(_titleCase(label), value);
      } else if (facts.length < 5) {
        addFact(_titleCase(label), value);
      }
    }
    final ref = _reference.firstMatch(text);
    if (ref != null) addFact('Reference', ref.group(0)!);

    final placeholderCounts = <String, int>{};
    for (final m in placeholderPattern.allMatches(text)) {
      final tag = m.group(0)!.replaceAll(RegExp(r'[\[\]]'), '').replaceAll(RegExp(r'_\d+$'), '');
      placeholderCounts[tag] = (placeholderCounts[tag] ?? 0) + 1;
    }
    if (placeholderCounts.isNotEmpty) {
      final parts = placeholderCounts.entries.map((e) => '${e.value} ${_tagLabel(e.key)}').join(', ');
      addFact('Protected', parts);
    }

    final dates = <KeyFact>[];
    final seenDates = <String>{};
    String? due;
    for (final line in lines) {
      for (final m in _date.allMatches(line)) {
        final value = m.group(0)!;
        if (!seenDates.add(value.toLowerCase())) continue;
        final label = _labelBefore(line, m.start) ?? 'Date';
        if (RegExp(r'due|by|before|deadline|follow', caseSensitive: false).hasMatch(line)) due ??= value;
        if (dates.length < 6) dates.add(KeyFact(_titleCase(label), value));
      }
    }

    final actions = <String>[];
    for (final line in lines) {
      if (actions.length >= 5) break;
      if (line.length < 12 || line.length > 160) continue;
      if (!_action.hasMatch(line)) continue;
      if (RegExp(r'^(?:date|due|total|amount)\s*:', caseSensitive: false).hasMatch(line)) continue;
      if (RegExp(r'^\S+\s*[:=]\s*\S+$').hasMatch(line) && !line.contains(' ')) continue;
      actions.add(_sentence(line));
    }
    if (bestType == 'Invoice' && total != null && due != null && !actions.any((a) => a.contains(total!))) {
      actions.insert(0, 'Pay $total by $due.');
    }

    final parts = <String>[];
    final vendor = _vendor(lines);
    final article = RegExp(r'^[AEIOU]').hasMatch(bestType) ? 'An' : 'A';
    parts.add('$article ${bestType.toLowerCase()}${vendor != null ? ' from $vendor' : ''}');
    if (total != null) parts.add('with a total of $total');
    if (due != null && bestType == 'Invoice') parts.add('due $due');
    var summary = '${parts.join(' ')}.';
    if (bestType == 'Document' || bestType == 'Developer log') {
      final preview = lines.take(2).join(' ').replaceAll(RegExp(r'\s+'), ' ');
      summary = '$article ${bestType.toLowerCase()} with ${lines.length} line${lines.length == 1 ? '' : 's'}. '
          'It begins: "${preview.length > 140 ? '${preview.substring(0, 140)}…' : preview}"';
    }
    if (placeholderCounts.isNotEmpty) {
      final n = placeholderCounts.values.fold<int>(0, (a, b) => a + b);
      summary += ' $n sensitive value${n == 1 ? ' was' : 's were'} replaced before summarizing.';
    }

    return AiSummary(
      documentType: bestType,
      summary: summary,
      keyFacts: facts,
      importantDates: dates,
      actions: actions,
      provider: AiProviderKind.rules,
    );
  }

  static String? _labelBefore(String line, int index) {
    final before = line.substring(0, index).trim().replaceAll(RegExp(r'[:\-–=|]+$'), '').trim();
    if (before.isEmpty) return null;
    final words = before.split(RegExp(r'\s+'));
    final label = words.length > 3 ? words.sublist(words.length - 3).join(' ') : before;
    if (label.length > 30) return null;
    return label;
  }

  static String? _labelFromPrevious(List<String> lines, int index) {
    for (var i = index - 1; i >= 0 && i >= index - 2; i--) {
      final l = lines[i].replaceAll(RegExp(r'[:\-–=|]+$'), '').trim();
      if (_amount.hasMatch(l)) return null;
      if (RegExp(r'[A-Za-z]{2,}').hasMatch(l) && l.split(RegExp(r'\s+')).length <= 4 && l.length <= 30) return l;
    }
    return null;
  }

  static String _titleCase(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  static String _sentence(String s) {
    final t = s.trim();
    return RegExp(r'[.!?]$').hasMatch(t) ? t : '$t.';
  }

  static String? _vendor(List<String> lines) {
    for (final l in lines.take(6)) {
      if (RegExp(r'\b(?:motors|ltd|limited|pvt|inc|llc|bank|hospital|clinic|labs|services|store|traders|enterprises)\b',
              caseSensitive: false)
          .hasMatch(l)) {
        var cleaned = l.split(RegExp(r'\s{2,}|\s+(?:INVOICE|Invoice)\b')).first.trim();
        // Drop OCR noise from logos (short leading tokens such as "AL").
        cleaned = cleaned.replaceFirst(RegExp(r'^(?:[^\sA-Za-z]+\s+|[A-Za-z]{1,2}\s+)+(?=[A-Z][a-z])'), '');
        if (cleaned.length <= 40 && !placeholderPattern.hasMatch(cleaned)) return cleaned;
      }
    }
    return null;
  }

  static String _tagLabel(String tag) => switch (tag) {
        'NAME' => 'name(s)',
        'EMAIL' => 'email(s)',
        'PHONE' => 'phone number(s)',
        'ADDRESS' => 'address(es)',
        'REDACTED' => 'manual redaction(s)',
        _ => tag.toLowerCase().replaceAll('_', ' '),
      };
}
