package io.github.hailingudhhd.countdown_days.wear

import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearPendingOp
import io.github.hailingudhhd.countdown_days.wear.model.WearSyncStatus
import io.github.hailingudhhd.countdown_days.wear.sync.WearChunkTransfer
import io.github.hailingudhhd.countdown_days.wear.sync.WearSyncEngine
import io.github.hailingudhhd.countdown_days.wear.sync.WearSyncEnvelope
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File

class WearProtocolTest {
    private fun fixture(path: String): JSONObject {
        val candidates = listOf(
            File("../../shared_contracts/$path"),
            File("shared_contracts/$path"),
        )
        val file = candidates.firstOrNull { it.exists() }
            ?: error("fixture not found: $path from ${File(".").absolutePath}")
        return JSONObject(file.readText(Charsets.UTF_8))
    }

    @Test
    fun canonicalDigestMatchesSharedPythonContractFixtures() {
        val incremental = WearSyncEnvelope.fromJson(
            fixture("fixtures/valid/sync-envelope-incremental.json"),
        )
        assertEquals("wearos", incremental.sourcePlatform)
        assertEquals(4, incremental.baseRevision)
        assertEquals(5, incremental.revision)
        assertTrue(incremental.conflicts.single().isPending)
        assertEquals(incremental.computePayloadSha256(), incremental.payloadSha256)

        val offline = WearSyncEnvelope.fromJson(
            fixture("fixtures/valid/sync-envelope-wear-offline-queue.json"),
        )
        assertTrue(offline.fullSnapshot)
        assertEquals(1, offline.pendingOps.size)
        assertEquals(offline.computePayloadSha256(), offline.payloadSha256)
    }

    @Test
    fun legacyV1EnvelopeUpcastsWithoutChangingEvents() {
        val legacy = WearSyncEnvelope.fromJson(
            fixture("fixtures/valid/sync-envelope-legacy-v1.json"),
        )
        assertEquals(1, legacy.schemaVersion)
        val upcast = legacy.upcastToCurrent()
        assertEquals(2, upcast.schemaVersion)
        assertEquals(legacy.events, upcast.events)
        assertEquals(upcast.computePayloadSha256(), upcast.payloadSha256)
        assertNotNull(WearSyncEnvelope.fromJson(upcast.toJson()))
    }

    @Test
    fun corruptDigestChunkAndRevisionAreRejected() {
        for (name in listOf(
            "sync-envelope-bad-digest.json",
            "sync-envelope-bad-platform.json",
            "sync-envelope-bad-chunk.json",
            "sync-envelope-revision-regression.json",
        )) {
            val raw = fixture("fixtures/invalid/$name")
            val rejected = runCatching { WearSyncEnvelope.fromJson(raw) }.isFailure
            assertTrue("expected rejection for $name", rejected)
        }
    }

    @Test
    fun engineAppliesOfflineUpsertAndDeleteIncrementally() {
        val eventJson = JSONObject(
            """{"id":"future-wear","title":"手表新增","targetAt":"2027-01-01T09:00:00.000+08:00","allDay":false,"repeatRule":"none","emoji":"⌚","colorValue":4280391411,"isPinned":false,"createdAt":"2026-12-29T09:00:00.000+08:00"}""",
        )
        val event = io.github.hailingudhhd.countdown_days.wear.model.WearEvent.fromJson(eventJson)
        val envelope = WearSyncEnvelope.create(
            deviceId = "wear-test",
            baseRevision = 1,
            revision = 2,
            generatedAt = "2026-12-29T09:00:00Z",
            deletedEventIds = listOf("old"),
            pendingOps = listOf(
                WearPendingOp("op-1", "upsert", event.id, 1, "2026-12-29T09:00:00Z", event),
                WearPendingOp("op-2", "delete", "old", 1, "2026-12-29T09:00:01Z"),
            ),
            transferId = "t-1",
        )
        val local = WearCacheSnapshot(
            events = listOf(
                event.copy(id = "old", title = "旧事件"),
                event.copy(id = "keep", title = "保留"),
            ),
            revision = 1,
        )
        val result = WearSyncEngine.apply(local, envelope)
        assertTrue(result.applied)
        assertEquals(2, result.snapshot.revision)
        assertEquals(2, result.appliedOperations)
        assertEquals(setOf("future-wear", "keep"), result.snapshot.events.map { it.id }.toSet())
        assertEquals(WearSyncStatus.SYNCED, result.snapshot.status)
    }

