import 'dart:async';
import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/countdown_audio_backend_io.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _StreamingFakePlayer implements CountdownAudioPlayer {
  final StreamController<void> _completed = StreamController<void>.broadcast();
  final StreamController<AudioPlaybackException> _errors =
      StreamController<AudioPlaybackException>.broadcast();
  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _duration =
      StreamController<Duration>.broadcast();
  Completer<void>? playCompleter;

  @override
  Stream<void> get completed => _completed.stream;

  @override
  Stream<AudioPlaybackException> get errors => _errors.stream;

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Stream<Duration> get duration => _duration.stream;

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {
    if (playCompleter != null) {
      await playCompleter!.future;
    }
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _completed.close();
    await _errors.close();
    await _position.close();
    await _duration.close();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'position telemetry updates progress without notifying screens',
    () async {
      final player = _StreamingFakePlayer();
      final session = GlobalCountdownAudioSession(playerFactory: () => player);
      var notifications = 0;
      var progressChanges = 0;
      session.addListener(() => notifications++);
      session.progressListenable.addListener(() => progressChanges++);

      await session.play(sourceId: 'a', path: 'C:/a.ogg');
      expect(notifications, 1);
      expect(session.isPlaying, isTrue);

      player._duration.add(const Duration(seconds: 10));
      player._position.add(const Duration(seconds: 4));
      await Future<void>.delayed(Duration.zero);

      expect(session.progress, closeTo(0.4, 1e-9));
      expect(session.progressListenable.value, closeTo(0.4, 1e-9));
      expect(progressChanges, greaterThan(0));
      expect(
        notifications,
        1,
        reason: 'high-frequency progress must not rebuild whole screens',
      );

      await session.stop();
      expect(notifications, 2);
      expect(session.progress, 0);
      expect(session.progressListenable.value, 0);

      session.dispose();
    },
  );

  test(
    'disposing during an in-flight play does not notify after dispose',
    () async {
      final player = _StreamingFakePlayer()..playCompleter = Completer<void>();
      final session = GlobalCountdownAudioSession(playerFactory: () => player);
      final playFuture = session.play(sourceId: 'slow', path: '/slow.ogg');
      await Future<void>.delayed(Duration.zero);

      session.dispose();
      player.playCompleter!.complete();
      await playFuture;

      expect(session.isPlaying, isFalse);
      expect(session.currentPath, isNull);
      expect(session.progress, 0);
    },
  );

  test(
    'asynchronous playback errors reset state and reach the callback',
    () async {
      final player = _StreamingFakePlayer();
      final reported = <AudioPlaybackException>[];
      final session = GlobalCountdownAudioSession(
        playerFactory: () => player,
        onPlaybackError: reported.add,
      );
      await session.play(sourceId: 'android', path: '/missing.ogg');
      expect(session.isPlaying, isTrue);

      final error = const AudioPlaybackException(
        'MediaPlayer error',
        kind: AudioPlaybackFailureKind.unsupportedFormat,
        code: 'audio_decode_failed',
      );
      player._errors.add(error);
      await Future<void>.delayed(Duration.zero);

      expect(session.isPlaying, isFalse);
      expect(session.currentPath, isNull);
      expect(session.lastPlaybackError, same(error));
      expect(reported, <AudioPlaybackException>[error]);

      session.dispose();
    },
  );

  test(
    'an error during opening fails play instead of reporting playing',
    () async {
      final player = _StreamingFakePlayer()..playCompleter = Completer<void>();
      final reported = <AudioPlaybackException>[];
      final session = GlobalCountdownAudioSession(
        playerFactory: () => player,
        onPlaybackError: reported.add,
      );
      final error = const AudioPlaybackException(
        'Unable to open',
        kind: AudioPlaybackFailureKind.unsupportedFormat,
        code: 'audio_decode_failed',
      );

      final playFuture = session.play(sourceId: 'android', path: '/broken.ogg');
      await Future<void>.delayed(Duration.zero);
      player._errors.add(error);
      await Future<void>.delayed(Duration.zero);
      player.playCompleter!.complete();

      await expectLater(playFuture, throwsA(same(error)));
      expect(session.isPlaying, isFalse);
      expect(session.currentPath, isNull);
      expect(
        reported,
        isEmpty,
        reason:
            'the caller awaiting play() owns the synchronous failure message',
      );

      session.dispose();
    },
  );

  test(
    'Android bridge reports playback errors separately from completion',
    () async {
      const channel = MethodChannel('countdown_days/android_audio');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      final directory = await Directory.systemTemp.createTemp(
        'countdown_audio_bridge_',
      );
      addTearDown(() async {
        if (await directory.exists()) {
          await directory.delete(recursive: true);
        }
      });
      final audioFile = File(
        '${directory.path}${Platform.pathSeparator}sample.ogg',
      );
      await audioFile.writeAsBytes(<int>[1, 2, 3]);

      final player = AndroidFrameworkCountdownAudioPlayer();
      final errors = <AudioPlaybackException>[];
      final errorSubscription = player.errors.listen(errors.add);
      var completedCount = 0;
      final completedSubscription = player.completed.listen((_) {
        completedCount += 1;
      });

      await player.playFile(audioFile.path);
      final codec = const StandardMethodCodec();
      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(
          const MethodCall('onPlaybackError', <String, Object>{
            'code': 'audio_decode_failed',
            'message': 'MediaPlayer error 1/-1007',
          }),
        ),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);

      expect(errors, hasLength(1));
      expect(errors.single.kind, AudioPlaybackFailureKind.unsupportedFormat);
      expect(errors.single.code, 'audio_decode_failed');
      expect(
        completedCount,
        0,
        reason: 'an error must never be emitted as a normal completion',
      );

      await messenger.handlePlatformMessage(
        channel.name,
        codec.encodeMethodCall(const MethodCall('onCompleted')),
        (_) {},
      );
      await Future<void>.delayed(Duration.zero);
      expect(completedCount, 1);

      await errorSubscription.cancel();
      await completedSubscription.cancel();
      await player.dispose();
    },
  );

  test('Android play failure maps platform errors and missing files', () async {
    const channel = MethodChannel('countdown_days/android_audio');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final player = AndroidFrameworkCountdownAudioPlayer();

    await expectLater(
      player.playFile(
        '${Directory.systemTemp.path}${Platform.pathSeparator}'
        'missing_countdown_audio.ogg',
      ),
      throwsA(
        isA<AudioPlaybackException>().having(
          (error) => error.kind,
          'kind',
          AudioPlaybackFailureKind.missingOrEmptyFile,
        ),
      ),
    );

    final directory = await Directory.systemTemp.createTemp(
      'countdown_audio_open_',
    );
    addTearDown(() async {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
    });
    final audioFile = File(
      '${directory.path}${Platform.pathSeparator}broken.ogg',
    );
    await audioFile.writeAsBytes(<int>[1, 2, 3]);
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(
        code: 'audio_open_failed',
        message: 'Unable to open audio',
      );
    });

    await expectLater(
      player.playFile(audioFile.path),
      throwsA(
        isA<AudioPlaybackException>()
            .having(
              (error) => error.kind,
              'kind',
              AudioPlaybackFailureKind.unsupportedFormat,
            )
            .having((error) => error.userMessage, 'message', contains('音频格式')),
      ),
    );
    await player.dispose();
  });
}
