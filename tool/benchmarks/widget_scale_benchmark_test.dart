import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Host-side Widget benchmark for 100 / 1,000 / 2,000 / 5,000 / 10,000 events.
///
/// Run explicitly with:
///   flutter test --no-pub tool/benchmarks/widget_scale_benchmark_test.dart
///
/// For isolated cold/hot processes and per-tier RSS:
///   dart tool/benchmarks/run_isolated_benchmarks.dart
///
/// Optional env for an isolated tier:
///   COUNTDOWN_BENCH_SCALE=1000
///   COUNTDOWN_BENCH_MODE=cold|hot
///   COUNTDOWN_BENCH_OUTPUT=/abs/path/widget_1000_hot.json
///
/// This file lives outside `test/`, so the normal regression suite skips it.
/// It measures the real Flutter widget pipeline in the host test runner:
/// initial home frame, list drags, calendar/month switching, sort switch,
/// search (with rebuild count), a periodic tick and editor open/close. It is
/// NOT a device GPU frame-time or scrolling smoothness measurement.
void main() {
  testWidgets('widget scale benchmark 100 / 1000 / 2000 / 5000 / 10000', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final scaleEnv = Platform.environment['COUNTDOWN_BENCH_SCALE'];
    final modeEnv = Platform.environment['COUNTDOWN_BENCH_MODE'];
    final outputOverride = Platform.environment['COUNTDOWN_BENCH_OUTPUT'];
    final isolated = outputOverride != null && outputOverride.isNotEmpty;

    if (scaleEnv != null && scaleEnv.isNotEmpty) {
      final count = int.parse(scaleEnv);
      final mode = modeEnv == 'cold' ? 'cold' : 'hot';
      if (mode == 'hot') {
        await _warmUp(tester);
      }
      final row = await _measureScale(tester, count, mode: mode);
      final payload = <String, Object?>{
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'environment': <String, Object?>{
          'platform': Platform.operatingSystem,
          'osVersion': Platform.operatingSystemVersion,
          'dartVersion': Platform.version,
          'execution': 'flutter test WidgetTester on host; software test renderer, not device GPU',
          'isolatedProcessPerTier': isolated,
          'mode': mode,
        },
        'rows': <Map<String, Object?>>[row],
      };
      final outputFile = File(
        isolated
            ? outputOverride
            : 'build${Platform.pathSeparator}benchmarks${Platform.pathSeparator}'
                  'widget_${count}_$mode.json',
      );
      outputFile.parent.createSync(recursive: true);
      outputFile.writeAsStringSync(
        '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
        flush: true,
      );
      // ignore: avoid_print
      print(
        'WIDGET_BENCHMARK mode=$mode n=$count '
        'homeFirstFrame=${row['homeFirstFrameMs']}ms '
        'fastScroll=${row['fastScrollMs']}ms '
        'calendarToggle=${row['calendarToggleMs']}ms '
        'monthSwitch=${row['monthSwitchMs']}ms '
        'sortSwitch=${row['sortSwitchMs']}ms '
        'search=${row['searchMs']}ms searchRebuilds=${row['searchRebuildCount']} '
        'tickRefresh=${row['tickRefreshMs']}ms '
        'editorOpenClose=${row['editorOpenCloseMs']}ms '
        'rssAfterHomeMb=${row['rssAfterHomeMb']}',
      );
      return;
    }

    // Direct all-in-one mode: cold startup is reported separately from hot
    // tiers. RSS is cumulative across rows in this mode; use the isolated
    // runner for per-tier RSS measurements.
    final coldRow = await _measureScale(tester, 100, mode: 'cold');
    await _warmUp(tester);
    final rows = <Map<String, Object?>>[
      for (final count in <int>[100, 1000, 2000, 5000, 10000])
        await _measureScale(tester, count, mode: 'hot'),
    ];
    final payload = <String, Object?>{
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'environment': <String, Object?>{
        'platform': Platform.operatingSystem,
        'osVersion': Platform.operatingSystemVersion,
        'dartVersion': Platform.version,
        'execution': 'flutter test WidgetTester on host; software test renderer, not device GPU',
        'isolatedProcessPerTier': false,
        'rssCumulativeAcrossRows': true,
      },
      'coldStartup': coldRow,
      'rows': rows,
    };
    final outputDirectory = Directory(
      'build${Platform.pathSeparator}benchmarks',
    );
    outputDirectory.createSync(recursive: true);
    final jsonFile = File(
      '${outputDirectory.path}${Platform.pathSeparator}widget_scale_benchmark.json',
    );
    jsonFile.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
      flush: true,
    );
    final markdownFile = File(
      '${outputDirectory.path}${Platform.pathSeparator}widget_scale_benchmark.md',
    );
    markdownFile.writeAsStringSync(_buildMarkdown(payload), flush: true);

    for (final row in rows) {
      // ignore: avoid_print
      print(
        'WIDGET_BENCHMARK mode=hot n=${row['eventCount']} '
        'homeFirstFrame=${row['homeFirstFrameMs']}ms '
        'fastScroll=${row['fastScrollMs']}ms '
        'calendarToggle=${row['calendarToggleMs']}ms '
        'monthSwitch=${row['monthSwitchMs']}ms '
        'sortSwitch=${row['sortSwitchMs']}ms '
        'search=${row['searchMs']}ms searchRebuilds=${row['searchRebuildCount']} '
        'tickRefresh=${row['tickRefreshMs']}ms '
        'editorOpenClose=${row['editorOpenCloseMs']}ms '
        'rssAfterHomeMb=${row['rssAfterHomeMb']}',
      );
    }
    expect(rows, hasLength(5));
  });
}

