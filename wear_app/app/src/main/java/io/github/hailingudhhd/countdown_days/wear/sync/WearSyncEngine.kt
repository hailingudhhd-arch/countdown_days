package io.github.hailingudhhd.countdown_days.wear.sync

import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearConflict
import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearPendingOp
import io.github.hailingudhhd.countdown_days.wear.model.WearSyncStatus
import org.json.JSONObject

data class WearSyncApplyResult(
    val snapshot: WearCacheSnapshot,
    val applied: Boolean,
    val appliedOperations: Int = 0,
    val message: String = "",
)

/**
 * Pure counterpart of Flutter's CrossDeviceSyncEngine. It never throws on
 * routine sync failures; callers persist the returned snapshot and show
 * [WearSyncStatus] on the complex-feature screen.
 */
object WearSyncEngine {
    fun apply(
        snapshot: WearCacheSnapshot,
        envelope: WearSyncEnvelope,
        localResourceDigests: Map<String, String> = snapshot.resourceDigests,
    ): WearSyncApplyResult {
        val ready = if (envelope.schemaVersion == 2) envelope else envelope.upcastToCurrent()
        if (ready.revision < ready.baseRevision) {
            return WearSyncApplyResult(
                snapshot = snapshot.copy(status = WearSyncStatus.REVISION_MISMATCH),
                applied = false,
                message = "同步版本回退，已拒绝覆盖",
            )
        }
        if (ready.revision == snapshot.revision && ready.baseRevision == snapshot.revision) {
            return WearSyncApplyResult(
                snapshot = snapshot.copy(status = WearSyncStatus.SYNCED),
                applied = false,
                message = "已是最新",
            )
        }
        if (!ready.fullSnapshot && ready.baseRevision != snapshot.revision) {
            val byId = snapshot.events.associateBy { it.id }
            val conflicts = ready.events.map { remote ->
                WearConflict(
                    conflictId = "revision-${ready.transferId}-${remote.id}",
                    eventId = remote.id,
                    resolution = "pending",
                    localRevision = snapshot.revision,
                    remoteRevision = ready.revision,
                    localEvent = byId[remote.id],
                    remoteEvent = remote,
                )
            }
            return WearSyncApplyResult(
                snapshot = snapshot.copy(
                    conflicts = conflicts,
                    status = WearSyncStatus.CONFLICT_PENDING,
                ),
                applied = false,
                message = "设备版本不一致，等待冲突处理",
            )
        }
        val pendingConflicts = ready.conflicts.filter { it.isPending }
        if (pendingConflicts.isNotEmpty()) {
            return WearSyncApplyResult(
                snapshot = snapshot.copy(
                    conflicts = ready.conflicts,
                    status = WearSyncStatus.CONFLICT_PENDING,
                ),
                applied = false,
                message = "存在未处理的同步冲突",
            )
        }
        val missing = ready.resources.map { it.path }.filter { it !in localResourceDigests }
        if (missing.isNotEmpty() || ready.resources.any {
                val local = localResourceDigests[it.path]
                local != null && local != it.sha256
            }
        ) {
            return WearSyncApplyResult(
                snapshot = snapshot.copy(status = WearSyncStatus.INTEGRITY_FAILURE),
                applied = false,
                message = "资源完整性校验失败",
            )
        }
        val byId = linkedMapOf<String, WearEvent>()
        var applied = 0
        if (ready.fullSnapshot) {
            ready.events.forEach {
                byId[it.id] = it
                applied += 1
            }
        } else {
            snapshot.events.forEach { byId[it.id] = it }
        }
        ready.deletedEventIds.forEach {
            if (byId.remove(it) != null) applied += 1
        }
        ready.pendingOps.forEach { op ->
            when (op.type) {
                "upsert", "restore" -> op.event?.let {
                    byId[op.eventId] = it
                    applied += 1
                }
                "delete" -> if (byId.remove(op.eventId) != null) applied += 1
                "complete" -> byId[op.eventId]?.let {
                    // Completion metadata is owned by the phone; the wrist
                    // keeps the event and refreshes its cached timestamp.
                    byId[op.eventId] = it.copy(note = it.note)
                    applied += 1
                }
            }
        }
        ready.conflicts.forEach { conflict ->
            when (conflict.resolution) {
                "keepRemote" -> conflict.remoteEvent?.let {
                    byId[conflict.eventId] = it
                    applied += 1
                }
                "merged" -> conflict.remoteEvent?.let { remote ->
                    val local = byId[conflict.eventId]
                    byId[conflict.eventId] = if (local == null) remote else local.copy(
                        title = remote.title,
                        targetAt = remote.targetAt,
                        allDay = remote.allDay,
                        repeatRule = remote.repeatRule,
                        emoji = remote.emoji,
                        note = remote.note,
                        milestones = remote.milestones,
                    )
                    applied += 1
                }
                "keepLocal" -> Unit
            }
        }
        return WearSyncApplyResult(
            snapshot = snapshot.copy(
                events = byId.values.toList(),
                revision = ready.revision,
                pendingOps = emptyList(),
                conflicts = emptyList(),
                resourceDigests = localResourceDigests,
                cachedAt = ready.generatedAt,
                status = WearSyncStatus.SYNCED,
            ),
            applied = true,
            appliedOperations = applied,
            message = "同步完成",
        )
    }

    fun enqueue(snapshot: WearCacheSnapshot, op: WearPendingOp): WearCacheSnapshot {
        val ops = snapshot.pendingOps.filterNot { it.opId == op.opId } + op
        return snapshot.copy(
            pendingOps = ops,
            status = WearSyncStatus.PENDING_UPLOAD,
        )
    }

    fun resolveConflict(
        snapshot: WearCacheSnapshot,
        conflictId: String,
        resolution: String,
    ): WearCacheSnapshot {
        require(resolution in WearConflict.resolutions) { "unsupported resolution" }
        return snapshot.copy(
            conflicts = snapshot.conflicts.map {
                if (it.conflictId == conflictId) it.copy(resolution = resolution) else it
            },
            status = if (resolution == "pending") {
                WearSyncStatus.CONFLICT_PENDING
            } else {
                WearSyncStatus.SYNCED
            },
        )
    }

    fun requestPayload(requestId: String, baseRevision: Int, deviceId: String): JSONObject =
        JSONObject()
            .put("type", "sync_request")
            .put("protocolVersion", WearSyncEnvelope.PROTOCOL_VERSION)
            .put("requestId", requestId)
            .put("baseRevision", baseRevision)
            .put("deviceId", deviceId)
}
