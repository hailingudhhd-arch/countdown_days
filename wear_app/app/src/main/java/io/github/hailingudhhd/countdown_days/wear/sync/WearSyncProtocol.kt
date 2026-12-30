package io.github.hailingudhhd.countdown_days.wear.sync

import io.github.hailingudhhd.countdown_days.wear.model.WearConflict
import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearEventRevision
import io.github.hailingudhhd.countdown_days.wear.model.WearPendingOp
import io.github.hailingudhhd.countdown_days.wear.model.WearResourceRef
import io.github.hailingudhhd.countdown_days.wear.model.WearTombstone
import org.json.JSONArray
import org.json.JSONObject
import java.security.MessageDigest

/**
 * Canonical JSON writer matching shared_contracts canonicalization:
 * recursive key sort, compact separators, UTF-8, raw (non-ASCII-escaped)
 * Unicode, and lowercase hex SHA-256.
 */
object WearCanonicalJson {
    fun encode(value: Any?): String = StringBuilder().also { append(it, value) }.toString()

    fun sha256(value: Any?): String {
        val bytes = MessageDigest.getInstance("SHA-256")
            .digest(encode(value).toByteArray(Charsets.UTF_8))
        return bytes.joinToString("") { "%02x".format(it) }
    }

    private fun append(out: StringBuilder, value: Any?) {
        when (value) {
            null -> out.append("null")
            is String -> appendString(out, value)
            is Boolean -> out.append(if (value) "true" else "false")
            is Int, is Long, is Short, is Byte -> out.append(value.toString())
            is Float, is Double -> out.append(value.toString())
            is JSONObject -> {
                val keys = value.keys().asSequence().toList().sorted()
                out.append('{')
                keys.forEachIndexed { index, key ->
                    if (index > 0) out.append(',')
                    appendString(out, key)
                    out.append(':')
                    append(out, value.opt(key))
                }
                out.append('}')
            }
            is Map<*, *> -> {
                val entries = value.entries
                    .map { it.key.toString() to it.value }
                    .sortedBy { it.first }
                out.append('{')
                entries.forEachIndexed { index, (key, item) ->
                    if (index > 0) out.append(',')
                    appendString(out, key)
                    out.append(':')
                    append(out, item)
                }
                out.append('}')
            }
            is JSONArray -> {
                out.append('[')
                for (i in 0 until value.length()) {
                    if (i > 0) out.append(',')
                    append(out, value.opt(i))
                }
                out.append(']')
            }
            is Iterable<*> -> {
                out.append('[')
                value.forEachIndexed { index, item ->
                    if (index > 0) out.append(',')
                    append(out, item)
                }
                out.append(']')
            }
            else -> appendString(out, value.toString())
        }
    }

    private fun appendString(out: StringBuilder, value: String) {
        out.append('"')
        for (ch in value) {
            when (ch) {
                '"' -> out.append("\\\"")
                '\\' -> out.append("\\\\")
                '\b' -> out.append("\\b")
                '\u000C' -> out.append("\\f")
                '\n' -> out.append("\\n")
                '\r' -> out.append("\\r")
                '\t' -> out.append("\\t")
                else -> if (ch.code < 0x20) {
                    out.append("\\u%04x".format(ch.code))
                } else {
                    out.append(ch)
                }
            }
        }
        out.append('"')
    }
}

