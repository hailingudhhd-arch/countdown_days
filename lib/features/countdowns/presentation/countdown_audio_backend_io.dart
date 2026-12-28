import 'dart:async';
import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';

Future<void> cleanupStaleCountdownAudioPreviews() async {
  final directory = Directory(
    '${Directory.systemTemp.path}${Platform.pathSeparator}countdown_days'
    '${Platform.pathSeparator}preview',
  );
  try {
    if (!await directory.exists()) {
      return;
    }
    await for (final entity in directory.list(followLinks: false)) {
      if (entity is File &&
          entity.uri.pathSegments.last.startsWith('preview_')) {
        try {
          await entity.delete();
        } on Object {
          // Another process can still own an obsolete decoder handle.
        }
      }
    }
  } on Object {
    // Temporary-file maintenance must never prevent app startup.
  }
}

CountdownAudioPlayer createPlatformCountdownAudioPlayer() {
  if (Platform.isAndroid) {
    return AndroidFrameworkCountdownAudioPlayer();
  }
  MediaKit.ensureInitialized();
  return MediaKitCountdownAudioPlayer();
}

/// Android preview player backed by the framework MediaPlayer.
///
/// This avoids loading libmpv into the Android UI process and makes a clean APK
/// build independent of network-fetched native jars. Desktop platforms keep
/// the existing media_kit backend unchanged.
class AndroidFrameworkCountdownAudioPlayer implements CountdownAudioPlayer {
  AndroidFrameworkCountdownAudioPlayer() {
    _channel.setMethodCallHandler(_handleNativeEvent);
  }

  static const MethodChannel _channel = MethodChannel(
    'countdown_days/android_audio',
  );

  final StreamController<void> _completedController =
      StreamController<void>.broadcast();
  final StreamController<AudioPlaybackException> _errorController =
      StreamController<AudioPlaybackException>.broadcast();
  final StreamController<Duration> _positionController =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _durationController =
      StreamController<Duration>.broadcast();
  bool _disposed = false;

  @override
  Stream<void> get completed => _completedController.stream;

  @override
  Stream<AudioPlaybackException> get errors => _errorController.stream;

  @override
  Stream<Duration> get position => _positionController.stream;

  @override
  Stream<Duration> get duration => _durationController.stream;

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {
    if (_disposed) {
      throw const AudioPlaybackException(
        'Android 播放器已释放',
        kind: AudioPlaybackFailureKind.backend,
        code: 'audio_disposed',
      );
    }
    final file = File(path).absolute;
    if (!await file.exists() || await file.length() == 0) {
      throw const AudioPlaybackException(
        '声音文件不存在或为空',
        kind: AudioPlaybackFailureKind.missingOrEmptyFile,
        code: 'audio_not_found',
      );
    }
    if (_disposed) {
      throw const AudioPlaybackException(
        'Android 播放器已释放',
        kind: AudioPlaybackFailureKind.backend,
        code: 'audio_disposed',
      );
    }
    try {
      await _channel.invokeMethod<void>('play', <String, Object>{
        'path': file.path,
        'volume': volume.clamp(0.0, 1.0),
      });
    } on PlatformException catch (error) {
      throw audioPlaybackExceptionForCode(
        error.code,
        error.message ?? error.code,
      );
    }
  }

  @override
  Future<void> stop() async {
    if (_disposed) {
      return;
    }
    try {
      await _channel.invokeMethod<void>('stop');
    } on PlatformException catch (error) {
      debugPrint('Android audio stop failed: $error');
    }
  }

  Future<void> _handleNativeEvent(MethodCall call) async {
    if (_disposed) {
      return;
    }
    switch (call.method) {
      case 'onStarted':
        final arguments = _arguments(call);
        _durationController.add(
          Duration(milliseconds: _milliseconds(arguments['durationMillis'])),
        );
      case 'onPosition':
        final arguments = _arguments(call);
        _positionController.add(
          Duration(milliseconds: _milliseconds(arguments['positionMillis'])),
        );
        _durationController.add(
          Duration(milliseconds: _milliseconds(arguments['durationMillis'])),
        );
      case 'onCompleted':
        _completedController.add(null);
      case 'onPlaybackError':
        final arguments = _arguments(call);
        final code = arguments['code'] as String? ?? 'audio_playback_failed';
        final message =
            arguments['message'] as String? ?? 'Android audio playback failed';
        debugPrint('Android audio playback failed [$code]: $message');
        _errorController.add(audioPlaybackExceptionForCode(code, message));
    }
  }

