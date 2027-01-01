import 'dart:io';
import 'dart:typed_data';

import 'package:countdown_days/app/app_background_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'saves a background atomically and cleans stale extension files',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'countdown-background-store-',
      );
      addTearDown(() async {
        if (await temporaryDirectory.exists()) {
          await temporaryDirectory.delete(recursive: true);
        }
      });
      final store = FileAppBackgroundStore(
        directoryProvider: () async => temporaryDirectory,
      );
      final backgroundDirectory = Directory(
        '${temporaryDirectory.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}backgrounds',
      );
      await backgroundDirectory.create(recursive: true);
      final leftoverTemp = File(
        '${backgroundDirectory.path}${Platform.pathSeparator}'
        'custom-background.png.tmp',
      );
      await leftoverTemp.writeAsBytes(const <int>[1, 2, 3]);

      final first = await store.save(
        bytes: <int>[1, 2, 3, 4],
        extension: 'jpg',
      );
      await store.save(bytes: <int>[1, 2, 3, 4], extension: 'jpg');
      expect(await File('$first.bak').exists(), isTrue);
      final second = await store.save(
        bytes: <int>[5, 6, 7, 8, 9],
        extension: 'png',
      );

      expect(second, endsWith('custom-background.png'));
      expect(await File(second).readAsBytes(), <int>[5, 6, 7, 8, 9]);
      expect(await File(first).exists(), isFalse);
      expect(await File('$first.bak').exists(), isFalse);
      expect(await leftoverTemp.exists(), isFalse);
      expect(
        await File(
          '${backgroundDirectory.path}${Platform.pathSeparator}'
          'custom-background.png.bak',
        ).exists(),
        isFalse,
      );
    },
  );

  test(
    'rejects oversized backgrounds without modifying the existing image',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'countdown-background-limit-',
      );
      addTearDown(() async {
        if (await temporaryDirectory.exists()) {
          await temporaryDirectory.delete(recursive: true);
        }
      });
      final store = FileAppBackgroundStore(
        directoryProvider: () async => temporaryDirectory,
      );
      final saved = await store.save(
        bytes: <int>[1, 2, 3, 4],
        extension: 'png',
      );
      final oversized = Uint8List(maximumBackgroundBytes + 1);

      await expectLater(
        () => store.save(bytes: oversized, extension: 'png'),
        throwsA(isA<FormatException>()),
      );
      expect(await File(saved).readAsBytes(), <int>[1, 2, 3, 4]);

      final memoryStore = MemoryAppBackgroundStore();
      await expectLater(
        () => memoryStore.save(bytes: oversized, extension: 'png'),
        throwsA(isA<FormatException>()),
      );
    },
  );

  test('replaces an existing background and retains a backup copy', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-replace-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );

    final path = await store.save(bytes: <int>[1, 2, 3], extension: 'png');
    await store.save(bytes: <int>[4, 5, 6, 7], extension: 'png');

    expect(await File(path).readAsBytes(), <int>[4, 5, 6, 7]);
    expect(await File('$path.bak').readAsBytes(), <int>[1, 2, 3]);
    expect(await File('$path.tmp').exists(), isFalse);
  });

  test(
    'failed replacement keeps both the current image and its backup',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'countdown-background-failure-',
      );
      addTearDown(() async {
        if (await temporaryDirectory.exists()) {
          await temporaryDirectory.delete(recursive: true);
        }
      });
      final store = FileAppBackgroundStore(
        directoryProvider: () async => temporaryDirectory,
      );
      final path = await store.save(bytes: <int>[1, 2, 3], extension: 'png');
      await store.save(bytes: <int>[4, 5, 6, 7], extension: 'png');
      final backup = File('$path.bak');
      expect(await backup.readAsBytes(), <int>[1, 2, 3]);
      final tmpBlocker = Directory('$path.tmp');
      await tmpBlocker.create();

      await expectLater(
        store.save(bytes: <int>[8, 9], extension: 'png'),
        throwsA(isA<FileSystemException>()),
      );

      expect(await File(path).readAsBytes(), <int>[4, 5, 6, 7]);
      expect(await backup.readAsBytes(), <int>[1, 2, 3]);
      expect(await tmpBlocker.exists(), isTrue);
    },
  );

  test('recover restores a missing primary background from backup', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-recover-missing-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );
    final path = await store.save(bytes: <int>[1, 2, 3], extension: 'png');
    await store.save(bytes: <int>[4, 5, 6, 7], extension: 'png');
    await File(path).delete();

    final recovered = await store.recover(path);

    expect(recovered, path);
    expect(await File(path).readAsBytes(), <int>[1, 2, 3]);
    expect(await File('$path.bak').exists(), isFalse);
  });

  test('recover replaces an empty primary background from backup', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-recover-empty-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );
    final path = await store.save(bytes: <int>[1, 2, 3], extension: 'png');
    await store.save(bytes: <int>[4, 5, 6, 7], extension: 'png');
    await File(path).writeAsBytes(const <int>[]);

    final recovered = await store.recover(path);

    expect(recovered, path);
    expect(await File(path).readAsBytes(), <int>[1, 2, 3]);
    expect(await File('$path.bak').exists(), isFalse);
  });

  test('recover returns null when primary and backup are both gone', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-recover-none-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );
    final path = await store.save(bytes: <int>[1, 2, 3], extension: 'png');
    await store.delete(path);
    await File('$path.tmp').writeAsBytes(const <int>[9]);

    final recovered = await store.recover(path);

    expect(recovered, isNull);
    expect(await File('$path.tmp').exists(), isFalse);
  });

  test('recover keeps a valid primary and rejects unmanaged paths', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-recover-valid-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );
    final path = await store.save(bytes: <int>[1, 2, 3], extension: 'png');
    await store.save(bytes: <int>[4, 5, 6, 7], extension: 'png');

    expect(await store.recover(path), path);
    expect(await File(path).readAsBytes(), <int>[4, 5, 6, 7]);
    expect(await File('$path.bak').readAsBytes(), <int>[1, 2, 3]);
    await expectLater(
      store.recover('${temporaryDirectory.path}/outside.png'),
      throwsArgumentError,
    );
  });
  test('temporary read-back verifies content, not just length, and keeps old image', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-temp-verify-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final setup = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );
    final path = await setup.save(bytes: <int>[1, 2, 3, 4], extension: 'png');
    final backupPath = '$path.bak';
    await File(backupPath).writeAsBytes(<int>[9, 9, 9, 9]);
    final backupBefore = await File(backupPath).readAsBytes();
    final hooked = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
      afterTemporaryWritten: (temporary) async {
        await temporary.writeAsBytes(<int>[7, 7, 7, 7], flush: true);
      },
    );

    await expectLater(
      () => hooked.save(bytes: <int>[5, 6, 7, 8], extension: 'png'),
      throwsA(
        isA<FileSystemException>().having(
          (error) => error.message,
          'message',
          '背景图片临时文件回读校验失败。',
        ),
      ),
    );
    expect(await File(path).readAsBytes(), <int>[1, 2, 3, 4]);
    expect(await File(backupPath).readAsBytes(), backupBefore);
    expect(await File('$path.tmp').exists(), isFalse);
  });

  test(
    'target read-back failure restores the previous image from backup',
    () async {
      final temporaryDirectory = await Directory.systemTemp.createTemp(
        'countdown-background-target-verify-',
      );
      addTearDown(() async {
        if (await temporaryDirectory.exists()) {
          await temporaryDirectory.delete(recursive: true);
        }
      });
      final setup = FileAppBackgroundStore(
        directoryProvider: () async => temporaryDirectory,
      );
      final path = await setup.save(bytes: <int>[1, 2, 3], extension: 'png');
      await setup.save(bytes: <int>[4, 5, 6], extension: 'png');
      var injected = false;
      final hooked = FileAppBackgroundStore(
        directoryProvider: () async => temporaryDirectory,
        afterTargetReplaced: (target) async {
          if (!injected) {
            injected = true;
            await target.writeAsBytes(<int>[9, 9, 9], flush: true);
          }
        },
      );

      await expectLater(
        () => hooked.save(bytes: <int>[7, 8, 9], extension: 'png'),
        throwsA(
          isA<FileSystemException>().having(
            (error) => error.message,
            'message',
            '背景图片写入回读校验失败。',
          ),
        ),
      );
      expect(await File(path).readAsBytes(), <int>[4, 5, 6]);
      expect(await File('$path.bak').readAsBytes(), <int>[4, 5, 6]);
      expect(await File('$path.tmp').exists(), isFalse);
    },
  );

  test('reads only managed background bytes for rollback', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-background-read-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = FileAppBackgroundStore(
      directoryProvider: () async => temporaryDirectory,
    );

    await expectLater(
      () => store.read(
        '${temporaryDirectory.path}${Platform.pathSeparator}outside.png',
      ),
      throwsA(isA<ArgumentError>()),
    );
    final saved = await store.save(bytes: <int>[1, 2, 3, 4], extension: 'png');
    expect(await store.read(saved), <int>[1, 2, 3, 4]);
    await File(saved).delete();
    expect(await store.read(saved), isNull);
  });
}
