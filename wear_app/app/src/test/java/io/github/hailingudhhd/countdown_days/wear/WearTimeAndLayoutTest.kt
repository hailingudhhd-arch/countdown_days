package io.github.hailingudhhd.countdown_days.wear

import io.github.hailingudhhd.countdown_days.wear.model.WearEvent
import io.github.hailingudhhd.countdown_days.wear.model.WearHomePlanner
import io.github.hailingudhhd.countdown_days.wear.model.WearQuickSwitch
import io.github.hailingudhhd.countdown_days.wear.model.WearMilestone
import io.github.hailingudhhd.countdown_days.wear.model.WearTime
import io.github.hailingudhhd.countdown_days.wear.ui.WearDisplayShape
import io.github.hailingudhhd.countdown_days.wear.ui.WearLayoutPolicy
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

class WearTimeAndLayoutTest {
    private val zone = ZoneId.of("Asia/Shanghai")

    private fun event(
        id: String,
        targetAt: String,
        title: String = id,
        allDay: Boolean = true,
        milestones: List<WearMilestone> = emptyList(),
    ) = WearEvent(
        id = id,
        title = title,
        targetAt = targetAt,
        allDay = allDay,
        repeatRule = "none",
        emoji = "📅",
        colorValue = 1L,
        isPinned = false,
        createdAt = "2026-12-01T00:00:00",
        milestones = milestones,
    )

    @Test
    fun allDayEventIsTodayThroughTheWholeLocalTargetDay() {
        val today = event("today", "2026-12-29T00:00:00", "今天交表")
        assertTrue(WearTime.isToday(today, Instant.parse("2026-12-29T15:59:59Z"), zone))
        assertEquals(0L, WearTime.calendarDaysFromToday(today, Instant.parse("2026-12-29T15:59:59Z"), zone))
        // 16:00Z is midnight Dec 30 in Shanghai.
        assertFalse(WearTime.isToday(today, Instant.parse("2026-12-29T16:00:00Z"), zone))
    }

    @Test
    fun offsetTimestampConvertsToTheWristLocalCalendarDate() {
        val event = event("future", "2027-01-01T09:00:00+08:00", "元旦", allDay = false)
        val now = Instant.parse("2026-12-29T02:00:00Z") // 10:00 Shanghai
        assertEquals(3L, WearTime.calendarDaysFromToday(event, now, zone))
    }

    @Test
    fun allDayImportPreservesWrittenDateRegardlessOfOffset() {
        val event = event("utc", "2026-12-29T00:00:00Z", "午夜")
        assertEquals(LocalDate.of(2026, 12, 29), WearTime.localDate(event.targetAt, ZoneOffset.UTC))
    }

    @Test
    fun homePlannerBuildsTodayRecentAndUpcomingMilestone() {
        val now = Instant.parse("2026-12-29T02:00:00Z")
        val events = listOf(
            event(
                "today",
                "2026-12-29T18:00:00+08:00",
                "今天交表",
                allDay = false,
                milestones = listOf(WearMilestone("交表", "2026-12-29T20:00:00+08:00")),
            ),
            event("tomorrow", "2026-12-30T09:00:00+08:00", "明天出发"),
            event("week", "2027-01-05T09:00:00+08:00", "一周后"),
            event("past", "2026-12-01T09:00:00+08:00", "已过"),
        )
        val home = WearHomePlanner.build(events, now, zone)
        assertEquals("就是今天", home.today.headline)
        assertEquals("今天交表", home.today.subline)
        assertEquals(listOf("tomorrow", "week"), home.recent.map { it.first.id })
        assertEquals("交表", home.milestones.single().milestone.label)
        assertEquals(0L, home.milestones.single().days)
    }

    @Test
    fun homePlannerFallsBackToCountUpWhenAllEventsArePast() {
        val now = Instant.parse("2026-12-29T02:00:00Z")
        val home = WearHomePlanner.build(
            listOf(event("past", "2026-12-20T00:00:00", "纪念日")),
            now,
            zone,
        )
        assertEquals("已过 9 天", home.today.headline)
        assertEquals("纪念日", home.today.subline)
        assertEquals(1, home.recent.size)
    }

    @Test
    fun roundSmallAndSquareLayoutsProduceDistinctReadableMetrics() {
        val round = WearLayoutPolicy.compute(192, 192, 2f, isRound = true)
        assertEquals(WearDisplayShape.ROUND, round.shape)
        assertTrue(round.compact)
        assertEquals("watch_small_round", round.goldenSlug)
        assertTrue(round.horizontalPaddingDp >= 14f)
        assertTrue(round.topPaddingDp >= 22f)
        assertTrue(round.bottomPaddingDp > round.topPaddingDp)

        val roundLarge = WearLayoutPolicy.compute(384, 384, 2f, isRound = true)
        assertFalse(roundLarge.compact)
        assertEquals("watch_round", roundLarge.goldenSlug)
        assertTrue(roundLarge.titleSizeSp > round.titleSizeSp)

        val square = WearLayoutPolicy.compute(180, 180, 2f, isRound = false)
        assertEquals(WearDisplayShape.SQUARE, square.shape)
        assertEquals("watch_small_square", square.goldenSlug)
        assertTrue(square.horizontalPaddingDp < round.horizontalPaddingDp)
        assertTrue(square.titleSizeSp == round.titleSizeSp)
    }

    @Test
    fun quickSwitchSelectsRecentEventWithoutLeavingHome() {
        val now = Instant.parse("2026-12-29T02:00:00Z")
        val events = listOf(
            event("a", "2026-12-30T09:00:00+08:00", "甲"),
            event("b", "2027-01-02T09:00:00+08:00", "乙"),
        )
        val home = WearHomePlanner.build(events, now, zone)
        assertEquals(home.today, WearQuickSwitch.resolve(home.today, home.recent, null))
        assertEquals(home.today, WearQuickSwitch.resolve(home.today, home.recent, 99))
        val second = WearQuickSwitch.resolve(home.today, home.recent, 1)
        assertEquals("还有 4 天", second.headline)
        assertEquals("📅 乙", second.subline)
    }
}