  static Map<Object?, Object?> _arguments(MethodCall call) {
    return call.arguments as Map<Object?, Object?>? ?? const {};
  }

  static int _milliseconds(Object? value) => (value as num?)?.toInt() ?? 0;

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    try {
      await _channel.invokeMethod<void>('dispose');
    } on PlatformException {
      // Activity teardown may remove the native handler first.
    }
    _channel.setMethodCallHandler(null);
    await _completedController.close();
    await _errorController.close();
    await _positionController.close();
    await _durationController.close();
  }
}

class MediaKitCountdownAudioPlayer implements CountdownAudioPlayer {
  MediaKitCountdownAudioPlayer({Player? player})
    : _player =
          player ??
          Player(
            configuration: const PlayerConfiguration(
              bufferSize: 2 * 1024 * 1024,
              // Audio-only: do not create a video HWND or a second swap chain
              // that could cover the parent window's DWM backdrop.
              vo: 'null',
              title: '倒数日声音预览',
            ),
          ) {
    _errorSubscription = _player.stream.error.listen((message) {
      _errorController.add(audioPlaybackExceptionFromMessage(message));
    });
  }

  final Player _player;
  final StreamController<AudioPlaybackException> _errorController =
      StreamController<AudioPlaybackException>.broadcast();
  StreamSubscription<String>? _errorSubscription;
  bool _disposed = false;

  @override
  Stream<void> get completed =>
      _player.stream.completed.where((isCompleted) => isCompleted).map((_) {});

  @override
  Stream<AudioPlaybackException> get errors => _errorController.stream;

  @override
  Stream<Duration> get position => _player.stream.position;

  @override
  Stream<Duration> get duration => _player.stream.duration;

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {
    if (_disposed) {
      throw const AudioPlaybackException(
        '音频播放器已释放',
        kind: AudioPlaybackFailureKind.backend,
        code: 'audio_disposed',
      );
    }
    final file = File(path).absolute;
    if (!await file.exists() || await file.length() == 0) {
      throw const AudioPlaybackException(
        '声音文件不存在或为空',
        kind: AudioPlaybackFailureKind.missingOrEmptyFile,
        code: 'audio_not_found',
      );
    }
    if (_disposed) {
      throw const AudioPlaybackException(
        '音频播放器已释放',
        kind: AudioPlaybackFailureKind.backend,
        code: 'audio_disposed',
      );
    }

    await _player.stop();
    await _player.setVolume(volume.clamp(0.0, 1.0) * 100);

    final prepared = Completer<void>();
    final playingSubscription = _player.stream.playing.listen((isPlaying) {
      if (isPlaying && !prepared.isCompleted) {
        prepared.complete();
      }
    });
    final errorSubscription = _player.stream.error.listen((message) {
      if (!prepared.isCompleted) {
        prepared.completeError(audioPlaybackExceptionFromMessage(message));
      }
    });

    try {
      if (_disposed) {
        throw const AudioPlaybackException(
          '音频播放器已释放',
          kind: AudioPlaybackFailureKind.backend,
          code: 'audio_disposed',
        );
      }
      await _player.open(Media(Uri.file(file.path).toString()), play: true);
      await _player.play();
      await Future.any<void>(<Future<void>>[
        prepared.future,
        Future<void>.delayed(const Duration(milliseconds: 350)),
      ]);
      if (_disposed) {
        throw const AudioPlaybackException(
          '音频播放器已释放',
          kind: AudioPlaybackFailureKind.backend,
          code: 'audio_disposed',
        );
      }
    } on AudioPlaybackException {
      rethrow;
    } on Object catch (error) {
      throw AudioPlaybackException('$error');
    } finally {
      await playingSubscription.cancel();
      await errorSubscription.cancel();
    }
  }

  @override
  Future<void> stop() async {
    if (_disposed) {
      return;
    }
    try {
      await _player.pause();
    } on Object {
      // There may be no media loaded yet.
    }
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    await _errorSubscription?.cancel();
    _errorSubscription = null;
    await _errorController.close();
    await _player.dispose();
  }
}
