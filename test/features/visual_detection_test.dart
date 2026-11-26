import 'dart:typed_data';

import 'package:detection_engine/detection_engine.dart';
import 'package:document_engine/document_engine.dart' show averageLuminance;
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:shareless/core/document/document_processor.dart';
import 'package:shareless/core/models/document.dart';
import 'package:shareless/core/platform/platform_services.dart';

import '../helpers.dart';

/// OCR that "reads" a synthetic PAN card layout.
class FakeOcr implements OcrEngine {
  @override
  String get label => 'Fake OCR';

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<OcrToken>> recognize(Uint8List png, {required int pageIndex}) async {
    final words = [
      ('INCOME', 0), ('TAX', 0), ('DEPARTMENT', 0),
      ('Permanent', 1), ('Account', 1), ('Number', 1),
      ('BNZPK7342Q', 2),
      ('/', 3), ('Name', 3),
      ('Kiran', 4), ('Rao', 4),
    ];
    return [
      for (var i = 0; i < words.length; i++)
        OcrToken(
          id: 't_$i',
          text: words[i].$1,
          box: TextBox(220.0 + (i % 3) * 60, 20.0 + words[i].$2 * 30, 270.0 + (i % 3) * 60, 40.0 + words[i].$2 * 30),
          lineIndex: words[i].$2,
          pageIndex: pageIndex,
        ),
    ];
  }

  @override
  Future<void> dispose() async {}
}

class FakeVisual implements VisualDetector {
  @override
  String get label => 'Fake face & barcode detector';

  @override
  Future<bool> isAvailable() async => true;

  @override
  Future<List<VisualRegion>> detect(Uint8List png) async => const [
        VisualRegion(VisualKind.face, TextBox(40, 60, 100, 130)),
        VisualRegion(VisualKind.code, TextBox(300, 150, 380, 230), confidence: 0.97),
      ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('photos and QR codes become redactable regions with honest provider labels', () async {
    final card = img.Image(width: 400, height: 260);
    img.fill(card, color: img.ColorRgb8(210, 225, 245));
    final png = Uint8List.fromList(img.encodePng(card));
    final services = await testServices(
      platform: PlatformServices(
        ocr: FakeOcr(),
        languageModel: const UnavailableLanguageModel('none'),
        library: MemoryLibraryStorage(),
        platformName: 'Android',
        isWeb: false,
        visual: FakeVisual(),
      ),
    );
    final doc = const DocumentProcessor().fromBytes(id: 'pan', name: 'pan.png', bytes: png, source: ImportSource.gallery);
    final session = services.session..load(doc);
    await session.analyze();
    final s = session.state;

    final face = s.findings.singleWhere((f) => f.category == SensitiveCategory.facePhoto);
    final code = s.findings.singleWhere((f) => f.category == SensitiveCategory.machineCode);
    expect(face.source, DetectionSource.visual);
    expect(s.visualEngine, 'Fake face & barcode detector');
    // The photo box is expanded beyond the face itself.
    final faceBox = s.findingBoxes[face.id]!.single;
    expect(faceBox.width, greaterThan(60));
    expect(faceBox.height, greaterThan(70));
    expect(s.findingBoxes[code.id]!.single.left, lessThan(300));
    // Text detection still works alongside.
    expect(s.findings.map((f) => f.category), containsAll([SensitiveCategory.pan, SensitiveCategory.personalName]));

    final out = (await session.applyRedactions())!;
    final burned = out.pages.single.png;
    expect(averageLuminance(burned, 45, 65, 95, 125), lessThan(1), reason: 'photo burned');
    expect(averageLuminance(burned, 305, 155, 375, 225), lessThan(1), reason: 'QR burned');
    expect(out.sanitizedText, isNot(contains('BNZPK7342Q')));
    expect(out.sanitizedText, isNot(contains('Kiran')));
  });

  test('disabling the categories skips visual detection', () async {
    final services = await testServices(
      prefs: {'settings.v1': '{"disabledCategories":["FACE_PHOTO","QR_BARCODE"]}'},
      platform: PlatformServices(
        ocr: FakeOcr(),
        languageModel: const UnavailableLanguageModel('none'),
        library: MemoryLibraryStorage(),
        platformName: 'Android',
        isWeb: false,
        visual: FakeVisual(),
      ),
    );
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 400, height: 260)));
    final session = services.session
      ..load(const DocumentProcessor().fromBytes(id: 'p', name: 'p.png', bytes: png, source: ImportSource.gallery));
    await session.analyze();
    expect(session.state.findings.where((f) => f.source == DetectionSource.visual), isEmpty);
  });
}
