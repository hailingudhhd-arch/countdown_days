package io.github.hailingudhhd.countdown_days

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import org.json.JSONArray
import java.util.Calendar

internal data class CountdownAlarmSyncResult(
    val scheduledCount: Int,
    val exactAlarmAllowed: Boolean,
)

/**
 * Persistent Android alarm registry.
 *
 * Flutter remains the source of truth for event data. This registry keeps only
 * the compact information Android needs while the Flutter engine is suspended
 * or the application process has been reclaimed.
 */
internal object CountdownAlarmScheduler {
    private const val PREFERENCES = "countdown_alarm_registry_v1"
    private const val PAYLOADS_KEY = "payloads"
    private const val ACTION_ALARM = "io.github.hailingudhhd.countdown_days.action.COUNTDOWN_ALARM"
    private const val EXTRA_EVENT_ID = "event_id"
    private const val EXTRA_OCCURRENCE = "occurrence_millis"
    private const val MISSED_TIMED_GRACE_MILLIS = 5 * 60 * 1000L

    @Synchronized
    fun sync(context: Context, incoming: List<CountdownAlarmPayload>): CountdownAlarmSyncResult {
        val previous = loadAll(context)
        val incomingIds = incoming.mapTo(mutableSetOf(), CountdownAlarmPayload::id)
        previous.keys.filterNot(incomingIds::contains).forEach { cancel(context, it) }

        val now = System.currentTimeMillis()
        val merged = linkedMapOf<String, CountdownAlarmPayload>()
        var scheduledCount = 0
        incoming.forEach { fresh ->
            val old = previous[fresh.id]
            var payload = if (old != null && old.scheduleKey == fresh.scheduleKey) {
                fresh.copy(lastFiredOccurrenceMillis = old.lastFiredOccurrenceMillis)
            } else {
                fresh
            }

            // The receiver may already have advanced a repeating all-day item
            // while Dart still regards today's midnight as the active target.
            if (
                old != null &&
                old.scheduleKey == fresh.scheduleKey &&
                old.triggerAtMillis > payload.triggerAtMillis
            ) {
                payload = payload.copy(triggerAtMillis = old.triggerAtMillis)
            }

            val resolved = resolveForScheduling(payload, now)
            if (resolved == null) {
                cancel(context, payload.id)
                merged[payload.id] = payload
            } else {
                val (updatedPayload, fireAtMillis) = resolved
                merged[updatedPayload.id] = updatedPayload
                schedulePendingIntent(context, updatedPayload, fireAtMillis)
                scheduledCount += 1
            }
        }
        saveAll(context, merged)
        return CountdownAlarmSyncResult(
            scheduledCount = scheduledCount,
            exactAlarmAllowed = canScheduleExactAlarms(context),
        )
    }

    /** Marks one occurrence as fired and atomically arms the next recurrence. */
    @Synchronized
    fun consume(
        context: Context,
        eventId: String,
        occurrenceMillis: Long,
    ): CountdownAlarmPayload? {
        val payloads = loadAll(context)
        val current = payloads[eventId] ?: return null
        if (current.triggerAtMillis != occurrenceMillis) {
            return null
        }

        val fired = current.copy(lastFiredOccurrenceMillis = occurrenceMillis)
        val next = nextOccurrenceAfter(fired, occurrenceMillis)
        if (next == null) {
            payloads[eventId] = fired
        } else {
            val advanced = fired.copy(triggerAtMillis = next)
            payloads[eventId] = advanced
            schedulePendingIntent(context, advanced, next)
        }
        saveAll(context, payloads)
        return current
    }

    /** Rebuilds pending intents after reboot, wall-clock changes, or an update. */
    @Synchronized
    fun rescheduleAll(context: Context): CountdownAlarmSyncResult {
        val payloads = loadAll(context)
        val rebuilt = linkedMapOf<String, CountdownAlarmPayload>()
        val now = System.currentTimeMillis()
        var scheduledCount = 0
        payloads.values.forEach { stored ->
            val relevant = relevantOccurrence(stored, now)
            val candidate = stored.copy(triggerAtMillis = relevant)
            val resolved = resolveForScheduling(candidate, now)
            if (resolved == null) {
                cancel(context, stored.id)
                rebuilt[stored.id] = candidate
            } else {
                val (updatedPayload, fireAtMillis) = resolved
                rebuilt[updatedPayload.id] = updatedPayload
                schedulePendingIntent(context, updatedPayload, fireAtMillis)
                scheduledCount += 1
            }
        }
        saveAll(context, rebuilt)
        return CountdownAlarmSyncResult(scheduledCount, canScheduleExactAlarms(context))
    }

    @Synchronized
    fun notificationIds(context: Context): List<Int> {
        return loadAll(context).values.map(CountdownAlarmPayload::notificationId)
    }

