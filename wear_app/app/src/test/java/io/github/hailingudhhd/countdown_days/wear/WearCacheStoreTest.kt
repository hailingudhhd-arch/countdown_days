package io.github.hailingudhhd.countdown_days.wear

import io.github.hailingudhhd.countdown_days.wear.data.MemoryWearKeyValueStore
import io.github.hailingudhhd.countdown_days.wear.data.WearCacheStore
import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearPendingOp
import io.github.hailingudhhd.countdown_days.wear.model.WearSyncStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class WearCacheStoreTest {
    private fun event(id: String, title: String) = WearEvent(
        id = id,
        title = title,
        targetAt = "2027-01-01T09:00:00.000+08:00",
        allDay = false,
        repeatRule = "none",
        emoji = "⌚",
        colorValue = 1L,
        isPinned = false,
        createdAt = "2026-12-01T00:00:00.000",
    )

    @Test
    fun offlineSnapshotRoundTripsWithPendingOpsAndDigest() {
        val kv = MemoryWearKeyValueStore()
        val store = WearCacheStore(kv)
        val snapshot = WearCacheSnapshot(
            events = listOf(event("a", "今天"), event("b", "明天")),
            revision = 7,
            pendingOps = listOf(WearPendingOp("op", "delete", "b", 7, "2026-12-29T09:00:00Z")),
            cachedAt = "2026-12-29T09:00:00Z",
            status = WearSyncStatus.PENDING_UPLOAD,
        )
        store.save(snapshot)
        val loaded = store.load()
        assertFalse(loaded.corrupt)
        assertFalse(loaded.recoveredFromBackup)
        assertEquals(7, loaded.snapshot.revision)
        assertEquals(listOf("a", "b"), loaded.snapshot.events.map { it.id })
        assertEquals(1, loaded.snapshot.pendingOps.size)
        assertEquals("2026-12-29T09:00:00Z", loaded.snapshot.cachedAt)
    }

    @Test
    fun damagedPrimaryRecoversFromPreviousValidBackup() {
        val kv = MemoryWearKeyValueStore()
        val store = WearCacheStore(kv)
        store.save(WearCacheSnapshot(events = listOf(event("a", "旧版")), revision = 1))
        store.save(WearCacheSnapshot(events = listOf(event("b", "新版")), revision = 2))
        kv.putString("wear_cache_v2_primary", "{torn-write")
        val recovered = store.load()
        assertFalse(recovered.corrupt)
        assertTrue(recovered.recoveredFromBackup)
        assertEquals(1, recovered.snapshot.revision)
        assertEquals("旧版", recovered.snapshot.events.single().title)
        // Primary was repaired, so the next load succeeds directly.
        assertEquals(1, store.load().snapshot.revision)
        assertFalse(store.load().recoveredFromBackup)
    }

    @Test
    fun bothSlotsDamagedReportsCorruptWithoutThrowing() {
        val kv = MemoryWearKeyValueStore()
        val store = WearCacheStore(kv)
        store.save(WearCacheSnapshot(events = listOf(event("a", "旧版")), revision = 1))
        store.save(WearCacheSnapshot(events = listOf(event("b", "新版")), revision = 2))
        kv.putString("wear_cache_v2_primary", """{"cacheFormat":"countdown-wear-cache","schemaVersion":2,"eventsSha256":"bad","snapshot":{}}""")
        kv.putString("wear_cache_v2_backup", "broken")
        val corrupt = store.load()
        assertTrue(corrupt.corrupt)
        assertTrue(corrupt.snapshot.events.isEmpty())
    }
}
