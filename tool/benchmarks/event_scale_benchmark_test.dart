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
    final temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_event_benchmark_',
    );
    try {
      // Warm the codec/repository code paths before the first measured tier
      // so 3-sample medians do not include first-call JIT compilation.
      await _measureScale(17, temporaryRoot);
      final rows = <Map<String, Object?>>[];
      for (final count in scales) {
        rows.add(await _measureScale(count, temporaryRoot));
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
          'encode=${row['encodeMs']}ms decode=${row['decodeMs']}ms '
          'repoSave=${row['repositorySaveMs']}ms '
          'repoLoad=${row['repositoryLoadMs']}ms '
          'controllerInit=${row['controllerInitializeMs']}ms '
          'sortCold=${row['sortColdMs']}ms sortWarm=${row['sortWarmMs']}ms '
          'statusDerive=${row['statusDeriveMs']}ms '
          'rssAfterLoadMb=${row['rssAfterLoadMb']}',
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
) async {
  final events = List<CountdownEvent>.generate(
    count,
    (index) => _benchmarkEvent(index),
    growable: false,
  );
  final encoded = CountdownStoreCodec.encode(events);

  final encodeSamples = <int>[];
  for (var run = 0; run < 3; run += 1) {
    final watch = Stopwatch()..start();
    CountdownStoreCodec.encode(events);
    watch.stop();
    encodeSamples.add(watch.elapsedMicroseconds);
  }
  final decodeSamples = <int>[];
  for (var run = 0; run < 3; run += 1) {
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
  for (var run = 0; run < 3; run += 1) {
    final watch = Stopwatch()..start();
    await repository.save(events);
    watch.stop();
    saveSamples.add(watch.elapsedMicroseconds);
  }
  final loadSamples = <int>[];
  for (var run = 0; run < 3; run += 1) {
    final watch = Stopwatch()..start();
    await repository.load();
    watch.stop();
    loadSamples.add(watch.elapsedMicroseconds);
  }

  final rssBeforeController = ProcessInfo.currentRss;
  final controllerInitSamples = <int>[];
  final coldSortSamples = <int>[];
  final warmSortSamples = <int>[];
  for (var run = 0; run < 3; run += 1) {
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

  final rssAfterLoad = ProcessInfo.currentRss;
  final statusSamples = <int>[];
  final now = DateTime(2026, 12, 28, 10);
  for (var run = 0; run < 3; run += 1) {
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

  return <String, Object?>{
    'eventCount': count,
    'jsonBytes': utf8.encode(encoded).length,
    'encodeMs': _medianMs(encodeSamples),
    'decodeMs': _medianMs(decodeSamples),
    'repositorySaveMs': _medianMs(saveSamples),
    'repositoryLoadMs': _medianMs(loadSamples),
    'controllerInitializeMs': _medianMs(controllerInitSamples),
    'sortColdMs': _medianMs(coldSortSamples),
    'sortWarmMs': _medianMs(warmSortSamples),
    'statusDeriveMs': _medianMs(statusSamples),
    'rssBeforeControllerBytes': rssBeforeController,
    'rssAfterLoadBytes': rssAfterLoad,
    'rssAfterLoadMb': _mb(rssAfterLoad),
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

double _medianMs(List<int> samples) {
  final sorted = List<int>.of(samples)..sort();
  final middle = sorted[sorted.length ~/ 2];
  return double.parse((middle / 1000).toStringAsFixed(3));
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
