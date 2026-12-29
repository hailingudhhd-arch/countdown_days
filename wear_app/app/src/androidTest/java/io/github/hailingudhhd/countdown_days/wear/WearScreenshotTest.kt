package io.github.hailingudhhd.countdown_days.wear

import android.graphics.Bitmap
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.unit.dp
import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearMilestone
import io.github.hailingudhhd.countdown_days.wear.model.WearSyncStatus
import io.github.hailingudhhd.countdown_days.wear.ui.WearColors
import io.github.hailingudhhd.countdown_days.wear.ui.WearHomeScreen
import io.github.hailingudhhd.countdown_days.wear.ui.WearLayoutPolicy
import io.github.hailingudhhd.countdown_days.wear.ui.WearTheme
import org.junit.Rule
import org.junit.Test
import java.io.File
import java.io.FileOutputStream
import java.time.LocalDate
import java.time.ZoneId

/**
 * Small-screen screenshot regression tests. Execute on a Wear OS emulator
 * (API 30-33) with `connectedDebugAndroidTest`; images are written to the
 * instrumentation external files dir under `wear-screenshots/` so CI can
 * archive round, square and compact baselines for pixel diffing.
 */
class WearScreenshotTest {
    @get:Rule
    val compose = createComposeRule()

    private fun demoSnapshot(): WearCacheSnapshot {
        val zone = ZoneId.systemDefault()
        val today = LocalDate.now(zone)
        fun iso(offsetDays: Long, hour: Int = 9): String =
            today.plusDays(offsetDays).atTime(hour, 0).atZone(zone).toOffsetDateTime().toString()
        val events = listOf(
            WearEvent(
                id = "today", title = "今天交表", targetAt = iso(0, 18),
                allDay = false, repeatRule = "none", emoji = "📅",
                colorValue = 1L, isPinned = true, createdAt = iso(-5),
            ),
            WearEvent(
                id = "tomorrow", title = "明天出发", targetAt = iso(1),
                allDay = true, repeatRule = "none", emoji = "🎯",
                colorValue = 2L, isPinned = false, createdAt = iso(-4),
            ),
            WearEvent(
                id = "week", title = "周末见朋友", targetAt = iso(4),
                allDay = true, repeatRule = "none", emoji = "☕",
                colorValue = 3L, isPinned = false, createdAt = iso(-3),
                milestones = listOf(WearMilestone("买票", iso(2, 12))),
            ),
        )
        return WearCacheSnapshot(
            events = events,
            revision = 5,
            cachedAt = "2026-12-29T09:00:00Z",
            status = WearSyncStatus.SYNCED,
            resourceDigests = mapOf("assets/sounds/alert.wav" to "a".repeat(64)),
        )
    }

    private fun capture(shapeName: String, widthDp: Int, heightDp: Int) {
        val round = shapeName.contains("round")
        val metrics = WearLayoutPolicy.compute(widthDp, heightDp, 2f, round)
        compose.setContent {
            WearTheme {
                Box(
                    modifier = Modifier
                        .size(widthDp.dp, heightDp.dp)
                        .clip(if (round) CircleShape else RoundedCornerShape(18.dp))
                        .background(WearColors.Background)
                        .testTag("wear-screen"),
                ) {
                    WearHomeScreen(
                        snapshot = demoSnapshot(),
                        metrics = metrics,
                        onEventClick = {},
                        onAdvanced = {},
                        onRequestSync = {},
                    )
                }
            }
        }
        compose.onNodeWithText("就是今天").assertIsDisplayed()
        val bitmap = compose.onNodeWithTag("wear-screen").captureToImage().asAndroidBitmap()
        val dir = File(
            androidx.test.platform.app.InstrumentationRegistry.getInstrumentation()
                .targetContext.getExternalFilesDir(null),
            "wear-screenshots",
        ).apply { mkdirs() }
        val file = File(dir, "${metrics.goldenSlug}.png")
        FileOutputStream(file).use { output ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
        }
        check(file.length() > 0) { "screenshot was not written: ${file.absolutePath}" }
        check(bitmap.width > 0 && bitmap.height > 0)
    }

    @Test
    fun roundSmallScreenshot() = capture("round", 192, 192)

    @Test
    fun squareSmallScreenshot() = capture("square", 180, 180)

    @Test
    fun roundLargeScreenshot() = capture("round", 384, 384)
}
