import 'categories.dart';
import 'finding.dart';

/// Specific document types ShareLess can identify offline from text cues and
/// detected sensitive identifiers.
enum DocumentType {
  aadhaarCard('Aadhaar card', 'Identity'),
  panCard('PAN card', 'Identity'),
  passport('Passport', 'Identity'),
  drivingLicence('Driving licence', 'Identity'),
  voterId('Voter ID', 'Identity'),
  abhaCard('ABHA health card', 'Identity'),
  nationalIdCard('National ID card', 'Identity'),
  visaPermit('Visa / permit', 'Identity'),
  rationCard('Ration card', 'Identity'),
  vehicleRc('Vehicle RC / insurance', 'Identity'),
  taxReturn('Tax return / Form 16', 'Financial'),
  salarySlip('Salary slip', 'Financial'),
  bankStatement('Bank statement', 'Financial'),
  invoice('Invoice / GST bill', 'Financial'),
  receipt('Payment receipt', 'Financial'),
  utilityBill('Utility bill', 'Financial'),
  insurancePolicy('Insurance policy', 'Financial'),
  medicalRecord('Medical record', 'Medical'),
  legalDocument('Legal document', 'Legal'),
  boardingPass('Boarding pass / ticket', 'Travel'),
  educationCertificate('Education certificate', 'Education'),
  developerLog('Developer log / config', 'Technical'),
  email('Email', 'Communication'),
  chat('Chat conversation', 'Communication'),
  general('Document', 'General');

  const DocumentType(this.label, this.groupLabel);

  /// Human-readable label shown in the results screen and risk report.
  final String label;

  /// Broad document family label.
  final String groupLabel;
}

/// Result of offline document classification.
class DocumentClassification {
  const DocumentClassification({
    required this.type,
    required this.confidence,
    this.cues = const [],
  });

  final DocumentType type;

  /// Heuristic confidence in `[0, 1]`.
  final double confidence;

  /// Short human-readable cues that led to this classification.
  final List<String> cues;

  static const unknown = DocumentClassification(
    type: DocumentType.general,
    confidence: 0,
  );
}

class _DocSpec {
  const _DocSpec(
    this.type,
    this.strongPhrases,
    this.weakPhrases, {
    this.categories = const [],
    this.minScore = 2.0,
  });

  final DocumentType type;
  final List<String> strongPhrases;
  final List<String> weakPhrases;
  final List<SensitiveCategory> categories;
  final double minScore;
}

/// Offline, deterministic document-type classifier combining keyword cues and
/// detected [Finding] categories.
class DocumentClassifier {
  const DocumentClassifier();

