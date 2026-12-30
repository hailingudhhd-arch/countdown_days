import 'dart:async';

import 'package:countdown_days/features/countdowns/presentation/countdown_audio_backend_io.dart'
    as platform;
import 'package:flutter/foundation.dart';

typedef CountdownAudioPlayerFactory = CountdownAudioPlayer Function();

/// App-wide audio preview state.
///
/// Cards and the editor must never create competing native players: doing so
/// leaves the old preview alive when a route changes and makes the waveform
/// unable to represent the actual preview. This small session owns one player
/// for the whole app and exposes a single listenable state to every surface.
class GlobalCountdownAudioSession extends ChangeNotifier {
  GlobalCountdownAudioSession({
    required this.playerFactory,
    this.onPlaybackError,
  });

  final CountdownAudioPlayerFactory playerFactory;

  /// Called when the active player reports an asynchronous playback failure
  /// (for example an Android MediaPlayer decode error) that has no caller
  /// awaiting a `Future`.
  final void Function(AudioPlaybackException error)? onPlaybackError;

  CountdownAudioPlayer? _player;
  StreamSubscription<void>? _completedSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  StreamSubscription<AudioPlaybackException>? _errorSubscription;
  AudioPlaybackException? _deferredPlaybackError;
  AudioPlaybackException? _lastPlaybackError;
  String? _sourceId;
  String? _path;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _progress = 0;
  bool _isPlaying = false;
  bool _operationInFlight = false;
  _PendingPlaybackRequest? _pendingPlaybackRequest;
  bool _isDisposed = false;
  int _generation = 0;
  int _debugListenerCount = 0;
  int _playerCreatedCount = 0;
  int _playRequestCount = 0;
  int _stopRequestCount = 0;

  /// Bounded diagnostic counters exposed only to the debug performance center.
  Map<String, dynamic> get diagnosticsSnapshot => <String, dynamic>{
    'playerCreatedCount': _playerCreatedCount,
    'playRequestCount': _playRequestCount,
    'stopRequestCount': _stopRequestCount,
    'listenerCount': _debugListenerCount,
    'isPlaying': _isPlaying,
    'sourceId': _sourceId,
  };

  /// Test-only listener gauge used by long-running leak checks. Production
  /// code must not branch on this value.
  @visibleForTesting
  int get debugListenerCount => _debugListenerCount;

  @override
  void addListener(VoidCallback listener) {
    super.addListener(listener);
    _debugListenerCount += 1;
  }

  @override
  void removeListener(VoidCallback listener) {
    super.removeListener(listener);
    if (_debugListenerCount > 0) {
      _debugListenerCount -= 1;
    }
  }

  /// Position/progress updates are high-frequency playback telemetry. They are
  /// published here so only the waveform painters repaint; [ChangeNotifier]
  /// listeners (whole screens) are notified only when the discrete playback
  /// state changes (start, stop, source switch).
  final ValueNotifier<double> progressListenable = ValueNotifier<double>(0);

  bool get isPlaying => _isPlaying;
  String? get currentPath => _path;
  Duration get position => _position;
  Duration get duration => _duration;
  double get progress => _progress;
  AudioPlaybackException? get lastPlaybackError => _lastPlaybackError;

  bool isPlayingFor(String sourceId) => _isPlaying && _sourceId == sourceId;

  Future<void> toggle({
    required String sourceId,
    required String path,
    double volume = 0.8,
  }) async {
    if (_isDisposed) {
      return;
    }
    if (isPlayingFor(sourceId)) {
      await stop();
      return;
    }

    await play(sourceId: sourceId, path: path, volume: volume);
  }

  /// Starts [sourceId] even when the same source is already active.
  ///
  /// A completion sound is an event, rather than a user-operated toggle: it
  /// must never be interpreted as a request to stop an already-playing sound.
  ///
  /// If another track is still opening its decoder, the newest request is kept
  /// as the single pending playback and the older attempt is invalidated. Once
  /// the native open settles, the stale attempt is stopped and the pending one
  /// starts, so a slow old track can never become the active one instead of
  /// the track the user chose last.
  Future<void> play({
    required String sourceId,
    required String path,
    double volume = 0.8,
  }) {
    if (_isDisposed) {
      return Future<void>.value();
    }
    _playRequestCount += 1;
    if (_operationInFlight) {
      ++_generation;
      final superseded = _pendingPlaybackRequest;
      _pendingPlaybackRequest = null;
      if (superseded != null && !superseded.completer.isCompleted) {
        superseded.completer.complete();
      }
      final pending = _PendingPlaybackRequest(
        sourceId: sourceId,
        path: path,
        volume: volume,
      );
      _pendingPlaybackRequest = pending;
      return pending.completer.future;
    }
    return _playNow(sourceId: sourceId, path: path, volume: volume);
  }

