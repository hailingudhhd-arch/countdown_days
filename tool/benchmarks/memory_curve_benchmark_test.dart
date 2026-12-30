import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/domain/event_lifecycle_tracker.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Isolated-process memory curve tier for 1k / 10k / 50k events.
///
/// Run one tier per process so RSS samples do not contaminate each other:
///   COUNTDOWN_MEMORY_CURVE_SCALE=50000 \
///   COUNTDOWN_MEMORY_CURVE_OUTPUT=build/benchmarks/memory_curve_50000.json \
///   flutter test --no-pub tool/benchmarks/memory_curve_benchmark_test.dart
///
/// `tool/benchmarks/run_memory_curve.py` drives all three tiers and computes
/// the aggregate trend. This is host RSS, not device PSS.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('memory curve tier samples lifecycle, search/sort churn and RSS trend', () async {
    final scale = int.parse(
      Platform.environment['COUNTDOWN_MEMORY_CURVE_SCALE'] ?? '1000',
    );
    final cycles = int.parse(
      Platform.environment['COUNTDOWN_MEMORY_CURVE_CYCLES'] ?? '8',
    );
    final base = DateTime(2027, 1, 1);
    final events = List<CountdownEvent>.generate(
      scale,
      (i) => CountdownEvent(
        id: 'memory-$i',
        title: 'Memory curve event $i ${i % 7 == 0 ? 'target' : 'regular'}',
        targetAt: base.add(Duration(hours: i)),
        allDay: i.isEven,
        createdAt: DateTime(2026, 1, 1),
        emoji: i.isEven ? '📅' : '🎯',
        colorValue: 0xFF65558F,
      ),
      growable: false,
    );
    final tracker = EventLifecycleTracker()
      ..recordReplacement(events.length, reason: 'benchmarkLoad');
    final repository = MemoryCountdownRepository(initialEvents: events);
    final controller = CountdownController(
      repository: repository,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 30, 10),
    );
    addTearDown(controller.dispose);
    await controller.initialize();
    final sorted = controller.events;
    expect(sorted, hasLength(scale));

    final rssBefore = ProcessInfo.currentRss;
    final rssSamples = <double>[];
    final searchMs = <double>[];
    final sortMs = <double>[];
    final filterMs = <double>[];
    final heapSamples = <double>[];
    var checksum = 0;

    // Warm the filter/sort code once before sampling the steady-state curve.
    _searchSortFilter(events, 0);

    for (var cycle = 0; cycle < cycles; cycle += 1) {
      final searchWatch = Stopwatch()..start();
      final matches = events
          .where(
            (event) =>
                event.title.contains('target') &&
                event.title.contains('${cycle % 5}'),
          )
          .toList(growable: false);
      searchWatch.stop();
      searchMs.add(searchWatch.elapsedMicroseconds / 1000);

      final sortWatch = Stopwatch()..start();
      final sortedMatches = List<CountdownEvent>.of(matches)
        ..sort((a, b) => a.targetAt.compareTo(b.targetAt));
      sortWatch.stop();
      sortMs.add(sortWatch.elapsedMicroseconds / 1000);
      checksum += sortedMatches.length;

      final filterWatch = Stopwatch()..start();
      var past = 0;
      for (final event in sorted) {
        if (event.isCompletedAt(DateTime(2026, 12, 30, 10))) {
          past += 1;
        }
      }
      filterWatch.stop();
      filterMs.add(filterWatch.elapsedMicroseconds / 1000);
      checksum += past;

      // A second pass prevents compiler liveness from hiding temporary lists.
      _searchSortFilter(events, cycle);
      rssSamples.add(_mb(ProcessInfo.currentRss));
      heapSamples.add(_mb(ProcessInfo.currentRss - rssBefore));
    }

    final firstHalf = rssSamples.take(rssSamples.length ~/ 2).toList();
    final secondHalf = rssSamples.skip(rssSamples.length ~/ 2).toList();
    final firstAvg = _avg(firstHalf);
    final secondAvg = _avg(secondHalf);
    final slope = _linearSlope(rssSamples);
    final lifecycle = tracker.snapshot();
    final imageCache = PaintingBinding.instance.imageCache;

    final payload = <String, Object?>{
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'environment': <String, Object?>{
        'platform': Platform.operatingSystem,
        'operatingSystemVersion': Platform.operatingSystemVersion,
        'dartVersion': Platform.version,
        'execution':
            'isolated flutter test host process; RSS is not device PSS',
      },
      'eventCount': scale,
      'cycles': cycles,
      'rssBeforeMb': _round(_mb(rssBefore)),
      'rssSamplesMb': rssSamples.map(_round).toList(growable: false),
      'heapDeltaSamplesMb': heapSamples.map(_round).toList(growable: false),
      'firstHalfAvgMb': _round(firstAvg),
      'secondHalfAvgMb': _round(secondAvg),
      'sustainedDeltaMb': _round(secondAvg - firstAvg),
      'linearSlopeMbPerCycle': _round(slope),
      'searchMsP50': _round(_percentile(searchMs, 0.5)),
      'searchMsP95': _round(_percentile(searchMs, 0.95)),
      'sortMsP50': _round(_percentile(sortMs, 0.5)),
      'sortMsP95': _round(_percentile(sortMs, 0.95)),
      'filterMsP50': _round(_percentile(filterMs, 0.5)),
      'filterMsP95': _round(_percentile(filterMs, 0.95)),
      'checksum': checksum,
      'eventLifecycle': lifecycle.toJson(),
      'controllerLifecycle': controller.eventLifecycleSnapshot.toJson(),
      'imageCache': <String, Object?>{
        'currentSize': imageCache.currentSize,
        'currentSizeBytes': imageCache.currentSizeBytes,
        'liveImageCount': imageCache.liveImageCount,
        'pendingImageCount': imageCache.pendingImageCount,
      },
      'audioCacheNote':
          'audio session holds at most one active decoded source; no map cache',
    };
    final output =
        Platform.environment['COUNTDOWN_MEMORY_CURVE_OUTPUT'] ??
        'build/benchmarks/memory_curve_$scale.json';
    final file = File(output);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
      flush: true,
    );
    // ignore: avoid_print
    print(
      'MEMORY_CURVE n=$scale cycles=$cycles rssBefore=${payload['rssBeforeMb']}MB '
      'firstHalf=${payload['firstHalfAvgMb']}MB '
      'secondHalf=${payload['secondHalfAvgMb']}MB '
      'sustainedDelta=${payload['sustainedDeltaMb']}MB '
      'slope=${payload['linearSlopeMbPerCycle']}MB/cycle',
    );
  });
}

