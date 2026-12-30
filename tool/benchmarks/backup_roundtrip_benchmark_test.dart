import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

/// Host-side `.cdbak` export/import timing for one event scale.
///
/// Run explicitly:
///   COUNTDOWN_BENCH_SCALE=1000 flutter test --no-pub \
///     tool/benchmarks/backup_roundtrip_benchmark_test.dart
/// Or run all four tiers via:
///   python3 tool/benchmarks/run_backup_roundtrip.py
///
/// No cover/audio resources are attached in this benchmark; it isolates the
/// event JSON archive, manifest, ZIP and restore transaction cost.
void main() {
  test('full backup export/import benchmark tier', () async {
    final environmentScale = Platform.environment['COUNTDOWN_BENCH_SCALE'];
    final outputOverride = Platform.environment['COUNTDOWN_BENCH_OUTPUT'];
    final scale = int.tryParse(environmentScale ?? '') ?? 1000;
    final root = await Directory.systemTemp.createTemp(
      'countdown_backup_benchmark_',
    );
    final sourceRoot = Directory('${root.path}/source');
    final targetRoot = Directory('${root.path}/target');
    try {
      DateTime clock() => DateTime(2026, 12, 30, 10, 20, 30);
      final events = <CountdownEvent>[
        for (var index = 0; index < scale; index += 1) _event(index),
      ];
      final sourceRepository = JsonFileCountdownRepository(
        directoryProvider: () async => sourceRoot,
        clock: clock,
      );
      await sourceRepository.save(events);
      final sourceService = FullBackupService(
        directoryProvider: () async => sourceRoot,
        coverImageStore: FileCoverImageStore(
          directoryProvider: () async => sourceRoot,
        ),
        audioFileStore: FileAudioFileStore(
          directoryProvider: () async => sourceRoot,
        ),
        clock: clock,
      );

      final exportWatch = Stopwatch()..start();
      final exported = await sourceService.exportBackup(events);
      exportWatch.stop();

      final targetRepository = JsonFileCountdownRepository(
        directoryProvider: () async => targetRoot,
        clock: clock,
      );
      final targetService = FullBackupService(
        directoryProvider: () async => targetRoot,
        coverImageStore: FileCoverImageStore(
          directoryProvider: () async => targetRoot,
        ),
        audioFileStore: FileAudioFileStore(
          directoryProvider: () async => targetRoot,
        ),
        clock: clock,
      );
      final importWatch = Stopwatch()..start();
      final imported = await targetService.importArchive(
        repository: targetRepository,
        bytes: exported.bytes,
        existing: const <CountdownEvent>[],
        mode: CountdownImportMode.replace,
      );
      importWatch.stop();
      final restored = await targetRepository.load();

      final row = <String, Object?>{
        'eventCount': scale,
        'archiveBytes': exported.bytes.length,
        'archiveMb': _round(exported.bytes.length / (1024 * 1024)),
        'exportMs': _round(exportWatch.elapsedMicroseconds / 1000),
        'importMs': _round(importWatch.elapsedMicroseconds / 1000),
        'restoredCount': restored?.length ?? 0,
        'importedCount': imported.importedCount,
        'rssAfterImportMb': _round(ProcessInfo.currentRss / (1024 * 1024)),
        'manifestVersion': exported.manifest.formatVersion,
      };
      final payload = <String, Object?>{
        'generatedAt': DateTime.now().toUtc().toIso8601String(),
        'environment': <String, Object?>{
          'platform': Platform.operatingSystem,
          'osVersion': Platform.operatingSystemVersion,
          'dartVersion': Platform.version,
          'execution': 'flutter test host .cdbak export/import; no media resources; in-memory ZIP',
        },
        'rows': <Map<String, Object?>>[row],
      };
      if (outputOverride != null && outputOverride.isNotEmpty) {
        final output = File(outputOverride);
        await output.parent.create(recursive: true);
        await output.writeAsString(
          '${const JsonEncoder.withIndent('  ').convert(payload)}\n',
          flush: true,
        );
      }
      // ignore: avoid_print
      print(
        'BACKUP_BENCH n=$scale archive=${row['archiveMb']}MB '
        'export=${row['exportMs']}ms import=${row['importMs']}ms '
        'restored=${row['restoredCount']} rss=${row['rssAfterImportMb']}MB',
      );
      expect(restored?.length, scale);
    } finally {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    }
  });
}

CountdownEvent _event(int index) {
  final createdAt = DateTime(2026, 1, 1).add(Duration(minutes: index));
  final targetAt = DateTime(2027, 1, 1).add(Duration(days: index % 730));
  return CountdownEvent(
    id: 'backup-bench-$index',
    title: '备份基准事件 $index',
    targetAt: targetAt,
    createdAt: createdAt,
    allDay: index % 4 == 0,
    repeatRule: index % 3 == 0 ? RepeatRule.yearly : RepeatRule.none,
    emoji: index % 2 == 0 ? '🎂' : '⏳',
    colorValue: 0xFF5E5CE6,
    isPinned: index % 17 == 0,
    note: index % 5 == 0 ? '完整备份往返基准备注' : '',
  );
}

double _round(num value) => double.parse(value.toStringAsFixed(1));
