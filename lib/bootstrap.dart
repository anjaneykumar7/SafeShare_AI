import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:privacy_guard/privacy_guard.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app/app.dart';
import 'app/dependencies.dart';
import 'core/ai/cloud_ai_service.dart';
import 'core/platform/platform_services.dart';

Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Never log document content: keep framework error output generic in release.
  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  final prefs = await SharedPreferences.getInstance();
  final platform = PlatformServices.create();
  unawaited(PlatformServices.cleanTemporaryFiles());

  try {
    await pdfrxFlutterInitialize();
  } catch (e) {
    debugPrint('pdfrx init failed: $e');
  }

  // Cloud AI is optional. Without Firebase configuration the app runs fully
  // local and reports cloud as "not configured".
  final cloud = CloudAiService(PrivacyGuard());
  await cloud.initialize();
  final model = platform.languageModel;
  if (cloud.ready && model.supportsHybrid) {
    // Android: approved, blacked-out text goes through the Firebase AI Logic
    // hybrid SDK (PREFER_IN_CLOUD) so it still gets an answer offline.
    cloud.hybrid = (instructions, prompt) async {
      final r = await model.generateHybrid(
          instructions: instructions, prompt: prompt, mode: HybridMode.preferInCloud);
      return (text: r.text, onDevice: r.onDevice);
    };
  }

  final services = AppServices.create(prefs: prefs, platform: platform, cloud: cloud);
  unawaited(services.ai.refresh());

  runApp(AppScope(services: services, child: const ShareLessApp()));
}
