import 'dart:io';

import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late FullBackupService service;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('countdown_orphans_test_');
    service = FullBackupService(
      directoryProvider: () async => root,
      coverImageStore: FileCoverImageStore(directoryProvider: () async => root),
      audioFileStore: FileAudioFileStore(directoryProvider: () async => root),
      clock: () => DateTime.utc(2026, 12, 27, 3),
    );
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test(
    'scan reports unreferenced managed files and ignores the rest',
    () async {
      final cover = await _writeResource(root, 'covers', 'event_a.png', 10);
      final sound = await _writeResource(root, 'sounds', 'event_s.mp3', 11);
      await _writeResource(root, 'covers', 'orphan_b.jpg', 5);
      await _writeResource(root, 'covers', 'orphan_c.webp', 7);
      await _writeResource(root, 'covers', 'orphan_upper.PNG', 2);
      await _writeResource(root, 'covers', 'event_a.png.tmp', 3);
      await _writeResource(root, 'covers', 'note.txt', 4);
      await _writeResource(root, 'covers', 'bad name.png', 2);
      await _writeResource(root, 'sounds', 'orphan_d.wav', 6);
      await _writeResource(root, 'sounds', 'orphan_d.wav.bak', 1);
      final nested = Directory(
        '${root.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}covers${Platform.pathSeparator}nested',
      );
      await nested.create(recursive: true);
      await File('${nested.path}${Platform.pathSeparator}keep.png')
          .writeAsBytes(<int>[1, 2, 3]);
      final event = _event(
        'e1',
        coverImagePath: cover.path,
        soundPath: sound.path,
      );

      final result = await service.scanOrphanResources(<CountdownEvent>[event]);

      expect(result.scannedFileCount, 6);
      expect(result.ignoredFileCount, 4);
      expect(result.totalCount, 4);
      expect(result.coverCount, 3);
      expect(result.audioCount, 1);
      expect(result.totalBytes, 20);
      expect(result.orphans.map((orphan) => orphan.relativeLabel), <String>[
        'covers/orphan_b.jpg',
        'covers/orphan_c.webp',
        'covers/orphan_upper.PNG',
        'sounds/orphan_d.wav',
      ]);
      expect(result.orphans.map((orphan) => orphan.byteSize), <int>[
        5,
        7,
        2,
        6,
      ]);
      expect(
        result.orphans.every((orphan) => File(orphan.path).isAbsolute),
        isTrue,
      );
    },
  );

  test('scan returns empty when resource directories do not exist', () async {
    final result = await service.scanOrphanResources(const <CountdownEvent>[]);

    expect(result.isEmpty, isTrue);
    expect(result.scannedFileCount, 0);
    expect(result.ignoredFileCount, 0);
    expect(result.totalBytes, 0);
  });

  test(
    'cleanup re-scans references and deletes only confirmed fresh orphans',
    () async {
      final referencedCover = await _writeResource(
        root,
        'covers',
        'cover_a.png',
        8,
      );
      final becameReferenced = await _writeResource(
        root,
        'covers',
        'orphan_1.png',
        4,
      );
      final orphanCover = await _writeResource(
        root,
        'covers',
        'orphan_2.jpg',
        5,
      );
      final orphanAudio = await _writeResource(
        root,
        'sounds',
        'orphan_3.mp3',
        6,
      );
      final outside = File('${root.path}${Platform.pathSeparator}outside.png');
      await outside.writeAsBytes(<int>[1, 2, 3]);
      final existing = _event('e1', coverImagePath: referencedCover.path);
      final scan = await service.scanOrphanResources(<CountdownEvent>[
        existing,
      ]);
      expect(scan.totalCount, 3);

      final updated = _event('e2', coverImagePath: becameReferenced.path);
      final fakeOutside = OrphanResource(
        kind: OrphanResourceKind.cover,
        path: outside.path,
        fileName: 'outside.png',
        byteSize: 3,
        modifiedAt: DateTime.utc(2026, 12, 27),
      );

      final result = await service.cleanupOrphanResources(
        events: <CountdownEvent>[existing, updated],
        orphans: <OrphanResource>[...scan.orphans, fakeOutside],
      );

      expect(result.failedCount, 0);
      expect(result.deletedCount, 2);
      expect(result.deletedBytes, 11);
      expect(result.deleted.map((orphan) => orphan.fileName).toSet(), <String>{
        'orphan_2.jpg',
        'orphan_3.mp3',
      });
      expect(result.skipped.map((orphan) => orphan.path).toSet(), <String>{
        becameReferenced.path,
        outside.path,
      });
      expect(await File(referencedCover.path).exists(), isTrue);
      expect(await File(becameReferenced.path).exists(), isTrue);
      expect(await File(orphanCover.path).exists(), isFalse);
      expect(await File(orphanAudio.path).exists(), isFalse);
      expect(await outside.exists(), isTrue);

      final rescan = await service.scanOrphanResources(<CountdownEvent>[
        existing,
        updated,
      ]);
      expect(rescan.isEmpty, isTrue);
    },
  );

  test('cleanup records per-file failures and continues with others', () async {
    final failingStore = _ThrowingDeleteCoverStore(
      FileCoverImageStore(directoryProvider: () async => root),
      failingFileName: 'orphan_fail.png',
    );
    final failingService = FullBackupService(
      directoryProvider: () async => root,
      coverImageStore: failingStore,
      audioFileStore: FileAudioFileStore(directoryProvider: () async => root),
    );
    final cover = await _writeResource(root, 'covers', 'orphan_fail.png', 4);
    final audio = await _writeResource(root, 'sounds', 'orphan_ok.mp3', 6);
    final scan = await failingService.scanOrphanResources(
      const <CountdownEvent>[],
    );
    expect(scan.totalCount, 2);

    final result = await failingService.cleanupOrphanResources(
      events: const <CountdownEvent>[],
      orphans: scan.orphans,
    );

    expect(result.deletedCount, 1);
    expect(result.deleted.single.fileName, 'orphan_ok.mp3');
    expect(result.failedCount, 1);
    expect(result.failures.single.resource.fileName, 'orphan_fail.png');
    expect(
      result.failures.single.message,
      contains('simulated delete failure'),
    );
    expect(await File(cover.path).exists(), isTrue);
    expect(await File(audio.path).exists(), isFalse);

    final rescan = await failingService.scanOrphanResources(
      const <CountdownEvent>[],
    );
    expect(rescan.totalCount, 1);
    expect(rescan.orphans.single.fileName, 'orphan_fail.png');
  });
}

CountdownEvent _event(String id, {String? coverImagePath, String? soundPath}) {
  return CountdownEvent(
    id: id,
    title: '事件 $id',
    targetAt: DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
    coverImagePath: coverImagePath,
    soundPath: soundPath,
  );
}

Future<File> _writeResource(
  Directory root,
  String folder,
  String name,
  int byteCount,
) async {
  final directory = Directory(
    '${root.path}${Platform.pathSeparator}countdown_days'
    '${Platform.pathSeparator}$folder',
  );
  await directory.create(recursive: true);
  final file = File('${directory.path}${Platform.pathSeparator}$name');
  await file.writeAsBytes(List<int>.filled(byteCount, 7));
  return file;
}

class _ThrowingDeleteCoverStore implements CoverImageStore {
  _ThrowingDeleteCoverStore(this._inner, {required this.failingFileName});

  final CoverImageStore _inner;
  final String failingFileName;

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) {
    return _inner.save(eventId: eventId, bytes: bytes, extension: extension);
  }

  @override
  Future<void> delete(String path) async {
    if (path.endsWith(failingFileName)) {
      throw const FileSystemException('simulated delete failure');
    }
    await _inner.delete(path);
  }
}