  static const _specs = <_DocSpec>[
    _DocSpec(
      DocumentType.aadhaarCard,
      ['unique identification authority', 'uidai', 'mera aadhaar', 'enrolment no', 'आधार', 'your aadhaar no'],
      ['aadhaar', 'aadhar', 'vid', 'year of birth', 'government of india', 'dob'],
      categories: [SensitiveCategory.aadhaar],
      minScore: 3.0,
    ),
    _DocSpec(
      DocumentType.panCard,
      ['income tax department', 'permanent account number', 'आयकर'],
      ['govt. of india', 'pan', 'father\'s name', 'date of birth', 'signature'],
      categories: [SensitiveCategory.pan],
      minScore: 3.0,
    ),
    _DocSpec(
      DocumentType.passport,
      ['republic of india', 'passport no', 'machine-readable', 'p<ind', 'date of issue', 'date of expiry', 'place of birth'],
      ['passport', 'nationality', 'surname', 'given name', 'sex'],
      categories: [SensitiveCategory.passport],
      minScore: 3.0,
    ),
    _DocSpec(
      DocumentType.drivingLicence,
      ['driving licence', 'driving license', 'driver license', 'driver\'s license', 'union of india', 'dvla', 'dmv'],
      ['licen', 'transport', 'blood group', 'class of vehicle', 'lmv', 'mcwg', 'valid till'],
      categories: [SensitiveCategory.drivingLicence],
      minScore: 3.0,
    ),
    _DocSpec(
      DocumentType.voterId,
      ['election commission', 'elector\'s photo identity', 'photo voter slip', 'मतदाता', 'निर्वाचन'],
      ['epic', 'voter', 'elector', 'assembly constituency', 'polling station', 'part name'],
      categories: [SensitiveCategory.voterId],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.abhaCard,
      ['ayushman bharat health account', 'abha number', 'abha address', '@abdm', 'आभा'],
      ['abha', 'abdm', 'ndhm', 'health account', 'health id'],
      categories: [SensitiveCategory.abha],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.visaPermit,
      ['residence permit', 'green card', 'oci card', 'overseas citizen of india', 'visa number', 'e-visa', 'uscis'],
      ['visa', 'entry permit', 'immigration', 'multiple entry', 'valid for'],
      categories: [SensitiveCategory.visaPermit],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.rationCard,
      ['ration card', 'food and civil supplies', 'public distribution', 'nfsa', 'fair price shop'],
      ['bpl', 'apl', 'pds', 'ration', 'family head', 'beneficiary'],
      categories: [SensitiveCategory.rationCard],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.nationalIdCard,
      ['social security card', 'social security administration', 'national insurance number', 'emirates id', 'singapore nric', 'national identity card'],
      ['ssn', 'nino', 'nric', 'fin', 'national id', 'citizen id', 'hmrc'],
      categories: [SensitiveCategory.nationalId],
      minScore: 3.0,
    ),
    _DocSpec(
      DocumentType.vehicleRc,
      ['certificate of registration', 'registration certificate', 'rto', 'fastag', 'e-challan', 'challan no', 'vahan', 'chassis no', 'engine no'],
      ['vehicle', 'registration', 'fuel', 'model', 'owner', 'chassis', 'vin'],
      categories: [SensitiveCategory.vehicleNumber],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.taxReturn,
      ['form 16', 'form 26as', 'itr-v', 'income tax return', 'assessment year', 'tax deducted at source', 'w-2', '1040', 'p60', 'notice of assessment'],
      ['tds', 'tan', 'deductor', 'taxable income', 'gross salary', 'refund', 'pan'],
      categories: [SensitiveCategory.taxId],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.salarySlip,
      ['salary slip', 'pay slip', 'payslip', 'net pay', 'gross earnings', 'total deductions', 'provident fund', 'ctc'],
      ['basic', 'hra', 'epf', 'uan', 'esic', 'earnings', 'deductions', 'employee id', 'designation'],
      categories: [SensitiveCategory.employmentId],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.bankStatement,
      ['account statement', 'bank statement', 'closing balance', 'opening balance', 'statement period', 'available balance'],
      ['statement', 'debit', 'credit', 'transaction', 'withdrawal', 'deposit', 'ifsc', 'iban', 'routing'],
      categories: [SensitiveCategory.bankAccount, SensitiveCategory.ifsc, SensitiveCategory.routingCode],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.invoice,
      ['tax invoice', 'gst invoice', 'invoice no', 'amount due', 'bill to', 'proforma invoice'],
      ['invoice', 'gst', 'gstin', 'qty', 'subtotal', 'total', 'due', 'hsn', 'cgst', 'sgst', 'igst'],
      categories: [SensitiveCategory.taxId],
      minScore: 2.0,
    ),
    _DocSpec(
      DocumentType.utilityBill,
      ['electricity bill', 'water bill', 'gas bill', 'broadband bill', 'mobile bill', 'postpaid bill', 'consumer no', 'meter reading', 'kwh'],
      ['tariff', 'units consumed', 'billing cycle', 'due date', 'utility', 'power', 'disconnect'],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.insurancePolicy,
      ['insurance policy', 'policy schedule', 'policy number', 'policy no', 'sum insured', 'sum assured', 'premium due'],
      ['insurer', 'nominee', 'policyholder', 'coverage', 'renewal', 'claim', 'deductible', 'premium'],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.medicalRecord,
      ['discharge summary', 'medical report', 'lab report', 'prescription', 'blood test', 'patient id', 'uhid', 'mrn'],
      ['patient', 'diagnosis', 'prescribed', 'hospital', 'doctor', 'dr.', 'discharge', 'follow-up', 'treatment', 'clinic', 'dosage', 'medicine', 'symptoms'],
      categories: [SensitiveCategory.patientId],
      minScore: 2.0,
    ),
    _DocSpec(
      DocumentType.legalDocument,
      ['rental agreement', 'lease agreement', 'non-disclosure', 'first information report', 'court of', 'petition no', 'power of attorney', 'affidavit', 'memorandum of understanding'],
      ['court', 'petition', 'plaintiff', 'defendant', 'hereby', 'agreement', 'clause', 'case no', 'fir', 'witness', 'signed'],
      categories: [SensitiveCategory.legalCaseId],
      minScore: 2.0,
    ),
    _DocSpec(
      DocumentType.boardingPass,
      ['boarding pass', 'pnr', 'booking reference', 'e-ticket', 'flight no', 'departure', 'arrival', 'gate', 'seat'],
      ['passenger', 'airline', 'terminal', 'baggage', 'itinerary', 'train', 'coach', 'berth', 'boarding'],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.educationCertificate,
      ['marksheet', 'mark sheet', 'grade sheet', 'transcript', 'degree certificate', 'provisional certificate', 'roll no', 'hall ticket', 'admit card', 'cgpa'],
      ['university', 'college', 'school', 'board', 'examination', 'semester', 'passed', 'division', 'student'],
      minScore: 2.5,
    ),
    _DocSpec(
      DocumentType.developerLog,
      ['traceback', 'stack trace', 'nullpointerexception', 'begin rsa private key', 'begin private key', 'database_url=', 'api_key=', 'aws_access_key'],
      ['error', 'debug', 'info', 'warn', 'exception', 'api', 'stack', '=', 'http', 'bearer', 'token', 'secret', 'localhost'],
      categories: [
        SensitiveCategory.apiKey,
        SensitiveCategory.jwt,
        SensitiveCategory.privateKey,
        SensitiveCategory.connectionString,
      ],
      minScore: 2.0,
    ),
    _DocSpec(
      DocumentType.receipt,
      ['payment receipt', 'payment received', 'transaction successful', 'thank you for your payment', 'order receipt'],
      ['receipt', 'paid', 'payment', 'txn', 'upi', 'reference', 'thank you for'],
      minScore: 2.0,
    ),
    _DocSpec(
      DocumentType.email,
      ['subject:', 'message-id:', 'reply-to:'],
      ['from:', 'to:', 'cc:', 'regards', 'dear', 'sent from'],
      minScore: 2.0,
    ),
    _DocSpec(
      DocumentType.chat,
      ['typing...', 'messages are end-to-end encrypted', 'missed voice call'],
      [' am', ' pm', 'you:', 'me:', 'sent', 'reply', 'forwarded'],
      minScore: 2.0,
    ),
  ];

