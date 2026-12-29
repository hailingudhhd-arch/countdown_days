package io.github.hailingudhhd.countdown_days.wear.data

import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearSyncStatus
import io.github.hailingudhhd.countdown_days.wear.sync.WearSyncApplyResult
import io.github.hailingudhhd.countdown_days.wear.sync.WearSyncEngine
import io.github.hailingudhhd.countdown_days.wear.sync.WearSyncEnvelope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import org.json.JSONObject

class WearRepository(
    private val cacheStore: WearCacheStore,
    private val clock: () -> String = { java.time.Instant.now().toString() },
) {
    private val _snapshot = MutableStateFlow(cacheStore.load().snapshot)
    val snapshot: StateFlow<WearCacheSnapshot> = _snapshot.asStateFlow()

    fun reload() {
        _snapshot.value = cacheStore.load().snapshot
    }

    fun applyEnvelopeJson(raw: String): WearSyncApplyResult {
        return try {
            val envelope = WearSyncEnvelope.fromJson(JSONObject(raw))
            applyEnvelope(envelope)
        } catch (error: Throwable) {
            val updated = _snapshot.value.copy(status = WearSyncStatus.INTEGRITY_FAILURE)
            persist(updated)
            WearSyncApplyResult(
                snapshot = updated,
                applied = false,
                message = "同步包损坏：${error.message ?: "格式错误"}",
            )
        }
    }

    fun applyEnvelope(envelope: WearSyncEnvelope): WearSyncApplyResult {
        val result = WearSyncEngine.apply(_snapshot.value, envelope)
        if (result.snapshot != _snapshot.value) {
            persist(result.snapshot)
        }
        return result
    }

    fun resolveConflict(conflictId: String, resolution: String) {
        val updated = WearSyncEngine.resolveConflict(_snapshot.value, conflictId, resolution)
        persist(updated)
    }

    fun markOffline() {
        if (_snapshot.value.status == WearSyncStatus.SYNCED) {
            persist(_snapshot.value.copy(status = WearSyncStatus.OFFLINE_CACHED))
        }
    }

    private fun persist(snapshot: WearCacheSnapshot) {
        val stamped = if (snapshot.cachedAt.isEmpty()) {
            snapshot.copy(cachedAt = clock())
        } else snapshot
        cacheStore.save(stamped)
        _snapshot.value = stamped
    }
}
