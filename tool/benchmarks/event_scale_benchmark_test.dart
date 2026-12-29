import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

/// Host-side data-scale benchmark for 100 / 1,000 / 2,000 / 5,000 / 10,000 events.
///
/// Run explicitly with:
///   flutter test --no-pub tool/benchmarks/event_scale_benchmark_test.dart
///
/// For one-process-per-tier RSS isolation:
///   dart tool/benchmarks/run_isolated_benchmarks.dart
///
/// Optional env for an isolated tier:
///   COUNTDOWN_BENCH_SCALE=1000
///   COUNTDOWN_BENCH_OUTPUT=/abs/path/event_1000.json
///
/// This file is outside `test/`, so the normal regression suite does not run
/// it. It measures serialization, file persistence, controller loading,
/// cold/warm sorting and status derivation on the host; it does not measure
/// GPU frame time, scrolling smoothness, animations, or pet runtime overhead.
void main() {
  test('event scale benchmark 100 / 1000 / 2000 / 5000 / 10000', () async {
    final environmentScale = Platform.environment['COUNTDOWN_BENCH_SCALE'];
    final outputOverride = Platform.environment['COUNTDOWN_BENCH_OUTPUT'];
    final scales = environmentScale == null
        ? const <int>[100, 1000, 2000, 5000, 10000]
        : <int>[int.parse(environmentScale)];
    final isolated = outputOverride != null && outputOverride.isNotEmpty;
    final sampleCount =
        int.tryParse(Platform.environment['COUNTDOWN_BENCH_SAMPLES'] ?? '') ??
        7;
    final temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_event_benchmark_',
    );
    try {
      // Warm the codec/repository code paths before the first measured tier
      // so 3-sample medians do not include first-call JIT compilation.
      await _measureScale(17, temporaryRoot, sampleCount);
      final rows = <Map<String, Object?>>[];
      for (final count in scales) {
        rows.add(await _measureScale(count, temporaryRoot, sampleCount));
      }
      final stamp = DateTime.now().toUtc().toIso8601String();
      final payload = <String, Object?>{
        'generatedAt': stamp,
        'environment': <String, Object?>{
          'platform': Platform.operatingSystem,
          'osVersion': Platform.operatingSystemVersion,
          'dartVersion': Platform.version,
          'execution': 'flutter test (host-side microbenchmark, not device UI)',
          'isolatedProcessPerTier': isolated,
        },
        'rows': rows,
      };
      if (isolated) {
        final outputFile = File(outputOverride);
        await outputFile.parent.create(recursive: true);
        await outputFile.writeAsString(
          '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
          flush: true,
        );
      } else {
        final outputDirectory = Directory(
          'build${Platform.pathSeparator}benchmarks',
        );
        await outputDirectory.create(recursive: true);
        final jsonFile = File(
          '${outputDirectory.path}${Platform.pathSeparator}event_scale_benchmark.json',
        );
        await jsonFile.writeAsString(
          '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
          flush: true,
        );
        final markdownFile = File(
          '${outputDirectory.path}${Platform.pathSeparator}event_scale_benchmark.md',
        );
        await markdownFile.writeAsString(_buildMarkdown(payload), flush: true);
      }

      for (final row in rows) {
        // ignore: avoid_print
        print(
          'BENCHMARK n=${row['eventCount']} bytes=${row['jsonBytes']} '
          'encodeP50=${row['encodeP50Ms']}ms encodeP95=${row['encodeP95Ms']}ms '
          'decodeP50=${row['decodeP50Ms']}ms decodeP95=${row['decodeP95Ms']}ms '
          'repoSaveP50=${row['repositorySaveP50Ms']}ms '
          'repoSaveP95=${row['repositorySaveP95Ms']}ms '
          'repoLoadP50=${row['repositoryLoadP50Ms']}ms '
          'repoLoadP95=${row['repositoryLoadP95Ms']}ms '
          'sortColdP50=${row['sortColdP50Ms']}ms '
          'sortWarmP50=${row['sortWarmP50Ms']}ms '
          'rssPeakMb=${row['rssPeakMb']}',
        );
      }
      expect(rows, hasLength(scales.length));
    } finally {
      if (await temporaryRoot.exists()) {
        await temporaryRoot.delete(recursive: true);
      }
    }
  });
}

