import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_tick_index.dart';
import 'package:flutter_test/flutter_test.dart';

/// Independent per-second tick benchmark for the home refresh path.
///
/// Run explicitly with:
///   flutter test --no-pub tool/benchmarks/tick_refresh_benchmark_test.dart
///
/// Optional:
///   COUNTDOWN_TICK_EVENTS=50000 COUNTDOWN_TICK_SAMPLES=2000
///   COUNTDOWN_TICK_OUTPUT=/abs/path/tick_refresh.json
///
/// The timer callback itself is excluded (Dart timers have platform
/// granularity); the measured section is the work the callback performs on
/// each tick: status-index lookups, sound candidate access, timed flag and
/// completed-reward cursor check.
void main() {
  test('tick refresh benchmark P50/P95/max at 50k events', () {
    final eventsCount = int.parse(
      Platform.environment['COUNTDOWN_TICK_EVENTS'] ?? '50000',
    );
    final samples = int.parse(
      Platform.environment['COUNTDOWN_TICK_SAMPLES'] ?? '2000',
    );
    final base = DateTime(2025, 1, 1);
    final events = List<CountdownEvent>.generate(
      eventsCount,
      (i) => CountdownEvent(
        id: 'event-$i',
        title: 'Event $i',
        targetAt: base.add(Duration(hours: i)),
        allDay: i.isEven,
        soundPath: i % 5000 == 0 ? '/tmp/sound.wav' : null,
        createdAt: DateTime(2024, 1, 1),
      ),
      growable: false,
    );
    final index = CountdownTickIndex(events);
    // Land 15 minutes after midnight so no timed (hourly) or all-day boundary
    // is crossed during the 2,000 one-second samples. This isolates the
    // steady-state per-tick path from the one-off "a new event completed" sweep.
    final settledAt = base.add(const Duration(days: 30, minutes: 15));
    final settledCount = index.completedCountAt(settledAt);
    final completedIds = events
        .where((event) => event.isCompletedAt(settledAt))
        .map((event) => event.id)
        .toList(growable: false);
    // Prime the steady-state cursor once; ticks then measure the real warm
    // callback path rather than only the first reward sweep.
    index.hasUnprocessedCompleted(now: settledAt, completedIds: completedIds);

    final micros = <int>[];
    var sink = 0;
    for (var sample = 0; sample < samples; sample += 1) {
      final now = settledAt.add(Duration(seconds: sample));
      final watch = Stopwatch()..start();
      final completed = index.hasUnprocessedCompleted(
        now: now,
        completedIds: completedIds,
      );
      sink += index.soundEvents.length;
      sink += index.hasTimedEvents ? 1 : 0;
      sink += completed ? 1 : 0;
      watch.stop();
      micros.add(watch.elapsedMicroseconds);
    }
    micros.sort();
    double ms(int value) => value / 1000;
    int percentile(double p) {
      final position = ((micros.length - 1) * p).round();
      return micros[position];
    }

    final p50 = ms(percentile(0.50));
    final p95 = ms(percentile(0.95));
    final max = ms(micros.last);
    final mean = ms(
      (micros.fold<int>(0, (sum, value) => sum + value) / micros.length)
          .round(),
    );
    final payload = <String, Object?>{
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'environment': <String, Object?>{
        'platform': Platform.operatingSystem,
        'dartVersion': Platform.version,
        'execution': 'flutter test host unit benchmark; excludes timer wait',
      },
      'eventCount': eventsCount,
      'samples': samples,
      'settledCompletedEvents': settledCount,
      'soundEvents': index.soundEvents.length,
      'p50Ms': p50,
      'p95Ms': p95,
      'maxMs': max,
      'meanMs': mean,
      'sink': sink,
    };
    final outputPath =
        Platform.environment['COUNTDOWN_TICK_OUTPUT'] ??
        'build${Platform.pathSeparator}benchmarks${Platform.pathSeparator}'
            'tick_refresh_$eventsCount.json';
    final file = File(outputPath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
      flush: true,
    );
    // ignore: avoid_print
    print(
      'TICK_BENCHMARK n=$eventsCount samples=$samples '
      'p50=${p50}ms p95=${p95}ms max=${max}ms mean=${mean}ms',
    );
    expect(
      p95,
      lessThan(5.0),
      reason: 'steady-state tick lookup must stay cheap',
    );
    expect(max, lessThan(25.0));
  });
}
