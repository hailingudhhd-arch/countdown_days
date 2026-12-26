package io.github.hailingudhhd.countdown_days

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File

/** Lightweight Android framework player for foreground previews. */
internal class AndroidPreviewAudioController(
    context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler {
    private val applicationContext = context.applicationContext
    private val channel = MethodChannel(messenger, CHANNEL)
    private val handler = Handler(Looper.getMainLooper())
    private var player: MediaPlayer? = null
    private var disposed = false

    private val positionTicker = object : Runnable {
        override fun run() {
            val current = player ?: return
            try {
                channel.invokeMethod(
                    "onPosition",
                    mapOf(
                        "positionMillis" to current.currentPosition.toLong(),
                        "durationMillis" to current.duration.coerceAtLeast(0).toLong(),
                    ),
                )
                if (current.isPlaying) {
                    handler.postDelayed(this, POSITION_INTERVAL_MILLIS)
                }
            } catch (_: Throwable) {
                // A concurrent stop/dispose owns the player state.
            }
        }
    }

    init {
        channel.setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("audio_disposed", "Android preview player is disposed", null)
            return
        }
        when (call.method) {
            "play" -> play(call, result)
            "stop" -> {
                releasePlayer()
                result.success(null)
            }

            "dispose" -> {
                dispose()
                result.success(null)
            }

            else -> result.notImplemented()
        }
    }

    private fun play(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val volume = (call.argument<Number>("volume")?.toFloat() ?: 0.8f).coerceIn(0f, 1f)
        if (path.isNullOrBlank()) {
            result.error("invalid_audio_path", "Audio path is empty", null)
            return
        }
        val file = File(path)
        if (!file.isFile || file.length() == 0L) {
            result.error("audio_not_found", "Audio file does not exist or is empty", null)
            return
        }

        releasePlayer()
        val mediaPlayer = MediaPlayer().apply {
            setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_MEDIA)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            setVolume(volume, volume)
            setOnPreparedListener { prepared ->
                try {
                    prepared.start()
                    channel.invokeMethod(
                        "onStarted",
                        mapOf("durationMillis" to prepared.duration.coerceAtLeast(0).toLong()),
                    )
                    handler.removeCallbacks(positionTicker)
                    handler.post(positionTicker)
                } catch (error: Throwable) {
                    reportPlaybackError(
                        "audio_playback_failed",
                        error.message ?: "Unable to start audio",
                    )
                }
            }
            setOnCompletionListener {
                channel.invokeMethod("onCompleted", null)
                releasePlayer()
            }
            setOnErrorListener { _, what, extra ->
                reportPlaybackError(
                    classifyPlaybackError(what, extra),
                    "MediaPlayer error $what/$extra",
                )
                true
            }
        }
        player = mediaPlayer
        try {
            mediaPlayer.setDataSource(file.absolutePath)
            mediaPlayer.prepareAsync()
            result.success(null)
        } catch (error: Throwable) {
            releasePlayer()
            result.error(
                "audio_open_failed",
                error.message ?: "Unable to open audio",
                null,
            )
        }
    }

    private fun classifyPlaybackError(what: Int, extra: Int): String {
        if (what == MediaPlayer.MEDIA_ERROR_SERVER_DIED) {
            return "audio_playback_failed"
        }
        return when (extra) {
            MediaPlayer.MEDIA_ERROR_IO,
            MediaPlayer.MEDIA_ERROR_MALFORMED,
            MediaPlayer.MEDIA_ERROR_UNSUPPORTED -> "audio_decode_failed"
            MediaPlayer.MEDIA_ERROR_TIMED_OUT -> "audio_playback_failed"
            else -> if (what == MediaPlayer.MEDIA_ERROR_UNKNOWN) {
                "audio_playback_failed"
            } else {
                "audio_decode_failed"
            }
        }
    }

    private fun reportPlaybackError(code: String, message: String) {
        try {
            channel.invokeMethod(
                "onPlaybackError",
                mapOf("code" to code, "message" to message),
            )
        } catch (_: Throwable) {
            // The engine may already be detached; the player still resets.
        } finally {
            releasePlayer()
        }
    }

    private fun releasePlayer() {
        handler.removeCallbacks(positionTicker)
        val current = player
        player = null
        if (current != null) {
            current.setOnPreparedListener(null)
            current.setOnCompletionListener(null)
            current.setOnErrorListener(null)
            try {
                current.stop()
            } catch (_: Throwable) {
                // Stopping an unprepared/already completed MediaPlayer throws.
            }
            current.reset()
            current.release()
        }
    }

    fun dispose() {
        if (disposed) {
            return
        }
        disposed = true
        releasePlayer()
        channel.setMethodCallHandler(null)
    }

    private companion object {
        const val CHANNEL = "countdown_days/android_audio"
        const val POSITION_INTERVAL_MILLIS = 200L
    }
}
