import 'package:privacy_guard/privacy_guard.dart';
import 'package:test/test.dart';

void main() {
  group('PrivacyGuard', () {
    final guard = PrivacyGuard();

    test('clean sanitized text can be approved and validated', () {
      final p = guard.prepare('Invoice for [NAME_1] at [ADDRESS_1]. Total 12500 INR.');
      expect(p.residual.clean, isTrue);
      final approved = guard.approve(p, displayedDigest: p.digest, userConfirmed: true);
      expect(approved.consent.payloadDigest, p.digest);
      expect(() => guard.validate(approved), returnsNormally);
    });

    test('residual sensitive content blocks approval', () {
      final p = guard.prepare('Contact [NAME_1] at leak@example.com');
      expect(p.residual.clean, isFalse);
      expect(
        () => guard.approve(p, displayedDigest: p.digest, userConfirmed: true),
        throwsA(isA<PrivacyViolation>().having((e) => e.code, 'code', 'residual_findings')),
      );
    });

    test('approval requires explicit confirmation', () {
      final p = guard.prepare('hello world');
      expect(() => guard.approve(p, displayedDigest: p.digest, userConfirmed: false),
          throwsA(isA<PrivacyViolation>()));
    });

    test('consent is bound to the displayed digest', () {
      final shown = guard.prepare('Summary of [NAME_1] visit');
      final other = guard.prepare('Summary of [NAME_1] visit, extra line');
      expect(
        () => guard.approve(other, displayedDigest: shown.digest, userConfirmed: true),
        throwsA(isA<PrivacyViolation>().having((e) => e.code, 'code', 'digest_mismatch')),
      );
    });

    test('changed payload invalidates consent', () {
      final p1 = guard.prepare('Doc about [NAME_1]', task: CloudTask.question, question: 'What is due?');
      final a1 = guard.approve(p1, displayedDigest: p1.digest, userConfirmed: true);
      final p2 = guard.prepare('Doc about [NAME_1]', task: CloudTask.question, question: 'Who signed?');
      expect(guard.consentCovers(a1.consent, p1), isTrue);
      expect(guard.consentCovers(a1.consent, p2), isFalse);
    });

    test('task is part of the digest', () {
      final s = guard.prepare('same text');
      final q = guard.prepare('same text', task: CloudTask.question, question: 'q?');
      expect(s.digest, isNot(q.digest));
    });

    test('question text is residual-scanned too', () {
      final p = guard.prepare('Doc', task: CloudTask.question, question: 'Is 9876543210 my number?');
      expect(p.residual.clean, isFalse);
    });

    test('consent expires', () {
      var now = DateTime(2026, 11, 25, 10);
      final g = PrivacyGuard(clock: () => now);
      final p = g.prepare('text');
      final a = g.approve(p, displayedDigest: p.digest, userConfirmed: true);
      now = now.add(const Duration(minutes: 31));
      expect(() => g.validate(a), throwsA(isA<PrivacyViolation>()));
    });

    test('empty and oversized payloads are rejected', () {
      expect(() => guard.prepare('   '), throwsA(isA<PrivacyViolation>()));
      expect(() => guard.prepare('a' * (maxPayloadChars + 1)), throwsA(isA<PrivacyViolation>()));
    });
  });

  group('RoutingPolicy (PRD AI routing table)', () {
    const policy = RoutingPolicy();

    test('original content never goes to cloud', () {
      for (final local in [true, false]) {
        for (final online in [true, false]) {
          expect(
              policy.isAllowed(ContentClass.original, ExecutionTarget.cloud,
                  localOnlyMode: local, online: online),
              isFalse);
        }
      }
      expect(
          policy.isAllowed(ContentClass.original, ExecutionTarget.onDevice,
              localOnlyMode: false, online: true),
          isTrue);
    });

    test('unapproved sanitized payload stays local', () {
      expect(
          policy.isAllowed(ContentClass.sanitizedUnapproved, ExecutionTarget.cloud,
              localOnlyMode: false, online: true),
          isFalse);
    });

    test('approved payload prefers local then cloud', () {
      expect(
          policy.plan(ContentClass.sanitizedApproved,
              onDeviceAvailable: true, localOnlyMode: false, online: true),
          [ExecutionTarget.onDevice, ExecutionTarget.cloud]);
    });

    test('offline or local-only mode removes cloud', () {
      expect(
          policy.plan(ContentClass.sanitizedApproved,
              onDeviceAvailable: false, localOnlyMode: false, online: false),
          isEmpty);
      expect(
          policy.plan(ContentClass.sanitizedApproved,
              onDeviceAvailable: true, localOnlyMode: true, online: true),
          [ExecutionTarget.onDevice]);
    });
  });
}
