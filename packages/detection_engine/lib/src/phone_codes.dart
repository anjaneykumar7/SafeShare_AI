/// ITU-T E.164 calling-code lookup used to identify countries for phone numbers.
library;

/// Resolved country/region information for a phone number's calling code.
class PhoneCountry {
  const PhoneCountry(this.code, this.name);

  /// Calling code digits without the leading `+` (e.g. `"91"`, `"44"`, `"1"`).
  final String code;

  /// Human-readable country or region name (e.g. `"India"`, `"United Kingdom"`).
  final String name;

  /// Formatted prefix (e.g. `"+91"`).
  String get dialCode => '+$code';

  @override
  String toString() => '$dialCode ($name)';
}

/// Ordered longest-prefix lookup table for common ITU-T E.164 calling codes.
const Map<String, String> _callingCodes = {
  // 1-digit codes
  '1': 'US / Canada',
  '7': 'Russia / Kazakhstan',

  // 2-digit codes
  '20': 'Egypt',
  '27': 'South Africa',
  '30': 'Greece',
  '31': 'Netherlands',
  '32': 'Belgium',
  '33': 'France',
  '34': 'Spain',
  '36': 'Hungary',
  '39': 'Italy',
  '40': 'Romania',
  '41': 'Switzerland',
  '43': 'Austria',
  '44': 'United Kingdom',
  '45': 'Denmark',
  '46': 'Sweden',
  '47': 'Norway',
  '48': 'Poland',
  '49': 'Germany',
  '51': 'Peru',
  '52': 'Mexico',
  '53': 'Cuba',
  '54': 'Argentina',
  '55': 'Brazil',
  '56': 'Chile',
  '57': 'Colombia',
  '58': 'Venezuela',
  '60': 'Malaysia',
  '61': 'Australia',
  '62': 'Indonesia',
  '63': 'Philippines',
  '64': 'New Zealand',
  '65': 'Singapore',
  '66': 'Thailand',
  '81': 'Japan',
  '82': 'South Korea',
  '84': 'Vietnam',
  '86': 'China',
  '90': 'Turkey',
  '91': 'India',
  '92': 'Pakistan',
  '93': 'Afghanistan',
  '94': 'Sri Lanka',
  '95': 'Myanmar',
  '98': 'Iran',

  // 3-digit codes
  '212': 'Morocco',
  '213': 'Algeria',
  '216': 'Tunisia',
  '218': 'Libya',
  '220': 'Gambia',
  '221': 'Senegal',
  '233': 'Ghana',
  '234': 'Nigeria',
  '251': 'Ethiopia',
  '254': 'Kenya',
  '255': 'Tanzania',
  '256': 'Uganda',
  '260': 'Zambia',
  '263': 'Zimbabwe',
  '351': 'Portugal',
  '352': 'Luxembourg',
  '353': 'Ireland',
  '354': 'Iceland',
  '358': 'Finland',
  '359': 'Bulgaria',
  '370': 'Lithuania',
  '371': 'Latvia',
  '372': 'Estonia',
  '380': 'Ukraine',
  '381': 'Serbia',
  '385': 'Croatia',
  '420': 'Czechia',
  '421': 'Slovakia',
  '852': 'Hong Kong',
  '853': 'Macau',
  '855': 'Cambodia',
  '856': 'Laos',
  '880': 'Bangladesh',
  '886': 'Taiwan',
  '960': 'Maldives',
  '961': 'Lebanon',
  '962': 'Jordan',
  '963': 'Syria',
  '964': 'Iraq',
  '965': 'Kuwait',
  '966': 'Saudi Arabia',
  '967': 'Yemen',
  '968': 'Oman',
  '970': 'Palestine',
  '971': 'UAE',
  '972': 'Israel',
  '973': 'Bahrain',
  '974': 'Qatar',
  '975': 'Bhutan',
  '976': 'Mongolia',
  '977': 'Nepal',
  '992': 'Tajikistan',
  '993': 'Turkmenistan',
  '994': 'Azerbaijan',
  '995': 'Georgia',
  '996': 'Kyrgyzstan',
  '998': 'Uzbekistan',
};

/// Returns the [PhoneCountry] for an international phone string such as
/// `+91 98765 43210`, `(+44) 7911 123456`, `0065 9123 4567`,
/// `tel:+14155550199`, `wa.me/919876543210`, or `91-98765-43210`.
///
/// Returns `null` when no international calling code is present or recognized.
PhoneCountry? identifyPhoneCountry(String phone) {
  var s = phone.trim();
  if (s.isEmpty) return null;
  final lower = s.toLowerCase();
  var explicitIntl = false;
  if (lower.startsWith('tel:')) {
    s = s.substring(4).trim();
  } else if (lower.startsWith('https://wa.me/')) {
    s = s.substring('https://wa.me/'.length).trim();
    explicitIntl = true;
  } else if (lower.startsWith('http://wa.me/')) {
    s = s.substring('http://wa.me/'.length).trim();
    explicitIntl = true;
  } else if (lower.startsWith('wa.me/')) {
    s = s.substring('wa.me/'.length).trim();
    explicitIntl = true;
  }

  // Strip wrapping parentheses around an explicit +CC prefix: "(+91) ..."
  if (s.startsWith('(+')) {
    s = s.substring(2);
    explicitIntl = true;
  } else if (s.startsWith('+')) {
    s = s.substring(1);
    explicitIntl = true;
  } else if (s.startsWith('00')) {
    s = s.substring(2);
    explicitIntl = true;
  }

  // Extract digits only from the start (after removing prefix above).
  final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;

  if (!explicitIntl) {
    // Only recognize unprefixed Indian 91-XXXXXXXXXX when it is a 12-digit mobile.
    if (digits.length == 12 && digits.startsWith('91') && RegExp(r'^91[6-9]').hasMatch(digits)) {
      return const PhoneCountry('91', 'India');
    }
    return null;
  }

  for (final len in const [3, 2, 1]) {
    if (digits.length <= len) continue;
    final prefix = digits.substring(0, len);
    final name = _callingCodes[prefix];
    if (name != null) return PhoneCountry(prefix, name);
  }
  return null;
}

/// True if [code] (digits without `+`) is a known E.164 calling code.
bool isKnownCallingCode(String code) => _callingCodes.containsKey(code);
