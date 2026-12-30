package io.github.hailingudhhd.countdown_days.wear.model

import org.json.JSONArray
import org.json.JSONObject

data class WearMilestone(
    val label: String,
    val targetAt: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("label", label)
        .put("targetAt", targetAt)

    companion object {
        fun fromJson(json: JSONObject): WearMilestone = WearMilestone(
            label = json.optString("label"),
            targetAt = json.optString("targetAt"),
        )
    }
}

/**
 * Event fields mirror shared_contracts/schemas/countdown-event.schema.json.
 * Dates stay as ISO-8601 strings so the exact shared wire format survives
 * round-trips without losing the all-day vs timed distinction.
 */
data class WearEvent(
    val id: String,
    val title: String,
    val targetAt: String,
    val allDay: Boolean,
    val repeatRule: String,
    val emoji: String,
    val colorValue: Long,
    val isPinned: Boolean,
    val createdAt: String,
    val note: String = "",
    val startAt: String? = null,
    val coverImagePath: String? = null,
    val soundPath: String? = null,
    val soundName: String? = null,
    val milestones: List<WearMilestone> = emptyList(),
) {
    fun toJson(): JSONObject {
        val json = JSONObject()
            .put("id", id)
            .put("title", title)
            .put("targetAt", targetAt)
            .put("allDay", allDay)
            .put("repeatRule", repeatRule)
            .put("emoji", emoji)
            .put("colorValue", colorValue)
            .put("isPinned", isPinned)
            .put("createdAt", createdAt)
        if (note.isNotEmpty()) json.put("note", note)
        startAt?.let { json.put("startAt", it) }
        coverImagePath?.let { json.put("coverImagePath", it) }
        soundPath?.let { json.put("soundPath", it) }
        soundName?.let { json.put("soundName", it) }
        if (milestones.isNotEmpty()) {
            json.put(
                "milestones",
                JSONArray().apply {
                    milestones.forEach { put(it.toJson()) }
                },
            )
        }
        return json
    }

    companion object {
        val repeatRules = setOf("none", "weekly", "monthly", "yearly")

        fun fromJson(json: JSONObject): WearEvent {
            val id = json.optString("id")
            require(id.isNotEmpty()) { "event id is required" }
            val repeatRule = json.optString("repeatRule", "none")
            require(repeatRule in repeatRules) { "unsupported repeatRule: $repeatRule" }
            val milestones = mutableListOf<WearMilestone>()
            val rawMilestones = json.optJSONArray("milestones")
            if (rawMilestones != null) {
                for (i in 0 until rawMilestones.length()) {
                    milestones += WearMilestone.fromJson(rawMilestones.getJSONObject(i))
                }
            }
            return WearEvent(
                id = id,
                title = json.optString("title"),
                targetAt = json.optString("targetAt"),
                allDay = json.optBoolean("allDay", true),
                repeatRule = repeatRule,
                emoji = json.optString("emoji", "📅"),
                colorValue = json.optLong("colorValue", 0xFF6750A4),
                isPinned = json.optBoolean("isPinned", false),
                createdAt = json.optString("createdAt"),
                note = json.optString("note"),
                startAt = json.optStringOrNull("startAt"),
                coverImagePath = json.optStringOrNull("coverImagePath"),
                soundPath = json.optStringOrNull("soundPath"),
                soundName = json.optStringOrNull("soundName"),
                milestones = milestones,
            )
        }
    }
}

internal fun JSONObject.optStringOrNull(key: String): String? {
    if (!has(key) || isNull(key)) return null
    return optString(key)
}

