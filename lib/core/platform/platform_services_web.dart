import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:detection_engine/detection_engine.dart';

import '../ai/ai_models.dart';
import '../ai/cloud_ai_service.dart' show FirebaseSetup;
import 'platform_services.dart';

/// JavaScript bridge defined in `web/shareless_bridge.js`.
extension type _Bridge._(JSObject _) implements JSObject {
  external JSPromise<JSString> ocr(JSUint8Array png);
  external JSPromise<JSString> aiAvailability();
  external JSPromise<JSString> aiPrompt(JSString instructions, JSString prompt);
  external JSString aiDownload();
  external JSString visualSupport();
  external JSPromise<JSString> visualDetect(JSUint8Array png);
  external JSString ocrSource();
}

@JS('sharelessBridge')
external _Bridge? get _bridge;

PlatformServices createPlatformServices() => PlatformServices(
      ocr: BrowserOcrEngine(),
      languageModel: BrowserLanguageModel(),
      library: MemoryLibraryStorage(),
      visual: BrowserVisualDetector(),
      platformName: 'Web',
      isWeb: true,
    );

Future<void> cleanTemporaryFiles() async {}

/// Tesseract.js (WebAssembly) running inside the browser. The image never
/// leaves the page; only the OCR engine files are downloaded once.
class BrowserOcrEngine implements OcrEngine {
  @override
  String get label {
    final src = _bridge?.ocrSource().toDart;
    return 'Tesseract.js in your browser (WebAssembly${src == null || src.isEmpty ? '' : ', $src'})';
  }

  @override
  Future<bool> isAvailable() async => _bridge != null;

  @override
  Future<List<OcrToken>> recognize(Uint8List png, {required int pageIndex}) async {
    final bridge = _bridge;
    if (bridge == null) throw UnsupportedError('Browser OCR bridge not loaded');
    final raw = (await bridge.ocr(png.toJS).toDart).toDart;
    final decoded = jsonDecode(raw);
    if (decoded is Map && decoded['error'] != null) {
      throw StateError('${decoded['error']}');
    }
    final words = decoded is Map ? decoded['words'] as List? ?? const [] : const [];
    final tokens = <OcrToken>[];
    for (final w in words) {
      if (w is! Map) continue;
      final text = '${w['t'] ?? ''}'.trim();
      if (text.isEmpty) continue;
      final conf = (w['c'] as num?)?.toDouble() ?? 100;
      if (conf < 20 && text.length <= 2) continue; // OCR noise
      tokens.add(OcrToken(
        id: 't_${tokens.length}',
        text: text,
        box: TextBox(
          (w['x0'] as num).toDouble(),
          (w['y0'] as num).toDouble(),
          (w['x1'] as num).toDouble(),
          (w['y1'] as num).toDouble(),
        ),
        lineIndex: (w['l'] as num?)?.toInt() ?? 0,
        pageIndex: pageIndex,
      ));
    }
    return tokens;
  }

  @override
  Future<void> dispose() async {}
}

/// The browser's Shape Detection API (FaceDetector / BarcodeDetector), when
/// available (e.g. Chrome on Android, ChromeOS, macOS).
class BrowserVisualDetector implements VisualDetector {
  @override
  String get label => 'Browser shape detection (on-device)';

  @override
  Future<bool> isAvailable() async {
    final support = _bridge?.visualSupport().toDart ?? '';
    return support.isNotEmpty;
  }

  @override
  Future<List<VisualRegion>> detect(Uint8List png) async {
    final bridge = _bridge;
    if (bridge == null) return const [];
    final decoded = jsonDecode((await bridge.visualDetect(png.toJS).toDart).toDart);
    if (decoded is! Map) return const [];
    final out = <VisualRegion>[];
    for (final (key, kind) in [('faces', VisualKind.face), ('codes', VisualKind.code)]) {
      for (final r in (decoded[key] as List?) ?? const []) {
        if (r is! Map) continue;
        final x = (r['x'] as num).toDouble();
        final y = (r['y'] as num).toDouble();
        out.add(VisualRegion(kind, TextBox(x, y, x + (r['w'] as num).toDouble(), y + (r['h'] as num).toDouble())));
      }
    }
    return out;
  }
}

/// Gemini Nano in Chrome through Firebase AI Logic's hybrid inference
/// (ONLY_ON_DEVICE), see web/shareless_bridge.js.
class BrowserLanguageModel extends OnDeviceLanguageModel {
  @override
  Future<OnDeviceCapability> capability() async {
    final bridge = _bridge;
    if (bridge == null) return const OnDeviceCapability.unavailable('Browser bridge not loaded');
    // Inference runs through Firebase AI Logic, so it needs Firebase.
    if (!FirebaseSetup.configured) {
      return const OnDeviceCapability.unavailable('On-device AI needs Firebase AI Logic (not configured in this build)');
    }
    try {
      final raw = jsonDecode((await bridge.aiAvailability().toDart).toDart) as Map;
      final status = '${raw['status']}';
      if (status == 'available') {
        return OnDeviceCapability(
          available: true,
          provider: AiProviderKind.chromeBuiltIn,
          status: status,
        );
      }
      final reason = switch (status) {
        'unsupported' => 'This browser has no built-in AI model (needs Chrome with the Prompt API)',
        'downloadable' || 'downloading' => 'Chrome built-in model is not downloaded yet',
        _ => 'Chrome built-in AI unavailable${raw['reason'] != null ? ': ${raw['reason']}' : ''}',
      };
      return OnDeviceCapability(
        available: false,
        provider: AiProviderKind.chromeBuiltIn,
        status: status,
        reason: reason,
      );
    } catch (e) {
      return OnDeviceCapability.unavailable('Browser AI check failed: $e');
    }
  }

  @override
  Future<String> generate({required String instructions, required String prompt}) async {
    final bridge = _bridge;
    if (bridge == null) throw const AiUnavailable('Browser bridge not loaded');
    try {
      return (await bridge.aiPrompt(instructions.toJS, prompt.toJS).toDart).toDart;
    } catch (e) {
      throw AiUnavailable('Browser AI failed: $e');
    }
  }

  @override
  Future<bool> requestDownload() async {
    final bridge = _bridge;
    if (bridge == null) return false;
    try {
      return bridge.aiDownload().toDart == 'started';
    } catch (_) {
      return false;
    }
  }
}
