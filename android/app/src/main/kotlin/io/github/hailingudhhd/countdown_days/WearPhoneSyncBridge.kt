package io.github.hailingudhhd.countdown_days

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.google.android.gms.wearable.MessageClient
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.Wearable
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject

/**
 * Bridges the phone Flutter engine with the standalone Wear OS app through the
 * Wearable Data Layer. The watch asks for a sync envelope; the Dart binding
 * builds a contract-v2 envelope for the watch's base revision. If the engine
 * is not ready yet, the most recently saved envelope is replayed.
 */
class WearPhoneSyncBridge(
    context: Context,
    messenger: BinaryMessenger,
) : MessageClient.OnMessageReceivedListener {
    private companion object {
        const val CHANNEL = "countdown_days/wear_sync"
        const val PATH_REQUEST = "/countdown/sync/request"
        const val PATH_ENVELOPE = "/countdown/sync/envelope"
        const val PATH_ACK = "/countdown/sync/ack"
    }

    private val appContext = context.applicationContext
    private val messageClient = Wearable.getMessageClient(appContext)
    private val channel = MethodChannel(messenger, CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())

    @Volatile
    private var latestSnapshot: String? = null

    fun start() {
        messageClient.addListener(this)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "updateSnapshot" -> {
                    val raw = call.argument<String>("envelopeJson")
                    if (raw.isNullOrBlank()) {
                        result.error("invalid_snapshot", "envelopeJson is required", null)
                    } else {
                        latestSnapshot = raw
                        result.success(true)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    fun stop() {
        messageClient.removeListener(this)
        channel.setMethodCallHandler(null)
    }

    override fun onMessageReceived(event: MessageEvent) {
        if (event.path == PATH_ACK || event.path != PATH_REQUEST) {
            return
        }
        val request = runCatching { JSONObject(String(event.data, Charsets.UTF_8)) }.getOrNull()
            ?: return
        val requestId = request.optString("requestId")
        val baseRevision = request.optLong("baseRevision", 0L)
        val deviceId = request.optString("deviceId")
        if (requestId.isBlank()) {
            return
        }
        deliverToMain {
            channel.invokeMethod(
                "buildWearEnvelope",
                mapOf(
                    "requestId" to requestId,
                    "baseRevision" to baseRevision,
                    "deviceId" to deviceId,
                ),
                object : MethodChannel.Result {
                    override fun success(result: Any?) {
                        val envelope = result as? String
                        if (!envelope.isNullOrBlank()) {
                            latestSnapshot = envelope
                            sendEnvelope(event.sourceNodeId, envelope)
                        } else {
                            latestSnapshot?.let { sendEnvelope(event.sourceNodeId, it) }
                        }
                    }

                    override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {
                        latestSnapshot?.let { sendEnvelope(event.sourceNodeId, it) }
                    }

                    override fun notImplemented() {
                        latestSnapshot?.let { sendEnvelope(event.sourceNodeId, it) }
                    }
                },
            )
        }
    }

    private fun sendEnvelope(nodeId: String, envelopeJson: String) {
        messageClient.sendMessage(
            nodeId,
            PATH_ENVELOPE,
            envelopeJson.toByteArray(Charsets.UTF_8),
        )
    }

    private fun deliverToMain(block: () -> Unit) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            block()
        } else {
            mainHandler.post(block)
        }
    }
}
