package app.shareless

import android.app.Activity
import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.OpenableColumns
import android.webkit.MimeTypeMap
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * Bridge (`shareless/share_intent`) for the Android share sheet: another app
 * (WhatsApp, Gallery, Files…) sends an image, PDF or text to ShareLess, and
 * the user reviews and blacks it out before sending it on.
 *
 * The shared file is read on the phone only, from a `content://` URI the
 * sending app granted, and handed to Dart in memory. Nothing is copied to
 * storage or uploaded.
 *
 * Dart calls `takePending` at start and whenever this side calls
 * `shareAvailable`; it gets one of
 *  - {name, mime, bytes}  a shared file (max 20 MB)
 *  - {text, name?}        shared plain text
 *  - {error}              something that could not be read
 *  - null                 nothing was shared
 */
class ShareIntentChannel(private val activity: Activity) {
    private var channel: MethodChannel? = null
    private var pending: Intent? = null
    private val io: ExecutorService = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(engine: FlutterEngine) {
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "takePending" -> {
                        val intent = pending
                        pending = null
                        if (intent == null) {
                            result.success(null)
                        } else {
                            io.execute {
                                val share = read(intent)
                                main.post { result.success(share) }
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Keeps a share intent for Dart; [notify] tells a running Dart side to take it. */
    fun offer(intent: Intent?, notify: Boolean) {
        if (intent == null || intent.action != Intent.ACTION_SEND) return
        // Reopened from Recents: the share was already handled.
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return
        pending = intent
        if (notify) channel?.invokeMethod("shareAvailable", null)
    }

    fun release() {
        channel?.setMethodCallHandler(null)
        channel = null
        pending = null
        io.shutdown()
    }

    private fun read(intent: Intent): Map<String, Any?> = try {
        val uri = streamOf(intent)
        if (uri != null) {
            readStream(uri, intent.type)
        } else {
            val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
            if (text.isNullOrBlank()) {
                mapOf("error" to "There was nothing to open in what was shared.")
            } else {
                mapOf("text" to text, "name" to intent.getStringExtra(Intent.EXTRA_SUBJECT))
            }
        }
    } catch (e: SecurityException) {
        mapOf("error" to "ShareLess was not allowed to read the shared file.")
    } catch (e: Exception) {
        mapOf("error" to "Could not read the shared file (${e.javaClass.simpleName}).")
    }

    @Suppress("DEPRECATION")
    private fun streamOf(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        }

    private fun readStream(uri: Uri, type: String?): Map<String, Any?> {
        // Only files another app granted us; never file:// paths, which could
        // point at ShareLess's own private storage.
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) {
            return mapOf("error" to "ShareLess can only open files shared by another app.")
        }
        val resolver = activity.contentResolver
        var name: String? = null
        var size = -1L
        resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME, OpenableColumns.SIZE), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val n = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                if (n >= 0 && !c.isNull(n)) name = c.getString(n)
                val s = c.getColumnIndex(OpenableColumns.SIZE)
                if (s >= 0 && !c.isNull(s)) size = c.getLong(s)
            }
        }
        if (size > MAX_BYTES) return TOO_BIG
        val mime = resolver.getType(uri) ?: type
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val out = ByteArrayOutputStream()
            val buf = ByteArray(64 * 1024)
            var total = 0L
            while (true) {
                val r = input.read(buf)
                if (r < 0) break
                total += r
                if (total > MAX_BYTES) return TOO_BIG
                out.write(buf, 0, r)
            }
            out.toByteArray()
        } ?: return mapOf("error" to "Could not open the shared file.")
        return mapOf("name" to withExtension(name?.takeIf { it.isNotBlank() } ?: "Shared file", mime), "mime" to mime, "bytes" to bytes)
    }

    private fun withExtension(name: String, mime: String?): String {
        if (name.substringAfterLast('/').contains('.')) return name
        val ext = mime?.let { MimeTypeMap.getSingleton().getExtensionFromMimeType(it) } ?: return name
        return "$name.$ext"
    }

    private companion object {
        const val CHANNEL = "shareless/share_intent"
        const val MAX_BYTES = 20L * 1024 * 1024
        val TOO_BIG = mapOf("error" to "Shared files must be 20 MB or smaller.")
    }
}
