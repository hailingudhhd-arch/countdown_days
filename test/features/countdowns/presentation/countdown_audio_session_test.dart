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
  final Map<String, Completer<void>> playGates = {};
  final Map<String, Object> playFailures = {};
  final List<String> playedPaths = [];
  int stopCalls = 0;
  int disposeCalls = 0;
  bool closeStreamsOnDispose = true;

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
    playedPaths.add(path);
    final gate = playGates[path];
    if (gate != null) {
      await gate.future;
    } else if (playCompleter != null) {
      await playCompleter!.future;
    }
    final failure = playFailures[path];
    if (failure != null) {
      throw failure;
    }
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    if (closeStreamsOnDispose) {
      await _completed.close();
      await _errors.close();
      await _position.close();
      await _duration.close();
    }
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
    await player.dispose();
    await expectLater(
      player.playFile(audioFile.path),
      throwsA(
        isA<AudioPlaybackException>().having(
          (error) => error.code,
          'code',
          'audio_disposed',
        ),
      ),
    );
  });

  test('player creation failure does not wedge the audio session', () async {
    var attempts = 0;
    final player = _StreamingFakePlayer();
    final session = GlobalCountdownAudioSession(
      playerFactory: () {
        attempts += 1;
        if (attempts == 1) {
          throw StateError('native player initialization failed');
        }
        return player;
      },
    );

    await expectLater(
      session.play(sourceId: 'first', path: '/first.ogg'),
      throwsA(isA<StateError>()),
    );
    expect(session.isPlaying, isFalse);
    expect(session.currentPath, isNull);

    await session.play(sourceId: 'retry', path: '/retry.ogg');
    expect(attempts, 2);
    expect(session.isPlayingFor('retry'), isTrue);
    expect(player.playedPaths, <String>['/retry.ogg']);
    session.dispose();
  });

  test(
    'rapid pause and resume cycles keep one consistent active track',
    () async {
      final player = _StreamingFakePlayer();
      final session = GlobalCountdownAudioSession(playerFactory: () => player);

      for (var index = 0; index < 12; index += 1) {
        final path = '/cycle-$index.ogg';
        await session.toggle(sourceId: 'cycle-$index', path: path);
        expect(session.isPlayingFor('cycle-$index'), isTrue);
        await session.stop();
        expect(session.isPlaying, isFalse);
        await session.stop();
      }

      await session.toggle(sourceId: 'final', path: '/final.ogg');
      expect(session.isPlayingFor('final'), isTrue);
      expect(session.currentPath, '/final.ogg');
      session.dispose();
    },
  );

  test(
    'a slow opening track cannot activate after a newer track was chosen',
    () async {
      final player = _StreamingFakePlayer();
      final gateA = Completer<void>();
      final gateB = Completer<void>();
      player.playGates['/a.ogg'] = gateA;
      player.playGates['/b.ogg'] = gateB;
      final session = GlobalCountdownAudioSession(playerFactory: () => player);

      final first = session.play(sourceId: 'a', path: '/a.ogg');
      await Future<void>.delayed(Duration.zero);
      final second = session.play(sourceId: 'b', path: '/b.ogg');
      await Future<void>.delayed(Duration.zero);
      expect(player.playedPaths, <String>['/a.ogg']);

      gateA.complete();
      await first;
      await Future<void>.delayed(Duration.zero);

      expect(player.playedPaths, <String>['/a.ogg', '/b.ogg']);
      expect(session.isPlaying, isFalse);
      expect(session.isPlayingFor('a'), isFalse);
      expect(player.stopCalls, greaterThanOrEqualTo(1));

      gateB.complete();
      await second;
      expect(session.isPlaying, isTrue);
      expect(session.isPlayingFor('b'), isTrue);
      expect(session.currentPath, '/b.ogg');
      expect(session.isPlayingFor('a'), isFalse);
      session.dispose();
    },
  );

  test('only the latest of several pending tracks is opened', () async {
    final player = _StreamingFakePlayer();
    final gateA = Completer<void>();
    final gateC = Completer<void>();
    player.playGates['/a.ogg'] = gateA;
    player.playGates['/c.ogg'] = gateC;
    final session = GlobalCountdownAudioSession(playerFactory: () => player);

    final first = session.play(sourceId: 'a', path: '/a.ogg');
    await Future<void>.delayed(Duration.zero);
    final second = session.play(sourceId: 'b', path: '/b.ogg');
    await Future<void>.delayed(Duration.zero);
    final third = session.play(sourceId: 'c', path: '/c.ogg');

    await second;
    expect(player.playedPaths, <String>['/a.ogg']);
    gateA.complete();
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(player.playedPaths, <String>['/a.ogg', '/c.ogg']);

    gateC.complete();
    await third;
    expect(session.isPlayingFor('c'), isTrue);
    expect(session.currentPath, '/c.ogg');
    session.dispose();
  });

  test(
    'stop clears a queued track while the old decoder open settles',
    () async {
      final player = _StreamingFakePlayer();
      final gateA = Completer<void>();
      final gateC = Completer<void>();
      player.playGates['/a.ogg'] = gateA;
      player.playGates['/c.ogg'] = gateC;
      final session = GlobalCountdownAudioSession(playerFactory: () => player);

      final first = session.play(sourceId: 'a', path: '/a.ogg');
      await Future<void>.delayed(Duration.zero);
      final cancelled = session.play(sourceId: 'b', path: '/b.ogg');
      await session.stop();
      await cancelled;
      expect(session.isPlaying, isFalse);

      final replacement = session.play(sourceId: 'c', path: '/c.ogg');
      expect(session.isPlaying, isFalse);
      gateA.complete();
      await first;
      await Future<void>.delayed(Duration.zero);
      expect(player.playedPaths, <String>['/a.ogg', '/c.ogg']);

      gateC.complete();
      await replacement;
      expect(session.isPlayingFor('c'), isTrue);
      session.dispose();
    },
  );

  test('a failed opening does not cancel a newer pending track', () async {
    final player = _StreamingFakePlayer();
    final gateA = Completer<void>();
    final gateB = Completer<void>();
    player.playGates['/a.ogg'] = gateA;
    player.playGates['/b.ogg'] = gateB;
    player.playFailures['/a.ogg'] = const AudioPlaybackException(
      'open failed',
      kind: AudioPlaybackFailureKind.unsupportedFormat,
    );
    final session = GlobalCountdownAudioSession(playerFactory: () => player);

    final first = session.play(sourceId: 'a', path: '/a.ogg');
    await Future<void>.delayed(Duration.zero);
    final second = session.play(sourceId: 'b', path: '/b.ogg');

    gateA.complete();
    await expectLater(first, throwsA(isA<AudioPlaybackException>()));
    await Future<void>.delayed(Duration.zero);
    gateB.complete();
    await second;

    expect(session.isPlayingFor('b'), isTrue);
    expect(session.currentPath, '/b.ogg');
    expect(player.playedPaths, <String>['/a.ogg', '/b.ogg']);
    session.dispose();
  });

  test(
    'play failure is recoverable and toggles keep state consistent',
    () async {
      final player = _StreamingFakePlayer();
      player.playFailures['/bad.ogg'] = const AudioPlaybackException(
        'bad file',
        kind: AudioPlaybackFailureKind.unsupportedFormat,
      );
      final session = GlobalCountdownAudioSession(playerFactory: () => player);

      await expectLater(
        session.play(sourceId: 'bad', path: '/bad.ogg'),
        throwsA(isA<AudioPlaybackException>()),
      );
      expect(session.isPlaying, isFalse);
      expect(session.currentPath, isNull);

      await session.toggle(sourceId: 'good', path: '/good.ogg');
      expect(session.isPlayingFor('good'), isTrue);
      await session.toggle(sourceId: 'good', path: '/good.ogg');
      expect(session.isPlaying, isFalse);
      await session.toggle(sourceId: 'good', path: '/good.ogg');
      expect(session.isPlayingFor('good'), isTrue);
      await session.toggle(sourceId: 'good', path: '/good.ogg');
      await session.toggle(sourceId: 'good', path: '/good.ogg');
      expect(session.isPlayingFor('good'), isTrue);
      await session.stop();
      expect(session.isPlaying, isFalse);
      expect(session.currentPath, isNull);
      session.dispose();
    },
  );

  test('dispose clears pending work and ignores late stream events', () async {
    final player = _StreamingFakePlayer()
      ..closeStreamsOnDispose = false
      ..playGates['/a.ogg'] = Completer<void>()
      ..playGates['/b.ogg'] = Completer<void>();
    final session = GlobalCountdownAudioSession(playerFactory: () => player);

    final first = session.play(sourceId: 'a', path: '/a.ogg');
    await Future<void>.delayed(Duration.zero);
    final pending = session.play(sourceId: 'b', path: '/b.ogg');

    session.dispose();
    await pending;
    session.dispose();
    expect(player.disposeCalls, 1);

    player.playGates['/a.ogg']!.complete();
    await first;
    await Future<void>.delayed(Duration.zero);
    expect(player.playedPaths, <String>['/a.ogg']);

    player._errors.add(const AudioPlaybackException('late error'));
    player._position.add(const Duration(seconds: 3));
    player._completed.add(null);
    await Future<void>.delayed(Duration.zero);
    expect(session.isPlaying, isFalse);
    expect(session.currentPath, isNull);
    expect(session.progress, 0);
  });
  test('50 rapid track switches always settle on the final request', () async {
    final player = _StreamingFakePlayer();
    final gateFirst = Completer<void>();
    player.playGates['/track-0.ogg'] = gateFirst;
    final session = GlobalCountdownAudioSession(playerFactory: () => player);

    final futures = <Future<void>>[
      session.play(sourceId: 'track-0', path: '/track-0.ogg'),
    ];
    await Future<void>.delayed(Duration.zero);
    for (var index = 1; index < 50; index += 1) {
      futures.add(
        session.play(sourceId: 'track-$index', path: '/track-$index.ogg'),
      );
    }
    await Future<void>.delayed(Duration.zero);
    gateFirst.complete();
    await Future.wait<void>(futures);

    expect(session.isPlaying, isTrue);
    expect(session.isPlayingFor('track-49'), isTrue);
    expect(session.currentPath, '/track-49.ogg');
    expect(player.playedPaths, contains('/track-49.ogg'));
    expect(player.playedPaths, isNot(contains('/track-48.ogg')));
    session.dispose();
  });

  test(
    'rapid switches survive a slow first load and a failed old load',
    () async {
      final player = _StreamingFakePlayer();
      final gateOld = Completer<void>();
      player.playGates['/old.ogg'] = gateOld;
      player.playFailures['/old.ogg'] = const AudioPlaybackException(
        'old file corrupt',
        kind: AudioPlaybackFailureKind.unsupportedFormat,
      );
      final session = GlobalCountdownAudioSession(playerFactory: () => player);

      final oldPlay = session.play(sourceId: 'old', path: '/old.ogg');
      for (var index = 0; index < 10; index += 1) {
        unawaited(
          session.play(sourceId: 'new-$index', path: '/new-$index.ogg'),
        );
      }
      await Future<void>.delayed(Duration.zero);
      gateOld.complete();
      await expectLater(oldPlay, throwsA(isA<AudioPlaybackException>()));
      await Future<void>.delayed(Duration.zero);

      expect(session.isPlayingFor('new-9'), isTrue);
      expect(session.currentPath, '/new-9.ogg');
      expect(player.playedPaths, isNot(contains('/new-8.ogg')));
      session.dispose();
    },
  );
}
