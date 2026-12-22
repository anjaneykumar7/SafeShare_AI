import 'package:detection_engine/detection_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shareless/core/ai/ai_models.dart';
import 'package:shareless/core/document/document_processor.dart';
import 'package:shareless/core/models/document.dart';
import 'package:shareless/core/storage/activity_log.dart';
import 'package:shareless/features/scanning/scan_session_state.dart';
import 'package:privacy_guard/privacy_guard.dart';

import '../helpers.dart';

const _text = '''Patient Name: Vikram Rao
DOB: 02/11/1990
Email vikram.rao@example.com, mobile +91 91234 56789
PAN BNZPM2501F
Please bring previous reports. Follow-up on 03 Dec 2026.''';

ImportedDocument _doc() => const DocumentProcessor().fromText(
      id: 'doc_test',
      name: 'note.txt',
      text: _text,
      source: ImportSource.paste,
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('analyzes text locally and reports the actual providers', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    final s = session.state;
    expect(s.phase, SessionPhase.reviewed);
    expect(s.findings.map((f) => f.category), containsAll([
      SensitiveCategory.personalName,
      SensitiveCategory.dateOfBirth,
      SensitiveCategory.email,
      SensitiveCategory.phone,
      SensitiveCategory.pan,
    ]));
    expect(s.selected.length, s.findings.length, reason: 'all suggestions selected by default');
    expect(s.contextualProvider, isNull, reason: 'no on-device model in tests');
    expect(s.steps.firstWhere((x) => x.id == 'ai').status, StepStatus.skipped);
    expect(s.risk.score, greaterThan(60));
    expect(services.activity.state.entries.first.kind, ActivityKind.scan);
  });

  test('apply produces sanitized text with no original values and a clean residual scan', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    final out = (await session.applyRedactions())!;
    expect(out.sanitizedText, contains('[NAME_1]'));
    expect(out.sanitizedText, contains('[EMAIL_1]'));
    for (final f in session.state.findings) {
      expect(out.sanitizedText, isNot(contains(f.value)));
    }
    expect(out.verified, isTrue);
    expect(services.guard().prepare(out.sanitizedText).residual.clean, isTrue);
  });

  test('keeping an item visible is reported, and blocks cloud approval', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    final email = session.state.findings.firstWhere((f) => f.category == SensitiveCategory.email);
    session.toggleFinding(email.id);
    final out = (await session.applyRedactions())!;
    expect(out.sanitizedText, contains(email.value));
    expect(out.keptVisible, 1);
    expect(out.verified, isTrue, reason: 'deliberately kept items are not unexpected residuals');
    final payload = services.guard().prepare(out.sanitizedText);
    expect(payload.residual.clean, isFalse);
    expect(() => services.guard().approve(payload, displayedDigest: payload.digest, userConfirmed: true),
        throwsA(isA<PrivacyViolation>()));
  });

  test('undo/redo and custom terms', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    final all = session.state.selected.length;
    session.setAllSelected(false);
    expect(session.state.selected, isEmpty);
    session.undo();
    expect(session.state.selected.length, all);
    session.redo();
    expect(session.state.selected, isEmpty);
    expect(session.addCustomTerm('reports'), 1);
    final out = (await session.applyRedactions())!;
    expect(out.sanitizedText, contains('[REDACTED_1]'));
    expect(out.sanitizedText, isNot(contains('reports')));
  });

  test('"Black these out too" covers a residual item the first scan missed', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    final email = session.state.findings.firstWhere((f) => f.category == SensitiveCategory.email);
    session.toggleFinding(email.id);
    // One residual matches an existing finding; the other ("reports") was
    // never a finding, as when OCR reads a value differently the second time.
    const missed = Finding(
      id: 'r_0',
      category: SensitiveCategory.personalName,
      severity: Severity.high,
      confidence: 0.9,
      start: 0,
      end: 7,
      value: 'reports',
      source: DetectionSource.rule,
    );
    session.coverResidual([email, missed]);
    expect(session.state.selected, contains(email.id));
    final out = (await session.applyRedactions())!;
    expect(out.sanitizedText, isNot(contains(email.value)));
    expect(out.sanitizedText, isNot(contains('reports')));
  });

  test('cancel stops analysis and returns to imported', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    final future = session.analyze();
    session.cancel();
    await future;
    expect(session.state.phase, SessionPhase.imported);
    expect(session.state.findings, isEmpty);
  });

  test('summaries run on-device; cloud is refused when not configured', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    final out = (await session.applyRedactions())!;
    final summary = await services.ai.summarizeOnDevice(out.sanitizedText);
    expect(summary.provider, AiProviderKind.rules);
    expect(summary.documentType, 'Medical record');
    expect(services.ai.cloudPossible, isFalse);
    final guard = services.guard();
    final payload = guard.prepare(out.sanitizedText);
    final approved = guard.approve(payload, displayedDigest: payload.digest, userConfirmed: true);
    expect(() => services.ai.summarizeInCloud(approved), throwsA(isA<AiUnavailable>()));
  });

  test('local-only mode blocks cloud even when everything else allows it', () async {
    final services = await testServices();
    await services.settings.setLocalOnly(true);
    expect(services.ai.cloudBlockedReason, isNotEmpty);
    expect(services.ai.cloudPossible, isFalse);
  });

  test('history can be disabled and the hash chain verifies', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    await session.applyRedactions();
    final entries = services.activity.state.entries.reversed.toList();
    expect(entries.length, 2);
    expect(ActivityLog.verifyChain(entries), isTrue);
    await services.settings.setKeepHistory(false);
    session.load(_doc());
    await session.analyze();
    expect(services.activity.state.entries.length, 2);
  });

  test('classifies the analyzed document offline', () async {
    final services = await testServices();
    final session = services.session..load(_doc());
    await session.analyze();
    expect(session.state.classification, isNotNull);
    expect(session.state.classification!.type, DocumentType.medicalRecord);
    expect(session.state.classification!.confidence, greaterThan(0.4));
  });

  test('custom regex redaction covers matching patterns and rejects invalid regex', () async {
    final services = await testServices();
    final doc = const DocumentProcessor().fromText(
      id: 'doc_regex',
      name: 'ids.txt',
      text: 'Assigned EMP-10234 and EMP-99881 to the case.',
      source: ImportSource.paste,
    );
    final session = services.session..load(doc);
    await session.analyze();
    expect(session.addCustomTerm('[invalid', isRegex: true), -1);
    expect(session.addCustomTerm(r'EMP-\d{5}', isRegex: true), 2);
    final out = (await session.applyRedactions())!;
    expect(out.sanitizedText, isNot(contains('EMP-10234')));
    expect(out.sanitizedText, isNot(contains('EMP-99881')));
  });
}
