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
  GlobalCountdownAudioSession({required this.playerFactory});

  final CountdownAudioPlayerFactory playerFactory;

  CountdownAudioPlayer? _player;
  StreamSubscription<void>? _completedSubscription;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration>? _durationSubscription;
  String? _sourceId;
  String? _path;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _progress = 0;
  bool _isPlaying = false;
  bool _operationInFlight = false;
  int _generation = 0;

  /// Position/progress updates are high-frequency playback telemetry. They are
  /// published here so only the waveform painters repaint; [ChangeNotifier]
  /// listeners (whole screens) are notified only when the discrete playback
  /// state changes (start, stop, source switch).
  final ValueNotifier<double> progressListenable =
      ValueNotifier<double>(0);

  bool get isPlaying => _isPlaying;
  String? get currentSourceId => _sourceId;
  String? get currentPath => _path;
  Duration get position => _position;
  Duration get duration => _duration;
  double get progress => _progress;

  bool isPlayingFor(String sourceId) => _isPlaying && _sourceId == sourceId;

  Future<void> toggle({
    required String sourceId,
    required String path,
    double volume = 0.8,
  }) async {
    if (_operationInFlight) {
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
  Future<void> play({
    required String sourceId,
    required String path,
    double volume = 0.8,
  }) async {
    if (_operationInFlight) {
      return;
    }

    _operationInFlight = true;
    final generation = ++_generation;
    final player = _player ??= playerFactory();
    try {
      // A different preview may still own the decoder. Only stop it when the
      // session is actually playing, preserving the first-play semantics of
      // injected test players and avoiding an unnecessary native round trip.
      if (_isPlaying) {
        await player.stop();
      }
      await _completedSubscription?.cancel();
      await _positionSubscription?.cancel();
      await _durationSubscription?.cancel();
      _completedSubscription = player.completed.listen((_) {
        if (generation == _generation) {
          _markStopped();
        }
      });
      _position = Duration.zero;
      _duration = Duration.zero;
      _publishProgress(0);
      _positionSubscription = player.position.listen((value) {
        if (generation == _generation) {
          _position = value;
          _publishProgressForPosition();
        }
      });
      _durationSubscription = player.duration.listen((value) {
        if (generation == _generation) {
          _duration = value;
          _publishProgressForPosition();
        }
      });
      await player.playFile(path, volume: volume);
      if (generation == _generation) {
        _sourceId = sourceId;
        _path = path;
        _isPlaying = true;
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
      if (generation == _generation) {
        _markStopped();
      }
      rethrow;
    } finally {
      _operationInFlight = false;
    }
  }

  Future<void> stop() async {
    final player = _player;
    ++_generation;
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
    _positionSubscription = null;
    _durationSubscription = null;
    _completedSubscription = null;
    unawaited(positionSubscription?.cancel());
    unawaited(durationSubscription?.cancel());
    unawaited(completedSubscription?.cancel());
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
    _progress = value;
    if (progressListenable.value != value) {
      progressListenable.value = value;
    }
  }

  @override
  void dispose() {
    _progress = 0;
    final subscription = _completedSubscription;
    _completedSubscription = null;
    unawaited(subscription?.cancel());
    final positionSubscription = _positionSubscription;
    final durationSubscription = _durationSubscription;
    _positionSubscription = null;
    _durationSubscription = null;
    unawaited(positionSubscription?.cancel());
    unawaited(durationSubscription?.cancel());
    final player = _player;
    _player = null;
    if (player != null) {
      unawaited(player.stop());
      unawaited(player.dispose());
    }
    progressListenable.dispose();
    super.dispose();
  }
}

Future<void> cleanupStaleCountdownAudioPreviews() async {
  await platform.cleanupStaleCountdownAudioPreviews();
}

abstract interface class CountdownAudioPlayer {
  Stream<void> get completed;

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

class AudioPlaybackException implements Exception {
  const AudioPlaybackException(this.message);

  final String message;

  @override
  String toString() => 'AudioPlaybackException: $message';
}
