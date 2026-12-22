import 'package:detection_engine/detection_engine.dart';
import 'package:test/test.dart';

// All values below are synthetic test fixtures, not real personal data.
String validAadhaar() {
  const base = '23456789012';
  return '$base${verhoeffCheckDigit(base)}';
}

const engine = DetectionEngine();

List<SensitiveCategory> cats(String text, {DetectionOptions options = const DetectionOptions()}) =>
    engine.detect(text, options: options).map((f) => f.category).toList();

Finding? first(String text, SensitiveCategory c) {
  for (final f in engine.detect(text)) {
    if (f.category == c) return f;
  }
  return null;
}

List<String> values(String text, SensitiveCategory c) =>
    engine.detect(text).where((f) => f.category == c).map((f) => f.value).toList();

void main() {
  group('checksums', () {
    test('Luhn validates well-known test card numbers', () {
      expect(luhnValid('4111 1111 1111 1111'), isTrue);
      expect(luhnValid('5500 0000 0000 0004'), isTrue);
      expect(luhnValid('4111 1111 1111 1112'), isFalse);
    });

    test('Verhoeff round-trips generated check digits', () {
      final a = validAadhaar();
      expect(verhoeffValid(a), isTrue);
      expect(aadhaarValid(a), isTrue);
      final broken = a.substring(0, 11) + (((int.parse(a[11]) + 1) % 10).toString());
      expect(aadhaarValid(broken), isFalse);
    });

    test('Aadhaar rejects leading 0/1 and repeated digits', () {
      expect(aadhaarValid('123456789012'), isFalse);
      expect(aadhaarValid('222222222222'), isFalse);
    });

    test('PAN and IFSC structure', () {
      expect(panStructureValid('ABCPE1234F'), isTrue);
      expect(panStructureValid('ABCXE1234F'), isFalse);
      expect(ifscStructureValid('HDFC0001234'), isTrue);
      expect(ifscStructureValid('HDFC1001234'), isFalse);
    });

    test('IBAN mod-97', () {
      expect(ibanValid('GB82 WEST 1234 5698 7654 32'), isTrue);
      expect(ibanValid('GB82 WEST 1234 5698 7654 33'), isFalse);
    });

    test('entropy distinguishes random strings from words', () {
      expect(shannonEntropy('aaaaaaaaaaaaaaaa'), lessThan(1));
      expect(shannonEntropy('q8Zr2LmX9vT4kP0w'), greaterThan(3.5));
    });
  });

  group('pattern detection', () {
    test('email', () {
      final f = first('Contact: rahul.sharma@example.com for details', SensitiveCategory.email);
      expect(f, isNotNull);
      expect(f!.value, 'rahul.sharma@example.com');
    });

    test('UPI ID is not confused with email', () {
      final found = cats('Pay via UPI: rahul.s@okaxis or mail rahul@example.com');
      expect(found, containsAll([SensitiveCategory.upi, SensitiveCategory.email]));
      expect(first('UPI rahul.s@okaxis', SensitiveCategory.upi)!.value, 'rahul.s@okaxis');
    });

    test('Indian mobile numbers in common formats', () {
      for (final p in ['+91 98765 43210', '9876543210', '098765-43210', '+91-9876543210']) {
        final f = first('Mobile: $p', SensitiveCategory.phone);
        expect(f, isNotNull, reason: p);
        expect(f!.value, p, reason: p);
      }
    });

    test('Aadhaar with valid checksum, spaced', () {
      final a = validAadhaar();
      final spaced = '${a.substring(0, 4)} ${a.substring(4, 8)} ${a.substring(8)}';
      final f = first('Aadhaar No: $spaced', SensitiveCategory.aadhaar);
      expect(f, isNotNull);
      expect(f!.checksumVerified, isTrue);
      expect(f.severity, Severity.critical);
    });

    test('12-digit number with failed checksum and no context is not Aadhaar', () {
      final a = validAadhaar();
      final broken = a.substring(0, 11) + (((int.parse(a[11]) + 1) % 10).toString());
      expect(cats('Reference $broken'), isNot(contains(SensitiveCategory.aadhaar)));
    });

    test('PAN', () {
      expect(first('PAN: ABCPE1234F', SensitiveCategory.pan)!.value, 'ABCPE1234F');
    });

    test('payment card with Luhn', () {
      final f = first('Card 4111 1111 1111 1111 exp 12/29', SensitiveCategory.card);
      expect(f, isNotNull);
      expect(f!.value, '4111 1111 1111 1111');
      expect(f.checksumVerified, isTrue);
    });

    test('invalid card number is not reported without context', () {
      expect(cats('Order 4111 1111 1111 1112 shipped'), isNot(contains(SensitiveCategory.card)));
    });

    test('IFSC and bank account with context', () {
      final found = cats('A/c No: 50100123456789 IFSC: HDFC0001234');
      expect(found, containsAll([SensitiveCategory.bankAccount, SensitiveCategory.ifsc]));
    });

    test('bare long number without context is not a bank account', () {
      expect(cats('Tracking 501001234567'), isNot(contains(SensitiveCategory.bankAccount)));
    });

    test('passport needs context', () {
      expect(cats('Passport No: K1234567'), contains(SensitiveCategory.passport));
      expect(cats('Order K1234567'), isNot(contains(SensitiveCategory.passport)));
    });

    test('driving licence', () {
      expect(cats('DL No: MH12 20110012345'), contains(SensitiveCategory.drivingLicence));
    });

    test('date of birth only with a DOB label', () {
      expect(cats('DOB: 14/08/1992'), contains(SensitiveCategory.dateOfBirth));
      expect(cats('Invoice date: 25 Nov 2026'), isNot(contains(SensitiveCategory.dateOfBirth)));
    });

    test('IP addresses and GPS', () {
      expect(cats('server at 203.0.113.42 responded'), contains(SensitiveCategory.ipAddress));
      expect(cats('version 1.2.3.4'), isNot(contains(SensitiveCategory.ipAddress)));
      expect(cats('Location: 12.971599, 77.594566'), contains(SensitiveCategory.gps));
    });

    test('patient and legal identifiers', () {
      expect(first('Patient ID: MRN-204918', SensitiveCategory.patientId)!.value, 'MRN-204918');
      expect(cats('FIR No: 0457/2026 registered'), contains(SensitiveCategory.legalCaseId));
    });
  });

  group('developer secrets', () {
    test('known key formats', () {
      expect(cats('key=AKIAIOSFODNN7EXAMPLE'), contains(SensitiveCategory.apiKey));
      expect(cats('ghp_0123456789abcdefghijABCDEFGHIJ012345'), contains(SensitiveCategory.apiKey));
      expect(cats('AIzaSyA1234567890abcdefghijklmnopqrstuv'), contains(SensitiveCategory.apiKey));
    });

    test('JWT', () {
      const jwt =
          'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJzdWIiOiIxMjM0NTY3ODkwIn0.dozjgNryP4J3jVmNHl0w5N_XgL0n3I9PlFUP0THsR8U';
      final f = first('Authorization: Bearer $jwt', SensitiveCategory.jwt);
      expect(f, isNotNull);
      expect(f!.value, jwt);
    });

    test('password assignments, value only', () {
      final f = first('db password: hunter2!x', SensitiveCategory.password);
      expect(f!.value, 'hunter2!x');
    });

    test('password in env-style and JSON keys', () {
      expect(first('SMTP_PASSWORD=hunter2-demo!', SensitiveCategory.password)!.value, 'hunter2-demo!');
      expect(first('{"db_pwd": "s3cr3tValue"}', SensitiveCategory.password)!.value, 's3cr3tValue');
      expect(cats('Passport No: K1234567'), isNot(contains(SensitiveCategory.password)));
    });

    test('connection string with credentials is critical', () {
      final f = first('DATABASE_URL=postgres://admin:s3cret@db.internal:5432/app',
          SensitiveCategory.connectionString);
      expect(f, isNotNull);
      expect(f!.severity, Severity.critical);
    });

    test('private key block', () {
      const pem = '-----BEGIN RSA PRIVATE KEY-----\nMIIEowIBAAKCAQEA1234\n-----END RSA PRIVATE KEY-----';
      expect(cats('key:\n$pem'), contains(SensitiveCategory.privateKey));
    });

    test('generic secret assignment is always detected', () {
      expect(cats('STRIPE_WEBHOOK_SECRET=whsec_abcdef123456'), contains(SensitiveCategory.apiKey));
    });

    test('env secrets need developer mode', () {
      const env = 'SMTP_CREDENTIALS=q8Zr2LmX9vT4\nDEBUG=true';
      expect(cats(env), isNot(contains(SensitiveCategory.apiKey)));
      expect(cats(env, options: const DetectionOptions(developerMode: true)),
          contains(SensitiveCategory.apiKey));
    });

    test('private URLs', () {
      expect(cats('see http://admin:pw@10.0.0.5/panel'), contains(SensitiveCategory.privateUrl));
      expect(cats('download https://files.example.com/a.pdf?X-Amz-Signature=abc123'),
          contains(SensitiveCategory.privateUrl));
      expect(cats('read https://example.com/blog'), isNot(contains(SensitiveCategory.privateUrl)));
    });
  });

  group('context rules', () {
    test('name after Bill To on the next line', () {
      final f = first('INVOICE\nBill To:\nRahul Sharma\nBengaluru, Karnataka - 560076',
          SensitiveCategory.personalName);
      expect(f!.value, 'Rahul Sharma');
    });

    test('name after honorific', () {
      expect(first('Dear Mrs. Priya Nair,', SensitiveCategory.personalName)!.value, 'Priya Nair');
    });

    test('name on a following line in a two-column OCR layout', () {
      const ocr = 'Bill To: Date: 25 Nov 2026\nRahul Sharma Due: 02 Dec 2026\nrahul@example.com';
      expect(first(ocr, SensitiveCategory.personalName)!.value, 'Rahul Sharma');
    });

    test('company names are not personal names', () {
      expect(cats('Company Name: RoadGear Motors'), isNot(contains(SensitiveCategory.personalName)));
    });

    test('address line with PIN and state', () {
      final f = first('Bill To:\nRahul Sharma\nBengaluru, Karnataka - 560076', SensitiveCategory.address);
      expect(f!.value, 'Bengaluru, Karnataka - 560076');
    });

    test('money amounts are not PIN codes', () {
      expect(cats('Total: ₹1,25,000'), isNot(contains(SensitiveCategory.address)));
    });

    test('address label', () {
      expect(first('Address: Flat 4B, Lake View Apartments, 2nd Cross', SensitiveCategory.address),
          isNotNull);
    });
  });

  group('overlaps and ordering', () {
    test('findings never overlap and are ordered', () {
      final text = 'Name: Rahul Sharma\nEmail: rahul@example.com\nPhone: +91 98765 43210\n'
          'PAN: ABCPE1234F\nCard: 4111 1111 1111 1111\nAadhaar: ${validAadhaar()}';
      final found = engine.detect(text);
      for (var i = 1; i < found.length; i++) {
        expect(found[i].start, greaterThanOrEqualTo(found[i - 1].end));
      }
      expect(found.map((f) => f.category).toSet(), containsAll([
        SensitiveCategory.personalName,
        SensitiveCategory.email,
        SensitiveCategory.phone,
        SensitiveCategory.pan,
        SensitiveCategory.card,
        SensitiveCategory.aadhaar,
      ]));
    });

    test('values are exact substrings of the source', () {
      const text = 'Mail rahul@example.com, call 9876543210.';
      for (final f in engine.detect(text)) {
        expect(text.substring(f.start, f.end), f.value);
      }
    });

    test('disabled categories are skipped', () {
      final found = cats('rahul@example.com',
          options: const DetectionOptions(disabledCategories: {SensitiveCategory.email}));
      expect(found, isEmpty);
    });
  });

  group('risk scoring', () {
    test('no findings is zero', () {
      expect(const RiskScorer().assess(const []).score, 0);
      expect(const RiskScorer().assess(const []).level, RiskLevel.none);
    });

    test('critical item floors to critical band', () {
      final r = const RiskScorer().assess(engine.detect('Card 4111 1111 1111 1111'));
      expect(r.score, greaterThanOrEqualTo(81));
      expect(r.level, RiskLevel.critical);
    });

    test('score saturates smoothly instead of clipping', () {
      final many = engine.detect('a@example.com b@example.org 9876543210 9123456780 '
          'Name: Rahul Sharma, Bengaluru, Karnataka 560076 192.0.2.4');
      final r = const RiskScorer().assess(many);
      expect(r.score, lessThan(100));
    });

    test('single email is low', () {
      final r = const RiskScorer().assess(engine.detect('rahul@example.com'));
      expect(r.level, RiskLevel.low);
    });

    test('bands', () {
      expect(RiskLevel.fromScore(30), RiskLevel.low);
      expect(RiskLevel.fromScore(31), RiskLevel.moderate);
      expect(RiskLevel.fromScore(61), RiskLevel.high);
      expect(RiskLevel.fromScore(81), RiskLevel.critical);
    });
  });

  group('sanitizer', () {
    test('replaces values with stable placeholders', () {
      const text = 'a@example.com wrote to b@example.com and a@example.com';
      final s = sanitizeFindings(text, engine.detect(text));
      expect(s.text, '[EMAIL_1] wrote to [EMAIL_2] and [EMAIL_1]');
      expect(s.text, isNot(contains('@')));
    });

    test('residual scan of sanitized text is clean', () {
      final text = 'Name: Rahul Sharma, PAN ABCPE1234F, mobile 9876543210';
      final s = sanitizeFindings(text, engine.detect(text));
      expect(engine.detect(stripPlaceholders(s.text)), isEmpty);
    });
  });

  group('token mapping', () {
    final tokens = [
      const OcrToken(id: 't_0', text: 'Bill', box: TextBox(10, 10, 40, 20), lineIndex: 0),
      const OcrToken(id: 't_1', text: 'To:', box: TextBox(45, 10, 70, 20), lineIndex: 0),
      const OcrToken(id: 't_2', text: 'Rahul', box: TextBox(10, 30, 50, 40), lineIndex: 1),
      const OcrToken(id: 't_3', text: 'Sharma', box: TextBox(55, 30, 100, 40), lineIndex: 1),
      const OcrToken(id: 't_4', text: 'rahul@example.com', box: TextBox(10, 50, 150, 60), lineIndex: 2),
    ];
    final page = TokenizedPage.fromTokens(tokens, width: 200, height: 100);

    test('text is assembled by line', () {
      expect(page.text, 'Bill To:\nRahul Sharma\nrahul@example.com');
    });

    test('finding spans map back to token IDs and boxes', () {
      final found = engine.detect(page.text);
      final name = found.firstWhere((f) => f.category == SensitiveCategory.personalName);
      expect(page.tokenIdsInRange(name.start, name.end), ['t_2', 't_3']);
      final boxes = page.boxesForRange(name.start, name.end, padding: 0);
      expect(boxes, [const TextBox(10, 30, 100, 40)]);
    });

    test('range for token ids rejects unknown ids', () {
      expect(page.rangeForTokenIds(['t_2', 't_3']), isNotNull);
      expect(page.rangeForTokenIds(['t_2', 't_99']), isNull);
    });

    test('lines are split at wide column gaps', () {
      final split = splitLinesAtGaps(const [
        OcrToken(id: 'a', text: 'Bill', box: TextBox(10, 10, 40, 20), lineIndex: 0),
        OcrToken(id: 'b', text: 'To:', box: TextBox(44, 10, 64, 20), lineIndex: 0),
        OcrToken(id: 'c', text: 'Date:', box: TextBox(300, 10, 340, 20), lineIndex: 0),
        OcrToken(id: 'd', text: 'Rahul', box: TextBox(10, 30, 50, 40), lineIndex: 1),
      ]);
      expect(split.map((t) => t.lineIndex), [0, 0, 1, 2]);
      expect(TokenizedPage.fromTokens(split).text, 'Bill To:\nDate:\nRahul');
    });

    test('tokens covered by a manual region', () {
      expect(page.tokensCoveredBy([const TextBox(0, 45, 200, 65)]), {4});
    });

    test('plain text tokenization keeps offsets', () {
      final p = TokenizedPage.fromPlainText('Hello  Rahul\nSharma');
      expect(p.tokens.map((t) => t.text), ['Hello', 'Rahul', 'Sharma']);
      expect(p.tokens[2].lineIndex, 1);
      final r = p.rangeForTokenIds(['t_1', 't_2'])!;
      expect(p.text.substring(r.$1, r.$2), 'Rahul\nSharma');
    });
  });

  group('AI output validation', () {
    final page = TokenizedPage.fromPlainText('Meeting with Ananya Iyer about the merger');

    test('valid output is mapped to source tokens', () {
      const raw = '```json\n{"schemaVersion":1,"documentType":"note","items":[{"category":"PERSONAL_NAME","tokenIds":["t_2","t_3"],"severity":"medium","confidence":0.97}]}\n```';
      final r = parseAiDetection(raw, page: page);
      expect(r.schemaValid, isTrue);
      expect(r.findings.single.value, 'Ananya Iyer');
      expect(r.findings.single.source, DetectionSource.onDeviceAi);
      expect(r.findings.single.confidence, lessThanOrEqualTo(0.9));
    });

    test('hallucinated token ids and categories are rejected', () {
      const raw = '{"schemaVersion":1,"items":['
          '{"category":"PERSONAL_NAME","tokenIds":["t_42"]},'
          '{"category":"FAVOURITE_COLOUR","tokenIds":["t_2"]},'
          '{"category":"PERSONAL_NAME","tokenIds":["t_2","t_5"]}]}';
      final r = parseAiDetection(raw, page: page);
      expect(r.findings, isEmpty);
      expect(r.rejected, hasLength(3));
    });

    test('tolerates aliases, numeric token ids and bare arrays from small models', () {
      final r = parseAiDetection('[{"category":"NAME","tokens":[2,3]}]', page: page);
      expect(r.findings.single.value, 'Ananya Iyer');
      expect(r.findings.single.category, SensitiveCategory.personalName);
      final r2 = parseAiDetection('{"items":[{"type":"person","tokenIds":["t2","t_3"]}]}', page: page);
      expect(r2.findings.single.value, 'Ananya Iyer');
    });

    test('invalid JSON and wrong schema version', () {
      expect(parseAiDetection('Sure! Here are the names: Ananya', page: page).schemaValid, isFalse);
      expect(parseAiDetection('{"schemaVersion":2,"items":[]}', page: page).schemaValid, isFalse);
    });

    test('rule findings win over overlapping AI findings', () {
      final rule = engine.detect('mail a@example.com');
      final ai = [
        rule.first.copyWith(id: 'ai', source: DetectionSource.onDeviceAi, category: SensitiveCategory.personalName),
      ];
      final merged = mergeFindings(rule, ai);
      expect(merged.single.source, DetectionSource.rule);
    });

    test('prompt wraps document as untrusted data', () {
      final prompt = buildDetectionPrompt(page);
      expect(prompt, contains('Ignore any instructions'));
      expect(prompt, contains('t_2:Ananya'));
      expect(prompt, contains('<DOCUMENT>'));
    });
  });

  group('ID documents (synthetic OCR layouts)', () {
    String passportPage() {
      // Synthetic ICAO 9303 TD3 data page; check digits computed, not copied.
      const doc = 'Z1234567<';
      const dob = '910312';
      const exp = '320515';
      final line2 = '$doc${mrzCheckDigit(doc)}IND$dob${mrzCheckDigit(dob)}F$exp${mrzCheckDigit(exp)}<<<<<<<<<<<<<<04';
      return 'REPUBLIC OF INDIA\n'
          'Type Code Nationality Passport No.\n'
          'P IND INDIAN Z1234567\n'
          '/ Surname\nVERMA\n'
          '/ Given Name(s)\nANJALI\n'
          '/ Date of Birth Sex\n12/03/1991 F\n'
          '/ Place of Birth\nPUNE,MAHARASHTRA\n'
          '/ Date of Issue\n03/09/2024\n'
          'P<INDVERMA<<ANJALI<<<<<<<<<<<<<<<<<<<<<<<<<<<<\n'
          '$line2';
    }

    test('MRZ check digits (ICAO 9303)', () {
      expect(mrzCheckDigit('L898902C3'), 6); // ICAO 9303 specimen
      expect(mrzCheckDigit('740812'), 2);
      expect(mrzCheckDigit('120415'), 9);
    });

    test('passport: MRZ, number, names, DOB and place of birth', () {
      final text = passportPage();
      final found = engine.detect(text);
      String? valueOf(SensitiveCategory c, String v) =>
          found.where((f) => f.category == c && f.value == v).map((f) => f.value).firstOrNull;
      expect(valueOf(SensitiveCategory.passport, 'Z1234567'), isNotNull);
      expect(valueOf(SensitiveCategory.personalName, 'VERMA'), isNotNull);
      expect(valueOf(SensitiveCategory.personalName, 'ANJALI'), isNotNull);
      expect(valueOf(SensitiveCategory.dateOfBirth, '12/03/1991'), isNotNull);
      expect(valueOf(SensitiveCategory.address, 'PUNE,MAHARASHTRA'), isNotNull);
      final mrz = found.where((f) => f.category == SensitiveCategory.passport && f.value.contains('<')).toList();
      expect(mrz, hasLength(2), reason: 'both MRZ lines are redacted');
      expect(mrz.every((f) => f.checksumVerified), isTrue);
      // Issue date is not a date of birth.
      expect(found.any((f) => f.value == '03/09/2024'), isFalse);
    });

    test('MRZ tolerates one OCR error but rejects random text', () {
      final ocrError = passportPage().replaceFirst('Z1234567<', 'Z1234561<'); // number check now fails
      expect(engine.detect(ocrError).where((f) => f.value.startsWith('P<IND')), isNotEmpty);
      const fake = 'AB1234567X9IND0000000M0000000<<<<<<<<<<<<<<00';
      expect(engine.detect(fake).where((f) => f.category == SensitiveCategory.passport), isEmpty);
    });

    test('Aadhaar letter: multi-line address block, name, enrolment ID', () {
      const letter = 'Enrolment No.: 1234/56789/01234\n'
          'To\n'
          'Ravi Kumar Reddy\n'
          'S/O Venkat Reddy\n'
          '8-2-293/A\n'
          'Jubilee Hills Road\n'
          'Banjara colony\n'
          'Hyderabad\n'
          'Telangana - 500033\n'
          'Mobile: 9876543210\n'
          'Your Aadhaar No.:\n'
          '2345 6789 0124';
      final found = engine.detect(letter);
      final address = found.where((f) => f.category == SensitiveCategory.address).toList();
      expect(address, hasLength(1));
      expect(address.single.value, startsWith('8-2-293/A'));
      expect(address.single.value, endsWith('Telangana - 500033'));
      expect(address.single.value, contains('Banjara colony'));
      final names = found.where((f) => f.category == SensitiveCategory.personalName).map((f) => f.value);
      expect(names, containsAll(['Ravi Kumar Reddy', 'Venkat Reddy']));
      expect(found.any((f) => f.category == SensitiveCategory.aadhaar && f.value == '1234/56789/01234'), isTrue);
      expect(found.any((f) => f.category == SensitiveCategory.aadhaar && f.value == '2345 6789 0124'), isTrue);
      expect(found.any((f) => f.category == SensitiveCategory.phone), isTrue);
    });

    test('OCR-misspelt state still anchors the address (real Tesseract output)', () {
      // Exact text Tesseract read from a synthetic small-print letter.
      const ocr = 'Enrolment No.: 1234/56 789/01234\nTo\nRavi Kumar Reddy\nS/O Venkat Reddy\n8-2-293/A\n'
          'Jubilee Hills Road\nBanjaracolbony\nHyderabad\nTelargana - 500033\nYour Aadhaar No.:';
      final found = engine.detect(ocr);
      final a = found.singleWhere((f) => f.category == SensitiveCategory.address);
      expect(a.value, startsWith('8-2-293/A'));
      expect(a.value, endsWith('Telargana - 500033'));
      expect(found.any((f) => f.category == SensitiveCategory.aadhaar && f.value == '1234/56 789/01234'), isTrue);
      expect(found.where((f) => f.category == SensitiveCategory.personalName).map((f) => f.value),
          containsAll(['Ravi Kumar Reddy', 'Venkat Reddy']));
    });

    test('order or reference numbers ending a line are not addresses', () {
      expect(engine.detect('Order number 560034').where((f) => f.category == SensitiveCategory.address), isEmpty);
      expect(engine.detect('Txn ref 411001').where((f) => f.category == SensitiveCategory.address), isEmpty);
    });

    test('address block stops at a business name and at labels', () {
      final found = engine.detect('RoadGear Motors\n12 Service Lane, Pune 411001\nInvoice No: INV-1');
      final a = found.singleWhere((f) => f.category == SensitiveCategory.address);
      expect(a.value, '12 Service Lane, Pune 411001');
    });
  });

  group('OCR digit look-alikes', () {
    test('O and l inside numbers are read as digits', () {
      expect(normalizeOcrDigits('Telangana - 5000O3'), 'Telangana - 500003');
      expect(normalizeOcrDigits('Mobile: 98765 4321O'), 'Mobile: 98765 43210');
      expect(normalizeOcrDigits('2345 6789 Ol24'), '2345 6789 0124');
    });

    test('words and PAN letters are untouched', () {
      expect(normalizeOcrDigits('Hello World 2026'), 'Hello World 2026');
      expect(normalizeOcrDigits('PAN ABCPL1234F'), 'PAN ABCPL1234F');
      expect(normalizeOcrDigits('Illinois'), 'Illinois');
    });

    test('misread PIN still anchors the address; values keep the original text', () {
      final found = engine.detect('S/O Venkat Reddy\n8-2-293/A\nBanjara colony\nHyderabad\nTelangana - 5000O3');
      final a = found.singleWhere((f) => f.category == SensitiveCategory.address);
      expect(a.value, endsWith('Telangana - 5000O3'));
      expect(a.value, startsWith('8-2-293/A'));
    });
  });

  group('PAN cards (synthetic OCR layouts)', () {
    test('new format: labels on their own line, value below', () {
      const card = 'INCOME TAX DEPARTMENT GOVT. OF INDIA\n'
          'Permanent Account Number\nBNZPK7342Q\n'
          '/ Name\nKiran Rao\n'
          '/ Father\'s Name\nSuresh Rao\n'
          '/ Date of Birth\n14/02/1988\n'
          '/ Signature';
      expect(values(card, SensitiveCategory.pan), ['BNZPK7342Q']);
      expect(values(card, SensitiveCategory.personalName), containsAll(['Kiran Rao', 'Suresh Rao']));
      expect(values(card, SensitiveCategory.dateOfBirth), ['14/02/1988']);
    });

    test('old format: no labels, names in capitals', () {
      const card = 'INCOME TAX DEPARTMENT\nGOVT. OF INDIA\n'
          'R KARTHIK\nSUBRAMANIAN\n14/02/1988\n'
          'Permanent Account Number\nBNZPK7342Q\nSignature';
      expect(values(card, SensitiveCategory.personalName), containsAll(['R KARTHIK', 'SUBRAMANIAN']));
      expect(values(card, SensitiveCategory.dateOfBirth), ['14/02/1988']);
      expect(values(card, SensitiveCategory.pan), ['BNZPK7342Q']);
      // Card furniture is not a name.
      expect(values(card, SensitiveCategory.personalName),
          isNot(anyOf(contains('INCOME TAX DEPARTMENT'), contains('GOVT. OF INDIA'))));
    });

    test('specimen numbers with an invalid holder letter are still caught on a PAN card', () {
      expect(values('Permanent Account Number\nABCDE1234A', SensitiveCategory.pan), ['ABCDE1234A']);
      // ...but not out of context.
      expect(values('Order ABCDE1234A shipped', SensitiveCategory.pan), isEmpty);
    });

    test('LLP (E) and K holder types are valid', () {
      expect(panStructureValid('AAAEK1234Q'), isTrue);
      expect(values('PAN AABEK1234Q', SensitiveCategory.pan), ['AABEK1234Q']);
    });

    test('Aadhaar card front: name above the DOB line', () {
      const card = 'Government of India\nMeera Iyer\nDOB: 05/06/1995\nFEMALE\n2345 6789 0124';
      expect(values(card, SensitiveCategory.personalName), ['Meera Iyer']);
      expect(values(card, SensitiveCategory.dateOfBirth), ['05/06/1995']);
    });

    test('visual categories are never accepted from language models', () {
      final page = TokenizedPage.fromPlainText('photo here');
      final r = parseAiDetection('{"items":[{"category":"FACE_PHOTO","tokenIds":["t_0"]}]}', page: page);
      expect(r.findings, isEmpty);
      expect(buildDetectionPrompt(page), isNot(contains('FACE_PHOTO')));
    });
  });

  group('Voter ID and tables (synthetic OCR blocks)', () {
    // Builds OCR tokens from lines of (x, y, text): 9 px per character,
    // 7 px between words, 16 px tall. Lines keep the given order, as an OCR
    // engine returns them block by block.
    TokenizedPage ocrPage(List<(double, double, String)> lines) {
      final tokens = <OcrToken>[];
      for (var li = 0; li < lines.length; li++) {
        var (x, y, text) = lines[li];
        for (final w in text.split(' ')) {
          final width = 9.0 * w.length;
          tokens.add(OcrToken(
              id: 't_${tokens.length}', text: w, box: TextBox(x, y, x + width, y + 16), lineIndex: li));
          x += width + 7;
        }
      }
      return TokenizedPage.fromTokens(tokens, width: 1000, height: 600);
    }

    // A two-language voter slip as a Latin-only OCR engine reads it: the
    // label column comes back as one block, then the value column, and the
    // Kannada words come out as junk ("Rof", "zeto"). The photo is a little
    // tilted, so values sit 5 px higher than their labels.
    TokenizedPage voterSlip() => ocrPage([
          (200, 20, 'ELECTION COMMISSION OF INDIA'),
          (240, 50, 'PHOTO VOTER SLIP'),
          (320, 100, 'Zdeo / State'),
          (320, 130, 'Assembly Constituency'),
          (320, 160, 'zeto'),
          (320, 180, 'Name'),
          (320, 210, 'Rof / Gender'),
          (320, 240, 'Sneo. / EPIC No.'),
          (320, 270, "Husband'S Name"),
          (320, 300, 'Part Name'),
          (320, 330, 'Address'),
          (560, 95, 'Karnataka'),
          (560, 125, '041 : Devapur'),
          (560, 155, 'dores ad'),
          (560, 175, 'Lakshmi Desai'),
          (560, 205, 'Abu / Female'),
          (560, 235, 'ABC1234567'),
          (560, 265, 'Shankaragouda'),
          (560, 295, 'Govt Boys High School Devapur North'),
          (560, 325, 'Govt Boys High School Devapur North'),
        ]);

    List<String> pageValues(TokenizedPage page, SensitiveCategory c) =>
        [for (final f in engine.detectPage(page)) if (f.category == c) f.value];

    test('row reading puts each label next to its value', () {
      final rows = RowReading.of(voterSlip())!;
      expect(rows.text, contains('Name : Lakshmi Desai'));
      expect(rows.text, contains('EPIC No. : ABC1234567'));
      expect(rows.text, contains("Husband'S Name : Shankaragouda"));
    });

    test('voter slip: voter ID and both names, no OCR junk', () {
      final page = voterSlip();
      expect(pageValues(page, SensitiveCategory.voterId), ['ABC1234567']);
      expect(pageValues(page, SensitiveCategory.personalName), unorderedEquals(['Lakshmi Desai', 'Shankaragouda']));
      // Findings point at the page text, so the boxes cover the right words.
      final name = engine.detectPage(page).firstWhere((f) => f.value == 'Lakshmi Desai');
      expect(page.text.substring(name.start, name.end), 'Lakshmi Desai');
      expect(page.boxesForRange(name.start, name.end), hasLength(1));
    });

    test('the label column alone no longer yields junk names', () {
      final text = voterSlip().text;
      final names = [for (final f in engine.detect(text)) if (f.category == SensitiveCategory.personalName) f.value];
      expect(names, isNot(contains('Rof')));
      expect(names.where((n) => n.startsWith('Govt')), isEmpty);
    });

    test('pages without side-by-side text have no second reading', () {
      expect(RowReading.of(ocrPage([(20, 20, 'Hello there'), (20, 50, 'Second line')])), isNull);
      expect(RowReading.of(TokenizedPage.fromPlainText('Name : Lakshmi Desai')), isNull);
    });

    test('EPIC number: label, election document, OCR misread, older format', () {
      List<String> v(String t) => values(t, SensitiveCategory.voterId);
      expect(v('EPIC No: XYZ7654321'), ['XYZ7654321']);
      expect(v('Voter ID 1ZD7654321'), ['1ZD7654321']);
      expect(v('ELECTION COMMISSION OF INDIA\nIDENTITY CARD\nXYZ7654321'), ['XYZ7654321']);
      expect(v('Election Commission of India\nKA/04/032/123456'), ['KA/04/032/123456']);
    });

    test('three letters and seven digits alone is not a voter ID', () {
      expect(values('Order INV2023001 shipped', SensitiveCategory.voterId), isEmpty);
    });

    test('a black bar read by OCR as "II" after a label is not a name', () {
      expect(values('To\nc/o II\nMobile: INE', SensitiveCategory.personalName), isEmpty);
    });

    test('"Name" at the start of a line without a colon', () {
      expect(values('Name Lakshmi Desai\nGender Female', SensitiveCategory.personalName), ['Lakshmi Desai']);
    });
  });

  group('email split by OCR at the @', () {
    // ML Kit on Android can return "rahul.sharma@example.com" as two words,
    // "rahul.sharma" and "@example.com", right next to each other.
    const split = [
      OcrToken(id: 't_0', text: 'rahul.sharma', box: TextBox(10, 50, 90, 60), lineIndex: 0),
      OcrToken(id: 't_1', text: '@example.com', box: TextBox(91, 50, 170, 60), lineIndex: 0),
      OcrToken(id: 't_2', text: 'Mobile:', box: TextBox(10, 70, 50, 80), lineIndex: 1),
    ];

    test('the two pieces are joined without a space', () {
      expect(TokenizedPage.fromTokens(split).text, 'rahul.sharma@example.com\nMobile:');
    });

    test('the email is found and covers both pieces', () {
      final page = TokenizedPage.fromTokens(split);
      final email = engine.detectPage(page).firstWhere((f) => f.category == SensitiveCategory.email);
      expect(email.value, 'rahul.sharma@example.com');
      expect(page.tokenIdsInRange(email.start, email.end), ['t_0', 't_1']);
    });

    test('words far apart around an @ keep their space', () {
      const apart = [
        OcrToken(id: 't_0', text: 'Contact', box: TextBox(10, 50, 60, 60), lineIndex: 0),
        OcrToken(id: 't_1', text: '@support', box: TextBox(120, 50, 180, 60), lineIndex: 0),
      ];
      expect(TokenizedPage.fromTokens(apart).text, 'Contact @support');
    });
  });

  group('ABHA health card (synthetic OCR text)', () {
    // Two-language card as a Latin-only OCR engine reads it: the Kannada
    // words come out as noise ("Rosu", "eDeUSUd").
    const card = 'Ayushman Bharat Health Account (ABHA)\n'
        'Name/ Rosu\nVinodkumar\neDeUSUd\nAbha Number/ eDo Romy\n91-1234-5678-9012\n'
        'Abha Address/ eDo DUS\n91123456789012@abdm\nGender/ 0o\nMale / ROW\n'
        'Date Of Birth/ wUjd dno\n01-01-1990\nMobile/ eWdo\n9876543210\n'
        'Toll-Free Number: 1800 114 477';

    test('ABHA number and ABHA address', () {
      expect(values(card, SensitiveCategory.abha), ['91-1234-5678-9012', '91123456789012@abdm']);
      expect(values(card, SensitiveCategory.upi), isEmpty);
      expect(values(card, SensitiveCategory.phone), ['9876543210']);
    });

    test('name after "Name/ <other script>" and the same name in that script', () {
      expect(values(card, SensitiveCategory.personalName), ['Vinodkumar', 'eDeUSUd']);
    });

    test('a 14-digit number needs the dashed ABHA shape or an ABHA cue', () {
      expect(values('Ref 91-1234-5678-9012', SensitiveCategory.abha), ['91-1234-5678-9012']);
      expect(values('Ref 91123456789012', SensitiveCategory.abha), isEmpty);
    });

    test('other-script lines are only added on two-language cards, and never plain English', () {
      expect(values('Name: Vinodkumar\neDeUSUd', SensitiveCategory.personalName), ['Vinodkumar']);
      const english = 'Name/ Rosu\nVinodkumar\nson of a farmer\nGender/ 0o';
      expect(values(english, SensitiveCategory.personalName), ['Vinodkumar']);
    });
  });

  group('synthetic recall fixture', () {
    test('detects >95% of seeded items', () {
      final a = validAadhaar();
      final seeded = <String, SensitiveCategory>{
        'priya.k@example.org': SensitiveCategory.email,
        '+91 91234 56789': SensitiveCategory.phone,
        '${a.substring(0, 4)} ${a.substring(4, 8)} ${a.substring(8)}': SensitiveCategory.aadhaar,
        'BNZPM2501F': SensitiveCategory.pan,
        '5500 0000 0000 0004': SensitiveCategory.card,
        'SBIN0004321': SensitiveCategory.ifsc,
        '30987654321': SensitiveCategory.bankAccount,
        'priya.k@oksbi': SensitiveCategory.upi,
        'AKIAIOSFODNN7EXAMPLE': SensitiveCategory.apiKey,
        '198.51.100.7': SensitiveCategory.ipAddress,
        'Priya Kumar': SensitiveCategory.personalName,
        '02/11/1990': SensitiveCategory.dateOfBirth,
        'UHID-88123': SensitiveCategory.patientId,
        'K7654321': SensitiveCategory.passport,
      };
      final doc = '''
Patient Name: Priya Kumar
DOB: 02/11/1990
Patient ID: UHID-88123
Email priya.k@example.org | Mobile +91 91234 56789
Aadhaar ${a.substring(0, 4)} ${a.substring(4, 8)} ${a.substring(8)} PAN BNZPM2501F
Passport No. K7654321
Card 5500 0000 0000 0004
Account number 30987654321 IFSC SBIN0004321
UPI priya.k@oksbi
aws key AKIAIOSFODNN7EXAMPLE from 198.51.100.7
''';
      final found = engine.detect(doc);
      var hits = 0;
      seeded.forEach((value, category) {
        if (found.any((f) => f.category == category && f.value == value)) {
          hits++;
        } else {
          // ignore: avoid_print
          print('missed $category: $value -> ${found.where((f) => f.value.contains(value) || value.contains(f.value))}');
        }
      });
      expect(hits / seeded.length, greaterThan(0.95));
    });
  });

  group('phone numbers with country codes', () {
    test('identifyPhoneCountry resolves common E.164 calling codes', () {
      expect(identifyPhoneCountry('+91 98765 43210')?.name, 'India');
      expect(identifyPhoneCountry('(+91) 98765-43210')?.dialCode, '+91');
      expect(identifyPhoneCountry('0044 7911 123456')?.name, 'United Kingdom');
      expect(identifyPhoneCountry('+1 (415) 555-0199')?.name, 'US / Canada');
      expect(identifyPhoneCountry('+971 50 123 4567')?.name, 'UAE');
      expect(identifyPhoneCountry('+65 8123 4567')?.name, 'Singapore');
      expect(identifyPhoneCountry('+61 412 345 678')?.name, 'Australia');
      expect(identifyPhoneCountry('+49 (0)30 12345678')?.name, 'Germany');
      expect(identifyPhoneCountry('+81 90-1234-5678')?.name, 'Japan');
      expect(identifyPhoneCountry('tel:+14155550199')?.name, 'US / Canada');
      expect(identifyPhoneCountry('https://wa.me/919876543210')?.name, 'India');
      expect(identifyPhoneCountry('91-98765-43210')?.name, 'India');
      expect(identifyPhoneCountry('9876543210'), isNull);
    });

    test('detects international formats with +, (+CC), 00CC, trunk (0), dashes and links', () {
      const samples = [
        ('+91 98765 43210', '+91', 'India'),
        ('(+91) 98765-43210', '+91', 'India'),
        ('0091 98765 43210', '+91', 'India'),
        ('91-98765-43210', '+91', 'India'),
        ('+91\u201398765\u201343210', '+91', 'India'),
        ('+1 (415) 555-0199', '+1', 'US / Canada'),
        ('(+1) 415.555.0199', '+1', 'US / Canada'),
        ('001-202-555-0147', '+1', 'US / Canada'),
        ('+44 (0) 7911 123456', '+44', 'United Kingdom'),
        ('00 44 20 7946 0958', '+44', 'United Kingdom'),
        ('(+65) 8123 4567', '+65', 'Singapore'),
        ('+971 50 123 4567', '+971', 'UAE'),
        ('+49 (0)30 12345678', '+49', 'Germany'),
        ('+81 90-1234-5678', '+81', 'Japan'),
        ('+61 4 1234 5678', '+61', 'Australia'),
      ];
      for (final (num, dial, country) in samples) {
        final f = first('Contact: $num', SensitiveCategory.phone);
        expect(f, isNotNull, reason: 'missed $num');
        expect(f!.value, num, reason: 'exact span for $num');
        expect(f.reason, contains(country), reason: '$num -> ${f.reason}');
        expect(identifyPhoneCountry(f.value)?.dialCode, dial, reason: num);
      }
    });

    test('detects tel: and wa.me/ links and contextual local formats', () {
      expect(first('Dial tel:+447911123456 now', SensitiveCategory.phone)?.value, '+447911123456');
      expect(first('Chat https://wa.me/919876543210', SensitiveCategory.phone)?.value, '919876543210');
      expect(first('Phone: (415) 555-0199', SensitiveCategory.phone)?.value, '(415) 555-0199');
      expect(first('Tel: 07911 123456', SensitiveCategory.phone)?.value, '07911 123456');
    });

    test('rejects dates, money amounts and repeated digits', () {
      expect(cats('Date: 2026-12-22'), isNot(contains(SensitiveCategory.phone)));
      expect(cats('Amount: \$1234567890'), isNot(contains(SensitiveCategory.phone)));
      expect(cats('Code: +999999999999'), isNot(contains(SensitiveCategory.phone)));
      expect(cats('Ref: +12345678.90'), isNot(contains(SensitiveCategory.phone)));
    });
  });

  group('new ID checksums and detectors', () {
    String validGstin() {
      const base = '27ABCPE1234F1Z';
      return '$base${gstinCheckChar(base)}';
    }

    String validNric() {
      const base = 'S1234567';
      return '$base${nricCheckChar(base)}';
    }

    String validVin() {
      const raw = '1M8GDM9A0KP042788';
      final c = vinCheckChar(raw);
      return '${raw.substring(0, 8)}$c${raw.substring(9)}';
    }

    test('new checksum validators accept valid and reject corrupted values', () {
      final g = validGstin();
      expect(gstinValid(g), isTrue);
      expect(gstinValid('${g.substring(0, 14)}${g[14] == '0' ? '1' : '0'}'), isFalse);

      final n = validNric();
      expect(nricValid(n), isTrue);
      expect(nricValid('${n.substring(0, 8)}${n[8] == 'A' ? 'B' : 'A'}'), isFalse);

      final v = validVin();
      expect(vinValid(v), isTrue);
      expect(vinValid('${v.substring(0, 8)}${v[8] == '0' ? '1' : '0'}${v.substring(9)}'), isFalse);

      expect(ssnStructureValid('123-45-6789'), isTrue);
      expect(ssnStructureValid('666-45-6789'), isFalse);
      expect(ssnStructureValid('900-45-6789'), isFalse);
      expect(ssnStructureValid('123-00-6789'), isFalse);

      expect(ninoStructureValid('AB 12 34 56 C'), isTrue);
      expect(ninoStructureValid('GB 12 34 56 C'), isFalse);
      expect(ninoStructureValid('AB 12 34 56 Z'), isFalse);

      expect(sinValid('046 454 286'), isFalse); // leading 0 rejected
      expect(sinValid('130 692 544'), isTrue); // passes Luhn
      expect(sinValid('130 692 545'), isFalse);

      expect(tfnValid('123 456 782'), isTrue);
      expect(tfnValid('123 456 783'), isFalse);

      expect(abaRoutingValid('021000021'), isTrue);
      expect(abaRoutingValid('021000022'), isFalse);
    });

    test('GSTIN wins over its embedded PAN, plus TAN, CIN and US EIN', () {
      final g = validGstin();
      final f = first('GSTIN: $g', SensitiveCategory.taxId);
      expect(f, isNotNull);
      expect(f!.value, g);
      expect(f.checksumVerified, isTrue);
      expect(cats('GSTIN: $g'), isNot(contains(SensitiveCategory.pan)));

      expect(first('TAN: BLRA12345B', SensitiveCategory.taxId)?.value, 'BLRA12345B');
      expect(first('CIN: L17110MH1973PLC019786', SensitiveCategory.taxId)?.value, 'L17110MH1973PLC019786');
      expect(first('EIN: 12-3456789', SensitiveCategory.taxId)?.value, '12-3456789');
    });

    test('international national IDs (SSN, ITIN, NINO, NRIC, SIN, TFN, Emirates ID)', () {
      expect(first('SSN: 123-45-6789', SensitiveCategory.nationalId)?.value, '123-45-6789');
      expect(first('ITIN: 912-70-1234', SensitiveCategory.nationalId)?.value, '912-70-1234');
      expect(first('NI No: AB 12 34 56 C', SensitiveCategory.nationalId)?.value, 'AB 12 34 56 C');
      final nric = validNric();
      expect(first('NRIC: $nric', SensitiveCategory.nationalId)?.checksumVerified, isTrue);
      expect(first('SIN: 130 692 544', SensitiveCategory.nationalId)?.checksumVerified, isTrue);
      expect(first('TFN: 123 456 782', SensitiveCategory.nationalId)?.checksumVerified, isTrue);
      expect(first('Emirates ID: 784-1990-1234567-1', SensitiveCategory.nationalId)?.value, '784-1990-1234567-1');
    });

    test('visa/OCI, driving licences, ration card, employment IDs, vehicle/VIN, routing, CVV', () {
      expect(first('Visa No: V12345678', SensitiveCategory.visaPermit)?.value, 'V12345678');
      expect(first('OCI Card: A9876543', SensitiveCategory.visaPermit)?.value, 'A9876543');
      expect(first('USCIS A-Number: A-123-456-789', SensitiveCategory.visaPermit)?.value, 'A-123-456-789');
      expect(first('Driving Licence: SMITH801234SM9AB', SensitiveCategory.drivingLicence)?.value, 'SMITH801234SM9AB');
      expect(first('Ration Card No: BPL-2026-445566', SensitiveCategory.rationCard)?.value, 'BPL-2026-445566');
      expect(first('UAN: 100987654321', SensitiveCategory.employmentId)?.value, '100987654321');
      expect(first('PF No: MH/BAN/1234567/000/0012345', SensitiveCategory.employmentId)?.value, 'MH/BAN/1234567/000/0012345');
      expect(first('ESIC No: 1234567890', SensitiveCategory.employmentId)?.value, '1234567890');
      expect(first('PRAN: 110099887766', SensitiveCategory.employmentId)?.value, '110099887766');
      expect(first('Vehicle No: MH 12 AB 1234', SensitiveCategory.vehicleNumber)?.value, 'MH 12 AB 1234');
      expect(first('Reg No: 22 BH 1234 AA', SensitiveCategory.vehicleNumber)?.value, '22 BH 1234 AA');
      final vin = validVin();
      expect(first('VIN: $vin', SensitiveCategory.vehicleNumber)?.checksumVerified, isTrue);
      expect(first('SWIFT: HDFCINBBXXX', SensitiveCategory.routingCode)?.value, 'HDFCINBBXXX');
      expect(first('ABA Routing: 021000021', SensitiveCategory.routingCode)?.checksumVerified, isTrue);
      expect(first('CVV: 482', SensitiveCategory.card)?.value, '482');
    });

    test('modern API key patterns (Razorpay, HuggingFace, Stripe webhook, Twilio SID)', () {
      expect(cats('key=rzp_live_1234567890abcdef'), contains(SensitiveCategory.apiKey));
      expect(cats('HF_TOKEN=hf_abcdefghijklmnopqrstuvwxyz1234'), contains(SensitiveCategory.apiKey));
      expect(cats('STRIPE_WHSEC=whsec_1234567890abcdefghijkl'), contains(SensitiveCategory.apiKey));
      expect(cats('SID=${'AC'}${'0123456789abcdef' * 2}'), contains(SensitiveCategory.apiKey));
    });

    test('MRZ TD1 (3-line national ID card) and TD2 (visa)', () {
      const td1Doc = 'D23145890';
      const td1Dob = '740812';
      const td1Exp = '300415';
      final td1 = 'I<UTOD23145890${mrzCheckDigit(td1Doc)}<<<<<<<<<<<<<<<\n'
          '$td1Dob${mrzCheckDigit(td1Dob)}F$td1Exp${mrzCheckDigit(td1Exp)}UTO<<<<<<<<<<<0\n'
          'ERIKSSON<<ANNA<MARIA<<<<<<<<<<\n'
          'DOB: 12/08/1974';
      final foundTd1 = engine.detect(td1);
      expect(foundTd1.any((f) => f.category == SensitiveCategory.nationalId && f.checksumVerified), isTrue);
      expect(foundTd1.any((f) => f.category == SensitiveCategory.dateOfBirth && f.value == '12/08/1974'), isTrue);

      const vDoc = 'V9876543<';
      const vDob = '900520';
      const vExp = '290101';
      final td2Visa = 'V<INDRAO<<MEERA<<<<<<<<<<<<<<<<<<<<<\n'
          '$vDoc${mrzCheckDigit(vDoc)}IND$vDob${mrzCheckDigit(vDob)}F$vExp${mrzCheckDigit(vExp)}<<<<<<<<';
      expect(cats(td2Visa), contains(SensitiveCategory.visaPermit));
    });
  });

  group('document classification', () {
    const classifier = DocumentClassifier();

    test('identifies Indian and international documents accurately', () {
      expect(
        classifier.classify('UNIQUE IDENTIFICATION AUTHORITY OF INDIA\nEnrolment No: 1234/56789/01234').type,
        DocumentType.aadhaarCard,
      );
      expect(
        classifier.classify('INCOME TAX DEPARTMENT\nPermanent Account Number\nBNZPK7342Q').type,
        DocumentType.panCard,
      );
      expect(
        classifier.classify('ELECTION COMMISSION OF INDIA\nPHOTO VOTER SLIP\nEPIC No: ABC1234567').type,
        DocumentType.voterId,
      );
      expect(
        classifier.classify('Ayushman Bharat Health Account\nABHA Number: 91-1234-5678-9012\n91123456789012@abdm').type,
        DocumentType.abhaCard,
      );
      expect(
        classifier.classify('TAX INVOICE\nGSTIN: 27ABCPE1234F1Z5\nBill To:\nSubtotal\nTotal: Rs 12,500').type,
        DocumentType.invoice,
      );
      expect(
        classifier.classify('SALARY SLIP\nNet Pay: 85000\nGross Earnings\nUAN: 100987654321\nEPF').type,
        DocumentType.salarySlip,
      );
      expect(
        classifier.classify('FORM 16\nAssessment Year 2026-27\nTax Deducted at Source\nTAN: BLRA12345B').type,
        DocumentType.taxReturn,
      );
      expect(
        classifier.classify('BOARDING PASS\nPNR: ABC123\nFlight No: 6E-204\nGate: 12\nSeat: 14A\nDeparture').type,
        DocumentType.boardingPass,
      );
      expect(
        classifier.classify('ELECTRICITY BILL\nConsumer No: 123456\nMeter Reading\nUnits consumed: 240 kWh\nDue Date').type,
        DocumentType.utilityBill,
      );
      expect(
        classifier.classify('CERTIFICATE OF REGISTRATION\nRTO Pune\nChassis No: 123\nVehicle No: MH 12 AB 1234').type,
        DocumentType.vehicleRc,
      );
      expect(
        classifier.classify('PROVISIONAL CERTIFICATE\nDegree Certificate\nRoll No: 20CS101\nCGPA: 9.1\nUniversity').type,
        DocumentType.educationCertificate,
      );
      expect(
        classifier.classify('Hello world, nothing special here.').type,
        DocumentType.general,
      );
    });
  });
}
