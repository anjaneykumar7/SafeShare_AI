package app.shareless

import android.content.Intent
import com.google.firebase.Firebase
import com.google.firebase.ai.DownloadStatus
import com.google.firebase.ai.GenerativeModel
import com.google.firebase.ai.InferenceMode
import com.google.firebase.ai.InferenceSource
import com.google.firebase.ai.OnDeviceConfig
import com.google.firebase.ai.OnDeviceExtension
import com.google.firebase.ai.OnDeviceModelOption
import com.google.firebase.ai.OnDeviceModelStatus
import com.google.firebase.ai.ai
import com.google.firebase.ai.type.FirebaseAIOnDeviceNotAvailableException
import com.google.firebase.ai.type.GenerativeBackend
import com.google.firebase.ai.type.PublicPreviewAPI
import com.google.firebase.ai.type.generationConfig
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

class MainActivity : FlutterActivity() {
    private var share: ShareIntentChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        HybridAiChannel.register(flutterEngine)
        share = ShareIntentChannel(this).also {
            it.register(flutterEngine)
            it.offer(intent, notify = false)
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        share?.offer(intent, notify = true)
    }

    override fun onDestroy() {
        HybridAiChannel.release()
        share?.release()
        share = null
        super.onDestroy()
    }
}

/**
 * Bridge (`shareless/on_device_ai`) to Firebase AI Logic hybrid inference:
 * Gemini Nano on the phone through the Firebase AI Logic on-device SDK
 * (`firebase-ai-ondevice`), and a cloud Gemini model through the same
 * `GenerativeModel`. Every request goes through Firebase AI Logic; nothing
 * calls a model API directly.
 *
 * The Dart side picks the inference mode per feature:
 *  - `onlyOnDevice`  original (unredacted) content and anything without the
 *                    user's consent. Never leaves the phone.
 *  - `preferInCloud` blacked-out text the user approved for the cloud; falls
 *                    back to Gemini Nano when the phone is offline.
 *  - `preferOnDevice` / `onlyInCloud` are accepted for completeness.
 *
 * Methods:
 *  - `getCapability` -> {available, provider, status, reason, model}
 *  - `download`      -> starts the Gemini Nano download when "downloadable"
 *  - `generate`      -> {text, provider, source: on_device | in_cloud}
 *
 * The default Firebase app is created by Dart (`Firebase.initializeApp`)
 * before any call; without it every method reports "unavailable".
 */
@OptIn(PublicPreviewAPI::class)
object HybridAiChannel {
    private const val CHANNEL = "shareless/on_device_ai"
    private const val PROVIDER = "android_gemini_nano"
    private const val DEFAULT_CLOUD_MODEL = "gemini-3.5-flash-lite"

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private var cloudModel = DEFAULT_CLOUD_MODEL

