import 'dart:async';
import 'dart:io';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:flutter_test/flutter_test.dart';

class _FileAwareAudioPlayer implements CountdownAudioPlayer {
  final StreamController<void> _completed = StreamController<void>.broadcast();
  final StreamController<AudioPlaybackException> _errors =
      StreamController<AudioPlaybackException>.broadcast();
  final StreamController<Duration> _position =
      StreamController<Duration>.broadcast();
  final StreamController<Duration> _duration =
      StreamController<Duration>.broadcast();
  final List<List<int>> playedBytes = <List<int>>[];
  int stopCalls = 0;
  int disposeCalls = 0;

  @override
  Stream<void> get completed => _completed.stream;

  @override
  Stream<AudioPlaybackException> get errors => _errors.stream;

  @override
  Stream<Duration> get position => _position.stream;

  @override
  Stream<Duration> get duration => _duration.stream;

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {
    final file = File(path);
    if (!await file.exists() || await file.length() == 0) {
      throw const AudioPlaybackException(
        '声音文件不存在或为空',
        kind: AudioPlaybackFailureKind.missingOrEmptyFile,
        code: 'audio_not_found',
      );
    }
    playedBytes.add(await file.readAsBytes());
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
  }

  @override
  Future<void> dispose() async {
    disposeCalls += 1;
    await _completed.close();
    await _errors.close();
    await _position.close();
    await _duration.close();
  }
}