    @Test
    fun revisionMismatchNeverOverwritesLocalState() {
        val event = io.github.hailingudhhd.countdown_days.wear.model.WearEvent.fromJson(
            JSONObject(
                """{"id":"shared","title":"手机改动","targetAt":"2027-01-01T09:00:00.000+08:00","allDay":false,"repeatRule":"none","emoji":"⌚","colorValue":1,"isPinned":false,"createdAt":"2026-12-01T00:00:00.000"}""",
            ),
        )
        val local = WearCacheSnapshot(
            events = listOf(event.copy(title = "手表改动")),
            revision = 5,
        )
        val envelope = WearSyncEnvelope.create(
            deviceId = "phone",
            baseRevision = 4,
            revision = 5,
            generatedAt = "2026-12-29T09:00:00Z",
            events = listOf(event),
            transferId = "t-conflict",
        )
        val result = WearSyncEngine.apply(local, envelope)
        assertFalse(result.applied)
        assertEquals(WearSyncStatus.CONFLICT_PENDING, result.snapshot.status)
        assertEquals("手表改动", result.snapshot.events.single().title)
        assertEquals(1, result.snapshot.conflicts.size)
    }

    @Test
    fun resourceIntegrityFailureFreezesApply() {
        val event = io.github.hailingudhhd.countdown_days.wear.model.WearEvent.fromJson(
            JSONObject(
                """{"id":"x","title":"事件","targetAt":"2027-01-01T09:00:00.000","allDay":true,"repeatRule":"none","emoji":"📅","colorValue":1,"isPinned":false,"createdAt":"2026-12-01T00:00:00.000"}""",
            ),
        )
        val envelope = WearSyncEnvelope.create(
            deviceId = "phone",
            baseRevision = 1,
            revision = 2,
            generatedAt = "2026-12-29T09:00:00Z",
            events = listOf(event),
            pendingOps = listOf(WearPendingOp("op", "upsert", event.id, 1, "2026-12-29T09:00:00Z", event)),
            resources = listOf(
                io.github.hailingudhhd.countdown_days.wear.model.WearResourceRef(
                    "assets/sounds/a.wav", "a".repeat(64), 10,
                ),
            ),
            transferId = "t-res",
        )
        val missing = WearSyncEngine.apply(WearCacheSnapshot(revision = 1), envelope)
        assertFalse(missing.applied)
        assertEquals(WearSyncStatus.INTEGRITY_FAILURE, missing.snapshot.status)
        assertTrue(missing.snapshot.events.isEmpty())

        val mismatch = WearSyncEngine.apply(
            WearCacheSnapshot(revision = 1, resourceDigests = mapOf("assets/sounds/a.wav" to "b".repeat(64))),
            envelope,
        )
        assertEquals(WearSyncStatus.INTEGRITY_FAILURE, mismatch.snapshot.status)

        val valid = WearSyncEngine.apply(
            WearCacheSnapshot(revision = 1, resourceDigests = mapOf("assets/sounds/a.wav" to "a".repeat(64))),
            envelope,
        )
        assertTrue(valid.applied)
        assertEquals("x", valid.snapshot.events.single().id)
    }

    @Test
    fun chunkTransferResumesAfterInterruptionAndRejectsOutOfOrder() {
        val first = WearChunkTransfer("transfer-1", 3)
        assertTrue(first.acceptChunk(0, "1".repeat(64), "a".repeat(64)))
        val resumed = first.advance()
        assertTrue(resumed.acceptChunk(0, "1".repeat(64)))
        assertFalse(resumed.acceptChunk(2, "3".repeat(64)))
        val restored = WearChunkTransfer.fromResumeJson(resumed.resumeJson())
        assertEquals(1, restored.nextChunkIndex)
        assertTrue(restored.acceptChunk(1, "2".repeat(64)))
        val second = restored.advance()
        assertFalse(second.acceptChunk(2, "3".repeat(64), "not-a-sha"))
        assertTrue(second.acceptChunk(2, "3".repeat(64), "a".repeat(64)))
        assertTrue(second.advance().isComplete)
    }
}
