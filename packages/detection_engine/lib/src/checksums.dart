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
