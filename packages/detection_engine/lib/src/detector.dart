import 'categories.dart';
import 'checksums.dart';
import 'finding.dart';
import 'phone_codes.dart';
import 'tokens.dart';

/// User-adjustable detection options.
class DetectionOptions {
  const DetectionOptions({
    this.developerMode = false,
    this.disabledCategories = const {},
    this.minimumConfidence = 0.5,
  });

  /// Enables extra rules for logs, `.env` files, JSON and code
  /// (generic `KEY=value` secrets and high-entropy strings).
  final bool developerMode;

  /// Categories the user switched off in detection preferences.
  final Set<SensitiveCategory> disabledCategories;

  /// Candidates below this heuristic confidence are dropped.
  final double minimumConfidence;

  DetectionOptions copyWith({
    bool? developerMode,
    Set<SensitiveCategory>? disabledCategories,
    double? minimumConfidence,
  }) {
    return DetectionOptions(
      developerMode: developerMode ?? this.developerMode,
      disabledCategories: disabledCategories ?? this.disabledCategories,
      minimumConfidence: minimumConfidence ?? this.minimumConfidence,
    );
  }
}

class _Candidate {
  _Candidate(
    this.category,
    this.start,
    this.end,
    this.confidence, {
    Severity? severity,
    this.checksum = false,
    this.source = DetectionSource.rule,
    required this.reason,
  }) : severity = severity ?? category.defaultSeverity;

  final SensitiveCategory category;
  final int start;
  final int end;
  final double confidence;
  final Severity severity;
  final bool checksum;
  final DetectionSource source;
  final String reason;
}

/// Deterministic sensitive-information detector.
///
/// The detector only ever reports spans that exist in the scanned text; it
/// never invents values. All rules are documented inline.
class DetectionEngine {
  const DetectionEngine();

  /// Scans [text] and returns non-overlapping findings ordered by position.
  List<Finding> detect(
    String text, {
    int pageIndex = 0,
    DetectionOptions options = const DetectionOptions(),
  }) {
    if (text.trim().isEmpty) return const [];
    return _findings(text, _candidates(text, options), pageIndex);
  }

  /// Scans an OCR page. Besides the page text in the OCR engine's own order,
  /// the page is read a second time row by row ([RowReading]) so a table's
  /// label and value are read together even when the OCR engine returned the
  /// label column and the value column as separate blocks. Findings from
  /// the second reading are mapped back onto the page text.
  List<Finding> detectPage(
    TokenizedPage page, {
    DetectionOptions options = const DetectionOptions(),
  }) {
    final text = page.text;
    if (text.trim().isEmpty) return const [];
    final c = _candidates(text, options);
    final rows = RowReading.of(page);
    if (rows != null) {
      for (final x in _candidates(rows.text, options)) {
        for (final (s, e) in rows.toPageRanges(page, x.start, x.end)) {
          final t = _trimRange(text, s, e);
          if (t.$2 <= t.$1) continue;
          // A hair lower so that, on a tie, the normal reading's span wins.
          c.add(_Candidate(x.category, t.$1, t.$2, x.confidence - 0.01,
              severity: x.severity,
              checksum: x.checksum,
              source: x.source,
              reason: '${x.reason} (read across the row)'));
        }
      }
    }
    return _findings(text, c, page.pageIndex);
  }

  /// Runs every rule over [text]; candidates may overlap.
  List<_Candidate> _candidates(String text, DetectionOptions options) {
    final source = text;
    // Rules run on a copy where OCR digit look-alikes inside numbers are fixed
    // (e.g. "500O04" -> "500004"). Same length, so offsets stay valid and
    // reported values are always taken from the original text.
    text = normalizeOcrDigits(text);
    final c = <_Candidate>[];
    _credentials(text, c, options);
    _jwt(text, c);
    _privateKeys(text, c);
    _connectionStrings(text, c);
    _urls(text, c);
    _emails(text, c);
    _upi(text, c);
    _cards(text, c);
    _aadhaar(text, c);
    _pan(text, c);
    _taxIds(text, c);
    _passport(text, c);
    _visaPermit(text, c);
    _drivingLicence(text, c);
    _voterId(text, c);
    _abha(text, c);
    _nationalIds(text, c);
    _rationCard(text, c);
    _employmentIds(text, c);
    _vehicleNumbers(text, c);
    _ifsc(text, c);
    _routingCodes(text, c);
    _bankAccounts(text, c);
    _phones(text, c);
    _ipAddresses(text, c);
    _gps(text, c);
    _dateOfBirth(text, c);
    _patientIds(text, c);
    _legalCaseIds(text, c);
    _aadhaarIds(text, c);
    _mrz(text, c);
    _idCardLayout(text, c);
    _names(text, c);
    _addresses(text, c);
    assert(source.length == text.length);
    return c
        .where((x) => !options.disabledCategories.contains(x.category))
        .where((x) => x.confidence >= options.minimumConfidence)
        .where((x) => x.end > x.start)
        .toList();
  }

  static List<Finding> _findings(String source, List<_Candidate> candidates, int pageIndex) {
    final accepted = resolveOverlaps(candidates);
    return [
      for (var i = 0; i < accepted.length; i++)
        Finding(
          id: 'item_p${pageIndex}_${(i + 1).toString().padLeft(3, '0')}',
          category: accepted[i].category,
          severity: accepted[i].severity,
          confidence: accepted[i].confidence,
          start: accepted[i].start,
          end: accepted[i].end,
          value: source.substring(accepted[i].start, accepted[i].end),
          source: accepted[i].source,
          pageIndex: pageIndex,
          checksumVerified: accepted[i].checksum,
          reason: accepted[i].reason,
        ),
    ];
  }

  // ---------------------------------------------------------------------------
  // Overlap resolution
  // ---------------------------------------------------------------------------

  /// Greedy, deterministic overlap resolution: higher severity wins, then
  /// higher confidence, then checksum-verified, then longer span, then
  /// earlier start, then category order.
  static List<_Candidate> resolveOverlaps(List<_Candidate> candidates) {
    final sorted = [...candidates]..sort((a, b) {
        var r = b.severity.index.compareTo(a.severity.index);
        if (r != 0) return r;
        r = b.confidence.compareTo(a.confidence);
        if (r != 0) return r;
        if (a.checksum != b.checksum) return a.checksum ? -1 : 1;
        r = (b.end - b.start).compareTo(a.end - a.start);
        if (r != 0) return r;
        r = a.start.compareTo(b.start);
        if (r != 0) return r;
        return a.category.index.compareTo(b.category.index);
      });
    final accepted = <_Candidate>[];
    for (final cand in sorted) {
      final clash = accepted.any((a) => cand.start < a.end && a.start < cand.end);
      if (!clash) accepted.add(cand);
    }
    accepted.sort((a, b) => a.start.compareTo(b.start));
    return accepted;
  }

  // ---------------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------------

  static String _before(String text, int start, int window) {
    final s = start - window < 0 ? 0 : start - window;
    return text.substring(s, start).toLowerCase();
  }

  static bool _hasContext(String text, int start, RegExp keywords, {int window = 40}) {
    return keywords.hasMatch(_before(text, start, window));
  }

  /// Adds the given capture group (or whole match) as a candidate, trimming
  /// trailing punctuation that OCR often attaches.
  static void _addGroup(
    List<_Candidate> out,
    RegExpMatch m,
    int group,
    SensitiveCategory category,
    double confidence, {
    Severity? severity,
    bool checksum = false,
    DetectionSource source = DetectionSource.rule,
    required String reason,
  }) {
    final value = m.group(group);
    if (value == null || value.isEmpty) return;
    final full = m.group(0)!;
    final offsetInMatch = group == 0 ? 0 : full.indexOf(value);
    if (offsetInMatch < 0) return;
    var start = m.start + offsetInMatch;
    var end = start + value.length;
    final trimmed = _trimRange(m.input, start, end);
    start = trimmed.$1;
    end = trimmed.$2;
    if (end <= start) return;
    out.add(_Candidate(category, start, end, confidence,
        severity: severity, checksum: checksum, source: source, reason: reason));
  }

  static (int, int) _trimRange(String text, int start, int end) {
    const trailing = '.,;:)]}>"\'`';
    const leading = '([{<"\'`';
    const pairs = {'(': ')', '[': ']', '{': '}', '<': '>'};
    while (end > start && (trailing.contains(text[end - 1]) || text[end - 1].trim().isEmpty)) {
      final ch = text[end - 1];
      if (ch == ')' || ch == ']' || ch == '}' || ch == '>') {
        final open = ch == ')' ? '(' : (ch == ']' ? '[' : (ch == '}' ? '{' : '<'));
        if (text.substring(start, end).contains(open)) break;
      }
      end--;
    }
    while (start < end && (leading.contains(text[start]) || text[start].trim().isEmpty)) {
      final close = pairs[text[start]];
      if (close != null && text.substring(start + 1, end).contains(close)) break;
      start++;
    }
    return (start, end);
  }

  // ---------------------------------------------------------------------------
  // Credentials & developer secrets
  // ---------------------------------------------------------------------------

  static final _knownKeyPatterns = <(RegExp, String)>[
    (RegExp(r'\b(?:AKIA|ASIA)[0-9A-Z]{16}\b'), 'AWS access key ID format'),
    (RegExp(r'\bAIza[0-9A-Za-z_\-]{35}(?![0-9A-Za-z_\-])'), 'Google API key format'),
    (RegExp(r'\b(?:ghp|gho|ghu|ghs|ghr)_[A-Za-z0-9]{36,255}\b'), 'GitHub token format'),
    (RegExp(r'\bgithub_pat_[A-Za-z0-9_]{22,255}\b'), 'GitHub fine-grained token format'),
    (RegExp(r'\bglpat-[A-Za-z0-9_\-]{20,}\b'), 'GitLab token format'),
    (RegExp(r'\bxox[abposr]-[A-Za-z0-9-]{10,}\b'), 'Slack token format'),
    (RegExp(r'\b(?:sk|rk)_(?:live|test)_[A-Za-z0-9]{16,}\b'), 'Stripe secret key format'),
    (RegExp(r'\bsk-(?:ant-|proj-)?[A-Za-z0-9_\-]{20,}\b'), 'AI provider secret key format'),
    (RegExp(r'\bSG\.[A-Za-z0-9_\-]{22}\.[A-Za-z0-9_\-]{43}\b'), 'SendGrid key format'),
    (RegExp(r'\bSK[0-9a-fA-F]{32}\b'), 'Twilio key format'),
    (RegExp(r'\bAC[0-9a-fA-F]{32}\b'), 'Twilio account SID format'),
    (RegExp(r'\brzp_(?:live|test)_[A-Za-z0-9]{14,}\b'), 'Razorpay API key format'),
    (RegExp(r'\bwhsec_[A-Za-z0-9]{20,}\b'), 'Stripe webhook secret format'),
    (RegExp(r'\bhf_[A-Za-z0-9]{20,}\b'), 'Hugging Face access token format'),
    (RegExp(r'\bdop_v1_[0-9a-fA-F]{64}\b'), 'DigitalOcean token format'),
    (RegExp(r'\bnpm_[A-Za-z0-9]{36}\b'), 'npm token format'),
    (RegExp(r'\bya29\.[0-9A-Za-z_\-]{20,}\b'), 'Google OAuth access token format'),
  ];

  static final _genericSecretAssignment = RegExp(
    r'''(?:api[_-]?key|apikey|secret[_-]?key|client[_-]?secret|secret|access[_-]?token|auth[_-]?token|refresh[_-]?token|private[_-]?token|token)["']?\s*[:=]\s*["']?([A-Za-z0-9_\-\.\/+=]{16,})''',
    caseSensitive: false,
  );

  static final _bearer = RegExp(r'\bBearer\s+([A-Za-z0-9_\-\.=~+\/]{20,})', caseSensitive: false);

  static final _password = RegExp(
    // Letter lookarounds (not \b) so SMTP_PASSWORD= and db_pwd: also match.
    r'''(?<![A-Za-z])(?:password|passwd|passcode|pwd|pass|m-?pin|upi\s*pin)(?![A-Za-z])["']?\s*(?:is\s*)?[:=]\s*["']?([^\s"',;]{4,64})''',
    caseSensitive: false,
  );

  static final _envSecret = RegExp(
    r'''^[ \t]*(?:export[ \t]+)?[A-Za-z_][A-Za-z0-9_]*(?:SECRET|TOKEN|KEY|PASSWORD|PASS|PWD|CREDENTIALS?|AUTH|DSN)[A-Za-z0-9_]*[ \t]*[=:][ \t]*["']?([^\s"'#]{6,})''',
    multiLine: true,
    caseSensitive: false,
  );

  static final _highEntropyToken = RegExp(r'(?<![A-Za-z0-9_\-+/=])[A-Za-z0-9_\-+/=]{32,}(?![A-Za-z0-9_\-+/=])');

