import 'dart:convert';
import 'dart:io';

/// Runs every benchmark tier in its own `flutter test` process so cold startup
/// is not mixed with warmed runs and RSS is not cumulative across tiers.
///
/// Usage (from repository root, with Flutter on PATH or FLUTTER_BIN set):
///   dart tool/benchmarks/run_isolated_benchmarks.dart
/// Optional stress tiers (20,000, 25,000 and 50,000 events, not run routinely):
///   COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart
Future<void> main() async {
  final flutter = Platform.environment['FLUTTER_BIN'] ?? 'flutter';
  final root = Directory.current;
  final outputDirectory = Directory(
    '${root.path}${Platform.pathSeparator}build${Platform.pathSeparator}'
    'benchmarks${Platform.pathSeparator}isolated',
  )..createSync(recursive: true);
  final includeStress = Platform.environment['COUNTDOWN_INCLUDE_STRESS'] == '1';
  final scaleOverride = Platform.environment['COUNTDOWN_BENCH_SCALES'];
  final scales = scaleOverride != null && scaleOverride.trim().isNotEmpty
      ? scaleOverride
            .split(',')
            .map((value) => int.parse(value.trim()))
            .toList(growable: false)
      : <int>[
          100,
          1000,
          2000,
          5000,
          10000,
          if (includeStress) ...<int>[20000, 25000, 50000],
        ];
  final eventRows = <Map<String, Object?>>[];
  final widgetRows = <Map<String, Object?>>[];

  for (final count in scales) {
    stdout.writeln(
      'Isolated benchmark tier $count (${scales.length} requested) ...',
    );
    final eventFile = File(
      '${outputDirectory.path}${Platform.pathSeparator}event_$count.json',
    );
    await _runTier(
      flutter: flutter,
      root: root,
      script: 'tool/benchmarks/event_scale_benchmark_test.dart',
      environment: <String, String>{
        'COUNTDOWN_BENCH_SCALE': '$count',
        'COUNTDOWN_BENCH_OUTPUT': eventFile.path,
      },
    );
    final eventPayload = _readPayload(eventFile);
    final eventRow = _firstRow(eventPayload, 'event', count);
    eventRows.add(<String, Object?>{
      ...eventRow,
      'isolatedProcessPerTier': true,
    });

    final modes = <String, Map<String, Object?>>{};
    for (final mode in const <String>['cold', 'hot']) {
      final widgetFile = File(
        '${outputDirectory.path}${Platform.pathSeparator}'
        'widget_${count}_$mode.json',
      );
      await _runTier(
        flutter: flutter,
        root: root,
        script: 'tool/benchmarks/widget_scale_benchmark_test.dart',
        environment: <String, String>{
          'COUNTDOWN_BENCH_SCALE': '$count',
          'COUNTDOWN_BENCH_MODE': mode,
          'COUNTDOWN_BENCH_OUTPUT': widgetFile.path,
        },
      );
      modes[mode] = _firstRow(_readPayload(widgetFile), 'widget-$mode', count);
    }
    final cold = modes['cold']!;
    final hot = modes['hot']!;
    widgetRows.add(<String, Object?>{
      'eventCount': count,
      'isolatedProcessPerTier': true,
      'coldHomeFirstFrameMs': cold['homeFirstFrameMs'],
      'hotHomeFirstFrameMs': hot['homeFirstFrameMs'],
      'listDragMs': hot['listDragMs'],
      'fastScrollMs': hot['fastScrollMs'],
      'scrollFrameP50Ms': hot['scrollFrameP50Ms'],
      'scrollFrameP95Ms': hot['scrollFrameP95Ms'],
      'calendarToggleMs': hot['calendarToggleMs'],
      'monthSwitchMs': hot['monthSwitchMs'],
      'monthSwitchP50Ms': hot['monthSwitchP50Ms'],
      'monthSwitchP95Ms': hot['monthSwitchP95Ms'],
      'backToListMs': hot['backToListMs'],
      'sortSwitchMs': hot['sortSwitchMs'],
      'searchMs': hot['searchMs'],
      'searchRebuildCount': hot['searchRebuildCount'],
      'tickRefreshMs': hot['tickRefreshMs'],
      'editorOpenCloseMs': hot['editorOpenCloseMs'],
      'rssAfterColdHomeMb': cold['rssAfterHomeMb'],
      'rssAfterHotHomeMb': hot['rssAfterHomeMb'],
      'rssColdDeltaMb': cold['rssDeltaMb'],
      'rssHotDeltaMb': hot['rssDeltaMb'],
    });
  }

  final stamp = DateTime.now().toUtc().toIso8601String();
  final environment = <String, Object?>{
    'platform': Platform.operatingSystem,
    'osVersion': Platform.operatingSystemVersion,
    'dartVersion': Platform.version,
    'isolatedProcessPerTier': true,
  };
  final eventPayload = <String, Object?>{
    'generatedAt': stamp,
    'environment': <String, Object?>{
      ...environment,
      'execution':
          'flutter test (host-side microbenchmark); one process per tier',
    },
    'rows': eventRows,
  };
  final widgetPayload = <String, Object?>{
    'generatedAt': stamp,
    'environment': <String, Object?>{
      ...environment,
      'execution': 'flutter test WidgetTester on host; software test renderer, not device GPU; one process per tier and per cold/hot mode',
    },
    'rows': widgetRows,
  };

  final benchmarkDirectory = Directory(
    '${root.path}${Platform.pathSeparator}build${Platform.pathSeparator}benchmarks',
  )..createSync(recursive: true);
  final encoder = const JsonEncoder.withIndent('  ');
  final eventBase = includeStress
      ? 'event_stress_benchmark'
      : 'event_scale_benchmark';
  final widgetBase = includeStress
      ? 'widget_stress_benchmark'
      : 'widget_scale_benchmark';
  File('${benchmarkDirectory.path}${Platform.pathSeparator}$eventBase.json')
      .writeAsStringSync('${encoder.convert(eventPayload)}\n', flush: true);
  File('${benchmarkDirectory.path}${Platform.pathSeparator}$eventBase.md')
      .writeAsStringSync(_buildEventMarkdown(eventPayload), flush: true);
  File('${benchmarkDirectory.path}${Platform.pathSeparator}$widgetBase.json')
      .writeAsStringSync('${encoder.convert(widgetPayload)}\n', flush: true);
  File('${benchmarkDirectory.path}${Platform.pathSeparator}$widgetBase.md')
      .writeAsStringSync(_buildWidgetMarkdown(widgetPayload), flush: true);

  for (final row in eventRows) {
    stdout.writeln(
      'EVENT n=${row['eventCount']} save=${row['repositorySaveMs']}ms '
      'load=${row['repositoryLoadMs']}ms rss=${row['rssAfterLoadMb']}MB',
    );
  }
  for (final row in widgetRows) {
    stdout.writeln(
      'WIDGET n=${row['eventCount']} cold=${row['coldHomeFirstFrameMs']}ms '
      'hot=${row['hotHomeFirstFrameMs']}ms '
      'rssCold=${row['rssAfterColdHomeMb']}MB '
      'rssHot=${row['rssAfterHotHomeMb']}MB',
    );
  }
}

