import 'dart:async';

import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:privacy_guard/privacy_guard.dart';

import 'prompts.dart';

/// Firebase configuration supplied at build time with `--dart-define` (or
/// `--dart-define-from-file=firebase.env.json`). Nothing here is secret: the
/// Firebase web API key identifies the project and is protected by App Check.
abstract final class FirebaseSetup {
  static const apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const messagingSenderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');
  static const authDomain = String.fromEnvironment('FIREBASE_AUTH_DOMAIN');
  static const storageBucket = String.fromEnvironment('FIREBASE_STORAGE_BUCKET');
  static const iosBundleId = String.fromEnvironment('FIREBASE_IOS_BUNDLE_ID');
  static const recaptchaSiteKey = String.fromEnvironment('FIREBASE_RECAPTCHA_SITE_KEY');
  static const appCheckDebug = bool.fromEnvironment('FIREBASE_APP_CHECK_DEBUG');

  /// Optional fixed App Check debug token for test builds handed to judges or
  /// testers (registered in the Firebase console). Injected by CI from a
  /// secret; never committed.
  static const appCheckDebugToken = String.fromEnvironment('FIREBASE_APP_CHECK_DEBUG_TOKEN');
  static const model = String.fromEnvironment('FIREBASE_AI_MODEL', defaultValue: 'gemini-3.5-flash-lite');

  static bool get configured =>
      apiKey.isNotEmpty && appId.isNotEmpty && projectId.isNotEmpty && messagingSenderId.isNotEmpty;
}

/// Cloud inference through Firebase AI Logic.
///
/// The public API only accepts [ApprovedSanitizedPayload]; prompts are built
/// here from the approved text, and [PrivacyGuard.validate] runs immediately
/// before every network call.
class CloudAiService {
  CloudAiService(this._guard);

  final PrivacyGuard _guard;
  bool _ready = false;
  bool _appCheckActive = false;
  String? _initError;

  bool get configured => FirebaseSetup.configured;
  bool get ready => _ready;
  bool get appCheckActive => _appCheckActive;
  String? get initError => _initError;
  String get modelName => FirebaseSetup.model;

  Future<void> initialize() async {
    if (!configured || _ready) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: FirebaseSetup.apiKey,
          appId: FirebaseSetup.appId,
          messagingSenderId: FirebaseSetup.messagingSenderId,
          projectId: FirebaseSetup.projectId,
          authDomain: FirebaseSetup.authDomain.isEmpty ? null : FirebaseSetup.authDomain,
          storageBucket: FirebaseSetup.storageBucket.isEmpty ? null : FirebaseSetup.storageBucket,
          iosBundleId: FirebaseSetup.iosBundleId.isEmpty ? null : FirebaseSetup.iosBundleId,
        ),
      );
      try {
        final debug = FirebaseSetup.appCheckDebug || FirebaseSetup.appCheckDebugToken.isNotEmpty;
        final token = FirebaseSetup.appCheckDebugToken.isEmpty ? null : FirebaseSetup.appCheckDebugToken;
        await FirebaseAppCheck.instance.activate(
          providerWeb: FirebaseSetup.recaptchaSiteKey.isEmpty
              ? null
              : ReCaptchaEnterpriseProvider(FirebaseSetup.recaptchaSiteKey),
          providerAndroid:
              debug ? AndroidDebugProvider(debugToken: token) : const AndroidPlayIntegrityProvider(),
          providerApple: debug ? AppleDebugProvider(debugToken: token) : const AppleAppAttestProvider(),
        );
        _appCheckActive = !kIsWeb || FirebaseSetup.recaptchaSiteKey.isNotEmpty;
      } catch (e) {
        _appCheckActive = false;
      }
      _ready = true;
    } catch (e) {
      _initError = 'Firebase initialisation failed: $e';
    }
  }

  /// Set on Android: approved requests then run through the Firebase AI Logic
  /// hybrid SDK in PREFER_IN_CLOUD mode (cloud Gemini, falling back to Gemini
  /// Nano on the phone if the network drops). Elsewhere requests use the
  /// Firebase AI Logic Dart SDK directly.
  Future<({String text, bool onDevice})> Function(String instructions, String prompt)? hybrid;

  /// Whether the last approved request was answered on the phone.
  bool lastRanOnDevice = false;

  GenerativeModel _model(String instructions, {required bool json}) {
    return FirebaseAI.googleAI(useLimitedUseAppCheckTokens: true).generativeModel(
      model: modelName,
      systemInstruction: Content.system(instructions),
      generationConfig: GenerationConfig(
        temperature: 0.2,
        maxOutputTokens: 1024,
        responseMimeType: json ? 'application/json' : null,
      ),
    );
  }

  /// Summarizes the approved sanitized payload. Returns raw model text (JSON).
  Future<String> summarize(ApprovedSanitizedPayload approved) async {
    if (approved.task != CloudTask.summarize) {
      throw const PrivacyViolation('wrong_task', 'Consent was not given for a summary.');
    }
    return _send(approved, Prompts.summaryInstructions, Prompts.summaryPrompt(approved.text),
        json: true);
  }

  /// Answers the approved question about the approved sanitized payload.
  Future<String> answer(ApprovedSanitizedPayload approved) async {
    if (approved.task != CloudTask.question || approved.question == null) {
      throw const PrivacyViolation('wrong_task', 'Consent was not given for this question.');
    }
    return _send(approved, Prompts.answerInstructions,
        Prompts.answerPrompt(approved.text, approved.question!),
        json: false);
  }

  Future<String> _send(
    ApprovedSanitizedPayload approved,
    String instructions,
    String prompt, {
    required bool json,
  }) async {
    if (!_ready) {
      throw StateError(_initError ?? 'Cloud AI is not configured in this build.');
    }
    // Network boundary: re-validate digest, consent age and residual scan.
    _guard.validate(approved);
    final viaHybrid = hybrid;
    if (viaHybrid != null) {
      final r = await viaHybrid(instructions, prompt).timeout(const Duration(seconds: 60));
      lastRanOnDevice = r.onDevice;
      return r.text;
    }
    lastRanOnDevice = false;
    final response = await _model(instructions, json: json)
        .generateContent([Content.text(prompt)]).timeout(const Duration(seconds: 45));
    return response.text ?? '';
  }
}