  Future<void> _playNow({
    required String sourceId,
    required String path,
    required double volume,
  }) async {
    _operationInFlight = true;
    final generation = ++_generation;
    try {
      if (_player == null) {
        _player = playerFactory();
        _playerCreatedCount += 1;
      }
      final player = _player!;
      // A different preview may still own the decoder. Only stop it when the
      // session is actually playing, preserving the first-play semantics of
      // injected test players and avoiding an unnecessary native round trip.
      if (_isPlaying) {
        await player.stop();
      }
      await _completedSubscription?.cancel();
      await _positionSubscription?.cancel();
      await _durationSubscription?.cancel();
      await _errorSubscription?.cancel();
      if (_isDisposed) {
        return;
      }
      _deferredPlaybackError = null;
      _completedSubscription = player.completed.listen((_) {
        if (!_isDisposed && generation == _generation) {
          _lastPlaybackError = null;
          _markStopped();
        }
      });
      _errorSubscription = player.errors.listen((error) {
        if (_isDisposed || generation != _generation) {
          return;
        }
        if (!_isPlaying) {
          // Native decoders can report an error while playFile is still
          // completing its platform call. Hold it until that call settles so
          // the session never flips to "playing" after a failure.
          _deferredPlaybackError = error;
          return;
        }
        _lastPlaybackError = error;
        _markStopped();
        onPlaybackError?.call(error);
      });
      _position = Duration.zero;
      _duration = Duration.zero;
      _publishProgress(0);
      _positionSubscription = player.position.listen((value) {
        if (!_isDisposed && generation == _generation) {
          _position = value;
          _publishProgressForPosition();
        }
      });
      _durationSubscription = player.duration.listen((value) {
        if (!_isDisposed && generation == _generation) {
          _duration = value;
          _publishProgressForPosition();
        }
      });
      await player.playFile(path, volume: volume);
      if (_isDisposed) {
        return;
      }
      if (generation == _generation && _deferredPlaybackError != null) {
        final deferred = _deferredPlaybackError!;
        _deferredPlaybackError = null;
        _lastPlaybackError = deferred;
        _markStopped();
        throw deferred;
      }
      if (generation == _generation) {
        _sourceId = sourceId;
        _path = path;
        _isPlaying = true;
        _lastPlaybackError = null;
        notifyListeners();
      } else {
        // stop() is allowed to cancel a slow Android decoder open. Some media
        // backends finish the pending open after the first stop request, so a
        // second idempotent stop here closes that race deterministically.
        try {
          await player.stop();
        } on Object {
          // The cancellation request already owns the authoritative UI state.
        }
      }
    } on Object {
      _deferredPlaybackError = null;
      if (!_isDisposed && generation == _generation) {
        _markStopped();
      }
      rethrow;
    } finally {
      if (_isDisposed) {
        _operationInFlight = false;
      } else {
        final pending = _pendingPlaybackRequest;
        if (pending != null) {
          _pendingPlaybackRequest = null;
          unawaited(_drainPendingPlayback(pending));
        } else {
          _operationInFlight = false;
        }
      }
    }
  }

  Future<void> _drainPendingPlayback(_PendingPlaybackRequest pending) async {
    try {
      await _playNow(
        sourceId: pending.sourceId,
        path: pending.path,
        volume: pending.volume,
      );
      if (!pending.completer.isCompleted) {
        pending.completer.complete();
      }
    } on Object catch (error, stackTrace) {
      if (!pending.completer.isCompleted) {
        pending.completer.completeError(error, stackTrace);
      }
    }
  }

  Future<void> stop() async {
    if (_isDisposed) {
      return;
    }
    _stopRequestCount += 1;
    final player = _player;
    ++_generation;
    final pending = _pendingPlaybackRequest;
    _pendingPlaybackRequest = null;
    if (pending != null && !pending.completer.isCompleted) {
      pending.completer.complete();
    }
    _deferredPlaybackError = null;
    _lastPlaybackError = null;
    // Update the controls immediately, including while playFile is still
    // opening the decoder. The previous implementation returned early in that
    // state, which made Android's pause/stop button appear broken.
    _markStopped();
    if (player != null) {
      try {
        await player.stop();
      } on Object {
        // The native player may already have completed; state reset is still
        // authoritative for the UI.
      }
    }
  }

  void _markStopped() {
    if (_isDisposed) {
      return;
    }
    final changed = _isPlaying || _sourceId != null || _path != null;
    _isPlaying = false;
    _sourceId = null;
    _path = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _publishProgress(0);
    final positionSubscription = _positionSubscription;
    final durationSubscription = _durationSubscription;
    final completedSubscription = _completedSubscription;
    final errorSubscription = _errorSubscription;
    _positionSubscription = null;
    _durationSubscription = null;
    _completedSubscription = null;
    _errorSubscription = null;
    unawaited(positionSubscription?.cancel());
    unawaited(durationSubscription?.cancel());
    unawaited(completedSubscription?.cancel());
    unawaited(errorSubscription?.cancel());
    if (changed) {
      notifyListeners();
    }
  }

  void _publishProgressForPosition() {
    final duration = _duration;
    _publishProgress(
      duration <= Duration.zero
          ? 0
          : (_position.inMicroseconds / duration.inMicroseconds)
                .clamp(0.0, 1.0)
                .toDouble(),
    );
  }

