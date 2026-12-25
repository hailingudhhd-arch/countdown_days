import 'dart:io';

import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late FileAudioFileStore store;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'audio_file_store_test_',
    );
    store = FileAudioFileStore(directoryProvider: () async => temporaryRoot);
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test('saves bytes to the managed sounds directory', () async {
    final path = await store.save(
      eventId: 'event-1',
      bytes: <int>[1, 2, 3],
      extension: '.OGG',
    );

    expect(File(path).isAbsolute, isTrue);
    expect(
      path,
      '${temporaryRoot.absolute.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}sounds${Platform.pathSeparator}event-1.ogg',
    );
    expect(await File(path).readAsBytes(), <int>[1, 2, 3]);
    expect(await File('$path.tmp').exists(), isFalse);
  });

  test('overwrites a sound and removes stale extensions', () async {
    final oldPath = await store.save(
      eventId: 'event-1',
      bytes: <int>[1],
      extension: 'mp3',
    );
    final newPath = await store.save(
      eventId: 'event-1',
      bytes: <int>[2, 3],
      extension: 'wav',
    );

    expect(newPath, isNot(oldPath));
    expect(await File(oldPath).exists(), isFalse);
    expect(await File(newPath).readAsBytes(), <int>[2, 3]);
  });

  test('rejects unsupported extensions and unsafe IDs', () async {
    for (final extension in <String>['flac', '../ogg', '']) {
      expect(
        () =>
            store.save(eventId: 'event', bytes: <int>[0], extension: extension),
        throwsArgumentError,
      );
    }
    for (final eventId in <String>[
      '../escape',
      r'..\escape',
      'nested/event',
      '',
    ]) {
      expect(
        () => store.save(eventId: eventId, bytes: <int>[0], extension: 'ogg'),
        throwsArgumentError,
      );
    }
  });

  test('deletes only managed sounds', () async {
    final path = await store.save(
      eventId: 'event-1',
      bytes: <int>[1],
      extension: 'ogg',
    );
    await store.delete(path);
    expect(await File(path).exists(), isFalse);

    final outside = File(
      '${temporaryRoot.path}${Platform.pathSeparator}outside.ogg',
    );
    await outside.writeAsBytes(<int>[9]);
    await expectLater(store.delete(outside.path), throwsArgumentError);
    expect(await outside.readAsBytes(), <int>[9]);
  });

  test('memory store snapshots bytes and supports deletion', () async {
    final memoryStore = MemoryAudioFileStore();
    final source = <int>[1, 2];
    final path = await memoryStore.save(
      eventId: 'event-1',
      bytes: source,
      extension: 'ogg',
    );
    source[0] = 9;

    expect(memoryStore.sounds[path], <int>[1, 2]);
    await memoryStore.delete(path);
    expect(memoryStore.sounds, isEmpty);
  });
}
