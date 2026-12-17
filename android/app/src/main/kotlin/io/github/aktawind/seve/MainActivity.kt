package io.github.aktawind.seve

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.UUID

/**
 * Reçoit les photos partagées depuis une autre application (Galerie, Photos…) :
 * « Partager » → Sève. Les images sont copiées dans le cache de l'application, puis leurs
 * chemins sont transmis à Flutter, qui propose de choisir la plante.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var dartReady = false
    private var pending: Map<String, Any>? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    // Flutter est prêt : on lui donne le partage reçu au lancement, s'il y en a un
                    "ready" -> {
                        dartReady = true
                        result.success(pending)
                        pending = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Lancée par un partage : une fois les photos ajoutées, on revient à la galerie
        handleShare(intent, closeWhenDone = true)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        handleShare(intent, closeWhenDone = false)
    }

    private fun handleShare(intent: Intent?, closeWhenDone: Boolean) {
        if (intent == null || intent.getBooleanExtra(HANDLED, false)) return
        val uris: List<Uri> = when (intent.action) {
            Intent.ACTION_SEND -> listOfNotNull(streamExtra(intent))
            Intent.ACTION_SEND_MULTIPLE -> streamListExtra(intent)
            else -> return
        }
        intent.putExtra(HANDLED, true) // Pas de second traitement (ex : rotation de l'écran)

        val dir = File(cacheDir, "shared").apply { mkdirs() }
        // Copie hors du fil principal : des photos lourdes ne doivent pas figer l'écran
        Thread {
            val paths = uris.mapNotNull { copy(it, dir) }
            mainHandler.post {
                deliver(mapOf("paths" to paths, "closeWhenDone" to closeWhenDone, "received" to uris.size))
            }
        }.start()
    }

    private fun deliver(share: Map<String, Any>) {
        if (dartReady) channel?.invokeMethod("shared", share) else pending = share
    }

    private fun copy(uri: Uri, dir: File): String? {
        return try {
            val extension = when (contentResolver.getType(uri)) {
                "image/png" -> "png"
                "image/webp" -> "webp"
                "image/heic", "image/heif" -> "heic"
                else -> "jpg"
            }
            val file = File(dir, "${UUID.randomUUID()}.$extension")
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { source -> file.outputStream().use { source.copyTo(it) } }
            file.absolutePath
        } catch (e: Exception) {
            null
        }
    }

    @Suppress("DEPRECATION")
    private fun streamExtra(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= 33) intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else intent.getParcelableExtra(Intent.EXTRA_STREAM)

    @Suppress("DEPRECATION")
    private fun streamListExtra(intent: Intent): List<Uri> =
        (if (Build.VERSION.SDK_INT >= 33) intent.getParcelableArrayListExtra(Intent.EXTRA_STREAM, Uri::class.java)
        else intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)) ?: emptyList()

    companion object {
        private const val CHANNEL = "io.github.aktawind.seve/share"
        private const val HANDLED = "io.github.aktawind.seve.SHARE_HANDLED"
    }
}