Future<Map<String, Object?>> _measureScale(
  int count,
  Directory temporaryRoot,
  int sampleCount,
) async {
  final events = List<CountdownEvent>.generate(
    count,
    (index) => _benchmarkEvent(index),
    growable: false,
  );
  final encoded = CountdownStoreCodec.encode(events);

  final encodeSamples = <int>[];
  for (var run = 0; run < sampleCount; run += 1) {
    final watch = Stopwatch()..start();
    CountdownStoreCodec.encode(events);
    watch.stop();
    encodeSamples.add(watch.elapsedMicroseconds);
  }
  final decodeSamples = <int>[];
  for (var run = 0; run < sampleCount; run += 1) {
    final watch = Stopwatch()..start();
    CountdownStoreCodec.decode(encoded);
    watch.stop();
    decodeSamples.add(watch.elapsedMicroseconds);
  }

  final repositoryRoot = Directory(
    '${temporaryRoot.path}${Platform.pathSeparator}repo_$count',
  );
  final repository = JsonFileCountdownRepository(
    directoryProvider: () async => repositoryRoot,
  );
  await repository.save(events);
  final saveSamples = <int>[];
  for (var run = 0; run < sampleCount; run += 1) {
    final watch = Stopwatch()..start();
    await repository.save(events);
    watch.stop();
    saveSamples.add(watch.elapsedMicroseconds);
  }
  final loadSamples = <int>[];
  for (var run = 0; run < sampleCount; run += 1) {
    final watch = Stopwatch()..start();
    await repository.load();
    watch.stop();
    loadSamples.add(watch.elapsedMicroseconds);
  }

  final rssBeforeController = ProcessInfo.currentRss;
  var rssPeak = rssBeforeController;
  void noteRss() {
    final current = ProcessInfo.currentRss;
    if (current > rssPeak) {
      rssPeak = current;
    }
  }

  final controllerInitSamples = <int>[];
  final coldSortSamples = <int>[];
  final warmSortSamples = <int>[];
  for (var run = 0; run < sampleCount; run += 1) {
    final controllerRepository = JsonFileCountdownRepository(
      directoryProvider: () async => repositoryRoot,
    );
    final controller = CountdownController(
      repository: controllerRepository,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 28, 10),
    );
    final initWatch = Stopwatch()..start();
    await controller.initialize();
    initWatch.stop();
    noteRss();
    controllerInitSamples.add(initWatch.elapsedMicroseconds);

    final coldWatch = Stopwatch()..start();
    final sorted = controller.events;
    coldWatch.stop();
    coldSortSamples.add(coldWatch.elapsedMicroseconds);
    expect(sorted, hasLength(count));

    final warmWatch = Stopwatch()..start();
    controller.events;
    warmWatch.stop();
    warmSortSamples.add(warmWatch.elapsedMicroseconds);
    controller.dispose();
  }

  noteRss();
  final rssAfterLoad = ProcessInfo.currentRss;
  final statusSamples = <int>[];
  final now = DateTime(2026, 12, 28, 10);
  for (var run = 0; run < sampleCount; run += 1) {
    final watch = Stopwatch()..start();
    var checksum = 0;
    for (final event in events) {
      final status = event.statusAt(now);
      checksum += status.days + (status.isPast ? 1 : 0);
    }
    watch.stop();
    statusSamples.add(watch.elapsedMicroseconds);
    expect(checksum, greaterThanOrEqualTo(0));
  }

  final encodeP50 = _percentileMs(encodeSamples, 0.50);
  final encodeP95 = _percentileMs(encodeSamples, 0.95);
  final decodeP50 = _percentileMs(decodeSamples, 0.50);
  final decodeP95 = _percentileMs(decodeSamples, 0.95);
  final saveP50 = _percentileMs(saveSamples, 0.50);
  final saveP95 = _percentileMs(saveSamples, 0.95);
  final loadP50 = _percentileMs(loadSamples, 0.50);
  final loadP95 = _percentileMs(loadSamples, 0.95);
  final initP50 = _percentileMs(controllerInitSamples, 0.50);
  final initP95 = _percentileMs(controllerInitSamples, 0.95);
  final sortColdP50 = _percentileMs(coldSortSamples, 0.50);
  final sortColdP95 = _percentileMs(coldSortSamples, 0.95);
  final sortWarmP50 = _percentileMs(warmSortSamples, 0.50);
  final sortWarmP95 = _percentileMs(warmSortSamples, 0.95);
  return <String, Object?>{
    'eventCount': count,
    'sampleCount': sampleCount,
    'jsonBytes': utf8.encode(encoded).length,
    'encodeMs': encodeP50,
    'encodeP50Ms': encodeP50,
    'encodeP95Ms': encodeP95,
    'decodeMs': decodeP50,
    'decodeP50Ms': decodeP50,
    'decodeP95Ms': decodeP95,
    'repositorySaveMs': saveP50,
    'repositorySaveP50Ms': saveP50,
    'repositorySaveP95Ms': saveP95,
    'repositoryLoadMs': loadP50,
    'repositoryLoadP50Ms': loadP50,
    'repositoryLoadP95Ms': loadP95,
    'controllerInitializeMs': initP50,
    'controllerInitializeP50Ms': initP50,
    'controllerInitializeP95Ms': initP95,
    'sortColdMs': sortColdP50,
    'sortColdP50Ms': sortColdP50,
    'sortColdP95Ms': sortColdP95,
    'sortWarmMs': sortWarmP50,
    'sortWarmP50Ms': sortWarmP50,
    'sortWarmP95Ms': sortWarmP95,
    'statusDeriveMs': _medianMs(statusSamples),
    'rssBeforeControllerBytes': rssBeforeController,
    'rssAfterLoadBytes': rssAfterLoad,
    'rssAfterLoadMb': _mb(rssAfterLoad),
    'rssPeakBytes': rssPeak,
    'rssPeakMb': _mb(rssPeak),
    'rssDeltaMb': _mb(rssAfterLoad - rssBeforeController),
  };
}

