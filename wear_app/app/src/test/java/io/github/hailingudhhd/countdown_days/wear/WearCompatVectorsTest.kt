package io.github.hailingudhhd.countdown_days.wear

import io.github.hailingudhhd.countdown_days.wear.sync.WearCanonicalJson
import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test
import java.io.File
import java.time.Instant
import java.time.OffsetDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter

/**
 * Kotlin/Wear side of the cross-language compatibility lab. The same vectors
 * are checked by shared_contracts/scripts/verify_compat_vectors.py,
 * harmony_app/scripts/verify_compat_vectors.mjs and Dart's
 * test/contracts/cross_language_compat_test.dart.
 */
class WearCompatVectorsTest {
    private fun compatDir(): File {
        val candidates = listOf(
            File("../../shared_contracts/fixtures/compat"),
            File("shared_contracts/fixtures/compat"),
        )
        return candidates.firstOrNull { it.exists() }
            ?: error("compat fixtures not found from ${File(".").absolutePath}")
    }

    @Test
    fun canonicalJsonAndSha256MatchSharedVectors() {
        val dir = compatDir()
        val doc = JSONObject(File(dir, "vectors.json").readText(Charsets.UTF_8))
        val vectors = doc.getJSONArray("vectors")
        for (i in 0 until vectors.length()) {
            val vector = vectors.getJSONObject(i)
            val file = File(dir, vector.getString("file"))
            val payload = JSONObject(file.readText(Charsets.UTF_8))
            assertEquals(
                "canonical mismatch for ${vector.getString("name")}",
                vector.getString("canonical"),
                WearCanonicalJson.encode(payload),
            )
            assertEquals(
                "sha256 mismatch for ${vector.getString("name")}",
                vector.getString("sha256"),
                WearCanonicalJson.sha256(payload),
            )
        }
    }

    @Test
    fun dateSemanticsMatchSharedVectors() {
        val dir = compatDir()
        val doc = JSONObject(File(dir, "vectors.json").readText(Charsets.UTF_8))
        val dates = doc.getJSONArray("dateSemantics")
        val formatter = DateTimeFormatter
            .ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'")
            .withZone(ZoneOffset.UTC)
        for (i in 0 until dates.length()) {
            val vector = dates.getJSONObject(i)
            val input = vector.getString("input")
            val instant = OffsetDateTime.parse(input).toInstant()
            val epochMs = instant.toEpochMilli()
            assertEquals(
                "epochMs mismatch for ${vector.getString("name")}",
                vector.getLong("epochMs"),
                epochMs,
            )
            assertEquals(
                "utcIso mismatch for ${vector.getString("name")}",
                vector.getString("utcIso"),
                formatter.format(instant),
            )
            assertEquals(
                "dateKey mismatch for ${vector.getString("name")}",
                vector.getString("dateKey"),
                input.substring(0, 10),
            )
            val milestones = vector.optJSONArray("milestones") ?: JSONArray()
            val offsets = vector.getJSONArray("milestoneOffsets")
            for (j in 0 until milestones.length()) {
                val milestone = milestones.getJSONObject(j)
                val target = OffsetDateTime.parse(
                    milestone.getString("targetAt"),
                ).toInstant()
                val offset = target.toEpochMilli() - epochMs
                val expected = offsets.getJSONObject(j)
                assertEquals(
                    "milestone offset mismatch for ${milestone.getString("label")}",
                    expected.getLong("offsetMs"),
                    offset,
                )
            }
        }
    }

    @Test
    fun instantRoundTripIsStable() {
        val instant = Instant.parse("2026-12-31T16:00:00.000Z")
        assertEquals(1798732800000L, instant.toEpochMilli())
    }
}
