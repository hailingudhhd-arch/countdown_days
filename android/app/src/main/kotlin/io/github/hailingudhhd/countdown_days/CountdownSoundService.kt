package io.github.hailingudhhd.countdown_days

import android.app.Service
import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.os.IBinder
import android.os.PowerManager
import org.json.JSONObject
import java.io.File
import java.util.ArrayDeque

/**
 * Short-lived foreground player used only for deadline sounds.
 *
 * It intentionally does not host a Flutter engine or libmpv. Android's native
 * MediaPlayer keeps the background path small and avoids loading the full UI
 * process merely to play an alarm.
 */
class CountdownSoundService : Service() {
    companion object {
        const val ACTION_PLAY = "io.github.hailingudhhd.countdown_days.action.PLAY_COUNTDOWN_SOUND"
        const val EXTRA_PAYLOAD_JSON = "payload_json"
    }

    private val queue = ArrayDeque<CountdownAlarmPayload>()
    private var player: MediaPlayer? = null
    private var activePayload: CountdownAlarmPayload? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action != ACTION_PLAY) {
            stopSelf(startId)
            return START_NOT_STICKY
        }
        val encoded = intent.getStringExtra(EXTRA_PAYLOAD_JSON)
        val payload = try {
            encoded?.let { CountdownAlarmPayload.fromJson(JSONObject(it)) }
        } catch (_: Throwable) {
            null
        }
        if (payload == null) {
            stopSelf(startId)
            return START_NOT_STICKY
        }

        queue.addLast(payload)
        // startForeground must happen promptly even when another item is still
        // playing; each item remains visible under its own notification ID.
        CountdownNotification.show(this, payload, ongoingAudio = true)
        if (activePayload == null) {
            playNext()
        }
        return START_NOT_STICKY
    }

    private fun playNext() {
        releasePlayer()
        val payload = queue.pollFirst()
        if (payload == null) {
            activePayload = null
            stopSelf()
            return
        }
        activePayload = payload
        startForeground(
            payload.notificationId,
            CountdownNotification.build(this, payload, ongoingAudio = true),
        )

        val mediaPlayer = MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            setOnPreparedListener { prepared -> prepared.start() }
            setOnCompletionListener { finishCurrent() }
            setOnErrorListener { _, _, _ ->
                finishCurrent()
                true
            }
        }
        player = mediaPlayer
        try {
            setMediaSource(mediaPlayer, payload.soundPath)
            mediaPlayer.prepareAsync()
        } catch (_: Throwable) {
            finishCurrent()
        }
    }

    private fun setMediaSource(mediaPlayer: MediaPlayer, source: String?) {
        if (source.isNullOrBlank()) {
            mediaPlayer.setDataSource(
                this,
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            )
            return
        }
        if (source.startsWith("assets/")) {
            assets.openFd("flutter_assets/$source").use { descriptor ->
                mediaPlayer.setDataSource(
                    descriptor.fileDescriptor,
                    descriptor.startOffset,
                    descriptor.length,
                )
            }
            return
        }
        val file = File(source)
        if (!file.isFile || file.length() == 0L) {
            mediaPlayer.setDataSource(
                this,
                RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM),
            )
            return
        }
        mediaPlayer.setDataSource(file.absolutePath)
    }

    private fun finishCurrent() {
        val finished = activePayload
        releasePlayer()
        if (finished != null) {
            CountdownNotification.show(this, finished, ongoingAudio = false)
        }
        activePayload = null
        if (queue.isEmpty()) {
            @Suppress("DEPRECATION")
            stopForeground(false)
            stopSelf()
        } else {
            playNext()
        }
    }

    private fun releasePlayer() {
        val current = player
        player = null
        if (current != null) {
            try {
                current.stop()
            } catch (_: Throwable) {
                // It may still be preparing or may already have completed.
            }
            current.reset()
            current.release()
        }
    }

    override fun onDestroy() {
        queue.clear()
        activePayload = null
        releasePlayer()
        @Suppress("DEPRECATION")
        stopForeground(true)
        super.onDestroy()
    }
}