    private fun resolveForScheduling(
        payload: CountdownAlarmPayload,
        now: Long,
    ): Pair<CountdownAlarmPayload, Long>? {
        var current = payload
        if (current.lastFiredOccurrenceMillis == current.triggerAtMillis) {
            val next = nextOccurrenceAfter(current, current.triggerAtMillis) ?: return null
            current = current.copy(triggerAtMillis = next)
        }

        if (current.triggerAtMillis > now) {
            return current to current.triggerAtMillis
        }
        if (current.allDay && isSameLocalDay(current.triggerAtMillis, now)) {
            return current to (now + 1_000L)
        }
        if (
            current.repeatRule == "none" &&
            now - current.triggerAtMillis <= MISSED_TIMED_GRACE_MILLIS
        ) {
            return current to (now + 1_000L)
        }
        val next = nextOccurrenceAfter(current, now) ?: return null
        val advanced = current.copy(triggerAtMillis = next)
        return advanced to next
    }

    private fun relevantOccurrence(payload: CountdownAlarmPayload, now: Long): Long {
        val base = baseCalendar(payload)
        if (!hasPassed(payload, base, now) || payload.repeatRule == "none") {
            return base.timeInMillis
        }

        return when (payload.repeatRule) {
            "weekly" -> {
                while (hasPassed(payload, base, now)) {
                    base.add(Calendar.DAY_OF_MONTH, 7)
                }
                base.timeInMillis
            }

            "monthly" -> monthlyOccurrenceAtOrAfter(payload, now)
            "yearly" -> yearlyOccurrenceAtOrAfter(payload, now)
            else -> base.timeInMillis
        }
    }

    private fun nextOccurrenceAfter(payload: CountdownAlarmPayload, reference: Long): Long? {
        return when (payload.repeatRule) {
            "weekly" -> Calendar.getInstance().run {
                timeInMillis = payload.triggerAtMillis
                do {
                    add(Calendar.DAY_OF_MONTH, 7)
                } while (timeInMillis <= reference)
                timeInMillis
            }

            "monthly" -> monthlyOccurrenceStrictlyAfter(payload, reference)
            "yearly" -> yearlyOccurrenceStrictlyAfter(payload, reference)
            else -> null
        }
    }

    private fun monthlyOccurrenceAtOrAfter(payload: CountdownAlarmPayload, now: Long): Long {
        val baseMonthIndex = payload.targetYear * 12 + payload.targetMonth - 1
        val nowCalendar = Calendar.getInstance().apply { timeInMillis = now }
        var monthIndex = maxOf(
            baseMonthIndex,
            nowCalendar.get(Calendar.YEAR) * 12 + nowCalendar.get(Calendar.MONTH),
        )
        var candidate = calendarForMonthIndex(payload, monthIndex)
        if (hasPassed(payload, candidate, now)) {
            monthIndex += 1
            candidate = calendarForMonthIndex(payload, monthIndex)
        }
        return candidate.timeInMillis
    }

    private fun monthlyOccurrenceStrictlyAfter(payload: CountdownAlarmPayload, reference: Long): Long {
        val referenceCalendar = Calendar.getInstance().apply { timeInMillis = reference }
        var monthIndex = referenceCalendar.get(Calendar.YEAR) * 12 + referenceCalendar.get(Calendar.MONTH)
        var candidate: Calendar
        do {
            monthIndex += 1
            candidate = calendarForMonthIndex(payload, monthIndex)
        } while (candidate.timeInMillis <= reference)
        return candidate.timeInMillis
    }

    private fun yearlyOccurrenceAtOrAfter(payload: CountdownAlarmPayload, now: Long): Long {
        val nowCalendar = Calendar.getInstance().apply { timeInMillis = now }
        var year = maxOf(payload.targetYear, nowCalendar.get(Calendar.YEAR))
        var candidate = calendarForYear(payload, year)
        if (hasPassed(payload, candidate, now)) {
            year += 1
            candidate = calendarForYear(payload, year)
        }
        return candidate.timeInMillis
    }

    private fun yearlyOccurrenceStrictlyAfter(payload: CountdownAlarmPayload, reference: Long): Long {
        val referenceCalendar = Calendar.getInstance().apply { timeInMillis = reference }
        var year = referenceCalendar.get(Calendar.YEAR)
        var candidate: Calendar
        do {
            year += 1
            candidate = calendarForYear(payload, year)
        } while (candidate.timeInMillis <= reference)
        return candidate.timeInMillis
    }

    private fun baseCalendar(payload: CountdownAlarmPayload): Calendar {
        return Calendar.getInstance().apply {
            clear()
            set(
                payload.targetYear,
                payload.targetMonth - 1,
                payload.targetDay,
                payload.targetHour,
                payload.targetMinute,
                payload.targetSecond,
            )
            set(Calendar.MILLISECOND, 0)
        }
    }

