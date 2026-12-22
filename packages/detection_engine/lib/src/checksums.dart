/// Checksum and structural validators used to reduce false positives.
library;

import 'dart:math' as math;

String digitsOnly(String input) => input.replaceAll(RegExp(r'[^0-9]'), '');

/// Luhn (mod 10) check used by payment cards.
bool luhnValid(String number) {
  final digits = digitsOnly(number);
  if (digits.length < 12) return false;
  var sum = 0;
  var alternate = false;
  for (var i = digits.length - 1; i >= 0; i--) {
    var n = digits.codeUnitAt(i) - 48;
    if (alternate) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alternate = !alternate;
  }
  return sum % 10 == 0;
}

/// Plausible card issuer prefix (IIN) and length.
bool cardPrefixPlausible(String number) {
  final d = digitsOnly(number);
  if (d.length < 13 || d.length > 19) return false;
  if (d.startsWith('4')) return true; // Visa
  final two = int.parse(d.substring(0, 2));
  final four = int.parse(d.substring(0, 4));
  if (two >= 51 && two <= 55) return true; // Mastercard
  if (four >= 2221 && four <= 2720) return true; // Mastercard 2-series
  if (two == 34 || two == 37) return true; // Amex
  if (d.startsWith('6')) return true; // Discover / RuPay / Maestro
  if (two == 35) return true; // JCB
  if (two == 36 || two == 38 || two == 30) return true; // Diners
  if (two == 50 || (two >= 56 && two <= 58)) return true; // Maestro
  if (two == 81 || two == 82) return true; // RuPay
  return false;
}

const List<List<int>> _verhoeffD = [
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
  [1, 2, 3, 4, 0, 6, 7, 8, 9, 5],
  [2, 3, 4, 0, 1, 7, 8, 9, 5, 6],
  [3, 4, 0, 1, 2, 8, 9, 5, 6, 7],
  [4, 0, 1, 2, 3, 9, 5, 6, 7, 8],
  [5, 9, 8, 7, 6, 0, 4, 3, 2, 1],
  [6, 5, 9, 8, 7, 1, 0, 4, 3, 2],
  [7, 6, 5, 9, 8, 2, 1, 0, 4, 3],
  [8, 7, 6, 5, 9, 3, 2, 1, 0, 4],
  [9, 8, 7, 6, 5, 4, 3, 2, 1, 0],
];

