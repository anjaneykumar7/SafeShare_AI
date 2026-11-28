import 'dart:typed_data';

import 'package:detection_engine/detection_engine.dart';

import '../ai/ai_models.dart';
import 'platform_services_stub.dart'
    if (dart.library.js_interop) 'platform_services_web.dart'
    if (dart.library.io) 'platform_services_io.dart' as impl;

/// Local text recognition. Implementations never send image data off-device
/// (on the web, recognition runs inside the browser via WebAssembly).
abstract class OcrEngine {
  /// Human-readable engine name for provider reporting.
  String get label;

  Future<bool> isAvailable();

  /// Recognises words in a PNG. Bounding boxes are in the PNG's pixel space.
  Future<List<OcrToken>> recognize(Uint8List png, {required int pageIndex});

  Future<void> dispose() async {}
}

/// A language model that runs entirely on this device (or in this browser).
abstract class OnDeviceLanguageModel {
  const OnDeviceLanguageModel();

  Future<OnDeviceCapability> capability();

  /// On-device only: the prompt never leaves the device.
  Future<String> generate({required String instructions, required String prompt});

  /// Asks the platform to download the model when it reports "downloadable".
  /// Returns true if a download was started.
  Future<bool> requestDownload();

  /// True when [generateHybrid] runs through the Firebase AI Logic hybrid
  /// inference SDK (one model, on-device and cloud, picked per request).
  bool get supportsHybrid => false;

  /// A Firebase AI Logic hybrid request with an explicit inference mode.
  /// Callers must only pass content that [mode] is allowed to send: anything
  /// other than [HybridMode.onlyOnDevice] may reach the cloud.
  Future<HybridText> generateHybrid({
    required String instructions,
    required String prompt,
    required HybridMode mode,
  }) =>
      throw const AiUnavailable('Hybrid inference is not available on this platform');
}

/// Firebase AI Logic inference modes.
enum HybridMode { onlyOnDevice, preferOnDevice, preferInCloud, onlyInCloud }

/// A hybrid response and where it actually ran.
class HybridText {
  const HybridText(this.text, {required this.onDevice});
  final String text;
  final bool onDevice;
}

enum VisualKind { face, code }

/// An image region found by on-device face or barcode detection, in the
/// page PNG's pixel space.
class VisualRegion {
  const VisualRegion(this.kind, this.box, {this.confidence = 0.9});
  final VisualKind kind;
  final TextBox box;
  final double confidence;
}

/// Finds faces (ID photos) and QR codes / barcodes in a page image, locally.
abstract class VisualDetector {
  String get label;
  Future<bool> isAvailable();
  Future<List<VisualRegion>> detect(Uint8List png);
}

class UnavailableVisualDetector implements VisualDetector {
  const UnavailableVisualDetector(this.reason);
  final String reason;

  @override
  String get label => 'Unavailable ($reason)';

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<List<VisualRegion>> detect(Uint8List png) async => const [];
}

/// Storage for redacted outputs the user explicitly saves to the Library.
abstract class LibraryStorage {
  /// True when saved items survive an app restart.
  bool get persistent;

  Future<void> put(String id, Uint8List bytes);
  Future<Uint8List?> get(String id);
  Future<void> delete(String id);
  Future<void> clear();
}

class PlatformServices {
  const PlatformServices({
    required this.ocr,
    required this.languageModel,
    required this.library,
    required this.platformName,
    required this.isWeb,
    this.visual = const UnavailableVisualDetector('not supported here'),
  });

  final OcrEngine ocr;
  final VisualDetector visual;
  final OnDeviceLanguageModel languageModel;
  final LibraryStorage library;
  final String platformName;
  final bool isWeb;

  static PlatformServices create() => impl.createPlatformServices();

  /// Deletes leftover temporary files from previous sessions (PRD §9).
  static Future<void> cleanTemporaryFiles() => impl.cleanTemporaryFiles();
}

/// In-memory library storage (web, tests).
class MemoryLibraryStorage implements LibraryStorage {
  final _items = <String, Uint8List>{};

  @override
  bool get persistent => false;

  @override
  Future<void> put(String id, Uint8List bytes) async => _items[id] = bytes;

  @override
  Future<Uint8List?> get(String id) async => _items[id];

  @override
  Future<void> delete(String id) async => _items.remove(id);

  @override
  Future<void> clear() async => _items.clear();
}

class UnavailableOcrEngine implements OcrEngine {
  const UnavailableOcrEngine(this.reason);
  final String reason;

  @override
  String get label => 'Unavailable ($reason)';

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<List<OcrToken>> recognize(Uint8List png, {required int pageIndex}) async =>
      throw UnsupportedError(reason);

  @override
  Future<void> dispose() async {}
}

class UnavailableLanguageModel extends OnDeviceLanguageModel {
  const UnavailableLanguageModel(this.reason);
  final String reason;

  @override
  Future<OnDeviceCapability> capability() async => OnDeviceCapability.unavailable(reason);

  @override
  Future<String> generate({required String instructions, required String prompt}) =>
      throw AiUnavailable(reason);

  @override
  Future<bool> requestDownload() async => false;
}
