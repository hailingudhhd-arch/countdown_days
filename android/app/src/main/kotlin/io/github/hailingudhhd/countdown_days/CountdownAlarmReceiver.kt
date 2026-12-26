package io.github.hailingudhhd.countdown_days

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build

class CountdownAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val eventId = intent.getStringExtra("event_id") ?: return
        val occurrenceMillis = intent.getLongExtra("occurrence_millis", Long.MIN_VALUE)
        if (occurrenceMillis == Long.MIN_VALUE) {
            return
        }
        val payload = CountdownAlarmScheduler.consume(context, eventId, occurrenceMillis) ?: return
        val soundPath = payload.soundPath
        if (soundPath.isNullOrBlank()) {
            CountdownNotification.show(context, payload, ongoingAudio = false)
            return
        }

        val serviceIntent = Intent(context, CountdownSoundService::class.java).apply {
            action = CountdownSoundService.ACTION_PLAY
            putExtra(CountdownSoundService.EXTRA_PAYLOAD_JSON, payload.toJson().toString())
        }
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(serviceIntent)
            } else {
                context.startService(serviceIntent)
            }
        } catch (_: Throwable) {
            // If an OEM blocks background service startup, the deadline must
            // still remain visible instead of disappearing without feedback.
            CountdownNotification.show(context, payload, ongoingAudio = false)
        }
    }
}

class CountdownStopSoundReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.stopService(Intent(context, CountdownSoundService::class.java))
        // One foreground service serializes simultaneous deadline sounds, so
        // the action must clear every queued/active alarm notification too.
        CountdownNotification.cancelAllActive(context)
    }
}

class CountdownSystemEventReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED",
            -> CountdownAlarmScheduler.rescheduleAll(context)
        }
    }
}
