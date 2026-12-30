package io.github.hailingudhhd.countdown_days.wear.model

import java.time.Instant
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.OffsetDateTime
import java.time.ZoneId
import java.time.ZonedDateTime
import java.time.format.DateTimeParseException
import java.time.temporal.ChronoUnit

/** Parses the shared Flutter ISO-8601 local/offset timestamps on the wrist. */
object WearTime {
    fun parse(value: String, zone: ZoneId = ZoneId.systemDefault()): Instant? {
        if (value.isBlank()) return null
        return try {
            Instant.parse(value)
        } catch (_: DateTimeParseException) {
            try {
                OffsetDateTime.parse(value).toInstant()
            } catch (_: DateTimeParseException) {
                try {
                    ZonedDateTime.parse(value).toInstant()
                } catch (_: DateTimeParseException) {
                    try {
                        LocalDateTime.parse(value).atZone(zone).toInstant()
                    } catch (_: DateTimeParseException) {
                        try {
                            LocalDate.parse(value).atStartOfDay(zone).toInstant()
                        } catch (_: DateTimeParseException) {
                            null
                        }
                    }
                }
            }
        }
    }

    fun localDate(value: String, zone: ZoneId = ZoneId.systemDefault()): LocalDate? =
        parse(value, zone)?.atZone(zone)?.toLocalDate()

    /**
     * Whole calendar days from today to [event]'s local date.
     * All-day and timed events both use their written local date, matching
     * CountdownEvent's all-day rule in shared_contracts.
     */
    fun calendarDaysFromToday(
        event: WearEvent,
        now: Instant = Instant.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): Long? {
        val targetDate = parse(event.targetAt, zone)?.atZone(zone)?.toLocalDate() ?: return null
        val today = now.atZone(zone).toLocalDate()
        return ChronoUnit.DAYS.between(today, targetDate)
    }

    fun isToday(
        event: WearEvent,
        now: Instant = Instant.now(),
        zone: ZoneId = ZoneId.systemDefault(),
    ): Boolean = calendarDaysFromToday(event, now, zone) == 0L
}

data class TodayCountdown(
    val event: WearEvent?,
    val days: Long?,
    val headline: String,
    val subline: String,
)

data class MilestoneEntry(
    val eventTitle: String,
    val milestone: WearMilestone,
    val days: Long?,
    val targetAt: Instant,
)

data class WearHomeSnapshot(
    val today: TodayCountdown,
    val recent: List<Pair<WearEvent, Long?>>,
    val milestones: List<MilestoneEntry>,
)

object WearQuickSwitch {
    /** Pure helper for the wrist home quick-switch strip; null selects today's default. */
    fun resolve(
        defaultToday: TodayCountdown,
        recent: List<Pair<WearEvent, Long?>>,
        index: Int?,
    ): TodayCountdown {
        if (index == null || index !in recent.indices) return defaultToday
        val (event, days) = recent[index]
        return TodayCountdown(
            event = event,
            days = days,
            headline = when {
                days == null -> "日期待定"
                days == 0L -> "就是今天"
                days > 0L -> "还有 $days 天"
                else -> "已过 ${-days} 天"
            },
            subline = "${event.emoji} ${event.title}",
        )
    }
}

object WearHomePlanner {
    fun build(
        events: List<WearEvent>,
        now: Instant = Instant.now(),
        zone: ZoneId = ZoneId.systemDefault(),
        maxRecent: Int = 3,
        maxMilestones: Int = 2,
    ): WearHomeSnapshot {
        val today = now.atZone(zone).toLocalDate()
        val dated = events.mapNotNull { event ->
            val date = WearTime.localDate(event.targetAt, zone) ?: return@mapNotNull null
            Triple(event, date, ChronoUnit.DAYS.between(today, date))
        }
        val todayEvent = dated
            .filter { it.third == 0L }
            .sortedWith(compareByDescending<Triple<WearEvent, LocalDate, Long>> { it.first.isPinned }
                .thenBy { it.first.targetAt })
            .firstOrNull()
        val future = dated.filter { it.third > 0L }
            .sortedWith(compareBy<Triple<WearEvent, LocalDate, Long>> { it.third }
                .thenByDescending { it.first.isPinned })
        val fallbackPast = dated.filter { it.third < 0L }
            .sortedByDescending { it.third }

        val todayCountdown = when {
            todayEvent != null -> TodayCountdown(
                event = todayEvent.first,
                days = 0L,
                headline = "就是今天",
                subline = todayEvent.first.title,
            )
            future.isNotEmpty() -> {
                val next = future.first()
                TodayCountdown(
                    event = next.first,
                    days = next.third,
                    headline = "还有 ${next.third} 天",
                    subline = "${next.first.emoji} ${next.first.title}",
                )
            }
            fallbackPast.isNotEmpty() -> {
                val past = fallbackPast.first()
                TodayCountdown(
                    event = past.first,
                    days = past.third,
                    headline = "已过 ${-past.third} 天",
                    subline = "${past.first.emoji} ${past.first.title}",
                )
            }
            else -> TodayCountdown(null, null, "暂无倒数", "从手机同步或添加事件")
        }

        val recentSource = if (future.isNotEmpty()) future else fallbackPast
        val recent = recentSource.take(maxRecent).map { it.first to it.third }

        val milestoneEntries = mutableListOf<MilestoneEntry>()
        for (event in events) {
            for (milestone in event.milestones) {
                val instant = WearTime.parse(milestone.targetAt, zone) ?: continue
                if (instant.isAfter(now)) {
                    val date = instant.atZone(zone).toLocalDate()
                    milestoneEntries += MilestoneEntry(
                        eventTitle = event.title,
                        milestone = milestone,
                        days = ChronoUnit.DAYS.between(today, date),
                        targetAt = instant,
                    )
                }
            }
        }
        milestoneEntries.sortBy { it.targetAt }
        return WearHomeSnapshot(
            today = todayCountdown,
            recent = recent,
            milestones = milestoneEntries.take(maxMilestones),
        )
    }
}