  static void _credentials(String text, List<_Candidate> out, DetectionOptions options) {
    for (final (re, why) in _knownKeyPatterns) {
      for (final m in re.allMatches(text)) {
        _addGroup(out, m, 0, SensitiveCategory.apiKey, 0.98, reason: why);
      }
    }
    for (final m in _genericSecretAssignment.allMatches(text)) {
      final v = m.group(1)!;
      if (shannonEntropy(v) >= 3.0 && !v.startsWith('eyJ')) {
        _addGroup(out, m, 1, SensitiveCategory.apiKey, 0.88,
            reason: 'Value assigned to a key/secret/token field');
      }
    }
    for (final m in _bearer.allMatches(text)) {
      if (!m.group(1)!.startsWith('eyJ')) {
        _addGroup(out, m, 1, SensitiveCategory.apiKey, 0.9, reason: 'Bearer token');
      }
    }
    for (final m in _password.allMatches(text)) {
      final v = m.group(1)!;
      if (v.contains('*') && v.replaceAll('*', '').isEmpty) continue; // already masked
      _addGroup(out, m, 1, SensitiveCategory.password, 0.92, reason: 'Value after a password label');
    }
    if (options.developerMode) {
      for (final m in _envSecret.allMatches(text)) {
        _addGroup(out, m, 1, SensitiveCategory.apiKey, 0.82,
            reason: 'Secret-like environment variable');
      }
      for (final m in _highEntropyToken.allMatches(text)) {
        final v = m.group(0)!;
        if (shannonEntropy(v) >= 4.0 && RegExp(r'\d').hasMatch(v) && RegExp(r'[A-Za-z]').hasMatch(v)) {
          _addGroup(out, m, 0, SensitiveCategory.apiKey, 0.6,
              severity: Severity.high, reason: 'High-entropy string (possible secret)');
        }
      }
    }
  }

  static final _jwtRe = RegExp(r'\beyJ[A-Za-z0-9_\-]{8,}\.eyJ[A-Za-z0-9_\-]{8,}\.[A-Za-z0-9_\-]{8,}');