data class WearSyncEnvelope(
    val schemaVersion: Int,
    val sourcePlatform: String,
    val deviceId: String,
    val baseRevision: Int,
    val revision: Int,
    val generatedAt: String,
    val fullSnapshot: Boolean,
    val events: List<WearEvent>,
    val deletedEventIds: List<String>,
    val pendingOps: List<WearPendingOp>,
    val conflicts: List<WearConflict>,
    val resources: List<WearResourceRef>,
    val transferId: String,
    val chunkIndex: Int,
    val chunkCount: Int,
    val eventRevisions: Map<String, WearEventRevision> = emptyMap(),
    val tombstones: List<WearTombstone> = emptyList(),
    val payloadSha256: String,
) {
    fun upcastToCurrent(): WearSyncEnvelope {
        if (schemaVersion == 2) return this
        return copy(schemaVersion = 2).withComputedDigest()
    }

    fun withComputedDigest(): WearSyncEnvelope =
        copy(payloadSha256 = computePayloadSha256())

    fun digestPayload(): Map<String, Any?> = linkedMapOf<String, Any?>(
        "schemaVersion" to schemaVersion,
        "sourcePlatform" to sourcePlatform,
        "baseRevision" to baseRevision,
        "revision" to revision,
        "events" to events.map { it.toJson() },
        "deletedEventIds" to deletedEventIds,
        "pendingOps" to pendingOps.map { it.toJson() },
        "conflicts" to conflicts.map { it.toJson() },
        "resources" to resources.map { it.toJson() },
    ).also { payload ->
        if (schemaVersion >= 2) {
            payload["eventRevisions"] = eventRevisions.toSortedMap()
                .mapValues { it.value.toJson() }
            payload["tombstones"] = tombstones.map { it.toJson() }
        }
    }

    fun computePayloadSha256(): String = WearCanonicalJson.sha256(digestPayload())

    fun toJson(): JSONObject {
        val json = JSONObject()
            .put("format", FORMAT)
            .put("protocolVersion", PROTOCOL_VERSION)
            .put("schemaVersion", schemaVersion)
            .put("sourcePlatform", sourcePlatform)
            .put("deviceId", deviceId)
            .put("baseRevision", baseRevision)
            .put("revision", revision)
            .put("generatedAt", generatedAt)
            .put("fullSnapshot", fullSnapshot)
            .put("events", JSONArray().apply { events.forEach { put(it.toJson()) } })
            .put("deletedEventIds", JSONArray(deletedEventIds))
            .put("pendingOps", JSONArray().apply { pendingOps.forEach { put(it.toJson()) } })
            .put("conflicts", JSONArray().apply { conflicts.forEach { put(it.toJson()) } })
            .put("resources", JSONArray().apply { resources.forEach { put(it.toJson()) } })
            .put("eventRevisions", JSONObject().apply {
                eventRevisions.toSortedMap().forEach { (id, metadata) ->
                    put(id, metadata.toJson())
                }
            })
            .put("tombstones", JSONArray().apply { tombstones.forEach { put(it.toJson()) } })
            .put("transferId", transferId)
            .put("chunkIndex", chunkIndex)
            .put("chunkCount", chunkCount)
            .put("payloadSha256", payloadSha256)
        return json
    }

    companion object {
        const val FORMAT = "countdown-days-sync-envelope"
        const val PROTOCOL_VERSION = 2
        val SOURCE_PLATFORMS = setOf(
            "android", "ios", "windows", "linux", "macos", "harmonyos", "wearos",
        )
        private val SHA256 = Regex("^[0-9a-f]{64}$")

        fun create(
            sourcePlatform: String = "wearos",
            deviceId: String,
            baseRevision: Int,
            revision: Int,
            generatedAt: String,
            fullSnapshot: Boolean = false,
            events: List<WearEvent> = emptyList(),
            deletedEventIds: List<String> = emptyList(),
            pendingOps: List<WearPendingOp> = emptyList(),
            conflicts: List<WearConflict> = emptyList(),
            resources: List<WearResourceRef> = emptyList(),
            eventRevisions: Map<String, WearEventRevision> = emptyMap(),
            tombstones: List<WearTombstone> = emptyList(),
            transferId: String,
            chunkIndex: Int = 0,
            chunkCount: Int = 1,
        ): WearSyncEnvelope {
            val placeholder = WearSyncEnvelope(
                schemaVersion = 2,
                sourcePlatform = sourcePlatform,
                deviceId = deviceId,
                baseRevision = baseRevision,
                revision = revision,
                generatedAt = generatedAt,
                fullSnapshot = fullSnapshot,
                events = events,
                deletedEventIds = deletedEventIds,
                pendingOps = pendingOps,
                conflicts = conflicts,
                resources = resources,
                transferId = transferId,
                chunkIndex = chunkIndex,
                chunkCount = chunkCount,
                eventRevisions = eventRevisions,
                tombstones = tombstones,
                payloadSha256 = "",
            )
            return placeholder.withComputedDigest()
        }

        fun fromJson(raw: JSONObject, verifyDigest: Boolean = true): WearSyncEnvelope {
            require(raw.optString("format") == FORMAT) { "unexpected sync envelope format" }
            require(raw.optInt("protocolVersion") == PROTOCOL_VERSION) {
                "unsupported sync protocol version"
            }
            val schemaVersion = raw.optInt("schemaVersion")
            require(schemaVersion == 1 || schemaVersion == 2) { "unsupported sync schemaVersion" }
            val sourcePlatform = raw.optString("sourcePlatform")
            require(sourcePlatform in SOURCE_PLATFORMS) { "unsupported sync sourcePlatform" }
            val deviceId = raw.optString("deviceId")
            require(deviceId.isNotEmpty()) { "sync deviceId is required" }
            val baseRevision = raw.optInt("baseRevision", -1)
            val revision = raw.optInt("revision", -1)
            require(baseRevision >= 0) { "baseRevision must be non-negative" }
            require(revision >= 0) { "revision must be non-negative" }
            require(revision >= baseRevision) { "sync revision regressed baseRevision" }
            val chunkIndex = raw.optInt("chunkIndex", -1)
            val chunkCount = raw.optInt("chunkCount", -1)
            require(chunkCount >= 1 && chunkIndex in 0 until chunkCount) {
                "sync chunk metadata is invalid"
            }
            val fullSnapshot = raw.optBoolean("fullSnapshot", false)
            val events = mutableListOf<WearEvent>()
            val rawEvents = raw.optJSONArray("events") ?: JSONArray()
            for (i in 0 until rawEvents.length()) {
                events += WearEvent.fromJson(rawEvents.getJSONObject(i))
            }
            val deleted = mutableListOf<String>()
            val rawDeleted = raw.optJSONArray("deletedEventIds") ?: JSONArray()
            for (i in 0 until rawDeleted.length()) deleted += rawDeleted.getString(i)
            require(deleted.size == deleted.toSet().size) { "deletedEventIds must be unique" }
            val ops = mutableListOf<WearPendingOp>()
            raw.optJSONArray("pendingOps")?.let { array ->
                for (i in 0 until array.length()) ops += WearPendingOp.fromJson(array.getJSONObject(i))
            }
            val conflicts = mutableListOf<WearConflict>()
            raw.optJSONArray("conflicts")?.let { array ->
                for (i in 0 until array.length()) conflicts += WearConflict.fromJson(array.getJSONObject(i))
            }
            val resources = mutableListOf<WearResourceRef>()
            raw.optJSONArray("resources")?.let { array ->
                for (i in 0 until array.length()) {
                    val resource = WearResourceRef.fromJson(array.getJSONObject(i))
                    require(resource.path.isNotEmpty() && SHA256.matches(resource.sha256) && resource.byteSize >= 0) {
                        "invalid sync resource"
                    }
                    resources += resource
                }
            }
            val eventRevisions = mutableMapOf<String, WearEventRevision>()
            raw.optJSONObject("eventRevisions")?.let { obj ->
                obj.keys().forEach { id ->
                    require(id.isNotEmpty()) { "event revision id is required" }
                    eventRevisions[id] = WearEventRevision.fromJson(obj.getJSONObject(id))
                }
            }
            val tombstones = mutableListOf<WearTombstone>()
            raw.optJSONArray("tombstones")?.let { array ->
                for (i in 0 until array.length()) {
                    tombstones += WearTombstone.fromJson(array.getJSONObject(i))
                }
            }
            require(tombstones.map { it.eventId }.toSet().size == tombstones.size) {
                "tombstones must be unique by eventId"
            }
            val transferId = raw.optString("transferId")
            require(transferId.isNotEmpty()) { "transferId is required" }
            val digest = raw.optString("payloadSha256")
            require(SHA256.matches(digest)) { "payloadSha256 is malformed" }
            val envelope = WearSyncEnvelope(
                schemaVersion = schemaVersion,
                sourcePlatform = sourcePlatform,
                deviceId = deviceId,
                baseRevision = baseRevision,
                revision = revision,
                generatedAt = raw.optString("generatedAt"),
                fullSnapshot = fullSnapshot,
                events = events,
                deletedEventIds = deleted,
                pendingOps = ops,
                conflicts = conflicts,
                resources = resources,
                transferId = transferId,
                chunkIndex = chunkIndex,
                chunkCount = chunkCount,
                eventRevisions = eventRevisions,
                tombstones = tombstones,
                payloadSha256 = digest,
            )
            if (verifyDigest) {
                require(envelope.computePayloadSha256() == digest) { "payload digest mismatch" }
            }
            return envelope
        }
    }
}

