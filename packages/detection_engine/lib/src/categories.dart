/// Severity of a single sensitive item.
enum Severity {
  low,
  medium,
  high,
  critical;

  /// Wire name used by the AI JSON schema (`"low"`, `"medium"`, ...).
  String get wireName => name;

  static Severity? tryParse(Object? value) {
    if (value is! String) return null;
    final v = value.trim().toLowerCase();
    for (final s in Severity.values) {
      if (s.name == v) return s;
    }
    return null;
  }
}

/// Coarse grouping used by the UI (chips, risk report breakdown).
enum CategoryGroup {
  personal('Personal information', 'e.g. name, address, phone'),
  identity('Identity information', 'e.g. Aadhaar, PAN, passport'),
  financial('Financial information', 'e.g. bank, card, UPI'),
  credentials('Credentials & secrets', 'e.g. API keys, passwords'),
  technical('Network & location', 'e.g. private URLs, IPs, GPS'),
  medicalLegal('Medical & legal', 'e.g. patient or case IDs');

  const CategoryGroup(this.label, this.hint);
  final String label;
  final String hint;
}

/// Every category ShareLess can detect. The wire name matches the
/// `category` field of the on-device AI detection schema.
enum SensitiveCategory {
  personalName('PERSONAL_NAME', 'Name', CategoryGroup.personal, Severity.medium, 'NAME'),
  dateOfBirth('DATE_OF_BIRTH', 'Date of birth', CategoryGroup.personal, Severity.medium, 'DOB'),
  address('ADDRESS', 'Address', CategoryGroup.personal, Severity.medium, 'ADDRESS'),
  phone('PHONE', 'Phone number', CategoryGroup.personal, Severity.medium, 'PHONE'),
  email('EMAIL', 'Email', CategoryGroup.personal, Severity.medium, 'EMAIL'),
  aadhaar('AADHAAR', 'Aadhaar number', CategoryGroup.identity, Severity.critical, 'AADHAAR'),
  pan('PAN', 'PAN', CategoryGroup.identity, Severity.high, 'PAN'),
  passport('PASSPORT', 'Passport number', CategoryGroup.identity, Severity.high, 'PASSPORT'),
  drivingLicence('DRIVING_LICENCE', 'Driving licence', CategoryGroup.identity, Severity.high, 'DL'),
  voterId('VOTER_ID', 'Voter ID', CategoryGroup.identity, Severity.high, 'VOTER_ID'),
  abha('ABHA', 'ABHA health ID', CategoryGroup.identity, Severity.high, 'ABHA'),
  nationalId('NATIONAL_ID', 'National ID (SSN/NINO/NRIC)', CategoryGroup.identity, Severity.critical, 'NATIONAL_ID'),
  taxId('TAX_ID', 'Tax / business ID', CategoryGroup.identity, Severity.high, 'TAX_ID'),
  visaPermit('VISA_PERMIT', 'Visa / permit ID', CategoryGroup.identity, Severity.high, 'VISA'),
  rationCard('RATION_CARD', 'Ration card', CategoryGroup.identity, Severity.high, 'RATION_CARD'),
  employmentId('EMPLOYMENT_ID', 'UAN / EPF / ESIC', CategoryGroup.identity, Severity.high, 'UAN_EPF'),
  vehicleNumber('VEHICLE_NUMBER', 'Vehicle number / VIN', CategoryGroup.identity, Severity.medium, 'VEHICLE'),
  bankAccount('BANK_ACCOUNT', 'Bank account', CategoryGroup.financial, Severity.high, 'BANK_ACCOUNT'),
  ifsc('IFSC', 'IFSC code', CategoryGroup.financial, Severity.low, 'IFSC'),
  routingCode('ROUTING_CODE', 'SWIFT / routing code', CategoryGroup.financial, Severity.low, 'ROUTING'),
  card('CARD', 'Payment card', CategoryGroup.financial, Severity.critical, 'CARD'),
  upi('UPI_ID', 'UPI ID', CategoryGroup.financial, Severity.high, 'UPI'),
  apiKey('API_KEY', 'API key / token', CategoryGroup.credentials, Severity.critical, 'API_KEY'),
  jwt('JWT', 'JSON Web Token', CategoryGroup.credentials, Severity.critical, 'JWT'),
  password('PASSWORD', 'Password', CategoryGroup.credentials, Severity.critical, 'PASSWORD'),
  privateKey('PRIVATE_KEY', 'Private key', CategoryGroup.credentials, Severity.critical, 'PRIVATE_KEY'),
  connectionString('CONNECTION_STRING', 'Connection string', CategoryGroup.credentials, Severity.critical, 'CONNECTION_STRING'),
  privateUrl('PRIVATE_URL', 'Private URL', CategoryGroup.technical, Severity.medium, 'URL'),
  ipAddress('IP_ADDRESS', 'IP address', CategoryGroup.technical, Severity.low, 'IP'),
  gps('GPS', 'GPS coordinates', CategoryGroup.technical, Severity.medium, 'GPS'),
  patientId('PATIENT_ID', 'Patient identifier', CategoryGroup.medicalLegal, Severity.high, 'PATIENT_ID'),
  legalCaseId('LEGAL_CASE_ID', 'Legal case identifier', CategoryGroup.medicalLegal, Severity.medium, 'CASE_ID'),

  // Visual categories: image regions found by on-device face/barcode
  // detection, not by text rules or language models.
  facePhoto('FACE_PHOTO', 'Face photo', CategoryGroup.identity, Severity.high, 'PHOTO'),
  machineCode('QR_BARCODE', 'QR code / barcode', CategoryGroup.identity, Severity.high, 'CODE');

  const SensitiveCategory(
    this.wireName,
    this.label,
    this.group,
    this.defaultSeverity,
    this.placeholderTag,
  );

  /// Name used in AI JSON (`"EMAIL"`, `"PERSONAL_NAME"`, ...).
  final String wireName;

  /// Human readable label.
  final String label;

  final CategoryGroup group;
  final Severity defaultSeverity;

  /// Tag used in text placeholders, e.g. `[EMAIL_1]`.
  final String placeholderTag;

  /// True for image-region categories (faces, QR codes) that text detectors
  /// and language models must never report.
  bool get isVisual => this == facePhoto || this == machineCode;

  static SensitiveCategory? fromWire(Object? value) {
    if (value is! String) return null;
    final v = value.trim().toUpperCase();
    for (final c in SensitiveCategory.values) {
      if (c.wireName == v) return c;
    }
    return null;
  }
}
