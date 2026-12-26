package io.github.hailingudhhd.countdown_days

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build

internal object CountdownNotification {
    private const val DEFAULT_CHANNEL_ID = "countdown_alerts_v1"
    private const val CUSTOM_AUDIO_CHANNEL_ID = "countdown_custom_audio_v1"

    fun ensureChannels(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            return
        }
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val alarmAttributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ALARM)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val defaultChannel = NotificationChannel(
            DEFAULT_CHANNEL_ID,
            "倒数日到期提醒",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "倒数结束时显示通知并播放系统提醒声"
            enableVibration(true)
            setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM), alarmAttributes)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        val customAudioChannel = NotificationChannel(
            CUSTOM_AUDIO_CHANNEL_ID,
            "倒数日自定义音乐",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "倒数结束时由应用前台音频服务播放所选音乐"
            enableVibration(true)
            setSound(null, null)
            lockscreenVisibility = Notification.VISIBILITY_PUBLIC
        }
        manager.createNotificationChannels(listOf(defaultChannel, customAudioChannel))
    }

    fun build(
        context: Context,
        payload: CountdownAlarmPayload,
        ongoingAudio: Boolean,
    ): Notification {
        ensureChannels(context)
        val hasCustomAudio = !payload.soundPath.isNullOrBlank()
        val channelId = if (hasCustomAudio) CUSTOM_AUDIO_CHANNEL_ID else DEFAULT_CHANNEL_ID
        val openIntent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
            putExtra("countdown_event_id", payload.id)
        }
        val openPendingIntent = PendingIntent.getActivity(
            context,
            payload.id.hashCode(),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(context, channelId)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(context)
        }
        builder
            .setSmallIcon(android.R.drawable.ic_lock_idle_alarm)
            .setColor(Color.rgb(101, 85, 143))
            .setContentTitle("${payload.emoji} ${payload.title}")
            .setContentText(
                payload.soundName?.let { "倒数时间到了 · $it" } ?: "倒数时间到了",
            )
            .setContentIntent(openPendingIntent)
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setAutoCancel(!ongoingAudio)
            .setOngoing(ongoingAudio)
            .setOnlyAlertOnce(ongoingAudio)
            .setWhen(payload.triggerAtMillis)
            .setShowWhen(true)

        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) {
            @Suppress("DEPRECATION")
            builder.setPriority(Notification.PRIORITY_MAX)
            if (!hasCustomAudio) {
                builder.setSound(RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM))
            }
        }
        if (ongoingAudio) {
            val stopIntent = Intent(context, CountdownStopSoundReceiver::class.java).apply {
                action = "io.github.hailingudhhd.countdown_days.action.STOP_COUNTDOWN_SOUND"
            }
            val stopPendingIntent = PendingIntent.getBroadcast(
                context,
                payload.notificationId,
                stopIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            builder.addAction(
                Notification.Action.Builder(
                    android.R.drawable.ic_media_pause,
                    "停止声音",
                    stopPendingIntent,
                ).build(),
            )
        }
        return builder.build()
    }

    fun show(context: Context, payload: CountdownAlarmPayload, ongoingAudio: Boolean) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(payload.notificationId, build(context, payload, ongoingAudio))
    }

    fun cancel(context: Context, notificationId: Int) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.cancel(notificationId)
    }

    fun cancelAllActive(context: Context) {
        val manager = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        CountdownAlarmScheduler.notificationIds(context).forEach(manager::cancel)
    }
}