const List<List<int>> _verhoeffP = [
  [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
  [1, 5, 7, 6, 2, 8, 3, 0, 9, 4],
  [5, 8, 0, 3, 7, 9, 6, 1, 4, 2],
  [8, 9, 1, 6, 0, 4, 3, 5, 2, 7],
  [9, 4, 5, 3, 1, 2, 6, 8, 7, 0],
  [4, 2, 8, 6, 5, 7, 3, 9, 0, 1],
  [2, 7, 9, 3, 8, 0, 6, 4, 1, 5],
  [7, 0, 4, 6, 9, 1, 3, 2, 5, 8],
];

const List<int> _verhoeffInv = [0, 4, 3, 2, 1, 5, 6, 7, 8, 9];

/// Verhoeff checksum validation (used by Aadhaar numbers).
bool verhoeffValid(String number) {
  final digits = digitsOnly(number);
  if (digits.isEmpty) return false;
  var c = 0;
  final reversed = digits.split('').reversed.toList();
  for (var i = 0; i < reversed.length; i++) {
    c = _verhoeffD[c][_verhoeffP[i % 8][int.parse(reversed[i])]];
  }
  return c == 0;
}

/// Computes the Verhoeff check digit for [number] (used to build test fixtures).
int verhoeffCheckDigit(String number) {
  final digits = digitsOnly(number);
  var c = 0;
  final reversed = digits.split('').reversed.toList();
  for (var i = 0; i < reversed.length; i++) {
    c = _verhoeffD[c][_verhoeffP[(i + 1) % 8][int.parse(reversed[i])]];
  }
  return _verhoeffInv[c];
}

/// Aadhaar: 12 digits, first digit 2-9, valid Verhoeff checksum.
bool aadhaarValid(String number) {
  final d = digitsOnly(number);
  if (d.length != 12) return false;
  if (d.startsWith('0') || d.startsWith('1')) return false;
  if (RegExp(r'^(\d)\1+$').hasMatch(d)) return false;
  return verhoeffValid(d);
}

/// PAN structure: AAAAA9999A where the 4th character is a holder-type code.
bool panStructureValid(String pan) {
  return RegExp(r'^[A-Z]{3}[ABCEFGHJKLPT][A-Z][0-9]{4}[A-Z]$').hasMatch(pan.trim());
}

/// IFSC structure: 4 letters, a literal 0, then 6 alphanumerics.
bool ifscStructureValid(String ifsc) {
  return RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$').hasMatch(ifsc.trim());
}

const _base36Chars = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ';

/// Valid Indian GST state/UT codes (01-38, plus 97 Other Territory, 99 Centre).
bool gstStateCodeValid(String code) {
  if (!RegExp(r'^\d{2}$').hasMatch(code)) return false;
  final n = int.parse(code);
  return (n >= 1 && n <= 38) || n == 97 || n == 99;
}

/// Computes the GSTIN Mod-36 check character for the first 14 characters.
String gstinCheckChar(String first14) {
  final s = first14.toUpperCase();
  var factor = 1;
  var sum = 0;
  for (var i = s.length - 1; i >= 0; i--) {
    final codePoint = _base36Chars.indexOf(s[i]);
    if (codePoint < 0) return '';
    var addend = factor * codePoint;
    factor = factor == 2 ? 1 : 2;
    addend = (addend ~/ 36) + (addend % 36);
    sum += addend;
  }
  final checkCodePoint = (36 - (sum % 36)) % 36;
  return _base36Chars[checkCodePoint];
}

/// Indian GSTIN: 15 chars = state code (2) + PAN (10) + entity (1) + 'Z' + check char (1).
bool gstinValid(String input) {
  final g = input.trim().toUpperCase();
  if (!RegExp(r'^\d{2}[A-Z]{5}\d{4}[A-Z][1-9A-Z]Z[0-9A-Z]$').hasMatch(g)) return false;
  if (!gstStateCodeValid(g.substring(0, 2))) return false;
  return gstinCheckChar(g.substring(0, 14)) == g[14];
}

/// Computes the Singapore NRIC/FIN check letter for a 1-letter prefix + 7 digits.
String nricCheckChar(String prefixAndDigits) {
  final s = prefixAndDigits.trim().toUpperCase();
  if (!RegExp(r'^[STFGM]\d{7}$').hasMatch(s)) return '';
  const weights = [2, 7, 6, 5, 4, 3, 2];
  var sum = 0;
  for (var i = 0; i < 7; i++) {
    sum += (s.codeUnitAt(i + 1) - 48) * weights[i];
  }
  final prefix = s[0];
  if (prefix == 'T' || prefix == 'G') sum += 4;
  if (prefix == 'M') sum += 3;
  final rem = sum % 11;
  if (prefix == 'S' || prefix == 'T') {
    const st = ['J', 'Z', 'I', 'H', 'G', 'F', 'E', 'D', 'C', 'B', 'A'];
    return st[rem];
  }
  if (prefix == 'M') {
    const m = ['X', 'W', 'U', 'T', 'R', 'Q', 'P', 'N', 'J', 'L', 'K'];
    return m[rem];
  }
  const fg = ['X', 'W', 'U', 'T', 'R', 'Q', 'P', 'N', 'M', 'L', 'K'];
  return fg[rem];
}

/// Singapore NRIC/FIN validation using the official weighted Mod-11 check letter.
bool nricValid(String input) {
  final s = input.trim().toUpperCase();
  if (!RegExp(r'^[STFGM]\d{7}[A-Z]$').hasMatch(s)) return false;
  return nricCheckChar(s.substring(0, 8)) == s[8];
}

/// US Social Security Number structural validation (rejects unassigned ranges).
bool ssnStructureValid(String input) {
  final d = digitsOnly(input);
  if (d.length != 9) return false;
  final area = int.parse(d.substring(0, 3));
  final group = int.parse(d.substring(3, 5));
  final serial = int.parse(d.substring(5, 9));
  if (area == 0 || area == 666 || area >= 900) return false;
  if (group == 0 || serial == 0) return false;
  return true;
}

/// UK National Insurance Number (NINO) HMRC structural validation.
bool ninoStructureValid(String input) {
  final s = input.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  if (!RegExp(r'^[A-CEGHJ-PR-TW-Z][A-CEGHJ-NPR-TW-Z]\d{6}[A-D]$').hasMatch(s)) return false;
  const disallowed = {'BG', 'GB', 'NK', 'KN', 'TN', 'NT', 'ZZ'};
  return !disallowed.contains(s.substring(0, 2));
}

/// Canadian Social Insurance Number: 9 digits passing Luhn (mod 10).
bool sinValid(String input) {
  final d = digitsOnly(input);
  if (d.length != 9) return false;
  if (d.startsWith('0') || d.startsWith('8')) return false;
  var sum = 0;
  var alternate = false;
  for (var i = d.length - 1; i >= 0; i--) {
    var n = d.codeUnitAt(i) - 48;
    if (alternate) {
      n *= 2;
      if (n > 9) n -= 9;
    }
    sum += n;
    alternate = !alternate;
  }
  return sum % 10 == 0;
}

/// Australian Tax File Number (TFN): 8 or 9 digits passing ATO Mod-11 check.
bool tfnValid(String input) {
  final d = digitsOnly(input);
  if (d.length == 9) {
    const w = [1, 4, 3, 7, 5, 8, 6, 9, 10];
    var sum = 0;
    for (var i = 0; i < 9; i++) {
      sum += (d.codeUnitAt(i) - 48) * w[i];
    }
    return sum > 0 && sum % 11 == 0;
  }
  if (d.length == 8) {
    const w = [10, 7, 8, 4, 6, 3, 5, 1];
    var sum = 0;
    for (var i = 0; i < 8; i++) {
      sum += (d.codeUnitAt(i) - 48) * w[i];
    }
    return sum > 0 && sum % 11 == 0;
  }
  return false;
}

/// US Fedwire ABA 9-digit routing number checksum: 3*(d0+d3+d6) + 7*(d1+d4+d7) + (d2+d5+d8) ≡ 0 (mod 10).
bool abaRoutingValid(String input) {
  final d = digitsOnly(input);
  if (d.length != 9) return false;
  final firstTwo = int.parse(d.substring(0, 2));
  final validPrefix = (firstTwo >= 0 && firstTwo <= 12) ||
      (firstTwo >= 21 && firstTwo <= 32) ||
      (firstTwo >= 61 && firstTwo <= 72) ||
      firstTwo == 80;
  if (!validPrefix) return false;
  int at(int i) => d.codeUnitAt(i) - 48;
  final sum = 3 * (at(0) + at(3) + at(6)) + 7 * (at(1) + at(4) + at(7)) + (at(2) + at(5) + at(8));
  return sum % 10 == 0;
}

const Map<String, int> _vinTranslit = {
  'A': 1, 'B': 2, 'C': 3, 'D': 4, 'E': 5, 'F': 6, 'G': 7, 'H': 8,
  'J': 1, 'K': 2, 'L': 3, 'M': 4, 'N': 5, 'P': 7, 'R': 9,
  'S': 2, 'T': 3, 'U': 4, 'V': 5, 'W': 6, 'X': 7, 'Y': 8, 'Z': 9,
};
const _vinWeights = [8, 7, 6, 5, 4, 3, 2, 10, 0, 9, 8, 7, 6, 5, 4, 3, 2];

/// Computes the ISO 3779 check digit (`'0'`–`'9'` or `'X'`) for a 17-char VIN.
String vinCheckChar(String vin) {
  final s = vin.trim().toUpperCase();
  if (s.length != 17 || RegExp(r'[IOQ]').hasMatch(s)) return '';
  var sum = 0;
  for (var i = 0; i < 17; i++) {
    if (i == 8) continue;
    final ch = s[i];
    final code = s.codeUnitAt(i);
    final v = (code >= 48 && code <= 57) ? code - 48 : _vinTranslit[ch];
    if (v == null) return '';
    sum += v * _vinWeights[i];
  }
  final rem = sum % 11;
  return rem == 10 ? 'X' : '$rem';
}

/// ISO 3779 Vehicle Identification Number (17 chars, no I/O/Q, Mod-11 check digit).
bool vinValid(String input) {
  final s = input.trim().toUpperCase();
  if (!RegExp(r'^[A-HJ-NPR-Z0-9]{17}$').hasMatch(s)) return false;
  return vinCheckChar(s) == s[8];
}

const Set<String> _indianVehicleStates = {
  'AN', 'AP', 'AR', 'AS', 'BR', 'CG', 'CH', 'DD', 'DL', 'DN', 'GA', 'GJ', 'HP', 'HR', 'JH', 'JK',
  'KA', 'KL', 'LA', 'LD', 'MH', 'ML', 'MN', 'MP', 'MZ', 'NL', 'OD', 'OR', 'PB', 'PY', 'RJ', 'SK',
  'TN', 'TR', 'TS', 'UK', 'UP', 'WB',
};

/// True if [code] is a valid 2-letter Indian RTO state/UT prefix.
bool indianVehicleStateValid(String code) => _indianVehicleStates.contains(code.trim().toUpperCase());

/// Shannon entropy in bits per character; used for generic secret detection.
double shannonEntropy(String s) {
  if (s.isEmpty) return 0;
  final counts = <int, int>{};
  for (final c in s.codeUnits) {
    counts[c] = (counts[c] ?? 0) + 1;
  }
  var entropy = 0.0;
  for (final n in counts.values) {
    final p = n / s.length;
    entropy -= p * (_log2(p));
  }
  return entropy;
}

double _log2(double x) => x <= 0 ? 0 : math.log(x) / math.ln2;
