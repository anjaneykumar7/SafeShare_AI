/// Offline, deterministic sensitive-information detection for ShareLess.
///
/// Everything in this package is pure Dart: no I/O, no network, no platform
/// channels. It can run on Android, iOS and the web, and in plain `dart test`.
library;

export 'src/ai_schema.dart';
export 'src/categories.dart';
export 'src/checksums.dart';
export 'src/detector.dart';
export 'src/document_classifier.dart';
export 'src/finding.dart';
export 'src/phone_codes.dart';
export 'src/risk_score.dart';
export 'src/sanitizer.dart';
export 'src/tokens.dart';
