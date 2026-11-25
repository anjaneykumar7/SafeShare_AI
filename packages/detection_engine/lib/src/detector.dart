import 'categories.dart';
import 'checksums.dart';
import 'finding.dart';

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
    _passport(text, c);
    _drivingLicence(text, c);
    _ifsc(text, c);
    _bankAccounts(text, c);
    _phones(text, c);
    _ipAddresses(text, c);
    _gps(text, c);
    _dateOfBirth(text, c);
    _patientIds(text, c);
    _legalCaseIds(text, c);
    _names(text, c);
    _addresses(text, c);

    final filtered = c
        .where((x) => !options.disabledCategories.contains(x.category))
        .where((x) => x.confidence >= options.minimumConfidence)
        .where((x) => x.end > x.start)
        .toList();
    final accepted = resolveOverlaps(filtered);
    return [
      for (var i = 0; i < accepted.length; i++)
        Finding(
          id: 'item_p${pageIndex}_${(i + 1).toString().padLeft(3, '0')}',
          category: accepted[i].category,
          severity: accepted[i].severity,
          confidence: accepted[i].confidence,
          start: accepted[i].start,
          end: accepted[i].end,
          value: text.substring(accepted[i].start, accepted[i].end),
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
    while (end > start && (trailing.contains(text[end - 1]) || text[end - 1].trim().isEmpty)) {
      end--;
    }
    while (start < end && (leading.contains(text[start]) || text[start].trim().isEmpty)) {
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
  }

  static final _aadhaarRe = RegExp(r'(?<![\d])[2-9]\d{3}[ \-]?\d{4}[ \-]?\d{4}(?![\d])');
  static final _aadhaarContext = RegExp(r'(?:aadhaar|aadhar|adhaar|\buid\b|uidai|आधार)');
  static final _accountContext = RegExp(r'(?:a/c|\bacct\b|account|\bac\s*no)');

  static void _aadhaar(String text, List<_Candidate> out) {
    for (final m in _aadhaarRe.allMatches(text)) {
      final v = m.group(0)!;
      final ctx = _hasContext(text, m.start, _aadhaarContext, window: 50);
      final acct = _hasContext(text, m.start, _accountContext, window: 30);
      if (acct && !ctx) continue; // a 12-digit account number, not an Aadhaar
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

  static final _panRe = RegExp(r'(?<![A-Z0-9])[A-Z]{3}[ABCFGHJLPT][A-Z]\d{4}[A-Z](?![A-Z0-9])');
  static final _panContext = RegExp(r'(?:\bpan\b|permanent account|income tax)');

  static void _pan(String text, List<_Candidate> out) {
    for (final m in _panRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, _panContext, window: 40);
      _addGroup(out, m, 0, SensitiveCategory.pan, ctx ? 0.98 : 0.9,
          reason: 'PAN structure (AAAAA9999A)');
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

  static final _dlRe = RegExp(
    r'(?<![A-Z0-9])[A-Z]{2}[ \-]?\d{2}[ \-]?(?:19|20)\d{2}[ \-]?\d{7}(?![A-Z0-9])',
  );
  static final _dlContext = RegExp(r'(?:driving|licen[cs]e|\bdl\b)');

  static void _drivingLicence(String text, List<_Candidate> out) {
    for (final m in _dlRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, _dlContext, window: 40);
      _addGroup(out, m, 0, SensitiveCategory.drivingLicence, ctx ? 0.95 : 0.8,
          reason: 'Indian driving licence format');
    }
  }

  static final _ifscRe = RegExp(r'(?<![A-Z0-9])[A-Z]{4}0[A-Z0-9]{6}(?![A-Z0-9])');

  static void _ifsc(String text, List<_Candidate> out) {
    for (final m in _ifscRe.allMatches(text)) {
      final ctx = _hasContext(text, m.start, RegExp(r'(?:ifsc|branch|bank)'), window: 40);
      _addGroup(out, m, 0, SensitiveCategory.ifsc, ctx ? 0.97 : 0.85, reason: 'IFSC code format');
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
  // Phones, network, location
  // ---------------------------------------------------------------------------

  static final _indianMobile = RegExp(r'(?<![\d+])(?:(?:\+|00)91[ \-]?|0)?[6-9](?:[ \-]?\d){9}(?![\d])');
  static final _intlPhone = RegExp(r'(?<![\d+])\+[1-9]\d{0,2}[ \-.]?(?:\(?\d{1,4}\)?[ \-.]?){1,4}\d{2,4}(?![\d])');
  static final _landline = RegExp(r'(?<![\d])(?:\(?0\d{2,4}\)?[ \-]?)\d{6,8}(?![\d])');
  static final _phoneContext =
      RegExp(r'(?:phone|\bph\b|tel|mobile|\bmob\b|cell|contact|call|whatsapp|फोन)');

  static void _phones(String text, List<_Candidate> out) {
    for (final m in _indianMobile.allMatches(text)) {
      final d = digitsOnly(m.group(0)!);
      if (d.length < 10 || d.length > 13) continue;
      final ctx = _hasContext(text, m.start, _phoneContext, window: 30);
      _addGroup(out, m, 0, SensitiveCategory.phone, ctx ? 0.96 : 0.88,
          reason: 'Indian mobile number format');
    }
    for (final m in _intlPhone.allMatches(text)) {
      final d = digitsOnly(m.group(0)!);
      if (d.length < 8 || d.length > 15) continue;
      _addGroup(out, m, 0, SensitiveCategory.phone, 0.85, reason: 'International phone format');
    }
    for (final m in _landline.allMatches(text)) {
      if (_hasContext(text, m.start, _phoneContext, window: 30)) {
        _addGroup(out, m, 0, SensitiveCategory.phone, 0.8, reason: 'Phone number near phone keyword');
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
    r"(?:\b(?:full\s+name|customer\s+name|patient\s+name|account\s+holder(?:\s+name)?|holder\s+name|card\s*holder|applicant(?:\s+name)?|employee\s+name|insured(?:\s+name)?|nominee|beneficiary|father'?s\s+name|mother'?s\s+name|spouse(?:\s+name)?|guardian|(?<!(?:company|bank|branch|product|file|business|shop|store|host|domain|brand|item|vendor|merchant|user|app|device|model|plan|project|network|wifi|account)[ \t]{1,3})name|patient|customer|client|employee|from|to|prepared\s+for|signed\s+by)\s*[:\-–]|\b(?:bill(?:ed)?\s+to|ship(?:ped)?\s+to|sold\s+to|dear|attn\.?|attention|s/o|d/o|w/o|c/o)\b[:\-–,]?)[ \t]*\n?[ \t]*",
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
  };

  static void _names(String text, List<_Candidate> out) {
    bool tryNameAt(int pos, double confidence, String reason, {int minWords = 1}) {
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
        end = bodyStart + w.end;
        if (!initial) count++;
      }
      if (end <= bodyStart || count == 0 || count < minWords) return false;
      // A single word after a weak label (e.g. "To:") is too ambiguous.
      if (count == 1 && confidence < 0.75) return false;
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
      if (tryNameAt(m.end, weak ? 0.7 : 0.82, reason)) continue;
      // Multi-column layouts (OCR) can put other text between the label and
      // the name: look at the start of the next two lines for a full name.
      if (weak) continue;
      for (final start in nextLineStarts(m.end, 2)) {
        if (tryNameAt(start, 0.74, '$reason (following line)', minWords: 2)) break;
      }
    }
    for (final m in _honorific.allMatches(text)) {
      tryNameAt(m.start, 0.8, 'Name after an honorific');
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

  static void _addresses(String text, List<_Candidate> out) {
    final lines = <(int, int)>[];
    var lineStart = 0;
    for (var i = 0; i <= text.length; i++) {
      if (i == text.length || text[i] == '\n') {
        lines.add((lineStart, i));
        lineStart = i + 1;
      }
    }
    bool looksLikeAddressLine(String l) {
      if (_moneyWords.hasMatch(l)) return false;
      final lower = l.toLowerCase();
      final hasPin = _pinCode.hasMatch(l);
      final hasPlace = _indianPlaces.any(lower.contains);
      final hasStreet = _streetWords.hasMatch(l) && RegExp(r'\d').hasMatch(l);
      return (hasPin && hasPlace) || hasStreet || (hasPin && l.contains(',') && _streetWords.hasMatch(l));
    }

    for (var li = 0; li < lines.length; li++) {
      final (s, e) = lines[li];
      if (e <= s) continue;
      final line = text.substring(s, e);
      final label = _addressLabel.firstMatch(line);
      if (label != null) {
        var start = s + label.end;
        var end = e;
        // Continue onto the next line when it looks like part of the address.
        if (li + 1 < lines.length) {
          final next = text.substring(lines[li + 1].$1, lines[li + 1].$2);
          if (looksLikeAddressLine(next)) end = lines[li + 1].$2;
        }
        final t = _trimRange(text, start, end);
        start = t.$1;
        end = t.$2;
        if (end - start >= 6) {
          out.add(_Candidate(SensitiveCategory.address, start, end, 0.9,
              source: DetectionSource.contextRule, reason: 'Text after an address label'));
        }
        continue;
      }
      if (!looksLikeAddressLine(line)) continue;
      // Skip lines that are mostly other data (e.g. "Phone: ...", "Total ...").
      if (RegExp(r'^\s*(?:phone|mobile|tel|email|total|amount|date|invoice|gst)', caseSensitive: false)
          .hasMatch(line)) {
        continue;
      }
      var start = s;
      // Include the previous line when it is a street line belonging to the same address.
      if (li > 0) {
        final (ps, pe) = lines[li - 1];
        final prev = text.substring(ps, pe);
        if (pe > ps &&
            _streetWords.hasMatch(prev) &&
            !_nameLabel.hasMatch(prev) &&
            !_addressLabel.hasMatch(prev) &&
            !looksLikeAddressLine(prev)) {
          start = ps;
        }
      }
      final t = _trimRange(text, start, e);
      final pinHit = _pinCode.hasMatch(line);
      final placeHit = _indianPlaces.any(line.toLowerCase().contains);
      out.add(_Candidate(SensitiveCategory.address, t.$1, t.$2,
          pinHit && placeHit ? 0.86 : 0.72,
          source: DetectionSource.contextRule,
          reason: pinHit ? 'Line with a PIN code and place name' : 'Street-style address line'));
    }
  }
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