data class WearPendingOp(
    val opId: String,
    val type: String,
    val eventId: String,
    val baseRevision: Int,
    val createdAt: String,
    val event: WearEvent? = null,
) {
    fun toJson(): JSONObject {
        val json = JSONObject()
            .put("opId", opId)
            .put("type", type)
            .put("eventId", eventId)
            .put("baseRevision", baseRevision)
            .put("createdAt", createdAt)
        event?.let { json.put("event", it.toJson()) }
        return json
    }

    companion object {
        val types = setOf("upsert", "delete", "complete", "restore")

        fun fromJson(json: JSONObject): WearPendingOp {
            val type = json.optString("type")
            require(type in types) { "unsupported op type: $type" }
            val eventJson = json.optJSONObject("event")
            return WearPendingOp(
                opId = json.optString("opId").ifEmpty { error("opId is required") },
                type = type,
                eventId = json.optString("eventId").ifEmpty { error("eventId is required") },
                baseRevision = json.optInt("baseRevision", 0),
                createdAt = json.optString("createdAt"),
                event = eventJson?.let { WearEvent.fromJson(it) },
            )
        }
    }
}

data class WearConflict(
    val conflictId: String,
    val eventId: String,
    val resolution: String,
    val localRevision: Int,
    val remoteRevision: Int,
    val localEvent: WearEvent? = null,
    val remoteEvent: WearEvent? = null,
) {
    val isPending: Boolean get() = resolution == "pending"

    fun toJson(): JSONObject {
        val json = JSONObject()
            .put("conflictId", conflictId)
            .put("eventId", eventId)
            .put("resolution", resolution)
            .put("localRevision", localRevision)
            .put("remoteRevision", remoteRevision)
        localEvent?.let { json.put("localEvent", it.toJson()) }
        remoteEvent?.let { json.put("remoteEvent", it.toJson()) }
        return json
    }

    companion object {
        val resolutions = setOf("pending", "keepLocal", "keepRemote", "merged")

        fun fromJson(json: JSONObject): WearConflict {
            val resolution = json.optString("resolution", "pending")
            require(resolution in resolutions) { "unsupported conflict resolution: $resolution" }
            return WearConflict(
                conflictId = json.optString("conflictId"),
                eventId = json.optString("eventId"),
                resolution = resolution,
                localRevision = json.optInt("localRevision", 0),
                remoteRevision = json.optInt("remoteRevision", 0),
                localEvent = json.optJSONObject("localEvent")?.let { WearEvent.fromJson(it) },
                remoteEvent = json.optJSONObject("remoteEvent")?.let { WearEvent.fromJson(it) },
            )
        }
    }
}

data class WearEventRevision(
    val revision: Int,
    val deviceId: String,
    val updatedAt: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("revision", revision)
        .put("deviceId", deviceId)
        .put("updatedAt", updatedAt)

    companion object {
        fun fromJson(json: JSONObject): WearEventRevision {
            require(json.optInt("revision", 0) >= 1) { "event revision must be positive" }
            val deviceId = json.optString("deviceId")
            require(deviceId.isNotEmpty()) { "event revision deviceId is required" }
            return WearEventRevision(
                revision = json.optInt("revision"),
                deviceId = deviceId,
                updatedAt = json.optString("updatedAt"),
            )
        }
    }
}

data class WearTombstone(
    val eventId: String,
    val revision: Int,
    val deviceId: String,
    val deletedAt: String,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("eventId", eventId)
        .put("revision", revision)
        .put("deviceId", deviceId)
        .put("deletedAt", deletedAt)

    companion object {
        fun fromJson(json: JSONObject): WearTombstone {
            val eventId = json.optString("eventId")
            require(eventId.isNotEmpty()) { "tombstone eventId is required" }
            require(json.optInt("revision", 0) >= 1) { "tombstone revision must be positive" }
            val deviceId = json.optString("deviceId")
            require(deviceId.isNotEmpty()) { "tombstone deviceId is required" }
            return WearTombstone(
                eventId = eventId,
                revision = json.optInt("revision"),
                deviceId = deviceId,
                deletedAt = json.optString("deletedAt"),
            )
        }
    }
}

data class WearResourceRef(
    val path: String,
    val sha256: String,
    val byteSize: Long,
) {
    fun toJson(): JSONObject = JSONObject()
        .put("path", path)
        .put("sha256", sha256)
        .put("byteSize", byteSize)

    companion object {
        fun fromJson(json: JSONObject): WearResourceRef = WearResourceRef(
            path = json.optString("path"),
            sha256 = json.optString("sha256"),
            byteSize = json.optLong("byteSize", -1),
        )
    }
}