Future<void> _runTier({
  required String flutter,
  required Directory root,
  required String script,
  required Map<String, String> environment,
}) async {
  final result = await Process.run(
    flutter,
    // 50k stress rows legitimately take longer than package:test's default
    // 30-second per-test timeout on shared CI hosts.
    <String>['test', '--no-pub', '--timeout', '5m', script],
    workingDirectory: root.path,
    environment: <String, String>{...Platform.environment, ...environment},
  );
  if (result.exitCode != 0) {
    stderr
      ..writeln('Benchmark failed: $script $environment')
      ..writeln(result.stdout)
      ..writeln(result.stderr);
    throw StateError('Isolated benchmark failed with exit ${result.exitCode}');
  }
}

Map<String, Object?> _readPayload(File file) {
  return (jsonDecode(file.readAsStringSync()) as Map<dynamic, dynamic>)
      .cast<String, Object?>();
}

Map<String, Object?> _firstRow(
  Map<String, Object?> payload,
  String label,
  int count,
) {
  final rows = (payload['rows'] as List<dynamic>)
      .cast<Map<dynamic, dynamic>>()
      .map((row) => row.cast<String, Object?>())
      .toList();
  if (rows.length != 1) {
    throw StateError('Expected one $label row for $count, got ${rows.length}');
  }
  return rows.single;
}

