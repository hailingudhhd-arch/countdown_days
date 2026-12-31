import 'dart:io';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/managed_blob_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late FileCoverImageStore store;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'cover_image_store_test_',
    );
    store = FileCoverImageStore(directoryProvider: () async => temporaryRoot);
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test('saves bytes to the managed covers directory with an absolute path', () async {
    final path = await store.save(
      eventId: 'birthday-1',
      bytes: <int>[1, 2, 3],
      extension: '.PNG',
    );

    expect(File(path).isAbsolute, isTrue);
    expect(
      path,
      '${temporaryRoot.absolute.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}covers${Platform.pathSeparator}birthday-1.png',
    );
    expect(await File(path).readAsBytes(), <int>[1, 2, 3]);
    expect(await File('$path.tmp').exists(), isFalse);
  });

  test(
    'blocked temporary directory fails without creating or deleting a cover',
    () async {
      final coverDirectory = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}covers',
      );
      await coverDirectory.create(recursive: true);
      final temporaryDirectory = Directory(
        '${coverDirectory.path}${Platform.pathSeparator}event.png.tmp',
      );
      await temporaryDirectory.create();

      await expectLater(
        store.save(eventId: 'event', bytes: <int>[1, 2, 3], extension: 'png'),
        throwsA(isA<FileSystemException>()),
      );

      expect(await temporaryDirectory.exists(), isTrue);
      expect(
        await File('${coverDirectory.path}${Platform.pathSeparator}event.png')
            .exists(),
        isFalse,
      );
    },
  );

  test(
    'preserves the original write error when backup restoration is blocked',
    () async {
      final coverDirectory = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}covers',
      );
      await coverDirectory.create(recursive: true);
      final targetDirectory = Directory(
        '${coverDirectory.path}${Platform.pathSeparator}event.png',
      );
      await targetDirectory.create();
      final backup = File(
        '${coverDirectory.path}${Platform.pathSeparator}event.png.bak',
      );
      await backup.writeAsBytes(<int>[9, 9, 9]);
      final temporaryDirectory = Directory(
        '${coverDirectory.path}${Platform.pathSeparator}event.png.tmp',
      );
      await temporaryDirectory.create();

      FileSystemException? failure;
      try {
        await store.save(
          eventId: 'event',
          bytes: <int>[1, 2, 3],
          extension: 'png',
        );
      } on FileSystemException catch (error) {
        failure = error;
      }

      expect(failure, isNotNull);
      expect(
        failure!.path,
        temporaryDirectory.path,
        reason: 'the temporary write error must win over the blocked restore',
      );
      expect(await backup.readAsBytes(), <int>[9, 9, 9]);
      expect(await targetDirectory.exists(), isTrue);
      expect(await temporaryDirectory.exists(), isTrue);
    },
  );

  test('verifies managed bytes after rename and restores the previous cover on corruption', () async {
    var corruptNextTarget = false;
    final verifiedStore = ManagedFileStore(
      directoryProvider: () async => temporaryRoot,
      subdirectory: 'covers',
      allowedExtensions: const <String>{'png'},
      label: '封面',
      afterTargetReplaced: (target) async {
        if (corruptNextTarget) {
          await target.writeAsBytes(<int>[9, 9], flush: true);
        }
      },
    );
    final path = await verifiedStore.save(
      eventId: 'verified',
      bytes: <int>[1, 2, 3],
      extension: 'png',
    );

    corruptNextTarget = true;
    await expectLater(
      verifiedStore.save(
        eventId: 'verified',
        bytes: <int>[4, 5, 6],
        extension: 'png',
      ),
      throwsA(
        isA<FileSystemException>().having(
          (error) => error.message,
          'message',
          contains('写入回读校验失败'),
        ),
      ),
    );

    expect(await File(path).readAsBytes(), <int>[1, 2, 3]);
    expect(await File('$path.bak').exists(), isFalse);
    expect(await File('$path.tmp').exists(), isFalse);

    await expectLater(
      verifiedStore.save(
        eventId: 'fresh',
        bytes: <int>[7, 8],
        extension: 'png',
      ),
      throwsA(isA<FileSystemException>()),
    );
    final freshPath =
        '${temporaryRoot.absolute.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}covers${Platform.pathSeparator}fresh.png';
    expect(await File(freshPath).exists(), isFalse);
  });

  test(
    'atomically overwrites a cover and removes the previous extension',
    () async {
      final pngPath = await store.save(
        eventId: 'trip',
        bytes: <int>[1],
        extension: 'png',
      );
      final jpgPath = await store.save(
        eventId: 'trip',
        bytes: <int>[4, 5, 6],
        extension: 'jpg',
      );
      await store.save(eventId: 'trip', bytes: <int>[7, 8], extension: 'jpg');

      expect(await File(pngPath).exists(), isFalse);
      expect(await File(jpgPath).readAsBytes(), <int>[7, 8]);
      expect(await File('$jpgPath.tmp').exists(), isFalse);
      expect(await File('$jpgPath.bak').exists(), isFalse);
    },
  );

  test('accepts only the supported image extensions', () async {
    final expectedExtensions = <String>[
      'jpg',
      'jpeg',
      'png',
      'webp',
      'gif',
      'bmp',
    ];

    for (final extension in expectedExtensions) {
      final path = await store.save(
        eventId: 'event-$extension',
        bytes: <int>[0],
        extension: extension.toUpperCase(),
      );
      expect(path.endsWith('.$extension'), isTrue);
    }

    for (final extension in <String>['svg', '../png', 'png/../jpg', '']) {
      expect(
        () =>
            store.save(eventId: 'event', bytes: <int>[0], extension: extension),
        throwsArgumentError,
      );
    }
  });

  test(
    'rejects dangerous event IDs instead of creating escaped files',
    () async {
      for (final eventId in <String>[
        '../escape',
        r'..\escape',
        'nested/event',
        r'nested\event',
        '',
      ]) {
        expect(
          () => store.save(eventId: eventId, bytes: <int>[0], extension: 'png'),
          throwsArgumentError,
        );
      }

      expect(
        await File('${temporaryRoot.path}${Platform.pathSeparator}escape.png')
            .exists(),
        isFalse,
      );
    },
  );

  test(
    'deletes managed covers and refuses paths outside the covers directory',
    () async {
      final managedPath = await store.save(
        eventId: 'managed',
        bytes: <int>[1],
        extension: 'webp',
      );
      await store.delete(managedPath);
      expect(await File(managedPath).exists(), isFalse);

      final outside = File(
        '${temporaryRoot.path}${Platform.pathSeparator}outside.png',
      );
      await outside.writeAsBytes(<int>[9]);
      await expectLater(store.delete(outside.path), throwsArgumentError);

      final traversalPath =
          '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
          '${Platform.pathSeparator}covers${Platform.pathSeparator}..'
          '${Platform.pathSeparator}..${Platform.pathSeparator}outside.png';
      await expectLater(store.delete(traversalPath), throwsArgumentError);
      expect(await outside.readAsBytes(), <int>[9]);
    },
  );

  test('rejects covers larger than the shared 10 MB limit', () async {
    expect(maximumCoverBytes, 10 * 1024 * 1024);
    final oversized = Uint8List(maximumCoverBytes + 1);

    await expectLater(
      Future.sync(
        () => store.save(
          eventId: 'oversized',
          bytes: oversized,
          extension: 'png',
        ),
      ),
      throwsArgumentError,
    );
    final coverDirectory = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}covers',
    );
    final leftovers = await coverDirectory.exists()
        ? await coverDirectory.list().toList()
        : const <FileSystemEntity>[];
    expect(leftovers, isEmpty);

    final memoryStore = MemoryCoverImageStore();
    await expectLater(
      Future.sync(
        () => memoryStore.save(
          eventId: 'oversized',
          bytes: oversized,
          extension: 'png',
        ),
      ),
      throwsArgumentError,
    );
    expect(memoryStore.images, isEmpty);
  });

  test(
    'memory store snapshots bytes, overwrites, and guards deletion',
    () async {
      final memoryStore = MemoryCoverImageStore();
      final source = <int>[1, 2];
      final firstPath = await memoryStore.save(
        eventId: 'event-1',
        bytes: source,
        extension: 'png',
      );
      source[0] = 9;

      expect(File(firstPath).isAbsolute, isTrue);
      expect(memoryStore.images[firstPath], <int>[1, 2]);

      final secondPath = await memoryStore.save(
        eventId: 'event-1',
        bytes: <int>[3],
        extension: 'jpeg',
      );
      expect(memoryStore.images.containsKey(firstPath), isFalse);
      expect(memoryStore.images[secondPath], <int>[3]);

      await memoryStore.delete(secondPath);
      expect(memoryStore.images, isEmpty);
      await expectLater(
        memoryStore.delete('/outside/event-1.jpeg'),
        throwsArgumentError,
      );
    },
  );
}
