package ai.safeshare.safeshare_ai

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        OnDeviceAiChannel.register(flutterEngine)
    }
}

/**
 * Bridge for on-device inference (`safeshare/on_device_ai`).
 *
 * Gemini Nano on Android is provided by AICore through the ML Kit GenAI
 * Prompt API / Firebase AI Logic hybrid SDK. That integration must be
 * validated on supported hardware (PRD §7 "Native compatibility") before it is
 * enabled, so this build reports the model as unavailable and the app runs in
 * deterministic local mode. It never substitutes cloud processing.
 */
object OnDeviceAiChannel {
    private const val CHANNEL = "safeshare/on_device_ai"

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCapability" -> result.success(
                    mapOf(
                        "available" to false,
                        "provider" to "android_gemini_nano",
                        "status" to "not_integrated",
                        "reason" to "Gemini Nano bridge is not enabled in this build",
                    ),
                )
                "generate" -> result.error(
                    "unavailable",
                    "Gemini Nano bridge is not enabled in this build",
                    null,
                )
                else -> result.notImplemented()
            }
        }
    }
}
