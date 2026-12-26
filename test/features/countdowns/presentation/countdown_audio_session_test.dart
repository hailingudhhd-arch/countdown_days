import 'dart:async';

import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:flutter_test/flutter_test.dart';

class _StreamingFakePlayer implements CountdownAudioPlayer {
  final StreamController<void> _completed = StreamController<void>.broadcast();
  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _duration =
      StreamController<Duration>.broadcast();

  @override
  Stream<void> get completed => _completed.stream;

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Stream<Duration> get duration => _duration.stream;

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async {
    await _completed.close();
    await _position.close();
    await _duration.close();
  }
}

void main() {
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
}
