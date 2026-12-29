package io.github.hailingudhhd.countdown_days.wear.notify

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.os.Build
import androidx.core.app.NotificationCompat
import io.github.hailingudhhd.countdown_days.wear.model.WearCacheSnapshot
import io.github.hailingudhhd.countdown_days.wear.model.WearTime

/**
 * Low-interruption wrist notification: at most one summary per day, no sound
 * or continuous alerting, and only when a cached event is actually today.
 */
object WearNotificationController {
    private const val CHANNEL_ID = "countdown_wear_reminders"
    private const val PREFS = "countdown_wear_notify"
    private const val LAST_NOTIFIED_KEY = "last_notified_day_event"

    fun ensureChannel(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java)
        if (manager.getNotificationChannel(CHANNEL_ID) != null) return
        manager.createNotificationChannel(
            NotificationChannel(
                CHANNEL_ID,
                "今日倒数",
                NotificationManager.IMPORTANCE_DEFAULT,
            ).apply {
                description = "手表端每日一次今日倒数摘要"
                setShowBadge(false)
                enableVibration(false)
                setSound(null, null)
            },
        )
    }

    fun showIfNeeded(context: Context, snapshot: WearCacheSnapshot) {
        val todayEvent = snapshot.events.firstOrNull { WearTime.isToday(it) } ?: return
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val todayKey = todayEvent.id + "@" + java.time.LocalDate.now().toString()
        if (prefs.getString(LAST_NOTIFIED_KEY, null) == todayKey) return
        ensureChannel(context)
        val notification = NotificationCompat.Builder(context, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.ic_popup_reminder)
            .setContentTitle("今天：${todayEvent.title}")
            .setContentText("${todayEvent.emoji} 今日倒数已到")
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setOnlyAlertOnce(true)
            .setLocalOnly(true)
            .setPriority(NotificationCompat.PRIORITY_DEFAULT)
            .build()
        context.getSystemService(NotificationManager::class.java)
            .notify(NOTIFICATION_ID, notification)
        prefs.edit().putString(LAST_NOTIFIED_KEY, todayKey).apply()
    }

    private const val NOTIFICATION_ID = 4102
}