void main() {
  test(
    'shared audio and cover files survive until the last reference is removed',
    () async {
      final audioStore = MemoryAudioFileStore();
      final coverStore = MemoryCoverImageStore();
      final sharedSound = await audioStore.save(
        eventId: 'shared-sound',
        bytes: <int>[1, 2, 3],
        extension: 'mp3',
      );
      final sharedCover = await coverStore.save(
        eventId: 'shared-cover',
        bytes: <int>[9, 8, 7],
        extension: 'png',
      );
      final first = CountdownEvent(
        id: 'first',
        title: '引用共享资源一',
        targetAt: DateTime(2027, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        coverImagePath: sharedCover,
        soundPath: sharedSound,
        soundName: 'shared.mp3',
      );
      final second = CountdownEvent(
        id: 'second',
        title: '引用共享资源二',
        targetAt: DateTime(2027, 1, 2),
        createdAt: DateTime(2026, 1, 1),
        coverImagePath: sharedCover,
        soundPath: sharedSound,
        soundName: 'shared.mp3',
      );
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[first, second],
      );
      final controller = CountdownController(
        repository: repository,
        coverImageStore: coverStore,
        audioFileStore: audioStore,
        clock: () => DateTime(2026, 12, 29, 10),
      );
      await controller.initialize();

      // Removing the sound/cover from one event must not delete the shared file
      // still referenced by the second event.
      await controller.update(
        first.copyWith(soundPath: null, soundName: null, coverImagePath: null),
        removeSound: true,
        removeCover: true,
      );
      expect(audioStore.sounds.containsKey(sharedSound), isTrue);
      expect(coverStore.images.containsKey(sharedCover), isTrue);
      expect(controller.events.map((e) => e.id).toSet(), <String>{
        'first',
        'second',
      });

      // Replacing the first event's audio creates a fresh storage ID while the
      // old shared file remains alive for the second event.
      await controller.update(
        controller.events.singleWhere((e) => e.id == 'first'),
        soundBytes: <int>[4, 5, 6],
        soundExtension: 'mp3',
        soundName: 'new.mp3',
      );
      final replacement = controller.events.singleWhere((e) => e.id == 'first');
      expect(replacement.soundPath, isNotNull);
      expect(replacement.soundPath, isNot(sharedSound));
      expect(audioStore.sounds.containsKey(sharedSound), isTrue);
      expect(audioStore.sounds[replacement.soundPath], <int>[4, 5, 6]);

      // Deleting the last event referencing the shared files removes them.
      await controller.delete('second');
      expect(audioStore.sounds.containsKey(sharedSound), isFalse);
      expect(coverStore.images.containsKey(sharedCover), isFalse);
      // The first event's new unique sound is untouched by the second deletion.
      expect(audioStore.sounds.containsKey(replacement.soundPath), isTrue);
      expect(controller.events.single.id, 'first');
    },
  );

  test(
    'deleting an event leaves an orphaned managed sound only when expected',
    () async {
      final audioStore = MemoryAudioFileStore();
      final repository = MemoryCountdownRepository(
        initialEvents: const <CountdownEvent>[],
      );
      final controller = CountdownController(
        repository: repository,
        audioFileStore: audioStore,
        clock: () => DateTime(2026, 12, 29, 10),
      );
      await controller.initialize();
      await controller.add(
        title: '独立音频事件',
        targetAt: DateTime(2027, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '⏳',
        colorValue: 0xFF5E5CE6,
        soundBytes: <int>[7, 7, 7],
        soundExtension: 'mp3',
        soundName: 'only.mp3',
      );
      final soundPath = controller.events.single.soundPath!;
      expect(audioStore.sounds.containsKey(soundPath), isTrue);

      await controller.delete(controller.events.single.id);

      expect(audioStore.sounds, isEmpty);
      expect(await repository.load(), isEmpty);
    },
  );

  test('audio player handles external deletion, move, and same-name content replacement', () async {
    final root = await Directory.systemTemp.createTemp(
      'countdown_audio_resource_',
    );
    addTearDown(() async {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });
    final store = FileAudioFileStore(directoryProvider: () async => root);
    final firstPath = await store.save(
      eventId: 'stable-sound-id',
      bytes: <int>[1, 2, 3],
      extension: 'mp3',
    );
    final player = _FileAwareAudioPlayer();
    final session = GlobalCountdownAudioSession(playerFactory: () => player);
    addTearDown(() async {
      session.dispose();
      await player.dispose();
    });

    await session.play(sourceId: 'event-a', path: firstPath);
    expect(session.isPlayingFor('event-a'), isTrue);
    expect(player.playedBytes, <List<int>>[
      <int>[1, 2, 3],
    ]);

    // Another event sharing the exact same managed file switches ownership
    // of the single preview player without duplicating storage.
    await session.play(sourceId: 'event-b', path: firstPath);
    expect(session.isPlayingFor('event-a'), isFalse);
    expect(session.isPlayingFor('event-b'), isTrue);

    // Same storage path overwritten externally with different bytes: the
    // next play must read the new bytes, not a filename-based cached copy.
    await store.save(
      eventId: 'stable-sound-id',
      bytes: <int>[4, 5, 6, 7],
      extension: 'mp3',
    );
    expect(
      await store.save(
        eventId: 'stable-sound-id',
        bytes: <int>[4, 5, 6, 7],
        extension: 'mp3',
      ),
      firstPath,
    );
    await session.stop();
    await session.play(sourceId: 'event-b', path: firstPath);
    expect(player.playedBytes.last, <int>[4, 5, 6, 7]);

    // External deletion while the path is still referenced by events fails
    // with the missing-file category instead of leaving a stuck playing UI.
    await File(firstPath).delete();
    await expectLater(
      session.play(sourceId: 'event-c', path: firstPath),
      throwsA(
        isA<AudioPlaybackException>().having(
          (error) => error.kind,
          'kind',
          AudioPlaybackFailureKind.missingOrEmptyFile,
        ),
      ),
    );
    expect(session.isPlaying, isFalse);
    expect(session.currentPath, isNull);

    // External move behaves like missing at the old path; saving a fresh
    // file for the stable ID restores playback.
    final movedPath = await store.save(
      eventId: 'stable-sound-id',
      bytes: <int>[8, 9],
      extension: 'mp3',
    );
    expect(movedPath, firstPath);
    final externalMove = File('$firstPath.external-moved');
    await File(firstPath).rename(externalMove.path);
    await expectLater(
      session.play(sourceId: 'event-c', path: firstPath),
      throwsA(isA<AudioPlaybackException>()),
    );
    expect(session.isPlaying, isFalse);
    await store.save(
      eventId: 'stable-sound-id',
      bytes: <int>[8, 9],
      extension: 'mp3',
    );
    await session.play(sourceId: 'event-c', path: firstPath);
    expect(session.isPlayingFor('event-c'), isTrue);
    expect(player.playedBytes.last, <int>[8, 9]);
    expect(await externalMove.exists(), isTrue);
  });

  test('full backup restore relocates audio/cover paths and removes old target files', () async {
    final root = await Directory.systemTemp.createTemp(
      'countdown_audio_backup_paths_',
    );
    addTearDown(() async {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });
    Directory env(String name) =>
        Directory('${root.path}${Platform.pathSeparator}$name');
    final sourceRoot = env('source');
    final targetRoot = env('target');
    await sourceRoot.create(recursive: true);
    await targetRoot.create(recursive: true);
    final sourceCover = FileCoverImageStore(
      directoryProvider: () async => sourceRoot,
    );
    final sourceAudio = FileAudioFileStore(
      directoryProvider: () async => sourceRoot,
    );
    final sourceService = FullBackupService(
      directoryProvider: () async => sourceRoot,
      coverImageStore: sourceCover,
      audioFileStore: sourceAudio,
      clock: () => DateTime(2026, 12, 29, 10),
    );
    const audioBytes = <int>[0x49, 0x44, 0x33, 1, 2, 3];
    const coverBytes = <int>[0x89, 0x50, 0x4E, 0x47];
    final sourceSound = await sourceAudio.save(
      eventId: 'source-sound',
      bytes: audioBytes,
      extension: 'mp3',
    );
    final sourceCoverPath = await sourceCover.save(
      eventId: 'source-cover',
      bytes: coverBytes,
      extension: 'png',
    );
    final sourceEvent = CountdownEvent(
      id: 'backup-audio',
      title: '备份音频路径',
      targetAt: DateTime(2027, 4, 1),
      createdAt: DateTime(2026, 1, 1),
      soundPath: sourceSound,
      soundName: 'backup.mp3',
      coverImagePath: sourceCoverPath,
    );
    final exported = await sourceService.exportBackup(<CountdownEvent>[
      sourceEvent,
    ]);

    final targetCover = FileCoverImageStore(
      directoryProvider: () async => targetRoot,
    );
    final targetAudio = FileAudioFileStore(
      directoryProvider: () async => targetRoot,
    );
    final targetService = FullBackupService(
      directoryProvider: () async => targetRoot,
      coverImageStore: targetCover,
      audioFileStore: targetAudio,
      clock: () => DateTime(2026, 12, 29, 10),
    );
    final oldSound = await targetAudio.save(
      eventId: 'old-sound',
      bytes: <int>[1, 1, 1],
      extension: 'mp3',
    );
    final oldCover = await targetCover.save(
      eventId: 'old-cover',
      bytes: <int>[2, 2, 2],
      extension: 'png',
    );
    final oldEvent = CountdownEvent(
      id: 'old-event',
      title: '旧事件',
      targetAt: DateTime(2027, 1, 1),
      createdAt: DateTime(2026, 1, 1),
      soundPath: oldSound,
      soundName: 'old.mp3',
      coverImagePath: oldCover,
    );
    final repository = JsonFileCountdownRepository(
      directoryProvider: () async => targetRoot,
    );
    await repository.save(<CountdownEvent>[oldEvent]);

    final outcome = await targetService.importArchive(
      repository: repository,
      bytes: exported.bytes,
      existing: <CountdownEvent>[oldEvent],
      mode: CountdownImportMode.replace,
    );
    expect(outcome.formatVersion, fullBackupFormatVersion);
    expect(outcome.restoredAudioCount, 1);
    expect(outcome.restoredCoverCount, 1);
    final restored = (await repository.load())!.single;
    expect(restored.id, 'backup-audio');
    expect(restored.soundPath, isNot(oldSound));
    expect(restored.soundPath, isNot(sourceSound));
    expect(restored.coverImagePath, isNot(oldCover));
    expect(await File(restored.soundPath!).readAsBytes(), audioBytes);
    expect(await File(restored.coverImagePath!).readAsBytes(), coverBytes);
    expect(await File(oldSound).exists(), isFalse);
    expect(await File(oldCover).exists(), isFalse);
  });
}
