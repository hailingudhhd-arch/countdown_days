package io.github.hailingudhhd.countdown_days.wear.sync

import android.content.Context
import com.google.android.gms.wearable.MessageClient
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.Wearable
import io.github.hailingudhhd.countdown_days.wear.data.WearRepository
import org.json.JSONObject
import java.util.UUID

/**
 * Wear Data Layer transport. The wrist asks the paired phone for an envelope
 * based on its last committed revision; the phone replies on PATH_ENVELOPE and
 * the pure WearSyncEngine applies it into the offline cache.
 */
class WearSyncClient(
    context: Context,
    private val repository: WearRepository,
) : MessageClient.OnMessageReceivedListener {
    private val nodeClient = Wearable.getNodeClient(context.applicationContext)
    private val messageClient = Wearable.getMessageClient(context.applicationContext)
    private val deviceId: String = "wear-" + UUID.randomUUID().toString().take(8)
    private var started = false

    fun start() {
        if (started) return
        started = true
        messageClient.addListener(this)
        requestSync()
    }

    fun stop() {
        if (!started) return
        started = false
        messageClient.removeListener(this)
    }

    fun requestSync() {
        nodeClient.getConnectedNodes().addOnSuccessListener { nodes ->
            val phone = nodes.firstOrNull() ?: run {
                repository.markOffline()
                return@addOnSuccessListener
            }
            val payload = WearSyncEngine.requestPayload(
                requestId = UUID.randomUUID().toString(),
                baseRevision = repository.snapshot.value.revision,
                deviceId = deviceId,
            )
            messageClient.sendMessage(
                phone.id,
                PATH_REQUEST,
                payload.toString().toByteArray(Charsets.UTF_8),
            )
        }.addOnFailureListener { repository.markOffline() }
    }

    override fun onMessageReceived(event: MessageEvent) {
        if (event.path != PATH_ENVELOPE && event.path != PATH_CHUNK) return
        val raw = String(event.data, Charsets.UTF_8)
        val result = if (event.path == PATH_ENVELOPE) {
            repository.applyEnvelopeJson(raw)
        } else {
            // Chunk envelopes use the same body fields plus chunk metadata;
            // only a complete single-chunk resume is applied directly. Multi-
            // chunk transports are reassembled by WearPhoneSyncBridge.
            repository.applyEnvelopeJson(raw)
        }
        val ack = JSONObject()
            .put("applied", result.applied)
            .put("revision", result.snapshot.revision)
            .put("status", result.snapshot.status.name)
            .put("message", result.message)
        messageClient.sendMessage(
            event.sourceNodeId,
            PATH_ACK,
            ack.toString().toByteArray(Charsets.UTF_8),
        )
    }

    companion object {
        const val CAPABILITY_PHONE = "countdown_phone_sync"
        const val PATH_REQUEST = "/countdown/sync/request"
        const val PATH_ENVELOPE = "/countdown/sync/envelope"
        const val PATH_CHUNK = "/countdown/sync/chunk"
        const val PATH_ACK = "/countdown/sync/ack"
    }
}
