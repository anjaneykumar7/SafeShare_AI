import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:detection_engine/detection_engine.dart';

/// Version of the cloud-processing policy the user consents to. Bump it when
/// the consent text or payload format changes; old consent becomes invalid.
const String cloudPolicyVersion = '2026-11-25.1';

/// Consent is only valid for a short time after approval.
const Duration consentLifetime = Duration(minutes: 30);

/// Maximum characters that may leave the device in one request.
const int maxPayloadChars = 24000;

/// Thrown whenever a privacy invariant would be violated.
class PrivacyViolation implements Exception {
  const PrivacyViolation(this.code, this.message);

  final String code;
  final String message;

  @override
  String toString() => 'PrivacyViolation($code): $message';
}

/// The task a cloud request performs. Part of the digest, so consent for a
/// summary does not cover a Q&A request and vice versa.
enum CloudTask { summarize, question }

/// Result of re-scanning text that is about to leave the device.
class ResidualScan {
  const ResidualScan(this.findings);

  final List<Finding> findings;

  bool get clean => findings.isEmpty;
}

/// Sanitized content prepared for possible cloud processing.
///
/// Only [PrivacyGuard.prepare] can create instances, and it always runs a
/// residual scan first.
final class SanitizedPayload {
  SanitizedPayload._({
    required this.text,
    required this.task,
    required this.excludedCounts,
    required this.residual,
    this.question,
  });

  /// Exactly the text that would be sent (placeholders included).
  final String text;
  final CloudTask task;

  /// Follow-up question for [CloudTask.question], included in the digest.
  final String? question;

  /// Placeholder tag -> number of removed items, shown on the consent screen.
  final Map<String, int> excludedCounts;
  final ResidualScan residual;

  /// Canonical serialization that the consent digest is computed over.
  String get canonical => jsonEncode({
        'v': 1,
        'policy': cloudPolicyVersion,
        'task': task.name,
        'text': text,
        if (question != null) 'question': question,
      });

  /// SHA-256 of [canonical], hex encoded.
  String get digest => sha256.convert(utf8.encode(canonical)).toString();

  /// Short digest for display (first 12 hex characters).
  String get shortDigest => digest.substring(0, 12);

  int get byteLength => utf8.encode(canonical).length;
}

/// A record of the user's explicit approval of one exact payload.
final class ConsentRecord {
  ConsentRecord._({
    required this.id,
    required this.payloadDigest,
    required this.policyVersion,
    required this.approvedAt,
  });

  final String id;
  final String payloadDigest;
  final String policyVersion;
  final DateTime approvedAt;

  Map<String, Object> toJson() => {
        'id': id,
        'payloadDigest': payloadDigest,
        'policyVersion': policyVersion,
        'approvedAt': approvedAt.toUtc().toIso8601String(),
      };
}

/// The only type a cloud-capable AI provider accepts.
///
/// It can be constructed only by [PrivacyGuard.approve], i.e. after
/// sanitization, a clean residual scan and explicit consent bound to the
/// payload digest.
final class ApprovedSanitizedPayload {
  ApprovedSanitizedPayload._(this.payload, this.consent);

  final SanitizedPayload payload;
  final ConsentRecord consent;

  String get text => payload.text;
  String? get question => payload.question;
  CloudTask get task => payload.task;
}

/// Enforces SafeShare AI's privacy invariants.
class PrivacyGuard {
  PrivacyGuard({
    this.engine = const DetectionEngine(),
    this.options = const DetectionOptions(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final DetectionEngine engine;
  final DetectionOptions options;
  final DateTime Function() _clock;
  var _counter = 0;

  /// Runs the residual scan used before export and before cloud consent.
  /// Placeholders are ignored; anything else that matches a rule is reported.
  ResidualScan residualScan(String text) {
    final findings = engine.detect(stripPlaceholders(text), options: options);
    return ResidualScan(findings);
  }

  /// Wraps already-sanitized text as a payload candidate.
  ///
  /// Throws if the text is empty or too large. A payload with residual
  /// findings can be created (so the UI can show them) but never approved.
  SanitizedPayload prepare(
    String sanitizedText, {
    CloudTask task = CloudTask.summarize,
    String? question,
    Map<String, int> excludedCounts = const {},
  }) {
    final text = sanitizedText.trim();
    if (text.isEmpty) {
      throw const PrivacyViolation('empty_payload', 'There is no sanitized text to send.');
    }
    if (text.length > maxPayloadChars) {
      throw const PrivacyViolation(
          'payload_too_large', 'The sanitized text is too long to send in one request.');
    }
    if (task == CloudTask.question && (question == null || question.trim().isEmpty)) {
      throw const PrivacyViolation('missing_question', 'A question is required.');
    }
    final q = question?.trim();
    final residual = residualScan(q == null ? text : '$text\n$q');
    return SanitizedPayload._(
      text: text,
      task: task,
      question: q,
      excludedCounts: Map.unmodifiable(excludedCounts),
      residual: residual,
    );
  }

  /// Records explicit consent for [payload].
  ///
  /// [displayedDigest] must be the digest that was shown to the user next to
  /// the exact payload preview, binding consent to what they saw.
  ApprovedSanitizedPayload approve(
    SanitizedPayload payload, {
    required String displayedDigest,
    required bool userConfirmed,
  }) {
    if (!userConfirmed) {
      throw const PrivacyViolation('not_confirmed', 'Explicit user approval is required.');
    }
    if (displayedDigest != payload.digest) {
      throw const PrivacyViolation(
          'digest_mismatch', 'The approved preview does not match the payload.');
    }
    if (!payload.residual.clean) {
      throw PrivacyViolation('residual_findings',
          'Residual scan found ${payload.residual.findings.length} sensitive item(s).');
    }
    _counter++;
    final now = _clock();
    final consent = ConsentRecord._(
      id: 'consent_${now.microsecondsSinceEpoch}_$_counter',
      payloadDigest: payload.digest,
      policyVersion: cloudPolicyVersion,
      approvedAt: now,
    );
    return ApprovedSanitizedPayload._(payload, consent);
  }

  /// Whether [consent] covers exactly [payload] (used when a payload changes).
  bool consentCovers(ConsentRecord consent, SanitizedPayload payload) =>
      consent.payloadDigest == payload.digest && consent.policyVersion == cloudPolicyVersion;

  /// Validation at the network boundary. Every cloud provider calls this
  /// immediately before sending.
  void validate(ApprovedSanitizedPayload approved) {
    final p = approved.payload;
    final c = approved.consent;
    if (c.policyVersion != cloudPolicyVersion) {
      throw const PrivacyViolation('policy_changed', 'Consent was given for an older policy.');
    }
    if (c.payloadDigest != p.digest) {
      throw const PrivacyViolation('digest_mismatch', 'Payload changed after consent.');
    }
    if (_clock().difference(c.approvedAt) > consentLifetime) {
      throw const PrivacyViolation('consent_expired', 'Consent expired. Please review again.');
    }
    final again = residualScan(p.question == null ? p.text : '${p.text}\n${p.question}');
    if (!again.clean) {
      throw const PrivacyViolation(
          'residual_findings', 'Sensitive content detected at the network boundary.');
    }
  }
}
