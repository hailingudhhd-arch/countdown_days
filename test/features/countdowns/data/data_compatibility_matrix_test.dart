import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('countdown_compat_matrix_');
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  File primaryFile([Directory? base]) => File(
    '${(base ?? root).path}${Platform.pathSeparator}countdown_days'
    '${Platform.pathSeparator}countdowns.v1.json',
  );

  test('matrix: schema v2 read, recover from backup, and re-save', () async {
    final repository = JsonFileCountdownRepository(
      directoryProvider: () async => root,
    );
    final original = <CountdownEvent>[_event('v2-a', '当前版本')];
    await repository.save(original);
    await repository.save(<CountdownEvent>[_event('v2-b', '第二版')]);
    // Damage primary; valid .bak must still be readable and recoverable.
    await primaryFile().writeAsString('{broken');
    final recovered = await repository.load();
    expect(recovered!.single.id, 'v2-a');
    await repository.save(recovered);
    final payload =
        jsonDecode(await primaryFile().readAsString()) as Map<String, dynamic>;
    expect(payload['schemaVersion'], 2);
    expect(payload['integrity'], isA<Map<String, dynamic>>());
    expect((await repository.load())!.single.id, 'v2-a');
  });

  test(
    'matrix: schema v1 read, restore data, and re-save upgrades to v2',
    () async {
      final repository = JsonFileCountdownRepository(
        directoryProvider: () async => root,
      );
      final original = <CountdownEvent>[_event('v1-a', '旧版事件')];
      await primaryFile().parent.create(recursive: true);
      await primaryFile().writeAsString(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': original.map((event) => event.toJson()).toList(),
        }),
      );
      final loaded = await repository.load();
      expect(loaded!.single.id, 'v1-a');
      await repository.save(loaded);
      final upgraded = jsonDecode(
        await primaryFile().readAsString(),
      ) as Map<String, dynamic>;
      expect(upgraded['schemaVersion'], 2);
      expect((await repository.load())!.single.title, '旧版事件');
    },
  );

  test(
    'matrix: legacy v1 .cdbak reads, restores and next export is v2',
    () async {
      final event = _event('legacy-backup', '旧版备份事件');
      final countdowns = jsonEncode(<String, Object>{
        'schemaVersion': 1,
        'events': <Object>[event.toJson()],
      });
      final archive = Archive()
        ..add(
          ArchiveFile.bytes(
            'manifest.json',
            utf8.encode(
              jsonEncode(<String, Object>{
                'format': fullBackupFormat,
                'formatVersion': legacyFullBackupFormatVersion,
                'appName': fullBackupAppName,
                'createdAt': '2026-12-27T02:00:00.000Z',
                'eventCount': 1,
                'coverCount': 0,
                'audioCount': 0,
              }),
            ),
          ),
        )
        ..add(ArchiveFile.bytes('countdowns.json', utf8.encode(countdowns)))
        ..add(
          ArchiveFile.bytes(
            'checksums.json',
            utf8.encode(
              jsonEncode(<String, Object>{
                'algorithm': 'sha256',
                'eventData': <String, Object>{
                  'path': 'countdowns.json',
                  'digest': sha256.convert(utf8.encode(countdowns)).toString(),
                },
                'covers': <Object>[],
                'audio': <Object>[],
              }),
            ),
          ),
        );
      final bytes = ZipEncoder().encodeBytes(archive);
      final service = FullBackupService(
        directoryProvider: () async => root,
        coverImageStore: FileCoverImageStore(
          directoryProvider: () async => root,
        ),
        audioFileStore: FileAudioFileStore(directoryProvider: () async => root),
        clock: () => DateTime(2026, 12, 29, 10),
      );
      final inspection = service.inspectBackup(
        bytes,
        existing: const <CountdownEvent>[],
      );
      expect(inspection.preview.isLegacy, isTrue);
      expect(inspection.manifest.formatVersion, legacyFullBackupFormatVersion);
      final repository = JsonFileCountdownRepository(
        directoryProvider: () async => root,
      );
      final outcome = await service.importArchive(
        repository: repository,
        bytes: bytes,
        existing: const <CountdownEvent>[],
        mode: CountdownImportMode.replace,
      );
      expect(outcome.importedCount, 1);
      expect((await repository.load())!.single.id, 'legacy-backup');

      // Re-saving after restoration writes current schema v2, and the next full
      // backup export is upgraded to format v2.
      final reExported = await service.exportBackup(
        await repository.load() ?? const <CountdownEvent>[],
      );
      expect(reExported.manifest.formatVersion, fullBackupFormatVersion);
      expect(reExported.manifest.formatVersion, 2);
    },
  );

  test('matrix: corrupted data diagnoses and fails safely without overwriting source', () async {
    final repository = JsonFileCountdownRepository(
      directoryProvider: () async => root,
    );
    await primaryFile().parent.create(recursive: true);
    await primaryFile().writeAsString('{corrupt payload');
    final before = await primaryFile().readAsString();

    await expectLater(repository.load(), throwsFormatException);
    expect(await primaryFile().readAsString(), before);
    expect(await File('${primaryFile().path}.corrupt').exists(), isFalse);
  });

  test(
    'matrix: unsupported future schema fails safely and is not overwritten',
    () async {
      final repository = JsonFileCountdownRepository(
        directoryProvider: () async => root,
      );
      final payload = jsonEncode(<String, Object>{
        'schemaVersion': 99,
        'events': <Object>[],
      });
      await primaryFile().parent.create(recursive: true);
      await primaryFile().writeAsString(payload);

      await expectLater(repository.load(), throwsFormatException);
      expect(await primaryFile().readAsString(), payload);
    },
  );
}

CountdownEvent _event(String id, String title) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );
}
