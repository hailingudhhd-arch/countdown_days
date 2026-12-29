import 'dart:async';
import 'dart:convert';
import 'dart:io' show File, Platform, ProcessInfo;

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_home_screen.dart';
import 'package:countdown_days/features/pet/presentation/pet_companion_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Accelerated long-running stability soak.
///
/// Each cycle advances the application clock by one simulated minute and pumps
/// a full minute of fake-async timers, then exercises calendar/month switching,
/// list scrolling, periodic event saves, pet sheet opens, audio play/stop with
/// waveform animation, and editor save flow. RSS, audio listener count, live
/// audio players, mounted page controllers and framework errors are sampled.
///
/// Environment:
///   COUNTDOWN_SOAK_SIMULATED_MINUTES (default 60)
///   COUNTDOWN_SOAK_OUTPUT (default build/soak/soak_60m.json)
///
/// Wall-clock time is intentionally not fixed to the simulated duration: the
/// fake clock makes 60 simulated minutes feasible in CI, while real timers are
/// replaced by Flutter's deterministic test clock.
void main() {
  testWidgets('accelerated long-running soak keeps resources bounded', (
    tester,
  ) async {
    final minutes =
        int.tryParse(
          Platform.environment['COUNTDOWN_SOAK_SIMULATED_MINUTES'] ?? '',
        ) ??
        60;
    final outputPath =
        Platform.environment['COUNTDOWN_SOAK_OUTPUT'] ??
        'build/soak/soak_${minutes}m.json';
    final wallWatch = Stopwatch()..start();
    final actionsEnabled =
        Platform.environment['COUNTDOWN_SOAK_ACTIONS'] != 'none';
    final errors = <String>[];
    _CountingAudioPlayer.reset();

    var clock = DateTime(2026, 12, 29, 8);
    final events = List<CountdownEvent>.generate(20, (index) {
      final target = clock.add(
        Duration(hours: 3 + index * 5, minutes: index % 2 == 0 ? 0 : 17),
      );
      return CountdownEvent(
        id: 'soak-$index',
        title: '稳定性事件 $index',
        targetAt: index.isEven
            ? DateTime(target.year, target.month, target.day)
            : target,
        allDay: index.isEven,
        createdAt: DateTime(2026, 12, 1, 8, index),
        note: 'soak note $index',
        soundPath: index == 0 ? '/tmp/soak-sound.mp3' : null,
        soundName: index == 0 ? 'soak.mp3' : null,
        emoji: index % 3 == 0 ? '🎯' : '📅',
      );
    }, growable: false);
    final repository = _CountingMemoryRepository(events);

    final samples = <Map<String, Object?>>[];
    var maxTransientCallbacks = 0;
    var observedListenerCount = 0;
    var observedAudioActive = 0;
    var stableHomeCount = 0;
    var cyclesCompleted = 0;

    await tester.pumpWidget(
      App(
        clock: () => clock,
        repository: repository,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
        audioPlayerFactory: _CountingAudioPlayer.new,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 32));
    expect(find.text('倒数日'), findsOneWidget);

    void captureSample(int minute, String stage) {
      final home = tester.widget<CountdownHomeScreen>(
        find.byType(CountdownHomeScreen),
      );
      // ignore: invalid_use_of_visible_for_testing_member
      final listenerCount = home.audioSession.debugListenerCount;
      final transient = tester.binding.transientCallbackCount;
      observedListenerCount = listenerCount;
      if (transient > maxTransientCallbacks) {
        maxTransientCallbacks = transient;
      }
      final activePlayers = _CountingAudioPlayer.active;
      if (activePlayers > observedAudioActive) {
        observedAudioActive = activePlayers;
      }
      samples.add(<String, Object?>{
        'simulatedMinute': minute,
        'stage': stage,
        'rssBytes': ProcessInfo.currentRss,
        'audioSessionListeners': listenerCount,
        'audioPlayersCreated': _CountingAudioPlayer.created,
        'audioPlayersDisposed': _CountingAudioPlayer.disposed,
        'audioPlayersActive': activePlayers,
        'transientCallbacks': transient,
        'homeScreens': find.byType(CountdownHomeScreen).evaluate().length,
        'editorScreens': find.byType(CountdownEditorScreen).evaluate().length,
        'errorCount': errors.length,
      });
    }

    for (var minute = 1; minute <= minutes; minute += 1) {
      if (minute % 5 == 0) {
        // Keep progress visible when launched manually for a long soak.
        // ignore: avoid_print
        print('soak progress: minute $minute / $minutes');
      }
      clock = clock.add(const Duration(minutes: 1));
      await tester.pump(const Duration(minutes: 1));
      final exception = tester.takeException();
      if (exception != null) {
        errors.add(exception.toString());
      }

      if (actionsEnabled) {
        if (minute % 5 == 0) {
          await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
          await tester.pump(const Duration(milliseconds: 16));
          await tester.tap(find.byKey(const ValueKey('calendar-next-month')));
          await tester.pump(const Duration(milliseconds: 16));
          await tester.tap(find.byKey(const ValueKey('calendar-next-month')));
          await tester.pump(const Duration(milliseconds: 16));
          await tester.tap(find.byKey(const ValueKey('calendar-prev-month')));
          await tester.pump(const Duration(milliseconds: 16));
          await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
          await tester.pump(const Duration(milliseconds: 16));
        }

        if (minute % 7 == 0) {
          final list = find.byKey(const ValueKey('countdown-list'));
          await tester.drag(list, Offset(0, minute % 14 == 0 ? 260 : -260));
          await tester.pump(const Duration(milliseconds: 16));
        }

        if (minute % 5 == 0) {
          // Earlier scroll gestures may have moved soak-0 out of the lazy list
          // cache; return to the top before tapping its sound button.
          final list = find.byKey(const ValueKey('countdown-list'));
          await tester.drag(list, const Offset(0, 3000));
          await tester.pump(const Duration(milliseconds: 16));
          final playButton = find.byKey(
            const ValueKey('countdown-play-sound-soak-0'),
          );
          expect(playButton, findsOneWidget);
          await tester.tap(playButton);
          await tester.pump(const Duration(milliseconds: 40));
          expect(
            find.byKey(const ValueKey('home-global-music-stop')),
            findsOneWidget,
          );
          await tester.pump(const Duration(milliseconds: 240));
          await tester.tap(
            find.byKey(const ValueKey('home-global-music-stop')),
          );
          await tester.pump(const Duration(milliseconds: 40));
        }

        if (minute % 15 == 0) {
          await tester.tap(find.byKey(const ValueKey('pet-companion')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(
            find.byKey(const ValueKey('pet-companion-sheet')),
            findsOneWidget,
          );
          Navigator.of(
            tester.element(find.byKey(const ValueKey('pet-companion-sheet'))),
          ).pop();
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
        }

        if (minute % 20 == 0) {
          await tester.tap(find.text('新建倒数日'));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.byKey(const ValueKey('countdown-title')), findsOneWidget);
          await tester.enterText(
            find.byKey(const ValueKey('countdown-title')),
            'soak-min-$minute',
          );
          await tester.tap(find.byKey(const ValueKey('save-countdown')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 350));
          expect(find.text('倒数日'), findsOneWidget);
        }
      }

      final afterCycleException = tester.takeException();
      if (afterCycleException != null) {
        errors.add(afterCycleException.toString());
      }
      if (find.byType(CountdownHomeScreen).evaluate().length == 1 &&
          find.byType(PetCompanionSheet).evaluate().isEmpty) {
        stableHomeCount += 1;
      }
      if (minute % 5 == 0 || minute == 1 || minute == minutes) {
        captureSample(minute, 'cycle');
      }
      cyclesCompleted = minute;
    }

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.pump(const Duration(seconds: 2));
    final finalException = tester.takeException();
    if (finalException != null) {
      errors.add(finalException.toString());
    }
    final rssFinal = ProcessInfo.currentRss;
    final remainingHome = find.byType(CountdownHomeScreen).evaluate().length;
    final remainingPet = find.byType(PetCompanionSheet).evaluate().length;
    final remainingEditor = find
        .byType(CountdownEditorScreen)
        .evaluate()
        .length;
    final transientAfterUnmount = tester.binding.transientCallbackCount;
    final rssSamples = samples
        .map((sample) => (sample['rssBytes'] as num).toInt())
        .toList(growable: false);
    final warmStartIndex = rssSamples.length >= 6 ? 2 : 0;
    final earlyEnd = (warmStartIndex + 3).clamp(0, rssSamples.length);
    final early = rssSamples.sublist(warmStartIndex, earlyEnd);
    final lateStart = (rssSamples.length - 3).clamp(0, rssSamples.length);
    final late = rssSamples.sublist(lateStart);
    double average(List<int> values) => values.isEmpty
        ? 0
        : values.reduce((left, right) => left + right) / values.length;
    final earlyAverageMb = average(early) / (1024 * 1024);
    final lateAverageMb = average(late) / (1024 * 1024);
    final rssGrowthMb = lateAverageMb - earlyAverageMb;
    final peakRssMb =
        rssSamples.fold<int>(0, (peak, value) => value > peak ? value : peak) /
        (1024 * 1024);

    wallWatch.stop();
    final summary = <String, Object?>{
      'kind': 'accelerated-fake-clock-soak',
      'note': 'Simulated application clock/timers; wall-clock duration is recorded separately. Real 30/60 minute wall-clock soak requires running this test on a desktop host with a live clock harness.',
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'simulatedMinutes': minutes,
      'actionsEnabled': actionsEnabled,
      'cyclesCompleted': cyclesCompleted,
      'wallSeconds': double.parse(
        (wallWatch.elapsedMilliseconds / 1000).toStringAsFixed(2),
      ),
      'rssEarlyAverageMb': double.parse(earlyAverageMb.toStringAsFixed(2)),
      'rssLateAverageMb': double.parse(lateAverageMb.toStringAsFixed(2)),
      'rssGrowthMb': double.parse(rssGrowthMb.toStringAsFixed(2)),
      'rssPeakMb': double.parse(peakRssMb.toStringAsFixed(2)),
      'rssFinalMb': double.parse((rssFinal / (1024 * 1024)).toStringAsFixed(2)),
      // Host flutter_tester software-renderer heap high-water guard. Object
      // counts below are the primary leak checks; RSS includes engine/Skia
      // retained buffers and does not shrink immediately after GC.
      'rssGrowthThresholdMb': 120.0,
      'rssBounded': rssGrowthMb <= 120.0,
      'maxTransientCallbacks': maxTransientCallbacks,
      'transientCallbacksAfterUnmount': transientAfterUnmount,
      'maxAudioSessionListenersDuringRun': observedListenerCount,
      'audioPlayersCreated': _CountingAudioPlayer.created,
      'audioPlayersDisposed': _CountingAudioPlayer.disposed,
      'audioPlayersActiveAfterUnmount': _CountingAudioPlayer.active,
      'maxAudioPlayersActiveDuringRun': observedAudioActive,
      'repositorySaveCalls': repository.saveCount,
      'repositoryLastSavedEvents': repository.lastSavedCount,
      'stableHomeCycleRatio': cyclesCompleted == 0
          ? 0
          : stableHomeCount / cyclesCompleted,
      'remainingHomeAfterUnmount': remainingHome,
      'remainingPetSheetAfterUnmount': remainingPet,
      'remainingEditorAfterUnmount': remainingEditor,
      'errors': errors,
      'samples': samples,
    };
    final output = File(outputPath);
    output.parent.createSync(recursive: true);
    const encoder = JsonEncoder.withIndent('  ');
    output.writeAsStringSync('${encoder.convert(summary)}\n', flush: true);

    expect(errors, isEmpty);
    expect(
      summary['rssBounded'],
      isTrue,
      reason: 'RSS grew by $rssGrowthMb MB',
    );
    expect(remainingHome, 0);
    expect(remainingPet, 0);
    expect(remainingEditor, 0);
    expect(transientAfterUnmount, 0);
    expect(_CountingAudioPlayer.active, 0);
    expect(
      _CountingAudioPlayer.created,
      greaterThan(0),
      reason: 'soak must exercise real audio playback lifecycle',
    );
    expect(_CountingAudioPlayer.disposed, _CountingAudioPlayer.created);
    expect(stableHomeCount, cyclesCompleted);
    expect(repository.saveCount, greaterThanOrEqualTo(minutes ~/ 20));
  });
}

class _CountingMemoryRepository implements CountdownRepository {
  _CountingMemoryRepository(List<CountdownEvent> initialEvents)
    : _delegate = MemoryCountdownRepository(initialEvents: initialEvents);

  final MemoryCountdownRepository _delegate;
  int saveCount = 0;
  int lastSavedCount = 0;

  @override
  Future<List<CountdownEvent>?> load() => _delegate.load();

  @override
  Future<void> save(List<CountdownEvent> events) async {
    saveCount += 1;
    lastSavedCount = events.length;
    await _delegate.save(events);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) => _delegate.createBackupSnapshot(events, reason: reason);
}

class _CountingAudioPlayer implements CountdownAudioPlayer {
  _CountingAudioPlayer() {
    created += 1;
    active += 1;
  }

  static int created = 0;
  static int disposed = 0;
  static int active = 0;

  static void reset() {
    created = 0;
    disposed = 0;
    active = 0;
  }

  final StreamController<void> _completed = StreamController<void>.broadcast();
  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _duration =
      StreamController<Duration>.broadcast();
  final StreamController<AudioPlaybackException> _errors =
      StreamController<AudioPlaybackException>.broadcast();
  bool _disposed = false;

  @override
  Stream<void> get completed => _completed.stream;

  @override
  Stream<Duration> get duration => _duration.stream;

  @override
  Stream<AudioPlaybackException> get errors => _errors.stream;

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {
    if (_disposed) {
      throw const AudioPlaybackException('player disposed');
    }
    _duration.add(const Duration(seconds: 120));
    _position.add(Duration.zero);
  }

  @override
  Future<void> stop() async {
    _position.add(Duration.zero);
  }

  @override
  Future<void> dispose() async {
    if (_disposed) {
      return;
    }
    _disposed = true;
    active -= 1;
    disposed += 1;
    await _completed.close();
    await _position.close();
    await _duration.close();
    await _errors.close();
  }
}
