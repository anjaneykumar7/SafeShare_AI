package app.shareless

import com.google.mlkit.genai.common.DownloadStatus
import com.google.mlkit.genai.common.FeatureStatus
import com.google.mlkit.genai.prompt.Generation
import com.google.mlkit.genai.prompt.GenerativeModel
import com.google.mlkit.genai.prompt.TextPart
import com.google.mlkit.genai.prompt.generateContentRequest
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        OnDeviceAiChannel.register(flutterEngine)
    }

    override fun onDestroy() {
        OnDeviceAiChannel.release()
        super.onDestroy()
    }
}

/**
 * Bridge for on-device inference (`shareless/on_device_ai`) using Gemini Nano
 * through Android AICore (ML Kit GenAI Prompt API).
 *
 * Methods:
 *  - `getCapability` -> {available, provider, status, reason}
 *  - `download`      -> starts the model download when status is "downloadable"
 *  - `generate`      -> {text, provider}; input never leaves the device
 *
 * On devices without AICore / Gemini Nano support it reports "unavailable",
 * and the app stays in deterministic local mode. It never falls back to the
 * cloud.
 */
object OnDeviceAiChannel {
    private const val CHANNEL = "shareless/on_device_ai"
    private const val PROVIDER = "android_gemini_nano"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var model: GenerativeModel? = null
    private var downloadJob: Job? = null
    private var lastDownloadError: String? = null

    private fun client(): GenerativeModel = model ?: Generation.getClient().also { model = it }

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            when (call.method) {
                "getCapability" -> scope.launch { result.success(capability()) }
                "download" -> scope.launch { result.success(startDownload()) }
                "generate" -> {
                    val instructions = call.argument<String>("instructions").orEmpty()
                    val prompt = call.argument<String>("prompt")
                    if (prompt.isNullOrEmpty()) {
                        result.error("bad_args", "prompt is required", null)
                    } else {
                        scope.launch { generate(instructions, prompt, result) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun release() {
        downloadJob?.cancel()
        try {
            model?.close()
        } catch (_: Throwable) {
        }
        model = null
    }

    private fun unavailable(status: String, reason: String) = mapOf(
        "available" to false,
        "provider" to PROVIDER,
        "status" to status,
        "reason" to reason,
    )

    private suspend fun capability(): Map<String, Any?> {
        return try {
            when (client().checkStatus()) {
                FeatureStatus.AVAILABLE -> mapOf(
                    "available" to true,
                    "provider" to PROVIDER,
                    "status" to "available",
                )
                FeatureStatus.DOWNLOADABLE -> unavailable(
                    "downloadable",
                    lastDownloadError?.let { "Gemini Nano download failed: $it" }
                        ?: "Gemini Nano is supported but not downloaded yet",
                )
                FeatureStatus.DOWNLOADING -> unavailable("downloading", "Gemini Nano is downloading")
                else -> unavailable(
                    "unavailable",
                    "Gemini Nano is not supported on this device (needs Android AICore on a supported phone)",
                )
            }
        } catch (e: Throwable) {
            unavailable("unavailable", "AICore is not available on this device (${e.message ?: e.javaClass.simpleName})")
        }
    }

    /** Starts the download in the background; progress is visible via `getCapability`. */
    private suspend fun startDownload(): Map<String, Any?> {
        if (downloadJob?.isActive == true) return mapOf("started" to true, "status" to "downloading")
        val status = try {
            client().checkStatus()
        } catch (e: Throwable) {
            return mapOf("started" to false, "reason" to (e.message ?: "AICore unavailable"))
        }
        if (status == FeatureStatus.AVAILABLE) return mapOf("started" to false, "status" to "available")
        if (status != FeatureStatus.DOWNLOADABLE && status != FeatureStatus.DOWNLOADING) {
            return mapOf("started" to false, "status" to "unavailable", "reason" to "Gemini Nano is not supported on this device")
        }
        lastDownloadError = null
        downloadJob = scope.launch {
            try {
                client().download().collect { s ->
                    if (s is DownloadStatus.DownloadFailed) lastDownloadError = s.e.message
                }
            } catch (e: Throwable) {
                lastDownloadError = e.message ?: e.javaClass.simpleName
            }
        }
        return mapOf("started" to true, "status" to "downloading")
    }

    private suspend fun generate(instructions: String, prompt: String, result: MethodChannel.Result) {
        try {
            if (client().checkStatus() != FeatureStatus.AVAILABLE) {
                result.error("unavailable", "Gemini Nano is not available on this device", null)
                return
            }
            val text = if (instructions.isBlank()) prompt else "$instructions\n\n$prompt"
            val response = client().generateContent(
                generateContentRequest(TextPart(text)) {
                    temperature = 0.2f
                    maxOutputTokens = 768
                },
            )
            val output = response.candidates.firstOrNull()?.text.orEmpty()
            result.success(mapOf("text" to output, "provider" to PROVIDER))
        } catch (e: Throwable) {
            result.error("generation_failed", e.message ?: e.javaClass.simpleName, null)
        }
    }
}