enum class WearSyncStatus(val label: String) {
    OFFLINE_CACHED("离线缓存"),
    SYNCED("已同步"),
    PENDING_UPLOAD("待上传"),
    CONFLICT_PENDING("待处理冲突"),
    INTEGRITY_FAILURE("资源校验失败"),
    REVISION_MISMATCH("版本回退"),
}

data class WearCacheSnapshot(
    val events: List<WearEvent> = emptyList(),
    val revision: Int = 0,
    val pendingOps: List<WearPendingOp> = emptyList(),
    val conflicts: List<WearConflict> = emptyList(),
    val resourceDigests: Map<String, String> = emptyMap(),
    val cachedAt: String = "",
    val status: WearSyncStatus = WearSyncStatus.OFFLINE_CACHED,
    val theme: String = "wear_oled",
    val eventRevisions: Map<String, WearEventRevision> = emptyMap(),
    val tombstones: List<WearTombstone> = emptyList(),
) {
    fun toJson(): JSONObject {
        val json = JSONObject()
            .put("schemaVersion", 2)
            .put("revision", revision)
            .put("cachedAt", cachedAt)
            .put("theme", theme)
            .put("events", JSONArray().apply { events.forEach { put(it.toJson()) } })
            .put("pendingOps", JSONArray().apply { pendingOps.forEach { put(it.toJson()) } })
            .put("conflicts", JSONArray().apply { conflicts.forEach { put(it.toJson()) } })
            .put(
                "resourceDigests",
                JSONObject().apply { resourceDigests.forEach { (path, sha) -> put(path, sha) } },
            )
            .put("eventRevisions", JSONObject().apply {
                eventRevisions.toSortedMap().forEach { (id, metadata) ->
                    put(id, metadata.toJson())
                }
            })
            .put("tombstones", JSONArray().apply { tombstones.forEach { put(it.toJson()) } })
        return json
    }

    companion object {
        fun fromJson(json: JSONObject): WearCacheSnapshot {
            val events = mutableListOf<WearEvent>()
            json.optJSONArray("events")?.let { array ->
                for (i in 0 until array.length()) {
                    events += WearEvent.fromJson(array.getJSONObject(i))
                }
            }
            val ops = mutableListOf<WearPendingOp>()
            json.optJSONArray("pendingOps")?.let { array ->
                for (i in 0 until array.length()) {
                    ops += WearPendingOp.fromJson(array.getJSONObject(i))
                }
            }
            val conflicts = mutableListOf<WearConflict>()
            json.optJSONArray("conflicts")?.let { array ->
                for (i in 0 until array.length()) {
                    conflicts += WearConflict.fromJson(array.getJSONObject(i))
                }
            }
            val digests = mutableMapOf<String, String>()
            json.optJSONObject("resourceDigests")?.let { obj ->
                obj.keys().forEach { key -> digests[key] = obj.optString(key) }
            }
            val revisions = mutableMapOf<String, WearEventRevision>()
            json.optJSONObject("eventRevisions")?.let { obj ->
                obj.keys().forEach { key ->
                    revisions[key] = WearEventRevision.fromJson(obj.getJSONObject(key))
                }
            }
            val tombstones = mutableListOf<WearTombstone>()
            json.optJSONArray("tombstones")?.let { array ->
                for (i in 0 until array.length()) {
                    tombstones += WearTombstone.fromJson(array.getJSONObject(i))
                }
            }
            return WearCacheSnapshot(
                events = events,
                revision = json.optInt("revision", 0),
                pendingOps = ops,
                conflicts = conflicts,
                resourceDigests = digests,
                cachedAt = json.optString("cachedAt"),
                theme = json.optString("theme", "wear_oled"),
                eventRevisions = revisions,
                tombstones = tombstones,
            )
        }
    }
}