Future<void> _warmUp(WidgetTester tester) async {
  final events = List<CountdownEvent>.generate(
    12,
    _benchmarkEvent,
    growable: false,
  );
  await tester.pumpWidget(
    _benchmarkApp(events, () => DateTime(2026, 12, 28, 10)),
  );
  await tester.pump(const Duration(milliseconds: 16));
  final toggle = find.byKey(const ValueKey('toggle-countdown-view'));
  if (toggle.evaluate().isNotEmpty) {
    await tester.tap(toggle);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();
}

Widget _benchmarkApp(List<CountdownEvent> events, DateTime Function() clock) {
  return App(
    clock: clock,
    repository: MemoryCountdownRepository(initialEvents: events),
    launchAtStartupService: MemoryLaunchAtStartupService(isSupported: false),
    audioPlayerFactory: _SilentAudioPlayer.new,
  );
}

Future<Map<String, Object?>> _measureScale(
  WidgetTester tester,
  int count, {
  required String mode,
}) async {
  final events = List<CountdownEvent>.generate(
    count,
    _benchmarkEvent,
    growable: false,
  );
  var now = DateTime(2026, 12, 28, 10);
  final rssBefore = ProcessInfo.currentRss;
  final homeWatch = Stopwatch()..start();
  await tester.pumpWidget(_benchmarkApp(events, () => now));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
  homeWatch.stop();
  expect(find.byKey(const ValueKey('toggle-countdown-view')), findsOneWidget);
  final rssAfterHome = ProcessInfo.currentRss;

  final listFinder = find.byKey(const ValueKey('countdown-list'));
  expect(listFinder, findsOneWidget);
  final dragWatch = Stopwatch()..start();
  await tester.drag(listFinder, const Offset(0, -640));
  await tester.pump(const Duration(milliseconds: 16));
  dragWatch.stop();
  for (var frame = 0; frame < 10; frame += 1) {
    await tester.pump(const Duration(milliseconds: 16));
  }
  final fastScrollWatch = Stopwatch()..start();
  final scrollFrameSamples = <int>[];
  for (var index = 0; index < 5; index += 1) {
    final frameWatch = Stopwatch()..start();
    await tester.drag(listFinder, const Offset(0, -400));
    await tester.pump(const Duration(milliseconds: 16));
    frameWatch.stop();
    scrollFrameSamples.add(frameWatch.elapsedMicroseconds);
  }
  fastScrollWatch.stop();
  final calendarWatch = Stopwatch()..start();
  await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
  await tester.pump(const Duration(milliseconds: 16));
  calendarWatch.stop();
  expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
  final monthWatch = Stopwatch()..start();
  final monthSwitchSamples = <int>[];
  for (var index = 0; index < 3; index += 1) {
    final switchWatch = Stopwatch()..start();
    await tester.tap(find.byKey(const ValueKey('calendar-next-month')));
    await tester.pump(const Duration(milliseconds: 16));
    switchWatch.stop();
    monthSwitchSamples.add(switchWatch.elapsedMicroseconds);
  }
  monthWatch.stop();
  final backWatch = Stopwatch()..start();
  await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
  await tester.pump(const Duration(milliseconds: 16));
  backWatch.stop();
  expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
  final sortWatch = Stopwatch()..start();
  await tester.tap(find.byKey(const ValueKey('countdown-sort-button')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('countdown-sort-title')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
  sortWatch.stop();
  var rebuilds = 0;
  final previousHook = debugOnRebuildDirtyWidget;
  debugOnRebuildDirtyWidget = (element, builtOnce) {
    rebuilds += 1;
  };
  final searchWatch = Stopwatch()..start();
  await tester.enterText(
    find.byKey(const ValueKey('countdown-search')),
    '基准事件 99',
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 16));
  searchWatch.stop();
  debugOnRebuildDirtyWidget = previousHook;
  expect(rebuilds, greaterThan(0));
  await tester.enterText(find.byKey(const ValueKey('countdown-search')), '');
  await tester.pump(const Duration(milliseconds: 16));
  now = now.add(const Duration(seconds: 1));
  final tickWatch = Stopwatch()..start();
  await tester.pump(const Duration(seconds: 1));
  await tester.pump(const Duration(milliseconds: 16));
  tickWatch.stop();
  final editorWatch = Stopwatch()..start();
  await tester.tap(find.byKey(const ValueKey('create-countdown')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.byKey(const ValueKey('countdown-title')), findsOneWidget);
  tester.state<NavigatorState>(find.byType(Navigator).first).pop();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  editorWatch.stop();
  expect(find.byKey(const ValueKey('toggle-countdown-view')), findsOneWidget);

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();

  return <String, Object?>{
    'eventCount': count,
    'mode': mode,
    'homeFirstFrameMs': _elapsedMs(homeWatch),
    'listDragMs': _elapsedMs(dragWatch),
    'fastScrollMs': _elapsedMs(fastScrollWatch),
    'scrollFrameP50Ms': _percentileMs(scrollFrameSamples, 0.50),
    'scrollFrameP95Ms': _percentileMs(scrollFrameSamples, 0.95),
    'calendarToggleMs': _elapsedMs(calendarWatch),
    'monthSwitchMs': _elapsedMs(monthWatch),
    'monthSwitchP50Ms': _percentileMs(monthSwitchSamples, 0.50),
    'monthSwitchP95Ms': _percentileMs(monthSwitchSamples, 0.95),
    'backToListMs': _elapsedMs(backWatch),
    'sortSwitchMs': _elapsedMs(sortWatch),
    'searchMs': _elapsedMs(searchWatch),
    'searchRebuildCount': rebuilds,
    'tickRefreshMs': _elapsedMs(tickWatch),
    'editorOpenCloseMs': _elapsedMs(editorWatch),
    'rssBeforeBytes': rssBefore,
    'rssAfterHomeBytes': rssAfterHome,
    'rssAfterHomeMb': _mb(rssAfterHome),
    'rssDeltaMb': _mb(rssAfterHome - rssBefore),
  };
}

CountdownEvent _benchmarkEvent(int index) {
  final createdAt = DateTime(2025, 1, 1).add(Duration(days: index % 365));
  // All benchmark events are in the future so the home screen does not spawn
  // a completion-reward backlog; this benchmark isolates layout/scroll/switch.
  final targetAt = DateTime(
    2027,
    1,
    1,
  ).add(Duration(days: index % 3650, hours: index % 24));
  final repeatRule = switch (index % 11) {
    0 => RepeatRule.monthly,
    5 => RepeatRule.yearly,
    8 => RepeatRule.weekly,
    _ => RepeatRule.none,
  };
  return CountdownEvent(
    id: 'bench-$index',
    title: '基准事件 $index',
    targetAt: targetAt,
    createdAt: createdAt,
    allDay: index % 4 == 0,
    repeatRule: repeatRule,
    emoji: index % 3 == 0 ? '🎂' : '⏳',
    colorValue: 0xFF5E5CE6,
    isPinned: index % 17 == 0,
    note: index % 5 == 0 ? '用于数据规模基准的备注内容' : '',
  );
}

double _elapsedMs(Stopwatch watch) =>
    double.parse((watch.elapsedMicroseconds / 1000).toStringAsFixed(3));

double _percentileMs(List<int> samples, double percentile) {
  if (samples.isEmpty) {
    return 0;
  }
  final sorted = List<int>.of(samples)..sort();
  final index = ((sorted.length - 1) * percentile).ceil().clamp(
    0,
    sorted.length - 1,
  );
  return double.parse((sorted[index] / 1000).toStringAsFixed(3));
}

double _mb(int bytes) =>
    double.parse((bytes / (1024 * 1024)).toStringAsFixed(1));

String _buildMarkdown(Map<String, Object?> payload) {
  final rows = (payload['rows'] as List<Object?>).cast<Map<String, Object?>>();
  final environment = payload['environment'] as Map<String, Object?>;
  final coldStartup = payload['coldStartup'] as Map<String, Object?>?;
  final buffer = StringBuffer()
    ..writeln('# Countdown Days Widget 规模基准（主机测试渲染器）')
    ..writeln()
    ..writeln('- 生成时间（UTC）：${payload['generatedAt']}')
    ..writeln('- 平台：${environment['platform']} / ${environment['osVersion']}')
    ..writeln('- Dart：${environment['dartVersion']}')
    ..writeln('- 执行方式：${environment['execution']}')
    ..writeln()
    ..writeln(
      '> 在 Flutter WidgetTester 主机环境中测量；拖动与切换包含测试手势及一帧等待，'
      '不是单帧 GPU 耗时，也不代表真机滚动流畅度或内存上限。'
      '直接运行模式已先单独记录一次冷启动首帧，随后预热并测量各档热态首帧；'
      '进程内 RSS 跨档累积，逐档独立 RSS 请使用 `dart tool/benchmarks/run_isolated_benchmarks.dart`。',
    )
    ..writeln();
  if (coldStartup != null) {
    buffer
      ..writeln(
        '独立冷启动记录（先于预热）：事件 ${coldStartup['eventCount']} 条，首帧 '
        '${coldStartup['homeFirstFrameMs']} ms。',
      )
      ..writeln();
  }
  buffer
    ..writeln(
      '| 事件数 | 热态首页首帧 ms | 列表拖动 ms | 快速滚动 ms | 切到日历 ms | 连续切月 ms | 切回列表 ms | 切换排序 ms | 搜索 ms | 搜索重建次数 | 计时刷新 ms | 编辑页开合 ms | 首页后 RSS MB |',
    )
    ..writeln(
      '| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
    );
  for (final row in rows) {
    buffer.writeln(
      '| ${row['eventCount']} | ${row['homeFirstFrameMs']} | '
      '${row['listDragMs']} | ${row['fastScrollMs']} | '
      '${row['calendarToggleMs']} | ${row['monthSwitchMs']} | '
      '${row['backToListMs']} | ${row['sortSwitchMs']} | '
      '${row['searchMs']} | ${row['searchRebuildCount']} | '
      '${row['tickRefreshMs']} | ${row['editorOpenCloseMs']} | '
      '${row['rssAfterHomeMb']} |',
    );
  }
  return buffer.toString();
}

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