    private fun calendarForMonthIndex(
        payload: CountdownAlarmPayload,
        monthIndex: Int,
    ): Calendar {
        val year = Math.floorDiv(monthIndex, 12)
        val month = Math.floorMod(monthIndex, 12)
        return Calendar.getInstance().apply {
            clear()
            set(year, month, 1, payload.targetHour, payload.targetMinute, payload.targetSecond)
            val clampedDay = payload.targetDay.coerceAtMost(getActualMaximum(Calendar.DAY_OF_MONTH))
            set(Calendar.DAY_OF_MONTH, clampedDay)
            set(Calendar.MILLISECOND, 0)
        }
    }

    private fun calendarForYear(payload: CountdownAlarmPayload, year: Int): Calendar {
        return Calendar.getInstance().apply {
            clear()
            set(year, payload.targetMonth - 1, 1, payload.targetHour, payload.targetMinute, payload.targetSecond)
            val clampedDay = payload.targetDay.coerceAtMost(getActualMaximum(Calendar.DAY_OF_MONTH))
            set(Calendar.DAY_OF_MONTH, clampedDay)
            set(Calendar.MILLISECOND, 0)
        }
    }

    private fun hasPassed(
        payload: CountdownAlarmPayload,
        candidate: Calendar,
        now: Long,
    ): Boolean {
        if (!payload.allDay) {
            return candidate.timeInMillis < now
        }
        val current = Calendar.getInstance().apply { timeInMillis = now }
        return localDateKey(candidate) < localDateKey(current)
    }

    private fun isSameLocalDay(left: Long, right: Long): Boolean {
        val leftCalendar = Calendar.getInstance().apply { timeInMillis = left }
        val rightCalendar = Calendar.getInstance().apply { timeInMillis = right }
        return localDateKey(leftCalendar) == localDateKey(rightCalendar)
    }

    private fun localDateKey(calendar: Calendar): Int {
        return calendar.get(Calendar.YEAR) * 512 + calendar.get(Calendar.DAY_OF_YEAR)
    }

    private fun schedulePendingIntent(
        context: Context,
        payload: CountdownAlarmPayload,
        fireAtMillis: Long,
    ) {
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val operation = pendingIntent(context, payload, PendingIntent.FLAG_UPDATE_CURRENT)
        if (canScheduleExactAlarms(context)) {
            alarmManager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAtMillis, operation)
        } else {
            // Permission remains the user's decision. Until it is granted,
            // Android still keeps a battery-friendly inexact reminder instead
            // of silently dropping the countdown.
            alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, fireAtMillis, operation)
        }
    }

    private fun canScheduleExactAlarms(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return true
        }
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return alarmManager.canScheduleExactAlarms()
    }

    private fun cancel(context: Context, eventId: String) {
        val intent = Intent(context, CountdownAlarmReceiver::class.java).apply {
            action = ACTION_ALARM
            data = Uri.parse("countdown-days://alarm/${Uri.encode(eventId)}")
        }
        val existing = PendingIntent.getBroadcast(
            context,
            eventId.hashCode(),
            intent,
            PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE,
        ) ?: return
        val alarmManager = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.cancel(existing)
        existing.cancel()
    }

    private fun pendingIntent(
        context: Context,
        payload: CountdownAlarmPayload,
        updateFlag: Int,
    ): PendingIntent {
        val intent = Intent(context, CountdownAlarmReceiver::class.java).apply {
            action = ACTION_ALARM
            data = Uri.parse("countdown-days://alarm/${Uri.encode(payload.id)}")
            putExtra(EXTRA_EVENT_ID, payload.id)
            putExtra(EXTRA_OCCURRENCE, payload.triggerAtMillis)
        }
        return PendingIntent.getBroadcast(
            context,
            payload.id.hashCode(),
            intent,
            updateFlag or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun loadAll(context: Context): LinkedHashMap<String, CountdownAlarmPayload> {
        val encoded = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .getString(PAYLOADS_KEY, null) ?: return linkedMapOf()
        return try {
            val array = JSONArray(encoded)
            LinkedHashMap<String, CountdownAlarmPayload>(array.length()).apply {
                for (index in 0 until array.length()) {
                    val payload = CountdownAlarmPayload.fromJson(array.getJSONObject(index))
                    put(payload.id, payload)
                }
            }
        } catch (_: Throwable) {
            // A damaged alarm index must never prevent the Flutter data store
            // from opening. The next foreground sync reconstructs this file.
            linkedMapOf()
        }
    }

    private fun saveAll(
        context: Context,
        payloads: Map<String, CountdownAlarmPayload>,
    ) {
        val array = JSONArray()
        payloads.values.forEach { array.put(it.toJson()) }
        context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            .edit()
            .putString(PAYLOADS_KEY, array.toString())
            .apply()
    }
}