  void _publishProgress(double value) {
    if (_isDisposed) {
      return;
    }
    _progress = value;
    if (progressListenable.value != value) {
      progressListenable.value = value;
    }
  }

  @override
  void dispose() {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    ++_generation;
    final pending = _pendingPlaybackRequest;
    _pendingPlaybackRequest = null;
    if (pending != null && !pending.completer.isCompleted) {
      pending.completer.complete();
    }
    _deferredPlaybackError = null;
    _lastPlaybackError = null;
    _isPlaying = false;
    _sourceId = null;
    _path = null;
    _position = Duration.zero;
    _duration = Duration.zero;
    _progress = 0;
    final subscription = _completedSubscription;
    _completedSubscription = null;
    unawaited(subscription?.cancel());
    final errorSubscription = _errorSubscription;
    _errorSubscription = null;
    unawaited(errorSubscription?.cancel());
    final positionSubscription = _positionSubscription;
    final durationSubscription = _durationSubscription;
    _positionSubscription = null;
    _durationSubscription = null;
    unawaited(positionSubscription?.cancel());
    unawaited(durationSubscription?.cancel());
    final player = _player;
    _player = null;
    if (player != null) {
      unawaited(player.stop().catchError((Object _) {}));
      unawaited(player.dispose().catchError((Object _) {}));
    }
    progressListenable.dispose();
    super.dispose();
  }
}

class _PendingPlaybackRequest {
  _PendingPlaybackRequest({
    required this.sourceId,
    required this.path,
    required this.volume,
  });

  final String sourceId;
  final String path;
  final double volume;
  final Completer<void> completer = Completer<void>();
}

Future<void> cleanupStaleCountdownAudioPreviews() async {
  await platform.cleanupStaleCountdownAudioPreviews();
}

abstract interface class CountdownAudioPlayer {
  Stream<void> get completed;

  /// Playback failures that happen after [playFile] started, including native
  /// decoder errors that have no pending Dart future to reject.
  Stream<AudioPlaybackException> get errors =>
      const Stream<AudioPlaybackException>.empty();

  /// Optional playback telemetry used by the lightweight waveform. Players
  /// that do not expose it can keep the default empty streams.
  Stream<Duration> get position => const Stream<Duration>.empty();

  Stream<Duration> get duration => const Stream<Duration>.empty();

  Future<void> playFile(String path, {double volume = 0.8});

  Future<void> stop();

  Future<void> dispose();
}

CountdownAudioPlayer createCountdownAudioPlayer() {
  return platform.createPlatformCountdownAudioPlayer();
}

enum AudioPlaybackFailureKind { missingOrEmptyFile, unsupportedFormat, backend }

class AudioPlaybackException implements Exception {
  const AudioPlaybackException(
    this.message, {
    this.kind = AudioPlaybackFailureKind.backend,
    this.code,
  });

  /// Technical message retained for diagnostics and existing callers.
  final String message;
  final AudioPlaybackFailureKind kind;
  final String? code;

  /// User-facing explanation used by SnackBars and dialogs.
  String get userMessage => switch (kind) {
    AudioPlaybackFailureKind.missingOrEmptyFile => '声音文件不存在或为空，请重新导入音频。',
    AudioPlaybackFailureKind.unsupportedFormat => '音频无法解码，请检查音频格式后重新导入。',
    AudioPlaybackFailureKind.backend => '播放失败，请检查音频输出设备或稍后重试。',
  };

  @override
  String toString() => 'AudioPlaybackException: $message';
}

/// Maps native bridge error codes and MediaKit messages to the shared
/// user-facing failure categories.
AudioPlaybackException audioPlaybackExceptionForCode(
  String? code,
  String message,
) {
  switch (code) {
    case 'audio_not_found':
    case 'invalid_audio_path':
      return AudioPlaybackException(
        message,
        kind: AudioPlaybackFailureKind.missingOrEmptyFile,
        code: code,
      );
    case 'audio_decode_failed':
    case 'audio_open_failed':
      return AudioPlaybackException(
        message,
        kind: AudioPlaybackFailureKind.unsupportedFormat,
        code: code,
      );
    default:
      return AudioPlaybackException(
        message,
        kind: AudioPlaybackFailureKind.backend,
        code: code,
      );
  }
}

AudioPlaybackException audioPlaybackExceptionFromMessage(String message) {
  final lower = message.toLowerCase();
  if (lower.contains('no such file') ||
      lower.contains('does not exist') ||
      lower.contains('not found')) {
    return AudioPlaybackException(
      message,
      kind: AudioPlaybackFailureKind.missingOrEmptyFile,
    );
  }
  if (lower.contains('recognize') ||
      lower.contains('decode') ||
      lower.contains('format') ||
      lower.contains('unsupported') ||
      lower.contains('failed to open') ||
      lower.contains('failed to load')) {
    return AudioPlaybackException(
      message,
      kind: AudioPlaybackFailureKind.unsupportedFormat,
    );
  }
  return AudioPlaybackException(message);
}