/** Resumable chunk cursor, persisted by WearCacheStore across process death. */
data class WearChunkTransfer(
    val transferId: String,
    val chunkCount: Int,
    val nextChunkIndex: Int = 0,
) {
    val isComplete: Boolean get() = nextChunkIndex >= chunkCount

    fun acceptChunk(chunkIndex: Int, chunkSha256: String, payloadSha256: String = ""): Boolean {
        if (isComplete || chunkIndex !in 0 until chunkCount) return false
        if (chunkIndex < nextChunkIndex) return true
        if (chunkIndex != nextChunkIndex) return false
        if (!Regex("^[0-9a-f]{64}$").matches(chunkSha256)) return false
        if (chunkIndex == chunkCount - 1 && payloadSha256.isNotEmpty() &&
            !Regex("^[0-9a-f]{64}$").matches(payloadSha256)
        ) return false
        return true
    }

    fun advance(): WearChunkTransfer = copy(nextChunkIndex = (nextChunkIndex + 1).coerceAtMost(chunkCount))

    fun resumeJson(): JSONObject = JSONObject()
        .put("schemaVersion", WearSyncEnvelope.PROTOCOL_VERSION)
        .put("transferId", transferId)
        .put("chunkCount", chunkCount)
        .put("nextChunkIndex", nextChunkIndex)
        .put("complete", isComplete)

    companion object {
        fun fromResumeJson(json: JSONObject): WearChunkTransfer {
            val transferId = json.optString("transferId")
            val chunkCount = json.optInt("chunkCount", -1)
            val next = json.optInt("nextChunkIndex", 0)
            require(transferId.isNotEmpty() && chunkCount >= 1 && next in 0..chunkCount) {
                "invalid chunk resume state"
            }
            return WearChunkTransfer(transferId, chunkCount, next)
        }
    }
}
