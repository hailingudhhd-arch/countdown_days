import 'dart:async';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/music_waveform.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _SilentAudioPlayer implements CountdownAudioPlayer {
  @override
  Stream<void> get completed => const Stream<void>.empty();

  @override
  Stream<Duration> get duration => const Stream<Duration>.empty();

  @override
  Stream<AudioPlaybackException> get errors =>
      const Stream<AudioPlaybackException>.empty();

  @override
  Stream<Duration> get position => const Stream<Duration>.empty();

  @override
  Future<void> dispose() async {}

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {}

  @override
  Future<void> stop() async {}
}

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  testWidgets('music waveform cancels its timer on pause and unmount', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: MusicWaveform(seed: 7, color: Colors.blue, isPlaying: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 32));

    await tester.pumpWidget(
      const MaterialApp(
        home: MusicWaveform(seed: 7, color: Colors.blue, isPlaying: false),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.pumpWidget(
      const MaterialApp(
        home: MusicWaveform(seed: 7, color: Colors.blue, isPlaying: true),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));

    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets('ticker mode pause stops waveform timer cleanly', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: TickerMode(
          enabled: false,
          child: MusicWaveform(seed: 9, color: Colors.green, isPlaying: true),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));

    expect(tester.takeException(), isNull);
    expect(tester.binding.transientCallbackCount, 0);
  });

  testWidgets(
    '50 repeated home enters and exits release timers and listeners',
    (tester) async {
      final events = List<CountdownEvent>.generate(
        12,
        (index) => CountdownEvent(
          id: 'runtime-$index',
          title: '反复进入退出 $index',
          targetAt: DateTime(2027, 1, 1 + (index % 20)),
          createdAt: DateTime(2026, 1, 1),
          allDay: index.isEven,
        ),
        growable: false,
      );

      for (var cycle = 0; cycle < 50; cycle += 1) {
        await tester.pumpWidget(
          App(
            now: DateTime(2026, 12, 28, 10),
            repository: MemoryCountdownRepository(initialEvents: events),
            launchAtStartupService: MemoryLaunchAtStartupService(
              isSupported: false,
            ),
            audioPlayerFactory: _SilentAudioPlayer.new,
          ),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 32));
        expect(find.text('倒数日'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        expect(tester.takeException(), isNull);
      }

      await tester.pump(const Duration(seconds: 2));
      expect(tester.binding.transientCallbackCount, 0);
      expect(tester.takeException(), isNull);
    },
  );
}