  static void _jwt(String text, List<_Candidate> out) {
    for (final m in _jwtRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.jwt, 0.98, reason: 'JSON Web Token structure');
    }
  }

  static final _pemBlock = RegExp(
    r'-----BEGIN (?:[A-Z0-9]+ )*PRIVATE KEY-----[\s\S]*?(?:-----END (?:[A-Z0-9]+ )*PRIVATE KEY-----|$)',
  );

  static void _privateKeys(String text, List<_Candidate> out) {
    for (final m in _pemBlock.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.privateKey, 0.99, reason: 'PEM private key block');
    }
  }

  static final _connUri = RegExp(
    r'''\b(?:postgres(?:ql)?|mysql|mariadb|mongodb(?:\+srv)?|rediss?|amqps?|mssql|sqlserver|jdbc:[a-z0-9]+|clickhouse|cockroachdb)://[^\s'"<>]+''',
    caseSensitive: false,
  );
  static final _adoConn = RegExp(
    r'(?:Server|Data Source|Host)\s*=\s*[^;\n]+;[^\n]*?(?:Password|Pwd)\s*=\s*[^;\n]+',
    caseSensitive: false,
  );

  static void _connectionStrings(String text, List<_Candidate> out) {
    for (final m in _connUri.allMatches(text)) {
      final hasCreds = RegExp(r'://[^/\s@]+:[^/\s@]+@').hasMatch(m.group(0)!);
      _addGroup(out, m, 0, SensitiveCategory.connectionString, hasCreds ? 0.97 : 0.85,
          severity: hasCreds ? Severity.critical : Severity.high,
          reason: hasCreds ? 'Database URI with embedded credentials' : 'Database connection URI');
    }
    for (final m in _adoConn.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.connectionString, 0.9,
          reason: 'Connection string containing a password');
    }
  }

  // ---------------------------------------------------------------------------
  // URLs, email, UPI
  // ---------------------------------------------------------------------------

  static final _url = RegExp(r'''\bhttps?://[^\s<>"'`]+''', caseSensitive: false);
  static final _privateHost = RegExp(
    r'^(?:localhost|127\.\d+\.\d+\.\d+|10\.\d+\.\d+\.\d+|192\.168\.\d+\.\d+|172\.(?:1[6-9]|2\d|3[01])\.\d+\.\d+|[^/]*\.(?:internal|local|corp|lan|intranet|home\.arpa))(?::\d+)?$',
    caseSensitive: false,
  );
  static final _sensitiveQuery = RegExp(
    r'[?&#](?:token|access_token|id_token|key|api_key|apikey|sig|signature|x-amz-signature|x-goog-signature|secret|auth|session|sessionid|sid|code|password|pwd|otp)=',
    caseSensitive: false,
  );

  static void _urls(String text, List<_Candidate> out) {
    for (final m in _url.allMatches(text)) {
      final url = m.group(0)!;
      final afterScheme = url.substring(url.indexOf('://') + 3);
      final authority = afterScheme.split(RegExp(r'[/?#]')).first;
      final host = authority.contains('@') ? authority.substring(authority.lastIndexOf('@') + 1) : authority;
      if (authority.contains('@') && authority.split('@').first.contains(':')) {
        _addGroup(out, m, 0, SensitiveCategory.privateUrl, 0.96,
            severity: Severity.critical, reason: 'URL with embedded username and password');
      } else if (_sensitiveQuery.hasMatch(url)) {
        _addGroup(out, m, 0, SensitiveCategory.privateUrl, 0.9,
            severity: Severity.high, reason: 'URL carrying a token or signature');
      } else if (_privateHost.hasMatch(host)) {
        _addGroup(out, m, 0, SensitiveCategory.privateUrl, 0.85, reason: 'Internal or private host');
      }
    }
  }

  static final _email = RegExp(
    r'(?<![A-Za-z0-9._%+\-])[A-Za-z0-9._%+\-]+@[A-Za-z0-9\-]+(?:\.[A-Za-z0-9\-]+)*\.[A-Za-z]{2,24}(?![A-Za-z0-9\-])',
  );

  static void _emails(String text, List<_Candidate> out) {
    for (final m in _email.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.email, 0.97, reason: 'Email address format');
    }
  }

  static const _upiHandles = {
    'okaxis', 'oksbi', 'okhdfcbank', 'okicici', 'ybl', 'ibl', 'axl', 'paytm', 'apl', 'upi',
    'ptyes', 'ptaxis', 'pthdfc', 'ptsbi', 'icici', 'hdfcbank', 'sbi', 'axisbank', 'kotak',
    'yesbank', 'freecharge', 'airtel', 'jio', 'slice', 'axisb', 'waaxis', 'wahdfcbank', 'wasbi',
    'waicici', 'indus', 'federal', 'pnb', 'boi', 'barodampay', 'unionbank', 'idfcbank', 'rbl',
    'aubank', 'jupiteraxis', 'fam', 'naviaxis', 'superyes', 'pingpay', 'mbk', 'kmbl',
  };

  static final _upiRe = RegExp(
    r'(?<![A-Za-z0-9._@\-])[A-Za-z0-9][A-Za-z0-9._\-]{1,255}@[A-Za-z][A-Za-z0-9]{1,63}(?![A-Za-z0-9.@\-])',
  );
  static final _upiContext = RegExp(r'\b(?:upi|vpa|pay to|gpay|phonepe|paytm|bhim)\b');

  static void _upi(String text, List<_Candidate> out) {
    for (final m in _upiRe.allMatches(text)) {
      final handle = m.group(0)!.split('@').last.toLowerCase();
      if (_upiHandles.contains(handle)) {
        _addGroup(out, m, 0, SensitiveCategory.upi, 0.95, reason: 'Known UPI handle @$handle');
      } else if (_hasContext(text, m.start, _upiContext, window: 40)) {
        _addGroup(out, m, 0, SensitiveCategory.upi, 0.82, reason: 'UPI-style ID near UPI keyword');
      } else {
        _addGroup(out, m, 0, SensitiveCategory.upi, 0.6,
            severity: Severity.medium, reason: 'name@handle identifier (possible UPI ID)');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Financial & identity numbers
  // ---------------------------------------------------------------------------

  static final _cardRe = RegExp(r'(?<![\d])(?:\d[ \-]?){12,18}\d(?![\d])');
  static final _cardContext = RegExp(r'\b(?:card|visa|mastercard|rupay|amex|debit|credit|cc)\b');
  static final _cvvRe = RegExp(r'\b(?:cvv2?|cvc2?|cvn|cid|security\s*code)\b\s*[:#=\-]?\s*(\d{3,4})(?![\d])', caseSensitive: false);

  static void _cards(String text, List<_Candidate> out) {
    for (final m in _cardRe.allMatches(text)) {
      final v = m.group(0)!;
      final d = digitsOnly(v);
      if (d.length < 13 || d.length > 19) continue;
      final cardCtx = _hasContext(text, m.start, _cardContext, window: 30);
      // An account number can pass Luhn by chance; account context wins.
      if (!cardCtx && _hasContext(text, m.start, _accountContext, window: 30)) continue;
      if (luhnValid(d) && cardPrefixPlausible(d)) {
        _addGroup(out, m, 0, SensitiveCategory.card, 0.97,
            checksum: true, reason: 'Card number (Luhn checksum valid)');
      } else if (cardCtx && d.length >= 15) {
        _addGroup(out, m, 0, SensitiveCategory.card, 0.55,
            reason: 'Card-like number near card keyword (checksum failed)');
      }
    }
    for (final m in _cvvRe.allMatches(text)) {
      _addGroup(out, m, 1, SensitiveCategory.card, 0.93,
          source: DetectionSource.contextRule, reason: 'Card security code (CVV/CVC)');
    }
  }

  static final _aadhaarRe = RegExp(r'(?<![\d])[2-9]\d{3}[ \-]?\d{4}[ \-]?\d{4}(?![\d])');
  static final _aadhaarContext = RegExp(r'(?:aadhaar|aadhar|adhaar|\buid\b|uidai|आधार)');
  static final _accountContext = RegExp(r'(?:a/c|\bacct\b|account|\bac\s*no)');
  static final _nonAadhaar12Context = RegExp(r'\b(?:uan|pran|esic|epf|pf\s*no|ration|card\s*no|pds)\b');

  static void _aadhaar(String text, List<_Candidate> out) {
    for (final m in _aadhaarRe.allMatches(text)) {
      final v = m.group(0)!;
      final ctx = _hasContext(text, m.start, _aadhaarContext, window: 50);
      final acct = _hasContext(text, m.start, _accountContext, window: 30);
      final otherId = _hasContext(text, m.start, _nonAadhaar12Context, window: 30);
      if ((acct || otherId) && !ctx) continue; // a 12-digit account/UAN/PRAN/ration number, not an Aadhaar
      if (aadhaarValid(v)) {
        final conf = ctx ? 0.99 : 0.9;
        _addGroup(out, m, 0, SensitiveCategory.aadhaar, conf,
            checksum: true, reason: 'Aadhaar number (Verhoeff checksum valid)');
      } else if (ctx) {
        _addGroup(out, m, 0, SensitiveCategory.aadhaar, 0.6,
            reason: 'Aadhaar-like number near Aadhaar keyword (checksum failed)');
      }
    }
  }

  static final _panRe = RegExp(r'(?<![A-Z0-9])[A-Z]{3}[ABCEFGHJKLPT][A-Z]\d{4}[A-Z](?![A-Z0-9])');
  static final _panLooseRe = RegExp(r'(?<![A-Z0-9])[A-Z]{5}\d{4}[A-Z](?![A-Z0-9])');
  static final _panContext = RegExp(r'(?:\bpan\b|permanent account|income tax)');
  static final _panCardCue = RegExp(r'income\s*tax|permanent\s+account\s+number|आयकर', caseSensitive: false);

  static void _pan(String text, List<_Candidate> out) {
    for (final m in _panRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, _panContext, window: 40);
      _addGroup(out, m, 0, SensitiveCategory.pan, ctx ? 0.98 : 0.9,
          reason: 'PAN structure (AAAAA9999A)');
    }
    // Specimen/printed cards may not follow the holder-type letter rule; on a
    // PAN card (or right after a PAN label) any AAAAA9999A token is the PAN.
    final onPanCard = _panCardCue.hasMatch(text);
    for (final m in _panLooseRe.allMatches(text)) {
      if (_panRe.hasMatch(m.group(0)!)) continue;
      if (onPanCard || _hasContext(text, m.start, _panContext, window: 40)) {
        _addGroup(out, m, 0, SensitiveCategory.pan, 0.86, reason: 'PAN-format number on a PAN card');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Tax & business IDs (GSTIN, TAN, CIN, US EIN)
  // ---------------------------------------------------------------------------

  static final _gstinRe = RegExp(r'(?<![A-Z0-9])\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z](?![A-Z0-9])');
  static final _gstinContext = RegExp(r'(?:\bgstin\b|\bgst\s*(?:no|number|id|in)?\b|tax\s*id)');
  static final _tanRe = RegExp(r'(?<![A-Z0-9])[A-Z]{4}\d{5}[A-Z](?![A-Z0-9])');
  static final _tanContext = RegExp(r'(?:\btan\b|tax\s*deduction|\btds\b)');
  static final _cinRe = RegExp(r'(?<![A-Z0-9])[LU]\d{5}[A-Z]{2}\d{4}[A-Z]{3}\d{6}(?![A-Z0-9])');
  static final _einRe = RegExp(r'(?<![\d\-])\d{2}-\d{7}(?![\d\-])');
  static final _einContext = RegExp(r'(?:\bein\b|\bfein\b|employer\s*id(?:entification)?|federal\s*tax\s*id)');

  static void _taxIds(String text, List<_Candidate> out) {
    for (final m in _gstinRe.allMatches(text)) {
      final v = m.group(0)!;
      final ctx = _hasContext(text, m.start, _gstinContext, window: 40);
      if (gstinValid(v)) {
        _addGroup(out, m, 0, SensitiveCategory.taxId, ctx ? 0.99 : 0.97,
            checksum: true, reason: 'Indian GSTIN (Mod-36 checksum valid)');
      } else if (ctx && gstStateCodeValid(v.substring(0, 2))) {
        _addGroup(out, m, 0, SensitiveCategory.taxId, 0.85,
            reason: 'GSTIN format near GST label (checksum failed)');
      }
    }
    for (final m in _tanRe.allMatches(text)) {
      if (_hasContext(text, m.start, _tanContext, window: 40)) {
        _addGroup(out, m, 0, SensitiveCategory.taxId, 0.94,
            source: DetectionSource.contextRule, reason: 'Indian TAN near TAN/TDS label');
      }
    }
    for (final m in _cinRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.taxId, 0.92,
          reason: 'Indian Corporate Identity Number (CIN)');
    }
    for (final m in _einRe.allMatches(text)) {
      if (_hasContext(text, m.start, _einContext, window: 40)) {
        _addGroup(out, m, 0, SensitiveCategory.taxId, 0.92,
            source: DetectionSource.contextRule, reason: 'US Employer Identification Number (EIN)');
      }
    }
  }

  static final _passportRe = RegExp(r'(?<![A-Z0-9])[A-Z]{1,2}[ ]?\d{6,8}(?![A-Z0-9])');
  static final _passportContext = RegExp(r'(?:passport|travel document)');

  static void _passport(String text, List<_Candidate> out) {
    for (final m in _passportRe.allMatches(text)) {
      if (!_hasContext(text, m.start, _passportContext, window: 50)) continue;
      final indian = RegExp(r'^[A-PR-WY][1-9]\d ?\d{4}[1-9]$').hasMatch(m.group(0)!);
      _addGroup(out, m, 0, SensitiveCategory.passport, indian ? 0.92 : 0.8,
          reason: 'Passport number near passport keyword');
    }
  }

  // ---------------------------------------------------------------------------
  // Visa, OCI, residence permit, alien number
  // ---------------------------------------------------------------------------

  static final _visaLabelRe = RegExp(
    r'\b(?:visa\s*(?:no\.?|number|id|#)|e-?visa\s*(?:no\.?|number)?|oci\s*(?:card|no\.?|number)?|residence\s*permit\s*(?:no\.?|number|id)?|green\s*card\s*(?:no\.?|number)?|alien\s*(?:registration\s*)?(?:no\.?|number|#)|uscis\s*(?:no\.?|#))\s*[:#\-]?\s*([A-Z0-9][A-Z0-9\-/]{5,18})',
    caseSensitive: false,
  );
  static final _alienNoRe = RegExp(r'(?<![A-Z0-9])A-?\d{3}-?\d{3}-?\d{2,3}(?![A-Z0-9])');
  static final _alienContext = RegExp(r'(?:\balien\b|\buscis\b|a-?number|green\s*card|immigration)');

  static void _visaPermit(String text, List<_Candidate> out) {
    for (final m in _visaLabelRe.allMatches(text)) {
      final v = m.group(1)!;
      if (!RegExp(r'\d').hasMatch(v)) continue;
      _addGroup(out, m, 1, SensitiveCategory.visaPermit, 0.91,
          source: DetectionSource.contextRule, reason: 'Visa, OCI or residence permit number');
    }
    for (final m in _alienNoRe.allMatches(text)) {
      if (_hasContext(text, m.start, _alienContext, window: 40)) {
        _addGroup(out, m, 0, SensitiveCategory.visaPermit, 0.92,
            source: DetectionSource.contextRule, reason: 'Alien / USCIS registration number');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Driving licences (India, UK DVLA, labeled US / generic)
  // ---------------------------------------------------------------------------

  static final _dlRe = RegExp(
    r'(?<![A-Z0-9])[A-Z]{2}[ \-]?\d{2}[ \-]?(?:19|20)\d{2}[ \-]?\d{7}(?![A-Z0-9])',
  );
  static final _ukDlRe = RegExp(
    r'(?<![A-Z0-9])[A-Z9]{5}\d(?:0[1-9]|1[0-2]|5[1-9]|6[0-2])(?:0[1-9]|[12]\d|3[01])\d[A-Z9]{2}\d[A-Z]{2}(?![A-Z0-9])',
  );
  static final _dlLabelRe = RegExp(
    r"\b(?:driver'?s?\s*licen[cs]e|driving\s*licen[cs]e|\bdl\s*(?:no\.?|number|#))\s*[:#\-]?\s*([A-Z0-9][A-Z0-9\- ]{5,19})",
    caseSensitive: false,
  );
  static final _dlContext = RegExp(r'(?:driving|driver|licen[cs]e|\bdl\b|dvla|dmv)');

  static void _drivingLicence(String text, List<_Candidate> out) {
    for (final m in _dlRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, _dlContext, window: 40);
      _addGroup(out, m, 0, SensitiveCategory.drivingLicence, ctx ? 0.95 : 0.8,
          reason: 'Indian driving licence format');
    }
    for (final m in _ukDlRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, _dlContext, window: 50);
      _addGroup(out, m, 0, SensitiveCategory.drivingLicence, ctx ? 0.96 : 0.82,
          reason: 'UK driving licence (DVLA) format');
    }
    for (final m in _dlLabelRe.allMatches(text)) {
      final v = m.group(1)!.trim();
      final compact = v.replaceAll(RegExp(r'[\s\-]'), '');
      if (compact.length < 6 || compact.length > 18 || !RegExp(r'\d{4,}').hasMatch(compact)) continue;
      // Avoid swallowing trailing label words like "DL No: MH12... Valid".
      final token = RegExp(r'^[A-Z0-9]+(?:[ \-][A-Z0-9]*\d[A-Z0-9]*)*', caseSensitive: false).firstMatch(v);
      if (token == null) continue;
      final start = m.start + m.group(0)!.indexOf(token.group(0)!);
      final trimmed = _trimRange(text, start, start + token.group(0)!.length);
      if (trimmed.$2 - trimmed.$1 < 6) continue;
      out.add(_Candidate(SensitiveCategory.drivingLicence, trimmed.$1, trimmed.$2, 0.84,
          source: DetectionSource.contextRule, reason: 'Driving licence number near its label'));
    }
  }

  /// Voter ID (EPIC): three letters and seven digits, e.g. ABC1234567.
  /// OCR often reads a leading "I" as "1", "l" or "|". Older cards use a
  /// state-coded form such as KA/04/032/123456.
  static final _epicRe = RegExp(r'(?<![A-Za-z0-9])[A-Z1l|][A-Z]{2} ?\d{7}(?![A-Za-z0-9])');
  static final _epicOldRe = RegExp(r'(?<![A-Za-z0-9/])[A-Z]{2}/\d{2}/\d{3}/\d{6,7}(?![A-Za-z0-9/])');
  static final _epicContext = RegExp(r'(?:\bepic\b|elector|\bvoter|election|मतदाता|निर्वाचन)');
  static final _electionDocCue = RegExp(
    r'election\s+commission|electoral|\bepic\b|\bvoter|elector|मतदाता|निर्वाचन',
    caseSensitive: false,
  );

  static void _voterId(String text, List<_Candidate> out) {
    // Without an election word nearby or on the page, three letters and
    // seven digits is just as likely an order or invoice number.
    final onElectionDoc = _electionDocCue.hasMatch(text);
    for (final m in _epicRe.allMatches(text)) {
      final clean = RegExp(r'^[A-Z]{3}').hasMatch(m.group(0)!);
      if (_hasContext(text, m.start, _epicContext, window: 60)) {
        _addGroup(out, m, 0, SensitiveCategory.voterId, clean ? 0.95 : 0.88,
            source: DetectionSource.contextRule, reason: 'Voter ID (EPIC) number near its label');
      } else if (onElectionDoc) {
        _addGroup(out, m, 0, SensitiveCategory.voterId, clean ? 0.9 : 0.8,
            reason: 'Voter ID (EPIC) number format on an election document');
      }
    }
    if (!onElectionDoc) return;
    for (final m in _epicOldRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.voterId, 0.85,
          reason: 'Older state-coded Voter ID number on an election document');
    }
  }

  /// ABHA (Ayushman Bharat Health Account): a 14-digit number printed as
  /// 91-1234-5678-9012, and an ABHA address such as name@abdm, which often
  /// is the number itself.
  static final _abhaNumberRe = RegExp(r'(?<![\d-])\d{2}([- ]?)\d{4}\1\d{4}\1\d{4}(?![\d-])');
  static final _abhaAddressRe = RegExp(r'(?<![A-Za-z0-9._@\-])[A-Za-z0-9][A-Za-z0-9._]{0,63}@(?:abdm|sbx|ndhm)(?![A-Za-z0-9.@\-])', caseSensitive: false);
  static final _abhaContext = RegExp(r'(?:abha|abdm|ayushman|health\s*(?:id|account)|आभा)');
  static final _abhaDocCue = RegExp(r'\babha\b|ayushman\s+bharat|\babdm\b|health\s+account|आभा', caseSensitive: false);

  static void _abha(String text, List<_Candidate> out) {
    for (final m in _abhaAddressRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.abha, 0.97, reason: 'ABHA address (@abdm)');
    }
    final onAbhaDoc = _abhaDocCue.hasMatch(text);
    for (final m in _abhaNumberRe.allMatches(text)) {
      final dashed = m.group(1) == '-';
      if (_hasContext(text, m.start, _abhaContext, window: 60)) {
        _addGroup(out, m, 0, SensitiveCategory.abha, 0.95,
            source: DetectionSource.contextRule, reason: 'ABHA number near its label');
      } else if (onAbhaDoc || dashed) {
        _addGroup(out, m, 0, SensitiveCategory.abha, dashed ? 0.88 : 0.8,
            reason: 'ABHA number format (14 digits, 2-4-4-4)');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // International National IDs (US SSN/ITIN, UK NINO, SG NRIC/FIN, CA SIN, AU TFN)
  // ---------------------------------------------------------------------------

  static final _ssnRe = RegExp(r'(?<![\d\-])\d{3}[ \-]\d{2}[ \-]\d{4}(?![\d\-])');
  static final _ssnCompactRe = RegExp(r'\b(?:ssn|ss#|social\s+security(?:\s*(?:no\.?|number|#))?)\s*[:#\-]?\s*(\d{9})(?![\d])', caseSensitive: false);
  static final _ssnContext = RegExp(r'(?:\bssn\b|social\s+security|\bss#|taxpayer\s*id|\bitin\b)');
  static final _ninoRe = RegExp(r'(?<![A-Z0-9])[A-CEGHJ-PR-TW-Z][A-CEGHJ-NPR-TW-Z](?: ?\d{2}){3} ?[A-D](?![A-Z0-9])');
  static final _ninoContext = RegExp(r'(?:\bnino\b|national\s+insurance|\bni\s*(?:no\.?|number|#|ref)\b|\bhmrc\b)');
  static final _nricRe = RegExp(r'(?<![A-Z0-9])[STFGM]\d{7}[A-Z](?![A-Z0-9])');
  static final _nricContext = RegExp(r'(?:\bnric\b|\bfin\b|singapore\s+id|identity\s+card)');
  static final _sinRe = RegExp(r'(?<![\d\-])\d{3}[ \-]?\d{3}[ \-]?\d{3}(?![\d\-])');
  static final _sinContext = RegExp(r'(?:\bsin\b|social\s+insurance)');
  static final _tfnRe = RegExp(r'(?<![\d\-])\d{3}[ \-]?\d{3}[ \-]?\d{2,3}(?![\d\-])');
  static final _tfnContext = RegExp(r'(?:\btfn\b|tax\s+file\s*(?:no\.?|number))');
  static final _genericNidRe = RegExp(
    r'\b(?:national\s+id(?:entity)?(?:\s*(?:no\.?|number|card|#))?|citizen\s*id|civil\s*id|emirates\s*id|nid\s*(?:no\.?|number|#))\s*[:#\-]?\s*([A-Z0-9][A-Z0-9\- ]{5,20})',
    caseSensitive: false,
  );
  static final _emiratesIdRe = RegExp(r'(?<![\d\-])784-\d{4}-\d{7}-\d(?![\d\-])');

  static void _nationalIds(String text, List<_Candidate> out) {
    // US SSN / ITIN
    for (final m in _ssnRe.allMatches(text)) {
      final v = m.group(0)!;
      final ctx = _hasContext(text, m.start, _ssnContext, window: 45);
      final isItin = RegExp(r'^9\d{2}[ \-](?:[56]\d|[789]\d)').hasMatch(v);
      if (ssnStructureValid(v)) {
        // Dashed 3-2-4 matches are strong with context or hyphens.
        final hasHyphen = v.contains('-');
        if (ctx || hasHyphen) {
          _addGroup(out, m, 0, SensitiveCategory.nationalId, ctx ? 0.98 : 0.84,
              reason: ctx ? 'US Social Security Number (SSN)' : 'US SSN format (AAA-GG-SSSS)');
        }
      } else if (ctx && isItin) {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.94,
            source: DetectionSource.contextRule, reason: 'US ITIN number');
      } else if (ctx) {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.72,
            source: DetectionSource.contextRule, reason: 'SSN-like number near SSN label');
      }
    }
    for (final m in _ssnCompactRe.allMatches(text)) {
      if (ssnStructureValid(m.group(1)!)) {
        _addGroup(out, m, 1, SensitiveCategory.nationalId, 0.95,
            source: DetectionSource.contextRule, reason: 'US Social Security Number (SSN)');
      }
    }
    // UK National Insurance Number (NINO)
    for (final m in _ninoRe.allMatches(text)) {
      final v = m.group(0)!;
      if (!ninoStructureValid(v)) continue;
      final ctx = _hasContext(text, m.start, _ninoContext, window: 45);
      final spaced = v.contains(' ');
      if (ctx) {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.96,
            source: DetectionSource.contextRule, reason: 'UK National Insurance Number (NINO)');
      } else if (spaced) {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.8,
            reason: 'UK National Insurance Number format');
      }
    }
    // Singapore NRIC / FIN (official Mod-11 check letter)
    for (final m in _nricRe.allMatches(text)) {
      final v = m.group(0)!;
      if (!nricValid(v)) continue;
      final ctx = _hasContext(text, m.start, _nricContext, window: 45);
      _addGroup(out, m, 0, SensitiveCategory.nationalId, ctx ? 0.99 : 0.92,
          checksum: true, reason: 'Singapore NRIC / FIN (Mod-11 checksum valid)');
    }
    // Canadian Social Insurance Number (Luhn checksum + context)
    for (final m in _sinRe.allMatches(text)) {
      if (!_hasContext(text, m.start, _sinContext, window: 40)) continue;
      final v = m.group(0)!;
      if (sinValid(v)) {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.96,
            checksum: true, source: DetectionSource.contextRule,
            reason: 'Canadian SIN (Luhn checksum valid)');
      } else {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.72,
            source: DetectionSource.contextRule, reason: 'SIN-like number near SIN label');
      }
    }
    // Australian Tax File Number (ATO Mod-11 checksum + context)
    for (final m in _tfnRe.allMatches(text)) {
      if (!_hasContext(text, m.start, _tfnContext, window: 40)) continue;
      final v = m.group(0)!;
      if (tfnValid(v)) {
        _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.96,
            checksum: true, source: DetectionSource.contextRule,
            reason: 'Australian Tax File Number (Mod-11 checksum valid)');
      }
    }
    // UAE Emirates ID (784-YYYY-NNNNNNN-C)
    for (final m in _emiratesIdRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.nationalId, 0.97,
          reason: 'UAE Emirates ID format');
    }
    // Generic labeled national ID (fallback for other countries)
    for (final m in _genericNidRe.allMatches(text)) {
      final raw = m.group(1)!.trim();
      final token = RegExp(r'^[A-Z0-9]+(?:[ \-][A-Z0-9]*\d[A-Z0-9]*)*', caseSensitive: false).firstMatch(raw);
      if (token == null) continue;
      final val = token.group(0)!;
      if (!RegExp(r'\d{4,}').hasMatch(val.replaceAll(RegExp(r'[\s\-]'), ''))) continue;
      final start = m.start + m.group(0)!.indexOf(val);
      final t = _trimRange(text, start, start + val.length);
      if (t.$2 - t.$1 < 6) continue;
      out.add(_Candidate(SensitiveCategory.nationalId, t.$1, t.$2, 0.88,
          source: DetectionSource.contextRule, reason: 'National ID number near its label'));
    }
  }

  // ---------------------------------------------------------------------------
  // Ration card & Employment / Social Security IDs (UAN, EPF, ESIC, PRAN)
  // ---------------------------------------------------------------------------

  static final _rationRe = RegExp(
    r'\b(?:ration\s*card(?:\s*(?:no\.?|number|id|#))?|nfsa\s*(?:no\.?|id)?|pds\s*(?:card|no\.?|id)|bpl\s*(?:card|no\.?)|apl\s*(?:card|no\.?))\s*[:#\-]?\s*([A-Z0-9][A-Z0-9\-/]{5,20})',
    caseSensitive: false,
  );

  static void _rationCard(String text, List<_Candidate> out) {
    for (final m in _rationRe.allMatches(text)) {
      if (!RegExp(r'\d{4,}').hasMatch(m.group(1)!)) continue;
      _addGroup(out, m, 1, SensitiveCategory.rationCard, 0.9,
          source: DetectionSource.contextRule, reason: 'Ration card number near its label');
    }
  }

  static final _uanRe = RegExp(
    r'\b(?:uan(?:\s*(?:no\.?|number|id|#))?|universal\s+account\s+(?:no\.?|number))\s*[:#\-]?\s*(1\d{11}|[1-9]\d{11})(?![\d])',
    caseSensitive: false,
  );
  static final _epfMemberRe = RegExp(
    r'(?<![A-Z0-9/])[A-Z]{2}/[A-Z]{3}/\d{5,7}/\d{3}/\d{5,7}(?![A-Z0-9/])',
  );
  static final _epfLabelRe = RegExp(
    r'\b(?:epf|pf)\s*(?:a/c|account|member)?\s*(?:no\.?|number|id|#)\s*[:#\-]?\s*([A-Z]{2}/?[A-Z0-9/]{8,26})',
    caseSensitive: false,
  );
  static final _esicRe = RegExp(
    r'\b(?:esic|esi|ip)\s*(?:no\.?|number|id|#)\s*[:#\-]?\s*(\d{10}|\d{17})(?![\d])',
    caseSensitive: false,
  );
  static final _pranRe = RegExp(
    r'\bpran\s*(?:no\.?|number|id|#)?\s*[:#\-]?\s*(\d{12})(?![\d])',
    caseSensitive: false,
  );

  static void _employmentIds(String text, List<_Candidate> out) {
    for (final m in _uanRe.allMatches(text)) {
      _addGroup(out, m, 1, SensitiveCategory.employmentId, 0.95,
          source: DetectionSource.contextRule, reason: 'EPFO Universal Account Number (UAN)');
    }
    for (final m in _epfMemberRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.employmentId, 0.93,
          reason: 'EPF / PF member ID format');
    }
    for (final m in _epfLabelRe.allMatches(text)) {
      if (!RegExp(r'\d{4,}').hasMatch(m.group(1)!)) continue;
      _addGroup(out, m, 1, SensitiveCategory.employmentId, 0.89,
          source: DetectionSource.contextRule, reason: 'EPF / PF account number near its label');
    }
    for (final m in _esicRe.allMatches(text)) {
      _addGroup(out, m, 1, SensitiveCategory.employmentId, 0.91,
          source: DetectionSource.contextRule, reason: 'ESIC / insured person number');
    }
    for (final m in _pranRe.allMatches(text)) {
      _addGroup(out, m, 1, SensitiveCategory.employmentId, 0.95,
          source: DetectionSource.contextRule, reason: 'NPS Permanent Retirement Account Number (PRAN)');
    }
  }

  // ---------------------------------------------------------------------------
  // Vehicle registration numbers & ISO 3779 VIN
  // ---------------------------------------------------------------------------

  static final _indianVehRe = RegExp(
    r'(?<![A-Z0-9])([A-Z]{2})[ \-]?\d{1,2}[ \-]?[A-Z]{1,3}[ \-]?\d{4}(?![A-Z0-9])',
  );
  static final _bhVehRe = RegExp(
    r'(?<![A-Z0-9])(?:2[1-9]|[3-9]\d)[ \-]?BH[ \-]?\d{4}[ \-]?[A-HJ-NP-Z]{2}(?![A-Z0-9])',
  );
  static final _vehContext = RegExp(
    r'(?:vehicle|reg(?:istration|\.?)\s*no|rc\s*no|car\s*no|bike\s*no|plate|fastag|challan|rto|motor|vahan)',
  );
  static final _vinRe = RegExp(r'(?<![A-Z0-9])[A-HJ-NPR-Z0-9]{17}(?![A-Z0-9])');
  static final _vinContext = RegExp(r'(?:\bvin\b|chassis|frame\s*no|vehicle\s+identification)');

  static void _vehicleNumbers(String text, List<_Candidate> out) {
    for (final m in _indianVehRe.allMatches(text)) {
      final state = m.group(1)!;
      if (!indianVehicleStateValid(state)) continue;
      final v = m.group(0)!;
      final ctx = _hasContext(text, m.start, _vehContext, window: 45);
      final hasSep = v.contains(' ') || v.contains('-');
      // Require separator or context so compact random codes don't trigger.
      if (ctx || hasSep) {
        _addGroup(out, m, 0, SensitiveCategory.vehicleNumber, ctx ? 0.94 : 0.8,
            reason: 'Indian vehicle registration number ($state)');
      }
    }
    for (final m in _bhVehRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.vehicleNumber, 0.92,
          reason: 'Indian BH-series vehicle registration number');
    }
    for (final m in _vinRe.allMatches(text)) {
      final v = m.group(0)!;
      if (!RegExp(r'\d').hasMatch(v) || !RegExp(r'[A-Z]').hasMatch(v)) continue;
      final ctx = _hasContext(text, m.start, _vinContext, window: 40);
      if (vinValid(v)) {
        _addGroup(out, m, 0, SensitiveCategory.vehicleNumber, ctx ? 0.98 : 0.88,
            checksum: true, reason: 'Vehicle Identification Number / VIN (ISO 3779 valid)');
      } else if (ctx) {
        _addGroup(out, m, 0, SensitiveCategory.vehicleNumber, 0.82,
            source: DetectionSource.contextRule, reason: 'VIN / chassis number near its label');
      }
    }
  }

  static final _ifscRe = RegExp(r'(?<![A-Z0-9])[A-Z]{4}0[A-Z0-9]{6}(?![A-Z0-9])');

  static void _ifsc(String text, List<_Candidate> out) {
    for (final m in _ifscRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, RegExp(r'(?:ifsc|branch|bank)'), window: 40);
      _addGroup(out, m, 0, SensitiveCategory.ifsc, ctx ? 0.97 : 0.85, reason: 'IFSC code format');
    }
  }

  // ---------------------------------------------------------------------------
  // SWIFT / BIC & US ABA Routing Numbers
  // ---------------------------------------------------------------------------

  static final _swiftRe = RegExp(r'(?<![A-Z0-9])[A-Z]{4}[A-Z]{2}[A-Z0-9]{2}(?:[A-Z0-9]{3})?(?![A-Z0-9])');
  static final _swiftContext = RegExp(r'(?:\bswift\b|\bbic\b|swift/bic|bank\s+identifier\s+code)');
  static final _abaRe = RegExp(r'(?<![\d])\d{9}(?![\d])');
  static final _abaContext = RegExp(r'(?:routing(?:\s*(?:no\.?|number|#))?|\baba\b|\brtn\b|transit\s*no)');

  static void _routingCodes(String text, List<_Candidate> out) {
    for (final m in _swiftRe.allMatches(text)) {
      if (!_hasContext(text, m.start, _swiftContext, window: 35)) continue;
      final v = m.group(0)!;
      // Avoid flagging ordinary English words like "PASSWORD" near "SWIFT".
      if (v.length == 8 && !RegExp(r'\d').hasMatch(v) && v == v.toLowerCase()) continue;
      _addGroup(out, m, 0, SensitiveCategory.routingCode, 0.93,
          source: DetectionSource.contextRule, reason: 'SWIFT / BIC bank code');
    }
    for (final m in _abaRe.allMatches(text)) {
      if (!_hasContext(text, m.start, _abaContext, window: 35)) continue;
      if (abaRoutingValid(m.group(0)!)) {
        _addGroup(out, m, 0, SensitiveCategory.routingCode, 0.95,
            checksum: true, source: DetectionSource.contextRule,
            reason: 'US ABA routing number (checksum valid)');
      }
    }
  }

  static final _acctRe = RegExp(r'(?<![\d])\d{9,18}(?![\d])');
  static final _acctContextWide =
      RegExp(r'(?:a/c|\bacct\b|account|\bac\s*no|bank|savings|current a)');
  static final _ibanRe = RegExp(r'(?<![A-Z0-9])[A-Z]{2}\d{2}(?: ?[A-Z0-9]{4}){2,7}(?: ?[A-Z0-9]{1,4})?(?![A-Z0-9])');

  static void _bankAccounts(String text, List<_Candidate> out) {
    for (final m in _acctRe.allMatches(text)) {
      if (_hasContext(text, m.start, _acctContextWide, window: 35)) {
        _addGroup(out, m, 0, SensitiveCategory.bankAccount, 0.88,
            reason: 'Account number near account keyword');
      }
    }
    for (final m in _ibanRe.allMatches(text)) {
      if (ibanValid(m.group(0)!)) {
        _addGroup(out, m, 0, SensitiveCategory.bankAccount, 0.97,
            checksum: true, reason: 'IBAN (mod-97 checksum valid)');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Phones (with country-code identification), network, location
  // ---------------------------------------------------------------------------

  static const _phoneSep = r'[ \-.\u2013\u2014\u2212/]';
  static final _indianMobile = RegExp(
    '(?<![\\d+])(?:(?:\\+|00)91$_phoneSep?|0)?[6-9](?:$_phoneSep?\\d){9}(?![\\d])',
  );
  static final _indianMobileNoPlus = RegExp(
    '(?<![\\d+])91$_phoneSep[6-9](?:$_phoneSep?\\d){9}(?![\\d])',
  );
  // Matches: +CC ..., (+CC) ..., 00CC ... (or 00 CC ...) with optional (0) trunk or (area) codes
  static final _intlPhone = RegExp(
    '(?<![\\d+])(?:\\(\\+[1-9]\\d{0,2}\\)|\\+[1-9]\\d{0,2}|00$_phoneSep?[1-9]\\d{0,2})$_phoneSep?(?:\\(\\d{1,5}\\)$_phoneSep?)?(?:\\d{1,5}$_phoneSep?){1,5}\\d{2,4}(?![\\d])',
  );
  static final _telOrWaPhone = RegExp(
    r'(?:tel:|(?:https?://)?wa\.me/)(\+?\d[\d\- ]{7,16}\d)',
    caseSensitive: false,
  );
  static final _landline = RegExp(
    '(?<![\\d])(?:\\(?0\\d{2,4}\\)?$_phoneSep?)\\d{6,8}(?![\\d])',
  );
  static final _nanpLocal = RegExp(
    '(?<![\\d+])(?:\\([2-9]\\d{2}\\)$_phoneSep?|[2-9]\\d{2}$_phoneSep)[2-9]\\d{2}$_phoneSep\\d{4}(?![\\d])',
  );
  static final _intlLocalMobile = RegExp(
    '(?<![\\d+])0(?:7\\d{3}|4\\d{2})$_phoneSep?\\d{3}$_phoneSep?\\d{3}(?![\\d])',
  );
  static final _phoneContext = RegExp(
    r'(?:phone|\bph\b|tel|telephone|mobile|\bmob\b|cell|contact|call|whatsapp|\bwa\b|fax|helpline|hotline|फोन|मोबाइल)',
  );

  static bool _allSameDigit(String d) => d.isNotEmpty && RegExp(r'^(\d)\1+$').hasMatch(d);
  static bool _looksLikeMoneyPrefix(String text, int start) =>
      start > 0 && r'$€£₹¥'.contains(text[start - 1]);
  static bool _looksLikeDate(String v) =>
      RegExp(r'^(?:00)?(?:19|20)\d{2}[\-./](?:0[1-9]|1[0-2])[\-./](?:0[1-9]|[12]\d|3[01])$').hasMatch(v.trim());

  static void _phones(String text, List<_Candidate> out) {
    for (final m in _indianMobile.allMatches(text)) {
      final raw = m.group(0)!;
      final d = digitsOnly(raw);
      if (d.length < 10 || d.length > 14 || _allSameDigit(d)) continue;
      if (_looksLikeMoneyPrefix(text, m.start)) continue;
      final ctx = _hasContext(text, m.start, _phoneContext, window: 35);
      final hasCc = raw.startsWith('+') || raw.startsWith('00');
      _addGroup(out, m, 0, SensitiveCategory.phone, ctx ? 0.96 : (hasCc ? 0.92 : 0.88),
          reason: hasCc ? 'Indian mobile number (+91, India)' : 'Indian mobile number format');
    }
    for (final m in _indianMobileNoPlus.allMatches(text)) {
      final d = digitsOnly(m.group(0)!);
      if (d.length != 12 || _allSameDigit(d)) continue;
      final ctx = _hasContext(text, m.start, _phoneContext, window: 35);
      _addGroup(out, m, 0, SensitiveCategory.phone, ctx ? 0.97 : 0.9,
          reason: 'Indian mobile number (91, India)');
    }
    for (final m in _intlPhone.allMatches(text)) {
      final raw = m.group(0)!;
      if (_looksLikeMoneyPrefix(text, m.start) || _looksLikeDate(raw)) continue;
      final d = digitsOnly(raw);
      final is00 = raw.startsWith('00');
      final coreDigits = is00 ? d.substring(2) : d;
      if (coreDigits.length < 8 || coreDigits.length > 15 || _allSameDigit(coreDigits)) continue;
      // Avoid matching bare currency/math decimals like "+12345678.90".
      if (RegExp(r'\.\d{2}$').hasMatch(raw) && !raw.contains(' ') && !raw.contains('-')) continue;
      final country = identifyPhoneCountry(raw);
      // For `00...` without `+`, require a known calling code or phone context.
      final ctx = _hasContext(text, m.start, _phoneContext, window: 35);
      if (is00 && country == null && !ctx) continue;
      final conf = country != null ? (ctx ? 0.97 : 0.91) : (ctx ? 0.9 : 0.83);
      final reason = country != null
          ? 'International phone number (${country.dialCode}, ${country.name})'
          : 'International phone format';
      _addGroup(out, m, 0, SensitiveCategory.phone, conf, reason: reason);
    }
    for (final m in _telOrWaPhone.allMatches(text)) {
      final raw = m.group(0)!;
      final country = identifyPhoneCountry(raw);
      final reason = country != null
          ? 'Phone link (${country.dialCode}, ${country.name})'
          : 'Phone / WhatsApp link';
      _addGroup(out, m, 1, SensitiveCategory.phone, 0.94, reason: reason);
    }
    for (final m in _landline.allMatches(text)) {
      if (_hasContext(text, m.start, _phoneContext, window: 35)) {
        _addGroup(out, m, 0, SensitiveCategory.phone, 0.82,
            reason: 'Phone number near phone keyword');
      }
    }
    for (final m in _nanpLocal.allMatches(text)) {
      if (_hasContext(text, m.start, _phoneContext, window: 35)) {
        _addGroup(out, m, 0, SensitiveCategory.phone, 0.88,
            reason: 'US / Canada phone number near phone keyword');
      }
    }
    for (final m in _intlLocalMobile.allMatches(text)) {
      if (_hasContext(text, m.start, _phoneContext, window: 35)) {
        _addGroup(out, m, 0, SensitiveCategory.phone, 0.84,
            reason: 'Mobile number near phone keyword');
      }
    }
  }

  static final _ipv4 = RegExp(
    r'(?<![\d.])(?:(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)\.){3}(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?![\d.])',
  );
  static final _ipv6 = RegExp(
    r'(?<![:\w])(?:(?:[A-Fa-f0-9]{1,4}:){7}[A-Fa-f0-9]{1,4}|(?:[A-Fa-f0-9]{1,4}:){1,6}:(?:[A-Fa-f0-9]{1,4}:){0,5}[A-Fa-f0-9]{1,4})(?![:\w])',
  );

  static void _ipAddresses(String text, List<_Candidate> out) {
    for (final m in _ipv4.allMatches(text)) {
      final ip = m.group(0)!;
      if (ip == '0.0.0.0' || ip.startsWith('127.') || ip == '255.255.255.255') continue;
      if (_hasContext(text, m.start, RegExp(r'(?:version|\bv)\s*$'), window: 10)) continue;
      final private = RegExp(r'^(?:10\.|192\.168\.|172\.(?:1[6-9]|2\d|3[01])\.)').hasMatch(ip);
      _addGroup(out, m, 0, SensitiveCategory.ipAddress, private ? 0.8 : 0.88,
          severity: private ? Severity.low : Severity.medium,
          reason: private ? 'Private network IPv4 address' : 'Public IPv4 address');
    }
    for (final m in _ipv6.allMatches(text)) {
      final v = m.group(0)!;
      if (!RegExp(r'[A-Fa-f0-9]{3,4}').hasMatch(v)) continue;
      _addGroup(out, m, 0, SensitiveCategory.ipAddress, 0.8, reason: 'IPv6 address');
    }
  }

  static final _gpsDecimal = RegExp(
    r'(?<![\d.])[-+]?(?:90(?:\.0{4,})|[1-8]?\d\.\d{4,})°?\s*[NS]?\s*,\s*[-+]?(?:180(?:\.0{4,})|1[0-7]\d\.\d{4,}|[1-9]?\d\.\d{4,})°?\s*[EW]?(?![\d.])',
  );
  static final _gpsDms = RegExp(
    r'''\d{1,2}°\s?\d{1,2}['′]\s?\d{1,2}(?:\.\d+)?["″]?\s?[NS][,\s]+\d{1,3}°\s?\d{1,2}['′]\s?\d{1,2}(?:\.\d+)?["″]?\s?[EW]''',
  );

  static void _gps(String text, List<_Candidate> out) {
    for (final m in _gpsDecimal.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.gps, 0.86, reason: 'Decimal latitude/longitude pair');
    }
    for (final m in _gpsDms.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.gps, 0.92, reason: 'Degrees/minutes/seconds coordinates');
    }
  }

  // ---------------------------------------------------------------------------
  // Context-dependent personal data
  // ---------------------------------------------------------------------------

  static const _months =
      r'(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|jun(?:e)?|jul(?:y)?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';
  static final _dateRe = RegExp(
    '(?<![\\d])(?:\\d{1,2}[/\\-.]\\d{1,2}[/\\-.](?:19|20)?\\d{2}|(?:19|20)\\d{2}-\\d{2}-\\d{2}|\\d{1,2}(?:st|nd|rd|th)?\\s+$_months\\.?,?\\s+(?:19|20)\\d{2}|$_months\\.?\\s+\\d{1,2}(?:st|nd|rd|th)?,?\\s+(?:19|20)\\d{2})(?![\\d])',
    caseSensitive: false,
  );
  static final _dobContext = RegExp(
    r'(?:\bdob\b|d\.o\.b|date of birth|birth\s*date|birthdate|born(?: on)?|birthday|जन्म)',
  );

  static void _dateOfBirth(String text, List<_Candidate> out) {
    for (final m in _dateRe.allMatches(text)) {
      if (_hasContext(text, m.start, _dobContext, window: 30)) {
        _addGroup(out, m, 0, SensitiveCategory.dateOfBirth, 0.93,
            source: DetectionSource.contextRule, reason: 'Date after a date-of-birth label');
      }
    }
  }

  static final _patientRe = RegExp(
    r'\b(?:patient\s*(?:id|no\.?|number|#)|mrn|uhid|medical\s*record\s*(?:no\.?|number)|hospital\s*(?:id|no\.?)|ip\s*no\.?|op\s*no\.?|health\s*id|abha(?:\s*(?:no\.?|number|id))?)\s*[:#\-]?\s*([A-Z0-9][A-Z0-9\-/]{3,24})',
    caseSensitive: false,
  );

  static void _patientIds(String text, List<_Candidate> out) {
    for (final m in _patientRe.allMatches(text)) {
      if (!RegExp(r'\d').hasMatch(m.group(1)!)) continue;
      _addGroup(out, m, 1, SensitiveCategory.patientId, 0.9,
          source: DetectionSource.contextRule, reason: 'Identifier after a patient/medical-record label');
    }
  }

  static final _caseRe = RegExp(
    r'\b(?:case\s*(?:no\.?|number|id)|cnr(?:\s*no\.?)?|fir\s*(?:no\.?|number)|suit\s*no\.?|petition\s*no\.?|crl\.?\s*(?:a|m\.?p|rev)\.?\s*no\.?|w\.?p\.?\s*(?:\(c\)\s*)?no\.?|o\.?s\.?\s*no\.?|docket\s*(?:no\.?|number))\s*[:#\-]?\s*([A-Z0-9][A-Z0-9\-/.()]{2,30})',
    caseSensitive: false,
  );
  static final _cnrRe = RegExp(r'(?<![A-Z0-9])[A-Z]{4}\d{2}\d{6}(?:19|20)\d{2}(?![A-Z0-9])');

  static void _legalCaseIds(String text, List<_Candidate> out) {
    for (final m in _caseRe.allMatches(text)) {
      if (!RegExp(r'\d').hasMatch(m.group(1)!)) continue;
      _addGroup(out, m, 1, SensitiveCategory.legalCaseId, 0.88,
          source: DetectionSource.contextRule, reason: 'Identifier after a case/FIR/CNR label');
    }
    for (final m in _cnrRe.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.legalCaseId, 0.75, reason: 'CNR number format');
    }
  }

  /// Labels after which a personal name usually follows.
  static final _nameLabel = RegExp(
    r"(?:\b(?:full\s+name|customer\s+name|patient\s+name|account\s+holder(?:\s+name)?|holder\s+name|card\s*holder|applicant(?:\s+name)?|employee\s+name|insured(?:\s+name)?|nominee|beneficiary|father'?s\s+name|mother'?s\s+name|spouse(?:\s+name)?|guardian|(?<!(?:company|bank|branch|product|file|business|shop|store|host|domain|brand|item|vendor|merchant|user|app|device|model|plan|project|network|wifi|account|part|polling|station|school|college|village|place|street|scheme|policy|course|event)[ \t]{1,3})name|patient|customer|client|employee|from|to|prepared\s+for|signed\s+by)\s*[:\-–]|\b(?:bill(?:ed)?\s+to|ship(?:ped)?\s+to|sold\s+to|dear|attn\.?|attention|s/o|d/o|w/o|c/o|surname|given\s+names?(?:\s*\(s\))?|first\s+name|last\s+name|holder'?s\s+name)(?![A-Za-z])[:\-–,]?|(?:(?<=\n)|^)[ \t]*to(?=[ \t]*\n)|(?<!(?:company|bank|branch|product|file|business|user|part|polling|station|school|college|village|place|street)[ \t]{1,3})name(?=[ \t]*\n)|(?:(?<=\n)|^)[ \t]*(?:(?:elector|father|mother|husband|wife|guardian|relation)['’]?s[ \t]+)?name(?=[ \t]+[A-Z][a-z])|(?:(?<=\n)|^)[ \t]*(?:(?:elector|father|mother|husband|wife|guardian|relation)['’]?s[ \t]+)?name[ \t]*/[^\n:]{0,30}\n|father'?s\s+name(?=[ \t]*\n))[ \t]*\n?[ \t]*",
    caseSensitive: false,
  );
  static final _honorific = RegExp(r'\b(?:Mr|Mrs|Ms|Miss|Dr|Shri|Smt|Sri|Kumari|Prof)\.?[ \t]+(?=[A-Z])');
  static final _nameBody = RegExp(r"(?:(?:Mr|Mrs|Ms|Miss|Dr|Shri|Smt|Sri|Kumari|Prof)\.?[ \t]+)?([A-Z][a-zA-Z'’\-]+(?:[ \t]+(?:[A-Z]\.?[ \t]+)?[A-Z][a-zA-Z'’\-]+){0,3})");

  static const _nameStopWords = {
    'invoice', 'date', 'total', 'amount', 'address', 'phone', 'email', 'the', 'bank', 'account',
    'number', 'payment', 'due', 'customer', 'details', 'limited', 'ltd', 'pvt', 'private',
    'motors', 'services', 'service', 'inc', 'llc', 'company', 'corp', 'corporation', 'street',
    'road', 'item', 'qty', 'description', 'subtotal', 'tax', 'gst', 'bill', 'ship', 'to', 'from',
    'name', 'team', 'support', 'sir', 'madam', 'all', 'hello', 'hi', 'thanks', 'regards',
    'patient', 'hospital', 'clinic', 'report', 'statement', 'branch', 'ifsc', 'pan', 'aadhaar',
    'mobile', 'card', 'upi', 'id', 'no', 'dob', 'gender', 'male', 'female', 'age', 'balance',
    'credit', 'debit', 'transaction', 'reference', 'ref', 'order', 'receipt', 'tel', 'fax',
    'website', 'www', 'http', 'https', 'pin', 'code', 'city', 'state', 'country', 'india',
    'subject', 're', 'fw', 'cc', 'bcc', 'date:', 'monday', 'tuesday', 'wednesday', 'thursday',
    'friday', 'saturday', 'sunday', 'january', 'february', 'march', 'april', 'may', 'june', 'july',
    'august', 'september', 'october', 'november', 'december', 'unknown', 'customer:', 'type',
    'govt', 'government', 'school', 'college', 'university', 'office', 'department', 'polling',
    'station', 'booth', 'assembly', 'constituency', 'election', 'commission', 'electoral', 'part',
    'serial', 'ward', 'sex', 'relation', 'husband', 'wife', 'father', 'mother', 'epic', 'voter',
    'elector',
  };

  /// A word that could be part of a name as OCR prints it: "Lakshmi",
  /// "D'Souza", "McDonald", "DESAI". Text in another script read by a
  /// Latin-only OCR engine comes out as junk such as "Ztk" or "QwRf".
  static final _nameWordShape = RegExp(r"^(?:[A-Z][a-z]*(?:['’\-]?[A-Z][a-z]+|['’\-][a-z]+)*|[A-Z]{2,}(?:['’\-][A-Z]+)*)$");
  static final _vowel = RegExp(r'[aeiouyAEIOUY]');

  static bool _plausibleNameWord(String word) {
    final w = word.endsWith('.') || word.endsWith(',') ? word.substring(0, word.length - 1) : word;
    // A redaction bar read by OCR comes out as strokes such as "II" or "lll".
    if (RegExp(r'^[Il|]+$').hasMatch(w)) return false;
    return _nameWordShape.hasMatch(w) && _vowel.hasMatch(w);
  }

  static void _names(String text, List<_Candidate> out) {
    bool tryNameAt(int pos, double confidence, String reason, {int minWords = 1, bool nextLine = false}) {
      final m = _nameBody.matchAsPrefix(text, pos);
      if (m == null) return false;
      final body = m.group(1)!;
      final bodyStart = m.end - body.length;
      var end = -1;
      var count = 0;
      for (final w in RegExp(r'\S+').allMatches(body)) {
        final word = w.group(0)!;
        final lw = word.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
        final initial = RegExp(r'^[A-Z]\.?$').hasMatch(word);
        if (_nameStopWords.contains(lw) || (lw.length < 2 && !initial)) break;
        if (!initial && !_plausibleNameWord(word)) break;
        end = bodyStart + w.end;
        if (!initial) count++;
      }
      if (end <= bodyStart || count == 0 || count < minWords) return false;
      // A single word after a weak label (e.g. "To:") is too ambiguous.
      if (count == 1 && confidence < 0.75) return false;
      final lineEnd = text.indexOf('\n', end);
      final rest = text.substring(end, lineEnd < 0 ? text.length : lineEnd);
      // "X / Gender" is a two-language label (OCR noise of the other script,
      // then the English label), not a name.
      if (RegExp(r'^\s*/').hasMatch(rest)) return false;
      // On a line of its own below the label, one word followed by more
      // words is usually the next label, not a name.
      if (nextLine && count == 1 && RegExp(r'[A-Za-z]{2}').hasMatch(rest)) return false;
      out.add(_Candidate(SensitiveCategory.personalName, bodyStart, end,
          count >= 2 ? confidence : confidence - 0.1,
          source: DetectionSource.contextRule, reason: reason));
      return true;
    }

    /// Start offsets of the next [n] lines after [pos].
    List<int> nextLineStarts(int pos, int n) {
      final starts = <int>[];
      var i = pos;
      while (starts.length < n) {
        final nl = text.indexOf('\n', i);
        if (nl < 0 || nl + 1 >= text.length) break;
        var s = nl + 1;
        while (s < text.length && (text[s] == ' ' || text[s] == '\t')) {
          s++;
        }
        starts.add(s);
        i = nl + 1;
      }
      return starts;
    }

    for (final m in _nameLabel.allMatches(text)) {
      final label = m.group(0)!.toLowerCase();
      final weak = RegExp(r'^\s*(?:from|to)\b').hasMatch(label);
      final reason = 'Name after "${m.group(0)!.trim().replaceAll(RegExp(r'\s+'), ' ')}" label';
      if (tryNameAt(m.end, weak ? 0.7 : 0.82, reason, nextLine: m.group(0)!.contains('\n'))) continue;
      // Multi-column layouts (OCR) can put other text between the label and
      // the name: look at the start of the next two lines for a full name.
      if (weak) continue;
      for (final start in nextLineStarts(m.end, 2)) {
        if (tryNameAt(start, 0.74, '$reason (following line)', minWords: 2, nextLine: true)) break;
      }
    }
    for (final m in _honorific.allMatches(text)) {
      tryNameAt(m.start, 0.8, 'Name after an honorific');
    }
    _otherScriptNames(text, out);
  }

  /// Two-language labels such as "Name/ ಹೆಸರು" or "ಲಿಂಗ / Gender".
  static final _bilingualLabel = RegExp(r'[A-Za-z]{3,}[ \t]*/[ \t]*[^\s/]|[^\s/][ \t]*/[ \t]*[A-Za-z]{3,}');
  static const _commonWords = {
    'a', 'an', 'the', 'of', 'and', 'or', 'to', 'in', 'on', 'for', 'with', 'by', 'at', 'is', 'are',
    'was', 'be', 'as', 'this', 'that', 'your', 'you', 'our', 'we', 'it', 'not', 'son', 'daughter',
    'signature', 'issued', 'valid', 'government', 'india', 'male', 'female', 'birth', 'year',
  };

  /// A word that is OCR noise from another script: non-Latin letters,
  /// symbols, capitals after small letters ("eDeUSUd"), or no vowel.
  static bool _junkWord(String w) {
    if (RegExp(r'[^\x00-\x7F]').hasMatch(w)) return true;
    if (_plausibleNameWord(w)) return false;
    final letters = w.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (letters.isEmpty || RegExp(r"[^A-Za-z'’.\-]").hasMatch(w)) return true;
    if (RegExp(r'[a-z][A-Z]').hasMatch(letters)) return true;
    return !_vowel.hasMatch(letters);
  }

  static bool _otherScriptLine(String line) {
    final t = line.trim();
    if (t.isEmpty || t.length > 40 || RegExp(r'[\d:/@]').hasMatch(t)) return false;
    final words = t.split(RegExp(r'\s+'));
    if (words.length > 4) return false;
    var junk = 0;
    for (final w in words) {
      final lw = w.toLowerCase().replaceAll(RegExp(r'[^a-z]'), '');
      if (_commonWords.contains(lw) || _nameStopWords.contains(lw) || _idHeaderWords.contains(lw)) return false;
      if (_junkWord(w)) junk++;
    }
    return junk * 2 >= words.length;
  }

  /// Two-language ID cards print the name twice: in English and, on the
  /// line next to it, in the regional script. A Latin-only OCR engine reads
  /// the second one as noise, so no rule can recognise it as a name. When a
  /// name fills its own line and the line right next to it is such noise,
  /// that line is covered too.
  static void _otherScriptNames(String text, List<_Candidate> out) {
    if (_bilingualLabel.allMatches(text).length < 2) return;
    final lines = _lines(text);
    final names = [for (final c in out) if (c.category == SensitiveCategory.personalName) c];
    for (final n in names) {
      final li = lines.indexWhere((l) => l.$1 <= n.start && n.start <= l.$2);
      if (li < 0) continue;
      final own = _trimRange(text, lines[li].$1, lines[li].$2);
      if (own.$1 != n.start || own.$2 != n.end) continue;
      for (final k in [li + 1, li - 1]) {
        if (k < 0 || k >= lines.length) continue;
        if (!_otherScriptLine(text.substring(lines[k].$1, lines[k].$2))) continue;
        final t = _trimRange(text, lines[k].$1, lines[k].$2);
        out.add(_Candidate(SensitiveCategory.personalName, t.$1, t.$2, n.confidence - 0.08,
            source: DetectionSource.contextRule, reason: 'The same name in another script, next to the name'));
        break;
      }
    }
  }

  static const _indianPlaces = [
    'andhra pradesh', 'arunachal', 'assam', 'bihar', 'chhattisgarh', 'goa', 'gujarat', 'haryana',
    'himachal', 'jharkhand', 'karnataka', 'kerala', 'madhya pradesh', 'maharashtra', 'manipur',
    'meghalaya', 'mizoram', 'nagaland', 'odisha', 'punjab', 'rajasthan', 'sikkim', 'tamil nadu',
    'telangana', 'tripura', 'uttar pradesh', 'uttarakhand', 'west bengal', 'delhi', 'new delhi',
    'jammu', 'kashmir', 'ladakh', 'puducherry', 'chandigarh', 'bengaluru', 'bangalore', 'mumbai',
    'pune', 'chennai', 'hyderabad', 'kolkata', 'gurugram', 'gurgaon', 'noida', 'ahmedabad',
    'jaipur', 'lucknow', 'kochi', 'cochin', 'thane', 'nagpur', 'indore', 'bhopal', 'surat',
    'vadodara', 'coimbatore', 'mysuru', 'mysore', 'visakhapatnam', 'patna', 'kanpur',
  ];
  static final _pinCode = RegExp(r'(?<![\d])[1-9]\d{2}[ ]?\d{3}(?![\d])');
  static final _streetWords = RegExp(
    r'\b(?:road|rd\.|street|lane|avenue|nagar|layout|colony|sector|marg|apartments?|apts?\.?|flat\s*(?:no\.?)?|society|enclave|vihar|puram|halli|h\.?\s?no\.?|house\s*no\.?|plot(?:\s*no\.?)?|village|taluk|tehsil|district|towers?|residency|chowk|gali)\b|\b\d+(?:st|nd|rd|th)\s+(?:cross|main|floor|block|stage|phase)\b',
    caseSensitive: false,
  );
  static final _moneyWords = RegExp(r'(?:₹|\brs\.?\s|\binr\b|\$|\busd\b|\beur\b|amount|total|balance|price|qty)', caseSensitive: false);
  static final _addressLabel = RegExp(
    r'\b(?:address|addr|residential address|permanent address|correspondence address|billing address|shipping address|delivery address)\s*[:\-–]\s*',
    caseSensitive: false,
  );

  static final _streetWordsLoose = RegExp(
    r'\b(?:colony|nagar|road|rd|street|st|lane|ln|layout|sector|block|marg|mandal|taluk|taluka|tehsil|district|dist|village|vill|post|near|opp|opposite|behind|main|cross|stage|phase|extension|extn|residency|apartments?|apts?|towers?|chowk|gali|bazaa?r|peth|wadi|palli|pally|guda|halli|puram|vihar|enclave|society|complex|building|bldg|floor|house|flat|plot|ward|circle|nagara|pura|ganj|bagh|garden|park|estate|cottage|villa)\b',
    caseSensitive: false,
  );
  static final _addressStop = RegExp(
    r'^\s*(?:to|from|dear|date|dob|d\.o\.b|enrol|enroll|mobile|mob|phone|ph|tel|e-?mail|aadhaa?r|vid|ref|your|subject|government|unique|invoice|total|amount|name|signature|issued|valid|address|year|gender|male|female|sex|passport|nationality)\b',
    caseSensitive: false,
  );
  static final _businessWords = RegExp(
    r'\b(?:motors|ltd|limited|pvt|private|inc|llc|bank|hospital|clinic|services|company|corp|store|traders|labs|enterprises|industries|solutions|technologies)\b',
    caseSensitive: false,
  );
  static final _pinTail = RegExp(r'[A-Za-z]{4,}[A-Za-z .]*\s*[-–,.]?\s*[1-9]\d{2}\s?\d{3}\s*[.,]?\s*$');
  static final _idLabelWords = RegExp(
    r'\b(?:no|number|id|ref|order|txn|transaction|account|a/c|invoice|bill|amount|total|code|otp|pin\s*code\s*no)\b\.?',
    caseSensitive: false,
  );
  static final _pinOnlyLine = RegExp(r'^\s*[-–,.]?\s*(?:pin\s*(?:code)?\s*[:\-]?\s*)?[1-9]\d{2}\s?\d{3}\s*\.?\s*$', caseSensitive: false);
  static final _placeOfBirth = RegExp(r'\bplace\s+of\s+birth\b[ \t]*[:\-–]?[ \t]*\n?', caseSensitive: false);

  static List<(int, int)> _lines(String text) {
    final lines = <(int, int)>[];
    var lineStart = 0;
    for (var i = 0; i <= text.length; i++) {
      if (i == text.length || text[i] == '\n') {
        lines.add((lineStart, i));
        lineStart = i + 1;
      }
    }
    return lines;
  }

  static void _addresses(String text, List<_Candidate> out) {
    final lines = _lines(text);
    String lineAt(int i) => text.substring(lines[i].$1, lines[i].$2);

    bool looksLikeAddressLine(String l) {
      if (_moneyWords.hasMatch(l)) return false;
      final lower = l.toLowerCase();
      final hasPin = _pinCode.hasMatch(l);
      final hasPlace = _indianPlaces.any(lower.contains);
      final hasStreet = _streetWords.hasMatch(l) && RegExp(r'\d').hasMatch(l);
      // "State - 500004" at the end of a line is an address even when OCR
      // misspells the place ("Telargana", "Andhra Pradash").
      final pinTail = _pinTail.hasMatch(l) && !_idLabelWords.hasMatch(l) && !_addressStop.hasMatch(l);
      return (hasPin && hasPlace) || hasStreet || pinTail || (hasPin && l.contains(',') && _streetWords.hasMatch(l));
    }

    /// A line that can be part of a multi-line address block (used only when
    /// walking away from a strong anchor such as a PIN-code line).
    bool isPart(String l) {
      final t = l.trim();
      if (t.length < 2 || t.length > 70) return false;
      if (t.contains('@') || _moneyWords.hasMatch(t) || _addressStop.hasMatch(t)) return false;
      if (_businessWords.hasMatch(t)) return false;
      if (RegExp(r'^(?:[sdwc]\s*/\s*o|h\.?\s*no|d\.?\s*no|door|house|flat|plot|#)', caseSensitive: false).hasMatch(t)) {
        return true;
      }
      if (RegExp(r'\d+\s*[-/]\s*\d+').hasMatch(t) && t.length <= 40) return true; // 6-3-563/K
      if (_streetWords.hasMatch(t) || _streetWordsLoose.hasMatch(t)) return true;
      if (_indianPlaces.any(t.toLowerCase().contains)) return true;
      if (_pinOnlyLine.hasMatch(t)) return true;
      // Short locality/city line: 1-4 alphabetic words, no digits.
      return RegExp(r"^[A-Za-z][A-Za-z.'’\-]*(?:[ ,]+[A-Za-z][A-Za-z.'’\-]*){0,3}[,.]?$").hasMatch(t);
    }

    // Names are detected first; an address block never swallows a name line.
    final nameRanges = [
      for (final c in out)
        if (c.category == SensitiveCategory.personalName) (c.start, c.end),
    ];
    bool isNameLine(int i) => nameRanges.any((r) => r.$1 < lines[i].$2 && lines[i].$1 < r.$2);

    void addBlock(int first, int last, double confidence, String reason) {
      final t = _trimRange(text, lines[first].$1, lines[last].$2);
      if (t.$2 - t.$1 < 4) return;
      out.add(_Candidate(SensitiveCategory.address, t.$1, t.$2, confidence,
          source: DetectionSource.contextRule, reason: reason));
    }

    for (var li = 0; li < lines.length; li++) {
      final (s, e) = lines[li];
      if (e <= s) continue;
      final line = lineAt(li);

      // 1. "Address:" label → the rest of the line plus following address lines.
      final label = _addressLabel.firstMatch(line);
      if (label != null) {
        var last = li;
        for (var k = li + 1; k < lines.length && k <= li + 6; k++) {
          final next = lineAt(k);
          if (!(isPart(next) || looksLikeAddressLine(next))) break;
          last = k;
          if (_pinCode.hasMatch(next)) break;
        }
        final t = _trimRange(text, s + label.end, lines[last].$2);
        if (t.$2 - t.$1 >= 6) {
          out.add(_Candidate(SensitiveCategory.address, t.$1, t.$2, 0.9,
              source: DetectionSource.contextRule, reason: 'Text after an address label'));
        }
        continue;
      }

      // 2. Anchor lines: PIN + place, street line with a number, or a bare PIN
      //    line following an address-like line.
      final pinOnly = _pinOnlyLine.hasMatch(line) && li > 0 && isPart(lineAt(li - 1));
      if (!looksLikeAddressLine(line) && !pinOnly) continue;
      if (_addressStop.hasMatch(line) && !_pinCode.hasMatch(line)) continue;

      // Walk upwards through the address block (house no., street, locality…).
      var first = li;
      for (var k = li - 1; k >= 0 && k >= li - 8; k--) {
        final prev = lineAt(k);
        if (prev.trim().isEmpty || !isPart(prev) || _addressLabel.hasMatch(prev) || isNameLine(k)) break;
        first = k;
      }
      // A street anchor without a PIN may continue downwards to the PIN line.
      var last = li;
      if (!_pinCode.hasMatch(line)) {
        for (var k = li + 1; k < lines.length && k <= li + 5; k++) {
          final next = lineAt(k);
          if (!(isPart(next) || looksLikeAddressLine(next))) break;
          last = k;
          if (_pinCode.hasMatch(next)) break;
        }
      }
      final pinHit = _pinCode.hasMatch(text.substring(lines[first].$1, lines[last].$2));
      final multi = last > first;
      addBlock(
        first,
        last,
        multi && pinHit ? 0.88 : (pinHit ? 0.86 : 0.72),
        multi ? 'Multi-line address block ending in a PIN code' : (pinHit ? 'Line with a PIN code and place name' : 'Street-style address line'),
      );
    }

    // 3. Place of birth (ID documents): the value after the label.
    for (final m in _placeOfBirth.allMatches(text)) {
      final lineEnd = text.indexOf('\n', m.end);
      final end = lineEnd < 0 ? text.length : lineEnd;
      final t = _trimRange(text, m.end, end);
      if (t.$2 - t.$1 >= 3 && t.$2 - t.$1 <= 40) {
        out.add(_Candidate(SensitiveCategory.address, t.$1, t.$2, 0.85,
            source: DetectionSource.contextRule, reason: 'Place of birth'));
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Aadhaar enrolment ID and Virtual ID
  // ---------------------------------------------------------------------------

  static final _enrolmentId = RegExp(
    r'\b(?:enrol?l?ment|eid)\s*(?:no|number|id)?\.?\s*[:\-]?\s*(\d[\d ]{2,5}\s*/\s*[\d ]{4,7}\s*/\s*[\d ]{4,7}\d)',
    caseSensitive: false,
  );

  /// EID groups are 4/5/5 digits; OCR sometimes inserts spaces inside them.
  static bool _eidShape(String v) {
    final parts = v.split('/').map((p) => p.replaceAll(' ', '')).toList();
    return parts.length == 3 && parts[0].length == 4 && parts[1].length == 5 && parts[2].length == 5;
  }
  static final _bareEnrolmentId = RegExp(r'(?<![\d/])\d{4}/\d{5}/\d{5}(?![\d/])');
  static final _vid = RegExp(r'\b(?:vid|virtual\s*id)\b\s*(?:no\.?|number)?\s*[:\-]?\s*(\d{4}\s?\d{4}\s?\d{4}\s?\d{4})', caseSensitive: false);

  static void _aadhaarIds(String text, List<_Candidate> out) {
    for (final m in _enrolmentId.allMatches(text)) {
      if (!_eidShape(m.group(1)!)) continue;
      _addGroup(out, m, 1, SensitiveCategory.aadhaar, 0.93,
          severity: Severity.high, source: DetectionSource.contextRule, reason: 'Aadhaar enrolment ID (EID)');
    }
    for (final m in _bareEnrolmentId.allMatches(text)) {
      _addGroup(out, m, 0, SensitiveCategory.aadhaar, 0.8,
          severity: Severity.high, reason: 'Aadhaar enrolment ID format (NNNN/NNNNN/NNNNN)');
    }
    for (final m in _vid.allMatches(text)) {
      _addGroup(out, m, 1, SensitiveCategory.aadhaar, 0.95,
          source: DetectionSource.contextRule, reason: 'Aadhaar Virtual ID (VID)');
    }
  }

  // ---------------------------------------------------------------------------
  // Machine-readable zone (ICAO 9303 TD3 passports, TD2 visas, TD1 ID cards)
  // ---------------------------------------------------------------------------

  static final _mrzLine2 = RegExp(r'^([A-Z0-9<]{9})([0-9O])([A-Z<]{3})([0-9O]{6})([0-9O])([MFX<])([0-9O]{6})([0-9O])');
  static final _mrzLine1 = RegExp(r'^([PVIAC])[A-Z<]([A-Z<]{3})([A-Z<]{5,})$');
  static final _mrzTd1Line1 = RegExp(r'^([IAC][A-Z<])([A-Z<]{3})([A-Z0-9<]{9})([0-9O])[A-Z0-9<]{15}$');
  static final _mrzTd1Line2 = RegExp(r'^([0-9O]{6})([0-9O])([MFX<])([0-9O]{6})([0-9O])([A-Z<]{3})[A-Z0-9<]{11}([0-9O])$');
  static final _mrzTd1Line3 = RegExp(r'^([A-Z<]{5,})$');
  static const _monthNames = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];

  static String _mrzCompact(String line) =>
      line.toUpperCase().replaceAll('«', '<<').replaceAll(RegExp(r'\s+'), '');

  static void _mrz(String text, List<_Candidate> out) {
    final lines = _lines(text);
    String num(String v) => v.replaceAll('O', '0');

    void propagateMrzValues({
      required List<(int, int)> mrzSpans,
      required String number,
      required SensitiveCategory docCategory,
      required String docLabel,
      required String dobRaw,
      String? surname,
      List<String> givenNames = const [],
    }) {
      bool insideMrz(int start) => mrzSpans.any((sp) => start >= sp.$1 && start < sp.$2);
      void findValue(String value, SensitiveCategory category, String reason) {
        if (value.length < 2) return;
        final re = RegExp('(?<![A-Za-z0-9])${RegExp.escape(value)}(?![A-Za-z0-9])', caseSensitive: false);
        for (final v in re.allMatches(text)) {
          if (insideMrz(v.start)) continue;
          out.add(_Candidate(category, v.start, v.end, 0.97, checksum: true, reason: reason));
        }
      }

      findValue(number, docCategory, '$docLabel number confirmed by the MRZ');
      if (surname != null && surname.isNotEmpty) {
        for (final part in surname.split(' ')) {
          findValue(part, SensitiveCategory.personalName, 'Surname confirmed by the MRZ');
        }
      }
      for (final g in givenNames) {
        findValue(g, SensitiveCategory.personalName, 'Given name confirmed by the MRZ');
      }
      final dob = num(dobRaw);
      final yy = int.parse(dob.substring(0, 2));
      final mm = int.parse(dob.substring(2, 4));
      final dd = dob.substring(4, 6);
      if (mm >= 1 && mm <= 12) {
        final nowYY = DateTime.now().year % 100;
        final yyyy = (yy > nowYY ? 1900 : 2000) + yy;
        final m2 = mm.toString().padLeft(2, '0');
        final mon = _monthNames[mm - 1];
        for (final f in ['$dd/$m2/$yyyy', '$dd-$m2-$yyyy', '$dd.$m2.$yyyy', '$dd $mon $yyyy', '$yyyy-$m2-$dd']) {
          findValue(f, SensitiveCategory.dateOfBirth, 'Date of birth confirmed by the MRZ');
        }
      }
    }

    for (var li = 0; li < lines.length; li++) {
      final (s, e) = lines[li];
      final compact = _mrzCompact(text.substring(s, e));
      if (compact.length < 28) continue;

      // 1. TD3 (passport) and TD2 (visa / travel document): 2 lines
      final m = _mrzLine2.firstMatch(compact);
      if (m != null) {
        final docNo = m.group(1)!;
        final checks = [
          mrzCheckDigit(docNo) == int.parse(num(m.group(2)!)),
          mrzCheckDigit(num(m.group(4)!)) == int.parse(num(m.group(5)!)),
          mrzCheckDigit(num(m.group(7)!)) == int.parse(num(m.group(8)!)),
        ];
        if (checks.where((c) => c).length >= 2) {
          var docCategory = SensitiveCategory.passport;
          var docLabel = 'Passport';
          final mrzSpans = <(int, int)>[];
          String? surname;
          var givenNames = <String>[];

          if (li > 0) {
            final l1 = _mrzCompact(text.substring(lines[li - 1].$1, lines[li - 1].$2));
            final m1 = _mrzLine1.firstMatch(l1);
            if (m1 != null) {
              final docType = m1.group(1)!;
              if (docType == 'V') {
                docCategory = SensitiveCategory.visaPermit;
                docLabel = 'Visa';
              } else if (docType == 'I' || docType == 'A' || docType == 'C') {
                docCategory = SensitiveCategory.nationalId;
                docLabel = 'ID card';
              }
              final t1 = _trimRange(text, lines[li - 1].$1, lines[li - 1].$2);
              mrzSpans.add(t1);
              out.add(_Candidate(docCategory, t1.$1, t1.$2, 0.99,
                  checksum: true,
                  reason: '$docLabel machine-readable zone (ICAO 9303 check digits valid)'));
              final parts = m1.group(3)!.split('<<');
              surname = parts.first.replaceAll('<', ' ').trim();
              if (parts.length > 1) {
                givenNames = parts[1].split('<').where((x) => x.length >= 2).toList();
              }
            }
          }
          final t2 = _trimRange(text, s, e);
          mrzSpans.add(t2);
          out.add(_Candidate(docCategory, t2.$1, t2.$2, 0.99,
              checksum: true,
              reason: '$docLabel machine-readable zone (ICAO 9303 check digits valid)'));
          propagateMrzValues(
            mrzSpans: mrzSpans,
            number: docNo.replaceAll('<', ''),
            docCategory: docCategory,
            docLabel: docLabel,
            dobRaw: m.group(4)!,
            surname: surname,
            givenNames: givenNames,
          );
          continue;
        }
      }

      // 2. TD1 (3-line national ID cards & residence permits, 30 chars/line)
      if (li >= 1 && compact.length == 30) {
        final m2 = _mrzTd1Line2.firstMatch(compact);
        if (m2 == null) continue;
        final prev1 = _mrzCompact(text.substring(lines[li - 1].$1, lines[li - 1].$2));
        final m1 = prev1.length == 30 ? _mrzTd1Line1.firstMatch(prev1) : null;
        if (m1 == null) continue;
        final docNo = m1.group(3)!;
        final checks = [
          mrzCheckDigit(docNo) == int.parse(num(m1.group(4)!)),
          mrzCheckDigit(num(m2.group(1)!)) == int.parse(num(m2.group(2)!)),
          mrzCheckDigit(num(m2.group(4)!)) == int.parse(num(m2.group(5)!)),
        ];
        if (checks.where((c) => c).length < 2) continue;

        final isResidence = m1.group(1)!.startsWith('I') == false && m1.group(1)!.startsWith('A');
        final docCategory = isResidence ? SensitiveCategory.visaPermit : SensitiveCategory.nationalId;
        final docLabel = isResidence ? 'Residence permit' : 'ID card';
        final mrzSpans = <(int, int)>[];
        void addTd1Line(int idx) {
          final t = _trimRange(text, lines[idx].$1, lines[idx].$2);
          mrzSpans.add(t);
          out.add(_Candidate(docCategory, t.$1, t.$2, 0.99,
              checksum: true, reason: '$docLabel TD1 machine-readable zone (ICAO 9303 valid)'));
        }

        addTd1Line(li - 1);
        addTd1Line(li);
        String? surname;
        var givenNames = <String>[];
        if (li + 1 < lines.length) {
          final next = _mrzCompact(text.substring(lines[li + 1].$1, lines[li + 1].$2));
          if (next.length >= 20 && _mrzTd1Line3.hasMatch(next)) {
            addTd1Line(li + 1);
            final parts = next.split('<<');
            surname = parts.first.replaceAll('<', ' ').trim();
            if (parts.length > 1) {
              givenNames = parts[1].split('<').where((x) => x.length >= 2).toList();
            }
          }
        }
        propagateMrzValues(
          mrzSpans: mrzSpans,
          number: docNo.replaceAll('<', ''),
          docCategory: docCategory,
          docLabel: docLabel,
          dobRaw: m2.group(1)!,
          surname: surname,
          givenNames: givenNames,
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // ID-card layouts without labels (PAN, Aadhaar front)
  // ---------------------------------------------------------------------------

  static const _idHeaderWords = {
    'income', 'department', 'govt', 'government', 'permanent', 'signature', 'duplicate', 'republic',
    'unique', 'identification', 'authority', 'enrolment', 'dob', 'birth', 'father', 'mother',
    'husband', 'holder', 'photo', 'qr', 'specimen', 'sample', 'issue', 'expiry', 'valid', 'nationality',
    'of', 'and', 'the', 'number', 'account', 'tax', 'india', 'card', 'name', 'pan', 'aadhaar', 'aadhar',
  };
  static final _idDocCue = RegExp(
    r'income\s*tax|permanent\s+account\s+number|government\s+of\s+india|govt\.?\s+of\s+india|unique\s+identification|aadhaa?r|आधार|आयकर',
    caseSensitive: false,
  );
  static final _dobLineCue = RegExp(r'\b(?:dob|d\.o\.b|date\s+of\s+birth|year\s+of\s+birth)\b|जन्म', caseSensitive: false);
  static final _anyDate = RegExp(r'(?<![\d/])\d{1,2}[/\-.]\d{1,2}[/\-.](?:19|20)\d{2}(?![\d/])');

  static bool _nameShaped(String line, {required bool upperOnly}) {
    final t = line.trim();
    if (t.length < 3 || t.length > 45 || RegExp(r'\d').hasMatch(t)) return false;
    final ok = upperOnly
        ? RegExp(r"^[A-Z][A-Z.']*(?:\s+[A-Z][A-Z.']*){0,4}$").hasMatch(t)
        : RegExp(r"^[A-Z][A-Za-z.']*(?:\s+[A-Z][A-Za-z.']*){1,4}$").hasMatch(t);
    if (!ok) return false;
    final words = t.toLowerCase().split(RegExp(r'\s+')).map((w) => w.replaceAll(RegExp(r'[^a-z]'), ''));
    if (words.any((w) => _idHeaderWords.contains(w) || _nameStopWords.contains(w))) return false;
    return words.any((w) => w.length >= 3);
  }

  static void _idCardLayout(String text, List<_Candidate> out) {
    if (!_idDocCue.hasMatch(text)) return;
    final lines = _lines(text);
    final onPanCard = _panCardCue.hasMatch(text);
    for (var li = 0; li < lines.length; li++) {
      final (s, e) = lines[li];
      if (e <= s) continue;
      final line = text.substring(s, e);
      // PAN cards carry exactly one date: the date of birth.
      if (onPanCard) {
        for (final m in _anyDate.allMatches(line)) {
          out.add(_Candidate(SensitiveCategory.dateOfBirth, s + m.start, s + m.end, 0.86,
              source: DetectionSource.contextRule, reason: 'Date on a PAN card (date of birth)'));
        }
        // Old-format PAN cards print the holder's and father's names in
        // capitals without labels.
        if (_nameShaped(line, upperOnly: true)) {
          final t = _trimRange(text, s, e);
          out.add(_Candidate(SensitiveCategory.personalName, t.$1, t.$2, 0.8,
              source: DetectionSource.contextRule, reason: 'Name line on a PAN card'));
        }
      }
      // Aadhaar-style cards: the holder's name is the line just above DOB.
      if (_dobLineCue.hasMatch(line) && li > 0) {
        for (var k = li - 1; k >= 0 && k >= li - 2; k--) {
          final prev = text.substring(lines[k].$1, lines[k].$2);
          if (prev.trim().isEmpty) continue;
          if (_nameShaped(prev, upperOnly: false) || _nameShaped(prev, upperOnly: true)) {
            final t = _trimRange(text, lines[k].$1, lines[k].$2);
            out.add(_Candidate(SensitiveCategory.personalName, t.$1, t.$2, 0.8,
                source: DetectionSource.contextRule, reason: 'Name line above the date of birth on an ID card'));
          }
          break;
        }
      }
    }
  }
}

/// ICAO 9303 check digit (weights 7, 3, 1; '<' = 0; A-Z = 10-35).
int mrzCheckDigit(String input) {
  const weights = [7, 3, 1];
  var sum = 0;
  for (var i = 0; i < input.length; i++) {
    final c = input.codeUnitAt(i);
    int v;
    if (c >= 48 && c <= 57) {
      v = c - 48;
    } else if (c >= 65 && c <= 90) {
      v = c - 55;
    } else {
      v = 0;
    }
    sum += v * weights[i % 3];
  }
  return sum % 10;
}

/// Replaces OCR look-alikes (O/o -> 0, I/l/| -> 1) inside number-like runs
/// that contain at least three real digits and are not part of a word
/// (so PAN letters such as "ABCPL1234F" are untouched). Length-preserving.
String normalizeOcrDigits(String text) {
  return text.replaceAllMapped(
    RegExp(r'(?<![A-Za-z])[0-9OoIl|][0-9OoIl|\-/ ]{2,}[0-9OoIl|](?![A-Za-z])'),
    (m) {
      final run = m.group(0)!;
      final digits = RegExp(r'[0-9]').allMatches(run).length;
      final lookalikes = RegExp(r'[OoIl|]').allMatches(run).length;
      if (digits < 3 || lookalikes == 0 || lookalikes > digits ~/ 2) return run;
      return run.replaceAll(RegExp('[Oo]'), '0').replaceAll(RegExp(r'[Il|]'), '1');
    },
  );
}

/// IBAN mod-97 validation.
bool ibanValid(String input) {
  final iban = input.replaceAll(' ', '').toUpperCase();
  if (iban.length < 15 || iban.length > 34) return false;
  if (!RegExp(r'^[A-Z]{2}\d{2}[A-Z0-9]+$').hasMatch(iban)) return false;
  final rearranged = iban.substring(4) + iban.substring(0, 4);
  var remainder = 0;
  for (final ch in rearranged.codeUnits) {
    final s = ch >= 65 ? (ch - 55).toString() : String.fromCharCode(ch);
    for (final d in s.codeUnits) {
      remainder = (remainder * 10 + (d - 48)) % 97;
    }
  }
  return remainder == 1;
}
