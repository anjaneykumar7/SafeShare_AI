import 'dart:io';

import 'package:detection_engine/detection_engine.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_barcode_scanning/google_mlkit_barcode_scanning.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

import '../ai/ai_models.dart';
import '../ai/cloud_ai_service.dart' show FirebaseSetup;
import 'platform_services.dart';

const _tempPrefix = 'ss_tmp_';

PlatformServices createPlatformServices() {
  final mobile = Platform.isAndroid || Platform.isIOS;
  return PlatformServices(
    ocr: mobile ? MlKitOcrEngine() : const UnavailableOcrEngine('OCR needs Android or iOS'),
    languageModel: mobile
        ? NativeOnDeviceLanguageModel()
        : const UnavailableLanguageModel('No on-device model on this platform'),
    library: FileLibraryStorage(),
    visual: mobile ? MlKitVisualDetector() : const UnavailableVisualDetector('needs Android or iOS'),
    platformName: Platform.isAndroid
        ? 'Android'
        : Platform.isIOS
            ? 'iOS'
            : Platform.operatingSystem,
    isWeb: false,
  );
}

Future<void> cleanTemporaryFiles() async {
  try {
    final dir = await getTemporaryDirectory();
    if (!await dir.exists()) return;
    await for (final entity in dir.list()) {
      final name = entity.uri.pathSegments.isEmpty ? '' : entity.uri.pathSegments.last;
      if (entity is File && name.startsWith(_tempPrefix)) {
        await entity.delete();
      }
    }
  } catch (_) {
    // Best effort.
  }
}

/// Google ML Kit text recognition (Latin script). Runs fully on-device.
class MlKitOcrEngine implements OcrEngine {
  TextRecognizer? _recognizer;

  @override
  String get label => 'Google ML Kit text recognition (on-device)';

  @override
  Future<bool> isAvailable() async => Platform.isAndroid || Platform.isIOS;

  @override
  Future<List<OcrToken>> recognize(Uint8List png, {required int pageIndex}) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$_tempPrefix${DateTime.now().microsecondsSinceEpoch}.png');
    await file.writeAsBytes(png, flush: true);
    try {
      _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
      final result = await _recognizer!.processImage(InputImage.fromFilePath(file.path));
      final tokens = <OcrToken>[];
      var line = 0;
      for (final block in result.blocks) {
        for (final l in block.lines) {
          for (final e in l.elements) {
            final r = e.boundingBox;
            tokens.add(OcrToken(
              id: 't_${tokens.length}',
              text: e.text,
              box: TextBox(r.left, r.top, r.right, r.bottom),
              lineIndex: line,
              pageIndex: pageIndex,
            ));
          }
          line++;
        }
      }
      return tokens;
    } finally {
      if (await file.exists()) await file.delete();
    }
  }

  @override
  Future<void> dispose() async {
    await _recognizer?.close();
    _recognizer = null;
  }
}

/// ML Kit face detection and barcode scanning, fully on-device.
class MlKitVisualDetector implements VisualDetector {
  FaceDetector? _faces;
  BarcodeScanner? _codes;

  @override
  String get label => 'Google ML Kit face & barcode detection (on-device)';

  @override
  Future<bool> isAvailable() async => Platform.isAndroid || Platform.isIOS;

  @override
  Future<List<VisualRegion>> detect(Uint8List png) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$_tempPrefix${DateTime.now().microsecondsSinceEpoch}_v.png');
    await file.writeAsBytes(png, flush: true);
    final regions = <VisualRegion>[];
    try {
      final input = InputImage.fromFilePath(file.path);
      _faces ??= FaceDetector(
        options: FaceDetectorOptions(performanceMode: FaceDetectorMode.accurate, minFaceSize: 0.05),
      );
      _codes ??= BarcodeScanner();
      for (final f in await _faces!.processImage(input)) {
        final r = f.boundingBox;
        regions.add(VisualRegion(VisualKind.face, TextBox(r.left, r.top, r.right, r.bottom)));
      }
      for (final c in await _codes!.processImage(input)) {
        final r = c.boundingBox;
        regions.add(VisualRegion(VisualKind.code, TextBox(r.left, r.top, r.right, r.bottom), confidence: 0.97));
      }
      return regions;
    } finally {
      if (await file.exists()) await file.delete();
    }
  }
}