  DocumentClassification classify(String text, [List<Finding> findings = const []]) {
    final lower = text.toLowerCase();
    if (lower.trim().isEmpty && findings.isEmpty) return DocumentClassification.unknown;

    final presentCategories = findings.map((f) => f.category).toSet();
    final hasMrz = findings.any((f) => (f.reason ?? '').toLowerCase().contains('machine-readable zone'));

    var bestType = DocumentType.general;
    var bestScore = 0.0;
    var bestCues = const <String>[];

    for (final spec in _specs) {
      var score = 0.0;
      final cues = <String>[];

      for (final p in spec.strongPhrases) {
        if (lower.contains(p)) {
          score += 2.2;
          if (cues.length < 3) cues.add('Matches "$p"');
        }
      }
      for (final p in spec.weakPhrases) {
        if (lower.contains(p)) {
          score += 1.0;
          if (cues.length < 3) cues.add('Contains "$p"');
        }
      }
      for (final c in spec.categories) {
        if (presentCategories.contains(c)) {
          score += 1.8;
          if (cues.length < 4) cues.add('Contains ${c.label}');
        }
      }
      if (spec.type == DocumentType.passport && hasMrz && presentCategories.contains(SensitiveCategory.passport)) {
        score += 3.0;
        cues.insert(0, 'Valid ICAO 9303 passport MRZ');
      }

      if (score >= spec.minScore && score > bestScore) {
        bestScore = score;
        bestType = spec.type;
        bestCues = cues;
      }
    }

    if (bestType == DocumentType.general) {
      return DocumentClassification.unknown;
    }

    final confidence = (bestScore / 7.5).clamp(0.45, 0.98);
    return DocumentClassification(
      type: bestType,
      confidence: confidence,
      cues: bestCues,
    );
  }
}
