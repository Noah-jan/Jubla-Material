package ch.materialverwaltung.jubla_material

import android.content.Intent
import android.nfc.NfcAdapter
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Leitet NFC-Sticker, die die App von aussen öffnen (jublamaterial://item/<id>),
 * an Flutter weiter.
 */
class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var initialUri: String? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        initialUri = uriFrom(intent)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "jubla_material/launch").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeInitialUri" -> {
                        result.success(initialUri)
                        initialUri = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        uriFrom(intent)?.let { channel?.invokeMethod("onUri", it) }
    }

    private fun uriFrom(intent: Intent?): String? {
        if (intent == null) return null
        val action = intent.action
        if (action == NfcAdapter.ACTION_NDEF_DISCOVERED || action == Intent.ACTION_VIEW) {
            val data = intent.data ?: return null
            if (data.scheme == "jublamaterial") return data.toString()
        }
        return null
    }
}