CountdownEvent _benchmarkEvent(int index) {
  final createdAt = DateTime(2025, 1, 1).add(Duration(days: index % 365));
  final targetAt = DateTime(
    2026,
    1,
    1,
  ).add(Duration(days: (index % 3650) - 365, hours: index % 24));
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

double _mb(int bytes) =>
    double.parse((bytes / (1024 * 1024)).toStringAsFixed(1));

double _medianMs(List<int> samples) => _percentileMs(samples, 0.50);

double _percentileMs(List<int> samples, double percentile) {
  final sorted = List<int>.of(samples)..sort();
  if (sorted.isEmpty) {
    return 0;
  }
  final index = ((sorted.length - 1) * percentile).ceil().clamp(
    0,
    sorted.length - 1,
  );
  return double.parse((sorted[index] / 1000).toStringAsFixed(3));
}

String _buildMarkdown(Map<String, Object?> payload) {
  final rows = (payload['rows'] as List<Object?>).cast<Map<String, Object?>>();
  final environment = payload['environment'] as Map<String, Object?>;
  final buffer = StringBuffer()
    ..writeln('# Countdown Days 数据规模基准')
    ..writeln()
    ..writeln('- 生成时间（UTC）：${payload['generatedAt']}')
    ..writeln('- 平台：${environment['platform']} / ${environment['osVersion']}')
    ..writeln('- Dart：${environment['dartVersion']}')
    ..writeln('- 执行方式：${environment['execution']}')
    ..writeln()
    ..writeln('> 仅为主机侧数据层微基准，3 次取中位数；每次运行前有预热，不代表真机帧率、滚动流畅度、动画或宠物运行时开销。')
    ..writeln(
      '> RSS 为未强制 GC 的主机进程常驻内存粗略快照，仅用于观察量级，不代表移动端内存占用；隔离进程运行由 `dart tool/benchmarks/run_isolated_benchmarks.dart` 生成。',
    )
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
