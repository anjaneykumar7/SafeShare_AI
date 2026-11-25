import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:mocktail/mocktail.dart';
import 'package:privacy_guard/privacy_guard.dart';
import 'package:safeshare_ai/app/dependencies.dart';
import 'package:safeshare_ai/core/ai/cloud_ai_service.dart';
import 'package:safeshare_ai/core/platform/platform_services.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockConnectivity extends Mock implements Connectivity {}

/// Platform services with no OCR and no on-device model (deterministic mode).
PlatformServices fakePlatform() => PlatformServices(
      ocr: const UnavailableOcrEngine('test'),
      languageModel: const UnavailableLanguageModel('No model in tests'),
      library: MemoryLibraryStorage(),
      platformName: 'Test',
      isWeb: false,
    );

Future<AppServices> testServices({Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final sp = await SharedPreferences.getInstance();
  final connectivity = MockConnectivity();
  when(() => connectivity.onConnectivityChanged).thenAnswer((_) => const Stream.empty());
  when(() => connectivity.checkConnectivity()).thenAnswer((_) async => [ConnectivityResult.wifi]);
  return AppServices.createForTest(
    prefs: sp,
    platform: fakePlatform(),
    cloud: CloudAiService(PrivacyGuard()),
    connectivity: connectivity,
  );
}
