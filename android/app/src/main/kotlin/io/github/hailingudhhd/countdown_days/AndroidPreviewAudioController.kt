package io.github.hailingudhhd.countdown_days

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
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
    private val audioManager =
        applicationContext.getSystemService(Context.AUDIO_SERVICE) as AudioManager
    private val audioAttributes = AudioAttributes.Builder()
        .setUsage(AudioAttributes.USAGE_MEDIA)
        .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
        .build()
    private val audioFocusListener = AudioManager.OnAudioFocusChangeListener { focusChange ->
        handler.post { handleAudioFocusChange(focusChange) }
    }
    private var audioFocusRequest: AudioFocusRequest? = null
    private var hasAudioFocus = false
    private var playbackVolume = 0.8f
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
        if (!requestAudioFocus()) {
            result.error(
                "audio_focus_denied",
                "Another app is currently using audio focus",
                null,
            )
            return
        }
        playbackVolume = volume
        val mediaPlayer = MediaPlayer().apply {
            setAudioAttributes(audioAttributes)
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

    private fun handleAudioFocusChange(focusChange: Int) {
        when (focusChange) {
            AudioManager.AUDIOFOCUS_LOSS,
            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT -> {
                val current = player ?: return
                player = null
                try {
                    channel.invokeMethod("onCompleted", null)
                } catch (_: Throwable) {
                    // The engine may already be detached; the player still resets.
                }
                releasePlayer(current)
            }

            AudioManager.AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK -> {
                try {
                    val ducked = playbackVolume * DUCK_VOLUME
                    player?.setVolume(ducked, ducked)
                } catch (_: Throwable) {
                    // A concurrent stop/release owns the player state.
                }
            }

            AudioManager.AUDIOFOCUS_GAIN -> {
                try {
                    player?.setVolume(playbackVolume, playbackVolume)
                } catch (_: Throwable) {
                    // A concurrent stop/release owns the player state.
                }
            }
        }
    }

    private fun requestAudioFocus(): Boolean {
        abandonAudioFocus()
        val result = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val request = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                .setAudioAttributes(audioAttributes)
                .setAcceptsDelayedFocusGain(false)
                .setWillPauseWhenDucked(false)
                .setOnAudioFocusChangeListener(audioFocusListener, handler)
                .build()
            audioFocusRequest = request
            audioManager.requestAudioFocus(request)
        } else {
            @Suppress("DEPRECATION")
            audioManager.requestAudioFocus(
                audioFocusListener,
                AudioManager.STREAM_MUSIC,
                AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
            )
        }
        hasAudioFocus = result == AudioManager.AUDIOFOCUS_REQUEST_GRANTED
        if (!hasAudioFocus) {
            audioFocusRequest = null
        }
        return hasAudioFocus
    }

    private fun abandonAudioFocus() {
        if (!hasAudioFocus) {
            return
        }
        hasAudioFocus = false
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            audioFocusRequest?.let { audioManager.abandonAudioFocusRequest(it) }
            audioFocusRequest = null
        } else {
            @Suppress("DEPRECATION")
            audioManager.abandonAudioFocus(audioFocusListener)
        }
    }

    private fun releasePlayer() {
        val current = player
        player = null
        releasePlayer(current)
    }

    private fun releasePlayer(current: MediaPlayer?) {
        handler.removeCallbacks(positionTicker)
        if (current == null) {
            abandonAudioFocus()
            return
        }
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
        abandonAudioFocus()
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
        const val DUCK_VOLUME = 0.2f
    }
}