/// Bridge to the native side:
/// * Android: Firebase AI Logic hybrid inference (Gemini Nano on the phone,
///   cloud Gemini behind the same model), see
///   android/app/src/main/kotlin/app/shareless/MainActivity.kt
/// * iOS: reports unavailable (Firebase AI Logic hybrid for Apple platforms
///   needs a newer Xcode than this project builds with).
class NativeOnDeviceLanguageModel extends OnDeviceLanguageModel {
  static const _channel = MethodChannel('shareless/on_device_ai');

  @override
  bool get supportsHybrid => Platform.isAndroid && FirebaseSetup.configured;

  @override
  Future<OnDeviceCapability> capability() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('getCapability', {'cloudModel': FirebaseSetup.model});
      if (raw == null) return const OnDeviceCapability.unavailable('No response from device');
      final available = raw['available'] == true;
      return OnDeviceCapability(
        available: available,
        provider: AiProviderKind.fromId('${raw['provider']}'),
        status: raw['status'] as String?,
        reason: raw['reason'] as String?,
      );
    } on MissingPluginException {
      return const OnDeviceCapability.unavailable('On-device model bridge not present in this build');
    } on PlatformException catch (e) {
      return OnDeviceCapability.unavailable(e.message ?? e.code);
    }
  }

  @override
  Future<String> generate({required String instructions, required String prompt}) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('generate', {
        'instructions': instructions,
        'prompt': prompt,
        'mode': HybridMode.onlyOnDevice.name,
        'cloudModel': FirebaseSetup.model,
      });
      final text = raw?['text'];
      if (text is! String) throw const AiUnavailable('Empty response from on-device model');
      return text;
    } on MissingPluginException {
      throw const AiUnavailable('On-device model bridge not present in this build');
    } on PlatformException catch (e) {
      throw AiUnavailable(e.message ?? e.code);
    }
  }

  @override
  Future<HybridText> generateHybrid({
    required String instructions,
    required String prompt,
    required HybridMode mode,
  }) async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('generate', {
        'instructions': instructions,
        'prompt': prompt,
        'mode': mode.name,
        'cloudModel': FirebaseSetup.model,
      });
      final text = raw?['text'];
      if (text is! String || text.isEmpty) throw const AiUnavailable('Empty response from Firebase AI Logic');
      return HybridText(text, onDevice: raw?['source'] == 'on_device');
    } on MissingPluginException {
      throw const AiUnavailable('Hybrid AI bridge not present in this build');
    } on PlatformException catch (e) {
      throw AiUnavailable(e.message ?? e.code);
    }
  }

  @override
  Future<bool> requestDownload() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('download', {'cloudModel': FirebaseSetup.model});
      return raw?['started'] == true;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}

/// Saves explicitly-kept redacted outputs in the app's private support
/// directory (not the shared gallery, excluded from user-visible storage).
class FileLibraryStorage implements LibraryStorage {
  Future<Directory> _dir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/library');
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  String _safe(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_\-]'), '_');

  @override
  bool get persistent => true;

  @override
  Future<void> put(String id, Uint8List bytes) async {
    final dir = await _dir();
    await File('${dir.path}/${_safe(id)}.bin').writeAsBytes(bytes, flush: true);
  }

  @override
  Future<Uint8List?> get(String id) async {
    final f = File('${(await _dir()).path}/${_safe(id)}.bin');
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  Future<void> delete(String id) async {
    final f = File('${(await _dir()).path}/${_safe(id)}.bin');
    if (await f.exists()) await f.delete();
  }

  @override
  Future<void> clear() async {
    final dir = await _dir();
    if (await dir.exists()) await dir.delete(recursive: true);
  }
}
