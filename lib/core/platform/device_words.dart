import 'package:flutter/foundation.dart' show kIsWeb;

/// Where on-device work happens, in plain words: the phone in the mobile apps,
/// the browser on the web. Keeps "On this phone" out of the web build.
abstract final class Here {
  /// "phone" or "browser".
  static const String device = kIsWeb ? 'browser' : 'phone';

  /// "Phone AI" or "Browser AI".
  static const String ai = kIsWeb ? 'Browser AI' : 'Phone AI';

  /// "On this phone" or "On this browser".
  static const String onThis = 'On this $device';
}
