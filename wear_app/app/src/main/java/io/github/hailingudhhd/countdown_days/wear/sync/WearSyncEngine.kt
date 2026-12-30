package io.github.hailingudhhd.countdown_days.wear.sync

import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearConflict
import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearEventRevision
import io.github.hailingudhhd.countdown_days.wear.model.WearTombstone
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
        val missing = ready.resources.map { it.path }.filter {
            it !in localResourceDigests && it !in snapshot.resourceDigests
        }
        val mismatched = ready.resources.any {
            val local = localResourceDigests[it.path] ?: snapshot.resourceDigests[it.path]
            local != null && local != it.sha256
        }
        if (missing.isNotEmpty() || mismatched) {
            return WearSyncApplyResult(
                snapshot = snapshot.copy(status = WearSyncStatus.INTEGRITY_FAILURE),
                applied = false,
                message = "资源完整性校验失败",
            )
        }

        val byId = linkedMapOf<String, WearEvent>()
        snapshot.events.forEach { byId[it.id] = it }
        val revisions = mutableMapOf<String, Int>()
        snapshot.eventRevisions.forEach { (id, meta) -> revisions[id] = meta.revision }
        snapshot.tombstones.forEach { tombstone ->
            val existing = revisions[tombstone.eventId] ?: 0
            if (tombstone.revision > existing) revisions[tombstone.eventId] = tombstone.revision
        }
        val tombstones = linkedMapOf<String, WearTombstone>()
        snapshot.tombstones.forEach { tombstones[it.eventId] = it }
        val conflicts = mutableListOf<WearConflict>()
        var applied = 0
        fun incomingRevisionFor(id: String): Int =
            ready.eventRevisions[id]?.revision ?: ready.revision
        fun sameEvent(left: WearEvent, right: WearEvent): Boolean =
            WearCanonicalJson.encode(left.toJson()) == WearCanonicalJson.encode(right.toJson())
        fun addConflict(id: String, remote: WearEvent? = null, tombstone: WearTombstone? = null) {
            conflicts += WearConflict(
                conflictId = if (tombstone == null) "event-${ready.transferId}-$id"
                else "tombstone-${ready.transferId}-$id",
                eventId = id,
                resolution = "pending",
                localRevision = revisions[id] ?: 0,
                remoteRevision = tombstone?.revision ?: incomingRevisionFor(id),
                localEvent = byId[id],
                remoteEvent = remote,
            )
        }
        fun applyUpsert(event: WearEvent, incomingRevision: Int) {
            val local = byId[event.id]
            val localRevision = revisions[event.id] ?: 0
            if (localRevision > incomingRevision) {
                addConflict(event.id, remote = event)
                return
            }
            if (localRevision == incomingRevision && local != null) {
                if (!sameEvent(local, event)) addConflict(event.id, remote = event)
                return
            }
            val localTombstone = tombstones[event.id]
            if (localRevision == incomingRevision && local == null &&
                localTombstone != null && localTombstone.revision == incomingRevision
            ) {
                addConflict(event.id, remote = event, tombstone = localTombstone)
                return
            }
            byId[event.id] = event
            revisions[event.id] = incomingRevision
            tombstones.remove(event.id)
            applied += 1
        }
        fun applyDelete(tombstone: WearTombstone) {
            val existing = tombstones[tombstone.eventId]
            if (existing != null && existing.revision >= tombstone.revision) return
            val local = byId[tombstone.eventId]
            val localRevision = revisions[tombstone.eventId] ?: 0
            if (local != null && localRevision > tombstone.revision) {
                addConflict(tombstone.eventId, remote = local, tombstone = tombstone)
                return
            }
            if (byId.remove(tombstone.eventId) != null) applied += 1
            revisions[tombstone.eventId] = tombstone.revision
            tombstones[tombstone.eventId] = tombstone
        }

        if (ready.fullSnapshot) {
            val incomingIds = mutableSetOf<String>()
            ready.events.forEach { incomingIds += it.id }
            ready.tombstones.forEach { incomingIds += it.eventId }
            incomingIds.addAll(ready.deletedEventIds)
            byId.keys.toList().forEach { id ->
                if (id !in incomingIds) {
                    val existingTombstone = ready.tombstones
                        .filter { it.eventId == id }
                        .maxByOrNull { it.revision }
                    val tombstone = existingTombstone ?: WearTombstone(
                        eventId = id,
                        revision = ready.revision,
                        deviceId = ready.deviceId,
                        deletedAt = ready.generatedAt,
                    )
                    if ((revisions[id] ?: 0) > tombstone.revision) {
                        addConflict(id, tombstone = tombstone)
                    } else {
                        byId.remove(id)
                        revisions[id] = tombstone.revision
                        tombstones[id] = tombstone
                        applied += 1
                    }
                }
            }
        }

        val allTombstones = linkedMapOf<String, WearTombstone>()
        ready.tombstones.forEach { tombstone ->
            val existing = allTombstones[tombstone.eventId]
            if (existing == null || tombstone.revision > existing.revision) {
                allTombstones[tombstone.eventId] = tombstone
            }
        }
        ready.deletedEventIds.forEach { id ->
            if (id !in allTombstones) {
                allTombstones[id] = WearTombstone(id, ready.revision, ready.deviceId, ready.generatedAt)
            }
        }
        allTombstones.values.forEach { applyDelete(it) }
        ready.events.forEach { event ->
            val tombstone = allTombstones[event.id]
            val rev = ready.eventRevisions[event.id]?.revision
                ?: if (tombstone != null) 0 else ready.revision
            if (tombstone != null && tombstone.revision > rev) return@forEach
            if (tombstone != null && tombstone.revision == rev) {
                addConflict(event.id, remote = event, tombstone = tombstone)
                return@forEach
            }
            applyUpsert(event, rev)
        }
        val seenOps = mutableSetOf<String>()
        ready.pendingOps.forEach { op ->
            if (!seenOps.add(op.opId)) return@forEach
            val rev = incomingRevisionFor(op.eventId)
            when (op.type) {
                "upsert", "restore" -> op.event?.let { applyUpsert(it, rev) }
                "delete" -> applyDelete(
                    WearTombstone(
                        op.eventId,
                        rev,
                        ready.deviceId,
                        op.createdAt.ifEmpty { ready.generatedAt },
                    ),
                )
                "complete" -> {
                    val existing = byId[op.eventId]
                    if (existing != null) {
                        if ((revisions[op.eventId] ?: 0) > rev) {
                            addConflict(op.eventId)
                        } else {
                            byId[op.eventId] = existing.copy(note = existing.note)
                            revisions[op.eventId] = rev
                            applied += 1
                        }
                    }
                }
            }
        }
        ready.conflicts.forEach { conflict ->
            val remote = conflict.remoteEvent
            when (conflict.resolution) {
                "keepRemote" -> if (remote != null) {
                    byId[remote.id] = remote
                    revisions[remote.id] = conflict.remoteRevision.coerceAtLeast(1)
                    tombstones.remove(remote.id)
                    applied += 1
                }
                "merged" -> if (remote != null) {
                    val local = byId[remote.id]
                    byId[remote.id] = if (local == null) remote else local.copy(
                        title = remote.title,
                        targetAt = remote.targetAt,
                        allDay = remote.allDay,
                        repeatRule = remote.repeatRule,
                        emoji = remote.emoji,
                        note = remote.note,
                        milestones = remote.milestones,
                    )
                    revisions[remote.id] = conflict.remoteRevision.coerceAtLeast(1)
                    tombstones.remove(remote.id)
                    applied += 1
                }
                "keepLocal" -> Unit
            }
        }
        if (conflicts.isNotEmpty()) {
            return WearSyncApplyResult(
                snapshot = snapshot.copy(
                    conflicts = conflicts,
                    status = WearSyncStatus.CONFLICT_PENDING,
                ),
                applied = false,
                message = "存在事件级并发冲突，已保留本地数据",
            )
        }
        val revisionObjects = revisions.mapValues { (id, revision) ->
            WearEventRevision(
                revision = revision,
                deviceId = ready.eventRevisions[id]?.deviceId ?: "local",
                updatedAt = ready.eventRevisions[id]?.updatedAt ?: ready.generatedAt,
            )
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
                eventRevisions = revisionObjects,
                tombstones = tombstones.values.toList(),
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
