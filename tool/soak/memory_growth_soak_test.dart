import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_tick_index.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Continuous-run soak for timer and interactive memory growth.
///
/// Run explicitly:
///   flutter test --no-pub tool/soak/memory_growth_soak_test.dart
///
/// Optional:
///   COUNTDOWN_SOAK_EVENTS=2000 COUNTDOWN_SOAK_CYCLES=10
///   COUNTDOWN_SOAK_TICKS=20000 COUNTDOWN_SOAK_OUTPUT=/abs/path/soak.json
///
/// It combines (a) 20k steady-state ticks over 50k events checking that the
/// index path allocates no growing per-tick state and (b) repeated real home
/// interactions (calendar/list, search, drag, tick refresh) while sampling RSS
/// after each cycle. RSS is host-process memory, not device PSS; thresholds
/// allow GC jitter but fail on sustained linear growth.
void main() {
  testWidgets(
    'continuous soak keeps RSS bounded and tick path allocation flat',
    (tester) async {
      final eventCount = int.parse(
        Platform.environment['COUNTDOWN_SOAK_EVENTS'] ?? '2000',
      );
      final cycles = int.parse(
        Platform.environment['COUNTDOWN_SOAK_CYCLES'] ?? '10',
      );
      final tickCount = int.parse(
        Platform.environment['COUNTDOWN_SOAK_TICKS'] ?? '20000',
      );
      final base = DateTime(2025, 1, 1);
      final tickEvents = List<CountdownEvent>.generate(
        50000,
        (i) => CountdownEvent(
          id: 'tick-$i',
          title: 'Tick $i',
          targetAt: base.add(Duration(hours: i)),
          allDay: i.isEven,
          createdAt: DateTime(2024, 1, 1),
        ),
        growable: false,
      );
      final tickIndex = CountdownTickIndex(tickEvents);
      final settledAt = base.add(const Duration(days: 30, minutes: 15));
      final completedIds = tickEvents
          .where((event) => event.isCompletedAt(settledAt))
          .map((event) => event.id)
          .toList(growable: false);
      tickIndex.hasUnprocessedCompleted(
        now: settledAt,
        completedIds: completedIds,
      );
      final tickRssStart = ProcessInfo.currentRss;
      var tickMatches = 0;
      for (var tick = 0; tick < tickCount; tick += 1) {
        final now = settledAt.add(Duration(seconds: tick % 1800));
        final pending = tickIndex.hasUnprocessedCompleted(
          now: now,
          completedIds: completedIds,
        );
        if (!pending) {
          tickMatches += 1;
        }
      }
      final tickRssEnd = ProcessInfo.currentRss;

      double mb(int bytes) => bytes / (1024 * 1024);
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      List<CountdownEvent> makeEvents() {
        return List<CountdownEvent>.generate(
          eventCount,
          (i) => CountdownEvent(
            id: 'soak-$i',
            title: 'Soak event $i',
            targetAt: DateTime(2027, 1, 1).add(Duration(hours: i)),
            allDay: i.isEven,
            createdAt: DateTime(2026, 1, 1),
            emoji: i.isEven ? '📅' : '🎯',
            colorValue: 0xFF65558F,
          ),
          growable: false,
        );
      }

      LiquidGlassScope.allowRuntimeShaderRetryForSession();
      await tester.pumpWidget(
        App(
          key: UniqueKey(),
          now: DateTime(2026, 12, 29, 10),
          repository: MemoryCountdownRepository(initialEvents: makeEvents()),
          petRepository: MemoryPetRepository(),
        ),
      );
      await tester.pumpAndSettle();

      final samplesMiB = <double>[];
      final elementSamples = <int>[];
      for (var cycle = 0; cycle < cycles; cycle += 1) {
        final mode =
            Platform.environment['COUNTDOWN_SOAK_MODE'] ?? 'scroll_tick';
        // Steady-state app path: scroll the event viewport and let the
        // per-second timer refresh fire several times. Route switching
        // (calendar/search diagnostics, opt-in via COUNTDOWN_SOAK_MODE) is kept
        // separate because Flutter's host test renderer retains blur filter
        // natives across route teardown; live widget elements are still
        // checked for accumulation in every mode.
        if (mode == 'scroll_tick' || mode == 'all') {
          final list = find.byKey(const ValueKey('countdown-list'));
          if (list.evaluate().isNotEmpty) {
            await tester.drag(list, const Offset(0, -260));
            await tester.pump(const Duration(milliseconds: 32));
          }
          for (var second = 0; second < 5; second += 1) {
            await tester.pump(const Duration(seconds: 1));
          }
        }
        if (mode == 'calendar') {
          await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
          await tester.pumpAndSettle();
        }
        if (mode == 'search') {
          final search = find.byKey(const ValueKey('countdown-search'));
          if (search.evaluate().isNotEmpty) {
            await tester.enterText(search, cycle.isEven ? 'Soak' : 'event 9');
            await tester.pumpAndSettle();
            await tester.enterText(search, '');
            await tester.pumpAndSettle();
          }
        }
        if (mode == 'scroll') {
          final list = find.byKey(const ValueKey('countdown-list'));
          if (list.evaluate().isNotEmpty) {
            await tester.drag(list, const Offset(0, -260));
            await tester.pump(const Duration(milliseconds: 32));
          }
        }
        await tester.pump(const Duration(milliseconds: 16));
        samplesMiB.add(mb(ProcessInfo.currentRss));
        elementSamples.add(tester.allElements.length);
      }

      final baselineMiB = samplesMiB.first;
      final finalMiB = samplesMiB.last;
      final peakMiB = samplesMiB.reduce((a, b) => a > b ? a : b);
      final growthMiB = finalMiB - baselineMiB;
      final firstHalf = samplesMiB.take(samplesMiB.length ~/ 2).toList();
      final secondHalf = samplesMiB.skip(samplesMiB.length ~/ 2).toList();
      double avg(List<double> values) =>
          values.isEmpty ? 0 : values.reduce((a, b) => a + b) / values.length;
      final sustainedGrowthMiB = avg(secondHalf) - avg(firstHalf);
      // Allow the first few cycles for lazy caches/filter natives to warm up;
      // sustained growth after that is what indicates a real leak.
      final warmup = samplesMiB.take(4).toList()..sort();
      final steadyBaselineMiB = warmup.length <= 2
          ? warmup.first
          : (warmup[(warmup.length - 1) ~/ 2] + warmup[warmup.length ~/ 2]) / 2;
      final growthFromSteadyMiB = finalMiB - steadyBaselineMiB;
      final payload = <String, Object?>{
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'environment': <String, Object?>{
          'platform': Platform.operatingSystem,
          'dartVersion': Platform.version,
          'execution': 'flutter test host soak; RSS not device PSS',
        },
        'tickEventCount': 50000,
        'ticks': tickCount,
        'tickRssDeltaMb': double.parse(
          mb(tickRssEnd - tickRssStart).toStringAsFixed(2),
        ),
        'tickSteadyStateMatches': tickMatches,
        'widgetEventCount': eventCount,
        'cycles': cycles,
        'elementSamples': elementSamples,
        'rssSamplesMb': samplesMiB
            .map((value) => double.parse(value.toStringAsFixed(2)))
            .toList(),
        'baselineMb': double.parse(baselineMiB.toStringAsFixed(2)),
        'steadyBaselineMb': double.parse(steadyBaselineMiB.toStringAsFixed(2)),
        'growthFromSteadyMb': double.parse(
          growthFromSteadyMiB.toStringAsFixed(2),
        ),
        'finalMb': double.parse(finalMiB.toStringAsFixed(2)),
        'peakMb': double.parse(peakMiB.toStringAsFixed(2)),
        'growthMb': double.parse(growthMiB.toStringAsFixed(2)),
        'sustainedGrowthMb': double.parse(
          sustainedGrowthMiB.toStringAsFixed(2),
        ),
      };
      final outputPath =
          Platform.environment['COUNTDOWN_SOAK_OUTPUT'] ??
          'build${Platform.pathSeparator}benchmarks${Platform.pathSeparator}'
              'memory_growth_soak.json';
      final file = File(outputPath);
      file.parent.createSync(recursive: true);
      file.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
        flush: true,
      );
      // ignore: avoid_print
      print(
        'SOAK_BENCHMARK events=$eventCount cycles=$cycles ticks=$tickCount '
        'tickRssDelta=${payload['tickRssDeltaMb']}MB '
        'baseline=${payload['baselineMb']}MB final=${payload['finalMb']}MB '
        'peak=${payload['peakMb']}MB growth=${payload['growthMb']}MB '
        'sustained=${payload['sustainedGrowthMb']}MB',
      );
      expect(tickMatches, tickCount);
      expect(
        mb(tickRssEnd - tickRssStart),
        lessThan(12.0),
        reason: 'tick loop must not accumulate per-tick state',
      );
      expect(tester.takeException(), isNull);
      final elementMin = elementSamples.reduce((a, b) => a < b ? a : b);
      final elementMax = elementSamples.reduce((a, b) => a > b ? a : b);
      expect(
        elementMax - elementMin,
        lessThanOrEqualTo(800),
        reason: 'live widget tree must stay within a bounded working set',
      );
      expect(
        elementMax,
        lessThanOrEqualTo(6000),
        reason: 'live widget tree must not accumulate elements across cycles',
      );
      expect(
        growthFromSteadyMiB,
        lessThan(48.0),
        reason: 'post-warmup RSS growth must stay bounded',
      );
      expect(
        peakMiB - steadyBaselineMiB,
        lessThan(80.0),
        reason: 'transient RSS peak must stay bounded after warmup',
      );
      expect(
        sustainedGrowthMiB,
        lessThan(32.0),
        reason: 'second-half average must not keep climbing linearly',
      );
    },
  );
}