String _buildEventMarkdown(Map<String, Object?> payload) {
  final rows = (payload['rows'] as List<Object?>).cast<Map<String, Object?>>();
  final environment = payload['environment'] as Map<String, Object?>;
  final buffer = StringBuffer()
    ..writeln('# Countdown Days 数据规模基准（隔离进程）')
    ..writeln()
    ..writeln('- 生成时间（UTC）：${payload['generatedAt']}')
    ..writeln('- 平台：${environment['platform']} / ${environment['osVersion']}')
    ..writeln('- Dart：${environment['dartVersion']}')
    ..writeln('- 执行方式：${environment['execution']}')
    ..writeln()
    ..writeln('> 每档独立 `flutter test` 进程，3 次取中位数；RSS 为单档进程内快照，不代表移动端内存。')
    ..writeln()
    ..writeln(
      '| 事件数 | JSON 字节 | 编码 ms | 解码 ms | 仓库保存 ms | 仓库加载 ms | 控制器初始化 ms | 冷排序 ms | 热排序 ms | 状态派生 ms | 加载后 RSS MB | RSS 增量 MB |',
    )
    ..writeln(
      '| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
    );
  for (final row in rows) {
    buffer.writeln(
      '| ${row['eventCount']} | ${row['jsonBytes']} | ${row['encodeMs']} | '
      '${row['decodeMs']} | ${row['repositorySaveMs']} | '
      '${row['repositoryLoadMs']} | ${row['controllerInitializeMs']} | '
      '${row['sortColdMs']} | ${row['sortWarmMs']} | ${row['statusDeriveMs']} | '
      '${row['rssAfterLoadMb']} | ${row['rssDeltaMb']} |',
    );
  }
  return buffer.toString();
}

String _buildWidgetMarkdown(Map<String, Object?> payload) {
  final rows = (payload['rows'] as List<Object?>).cast<Map<String, Object?>>();
  final environment = payload['environment'] as Map<String, Object?>;
  final buffer = StringBuffer()
    ..writeln('# Countdown Days Widget 规模基准（隔离进程 / 主机测试渲染器）')
    ..writeln()
    ..writeln('- 生成时间（UTC）：${payload['generatedAt']}')
    ..writeln('- 平台：${environment['platform']} / ${environment['osVersion']}')
    ..writeln('- Dart：${environment['dartVersion']}')
    ..writeln('- 执行方式：${environment['execution']}')
    ..writeln()
    ..writeln(
      '> 每档的冷启动（独立进程首次首帧）与热态（独立进程完成预热后测量）分别运行、互不混表；'
      '交互耗时含测试手势与帧等待，不是设备单帧 GPU 耗时。'
      '搜索重建次数通过 `debugOnRebuildDirtyWidget` 统计该操作周期内重建的 Element 数。',
    )
    ..writeln()
    ..writeln(
      '| 事件数 | 冷启动首帧 ms | 热态首帧 ms | 列表拖动 ms | 快速滚动 ms | 切到日历 ms | 连续切月 ms | 切回列表 ms | 切换排序 ms | 搜索 ms | 搜索重建次数 | 计时刷新 ms | 编辑页开合 ms | 冷启动首页 RSS MB | 热态首页 RSS MB |',
    )
    ..writeln(
      '| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
    );
  for (final row in rows) {
    buffer.writeln(
      '| ${row['eventCount']} | ${row['coldHomeFirstFrameMs']} | '
      '${row['hotHomeFirstFrameMs']} | ${row['listDragMs']} | '
      '${row['fastScrollMs']} | ${row['calendarToggleMs']} | '
      '${row['monthSwitchMs']} | ${row['backToListMs']} | '
      '${row['sortSwitchMs']} | ${row['searchMs']} | '
      '${row['searchRebuildCount']} | ${row['tickRefreshMs']} | '
      '${row['editorOpenCloseMs']} | ${row['rssAfterColdHomeMb']} | '
      '${row['rssAfterHotHomeMb']} |',
    );
  }
  return buffer.toString();
}
