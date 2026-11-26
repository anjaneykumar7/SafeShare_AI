import 'dart:convert';

import 'package:detection_engine/detection_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shareless/core/ai/ai_models.dart';
import 'package:shareless/core/document/document_processor.dart';
import 'package:shareless/core/models/document.dart';
import 'package:shareless/core/platform/platform_services.dart';

import '../helpers.dart';

/// Stands in for Gemini Nano: flags the tokens of "Ananya Iyer" and also
/// returns a hallucinated token ID that must be rejected.
class FakeNano implements OnDeviceLanguageModel {
  final prompts = <String>[];
  var downloads = 0;

  @override
  Future<OnDeviceCapability> capability() async =>
      const OnDeviceCapability(available: true, provider: AiProviderKind.androidGeminiNano, status: 'available');

  @override
  Future<String> generate({required String instructions, required String prompt}) async {
    prompts.add(prompt);
    if (prompt.contains('<DOCUMENT>') && prompt.contains(':Ananya')) {
      final ids = RegExp(r'(t_\d+):(Ananya|Iyer)').allMatches(prompt).map((m) => m.group(1)).toList();
      return jsonEncode({
        'schemaVersion': 1,
        'documentType': 'note',
        'items': [
          {'category': 'PERSONAL_NAME', 'tokenIds': ids, 'severity': 'medium', 'confidence': 0.95},
          {'category': 'PERSONAL_NAME', 'tokenIds': ['t_999']},
        ],
      });
    }
    return '{"documentType":"Note","summary":"A meeting note about a merger.","keyFacts":[],"importantDates":[],"actions":[]}';
  }

  @override
  Future<bool> requestDownload() async {
    downloads++;
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('contextual names come from the on-device model and are validated against tokens', () async {
    final nano = FakeNano();
    final services = await testServices(
      platform: PlatformServices(
        ocr: const UnavailableOcrEngine('test'),
        languageModel: nano,
        library: MemoryLibraryStorage(),
        platformName: 'Android',
        isWeb: false,
      ),
    );
    final doc = const DocumentProcessor().fromText(
      id: 'd',
      name: 'note.txt',
      text: 'Meeting with Ananya Iyer about the merger on Friday.',
      source: ImportSource.paste,
    );
    final session = services.session..load(doc);
    await session.analyze();
    final s = session.state;
    // Rules alone cannot find this name (no label); Gemini Nano does.
    final name = s.findings.singleWhere((f) => f.category == SensitiveCategory.personalName);
    expect(name.value, 'Ananya Iyer');
    expect(name.source, DetectionSource.onDeviceAi);
    expect(s.contextualProvider, AiProviderKind.androidGeminiNano);
    expect(s.aiRejected, 1, reason: 'hallucinated token id is rejected');

    final out = (await session.applyRedactions())!;
    expect(out.sanitizedText, isNot(contains('Ananya')));
    final summary = await services.ai.summarizeOnDevice(out.sanitizedText);
    expect(summary.provider, AiProviderKind.androidGeminiNano);
    expect(nano.prompts.last, isNot(contains('Ananya')), reason: 'summary only sees sanitized text');
  });

  test('long sanitized text is truncated for the on-device context window', () async {
    final nano = FakeNano();
    final services = await testServices(
      platform: PlatformServices(
        ocr: const UnavailableOcrEngine('test'),
        languageModel: nano,
        library: MemoryLibraryStorage(),
        platformName: 'Android',
        isWeb: false,
      ),
    );
    await services.ai.refresh();
    await services.ai.summarizeOnDevice('word ' * 5000);
    expect(nano.prompts.last.length, lessThan(6300));
    expect(nano.prompts.last, contains('truncated for the on-device model'));
  });
}