    /** The on-device model category in use: Gemini Nano 4 (preview) when the phone has it, else stable. */
    private var option: OnDeviceModelOption = OnDeviceModelOption.STABLE
    private var downloadJob: Job? = null
    private var lastDownloadError: String? = null

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).setMethodCallHandler { call, result ->
            call.argument<String>("cloudModel")?.takeIf { it.isNotBlank() }?.let { cloudModel = it }
            when (call.method) {
                "getCapability" -> scope.launch { result.success(capability()) }
                "download" -> scope.launch { result.success(startDownload()) }
                "generate" -> {
                    val instructions = call.argument<String>("instructions").orEmpty()
                    val prompt = call.argument<String>("prompt")
                    val mode = modeOf(call.argument<String>("mode"))
                    if (prompt.isNullOrEmpty()) {
                        result.error("bad_args", "prompt is required", null)
                    } else {
                        scope.launch { generate(instructions, prompt, mode, result) }
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun release() {
        downloadJob?.cancel()
    }

    private fun modeOf(name: String?): InferenceMode = when (name) {
        "preferOnDevice" -> InferenceMode.PREFER_ON_DEVICE
        "preferInCloud" -> InferenceMode.PREFER_IN_CLOUD
        "onlyInCloud" -> InferenceMode.ONLY_IN_CLOUD
        else -> InferenceMode.ONLY_ON_DEVICE
    }

    /** One `GenerativeModel` per inference mode, as Firebase AI Logic recommends. */
    private fun model(mode: InferenceMode, opt: OnDeviceModelOption = option): GenerativeModel =
        Firebase.ai(backend = GenerativeBackend.googleAI(), useLimitedUseAppCheckTokens = true).generativeModel(
            modelName = cloudModel,
            generationConfig = generationConfig {
                temperature = 0.2f
                maxOutputTokens = 1024
            },
            onDeviceConfig = OnDeviceConfig(mode = mode, modelOption = opt),
        )

    private fun extension(opt: OnDeviceModelOption): OnDeviceExtension =
        model(InferenceMode.PREFER_ON_DEVICE, opt).onDeviceExtension
            ?: throw IllegalStateException("The Firebase AI Logic SDK has no on-device extension")

    private fun label(opt: OnDeviceModelOption) =
        if (opt == OnDeviceModelOption.PREVIEW) "Gemini Nano 4 (preview)" else "Gemini Nano"

    private fun unavailable(status: String, reason: String) = mapOf(
        "available" to false,
        "provider" to PROVIDER,
        "status" to status,
        "reason" to reason,
    )

    /**
     * Picks the best on-device category the phone offers. A model that is ready
     * now wins; Gemini Nano 4 (preview, needs the AICore developer preview) is
     * preferred over the stable model at the same readiness.
     */
    private suspend fun choose(): Pair<OnDeviceModelOption, OnDeviceModelStatus>? {
        val found = mutableListOf<Pair<OnDeviceModelOption, OnDeviceModelStatus>>()
        for (opt in listOf(OnDeviceModelOption.PREVIEW, OnDeviceModelOption.STABLE)) {
            val status = try {
                extension(opt).checkStatus()
            } catch (e: IllegalStateException) {
                throw e
            } catch (e: Exception) {
                continue
            }
            if (status != OnDeviceModelStatus.UNAVAILABLE) found += opt to status
        }
        return found.firstOrNull { it.second == OnDeviceModelStatus.AVAILABLE }
            ?: found.firstOrNull { it.second == OnDeviceModelStatus.DOWNLOADING }
            ?: found.firstOrNull()
    }

    private suspend fun capability(): Map<String, Any?> {
        return try {
            val (opt, status) = choose()
                ?: return unavailable(
                    "unavailable",
                    "Gemini Nano is not supported on this phone; Firebase AI Logic will use the cloud only with your consent",
                )
            option = opt
            when (status) {
                OnDeviceModelStatus.AVAILABLE -> mapOf(
                    "available" to true,
                    "provider" to PROVIDER,
                    "status" to "available",
                    "model" to label(opt),
                )
                OnDeviceModelStatus.DOWNLOADING -> unavailable("downloading", "${label(opt)} is downloading")
                else -> unavailable(
                    "downloadable",
                    lastDownloadError?.let { "${label(opt)} download failed: $it" }
                        ?: "${label(opt)} is supported but not downloaded yet",
                )
            }
        } catch (e: IllegalStateException) {
            unavailable("unavailable", "Firebase AI Logic is not set up in this build")
        } catch (e: Exception) {
            unavailable("unavailable", "On-device AI is not available (${e.message ?: e.javaClass.simpleName})")
        }
    }

    /** Starts the download in the background; progress is visible via `getCapability`. */
    private suspend fun startDownload(): Map<String, Any?> {
        if (downloadJob?.isActive == true) return mapOf("started" to true, "status" to "downloading")
        val chosen = try {
            choose()
        } catch (e: Exception) {
            return mapOf("started" to false, "reason" to (e.message ?: "Firebase AI Logic is not set up"))
        } ?: return mapOf("started" to false, "status" to "unavailable", "reason" to "Gemini Nano is not supported on this phone")
        val (opt, status) = chosen
        option = opt
        if (status == OnDeviceModelStatus.AVAILABLE) return mapOf("started" to false, "status" to "available")
        lastDownloadError = null
        downloadJob = scope.launch {
            try {
                extension(opt).download().collect { s ->
                    if (s is DownloadStatus.DownloadFailed) lastDownloadError = s.exception.message
                }
            } catch (e: CancellationException) {
                throw e
            } catch (e: Exception) {
                lastDownloadError = e.message ?: e.javaClass.simpleName
            }
        }
        return mapOf("started" to true, "status" to "downloading")
    }

    private suspend fun generate(
        instructions: String,
        prompt: String,
        mode: InferenceMode,
        result: MethodChannel.Result,
    ) {
        try {
            val text = if (instructions.isBlank()) prompt else "$instructions\n\n$prompt"
            val response = model(mode).generateContent(text)
            val source = if (response.inferenceSource == InferenceSource.ON_DEVICE) "on_device" else "in_cloud"
            result.success(mapOf("text" to response.text.orEmpty(), "provider" to PROVIDER, "source" to source))
        } catch (e: CancellationException) {
            throw e
        } catch (e: FirebaseAIOnDeviceNotAvailableException) {
            result.error("unavailable", e.message ?: "Gemini Nano is not available on this phone", null)
        } catch (e: IllegalStateException) {
            result.error("unavailable", "Firebase AI Logic is not set up in this build", null)
        } catch (e: Exception) {
            result.error("generation_failed", e.message ?: e.javaClass.simpleName, null)
        }
    }
}