void _searchSortFilter(List<CountdownEvent> events, int cycle) {
  final matches =
      events
          .where((event) => event.title.contains('${cycle % 5}'))
          .toList(growable: false)
        ..sort((a, b) => a.title.compareTo(b.title));
  if (matches.length > 1) {
    matches.first.title.length;
  }
}

double _mb(int bytes) => bytes / (1024 * 1024);

double _round(double value) => double.parse(value.toStringAsFixed(3));

double _avg(List<double> values) =>
    values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;

double _percentile(List<double> values, double p) {
  if (values.isEmpty) {
    return 0;
  }
  final sorted = List<double>.of(values)..sort();
  final index = ((sorted.length - 1) * p).round().clamp(0, sorted.length - 1);
  return sorted[index];
}

double _linearSlope(List<double> values) {
  if (values.length < 2) {
    return 0;
  }
  final n = values.length;
  var sumX = 0.0;
  var sumY = 0.0;
  var sumXY = 0.0;
  var sumXX = 0.0;
  for (var i = 0; i < n; i += 1) {
    sumX += i;
    sumY += values[i];
    sumXY += i * values[i];
    sumXX += i * i;
  }
  final denominator = n * sumXX - sumX * sumX;
  return denominator == 0 ? 0 : (n * sumXY - sumX * sumY) / denominator;
}
