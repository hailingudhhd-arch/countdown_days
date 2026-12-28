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
/// This file lives outside `test/`, so the normal regression suite skips it.
/// It measures the real Flutter widget pipeline in the host test runner:
/// initial home frame, one list drag frame, calendar/list toggle frame and a
/// second list switch. It is NOT a device GPU frame-time or scrolling
/// smoothness measurement and must be reported separately from the host data
/// benchmark.
void main() {
  testWidgets('widget scale benchmark 100 / 1000 / 2000 / 5000 / 10000', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final rows = <Map<String, Object?>>[];
    for (final count in <int>[100, 1000, 2000, 5000, 10000]) {
      rows.add(await _measureScale(tester, count));
    }

    final stamp = DateTime.now().toUtc().toIso8601String();
    final payload = <String, Object?>{
      'generatedAt': stamp,
      'environment': <String, Object?>{
        'platform': Platform.operatingSystem,
        'osVersion': Platform.operatingSystemVersion,
        'dartVersion': Platform.version,
        'execution': 'flutter test WidgetTester on host; software test renderer, not device GPU',
      },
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
        'WIDGET_BENCHMARK n=${row['eventCount']} '
        'homeFirstFrame=${row['homeFirstFrameMs']}ms '
        'listDrag=${row['listDragMs']}ms '
        'calendarToggle=${row['calendarToggleMs']}ms '
        'backToList=${row['backToListMs']}ms '
        'rssAfterHomeMb=${row['rssAfterHomeMb']}',
      );
    }
    expect(rows, hasLength(5));
  });
}

Future<Map<String, Object?>> _measureScale(
  WidgetTester tester,
  int count,
) async {
  final events = List<CountdownEvent>.generate(
    count,
    _benchmarkEvent,
    growable: false,
  );
  final repository = MemoryCountdownRepository(initialEvents: events);
  final rssBefore = ProcessInfo.currentRss;

  final homeWatch = Stopwatch()..start();
  await tester.pumpWidget(
    App(
      now: DateTime(2026, 12, 28, 10),
      repository: repository,
      launchAtStartupService: MemoryLaunchAtStartupService(isSupported: false),
      audioPlayerFactory: _SilentAudioPlayer.new,
    ),
  );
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
  for (var frame = 0; frame < 30; frame += 1) {
    await tester.pump(const Duration(milliseconds: 16));
  }

  final calendarWatch = Stopwatch()..start();
  await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
  await tester.pump(const Duration(milliseconds: 16));
  calendarWatch.stop();
  expect(find.byTooltip('切换到列表视图'), findsOneWidget);

  final backWatch = Stopwatch()..start();
  await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
  await tester.pump(const Duration(milliseconds: 16));
  backWatch.stop();
  expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);

  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump();

  return <String, Object?>{
    'eventCount': count,
    'homeFirstFrameMs': _elapsedMs(homeWatch),
    'listDragMs': _elapsedMs(dragWatch),
    'calendarToggleMs': _elapsedMs(calendarWatch),
    'backToListMs': _elapsedMs(backWatch),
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

double _mb(int bytes) =>
    double.parse((bytes / (1024 * 1024)).toStringAsFixed(1));

String _buildMarkdown(Map<String, Object?> payload) {
  final rows = (payload['rows'] as List<Object?>).cast<Map<String, Object?>>();
  final environment = payload['environment'] as Map<String, Object?>;
  final buffer = StringBuffer()
    ..writeln('# Countdown Days Widget 规模基准（主机测试渲染器）')
    ..writeln()
    ..writeln('- 生成时间（UTC）：${payload['generatedAt']}')
    ..writeln('- 平台：${environment['platform']} / ${environment['osVersion']}')
    ..writeln('- Dart：${environment['dartVersion']}')
    ..writeln('- 执行方式：${environment['execution']}')
    ..writeln()
    ..writeln(
      '> 在 Flutter WidgetTester 主机环境中测量冷启动首页首帧、一次列表拖动、一次日历/列表切换的墙钟耗时；'
      '拖动与切换包含测试手势及一帧等待，不是单帧 GPU 耗时，也不代表真机滚动流畅度或内存上限。'
      '100 条一档包含首次应用启动/JIT/着色器预热，因此首帧高于后续档位。RSS 为未强制 GC 的主机进程快照。',
    )
    ..writeln()
    ..writeln(
      '| 事件数 | 首页首帧 ms | 列表拖动操作 ms | 切到日历操作 ms | 切回列表操作 ms | 首页后 RSS MB | RSS 增量 MB |',
    )
    ..writeln('| ---: | ---: | ---: | ---: | ---: | ---: | ---: |');
  for (final row in rows) {
    buffer.writeln(
      '| ${row['eventCount']} | ${row['homeFirstFrameMs']} | '
      '${row['listDragMs']} | ${row['calendarToggleMs']} | '
      '${row['backToListMs']} | ${row['rssAfterHomeMb']} | '
      '${row['rssDeltaMb']} |',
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
