import 'dart:async';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seeds a pinned New Year sample only for a new store', () async {
    final repository = MemoryCountdownRepository();
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21),
    );

    await controller.initialize();

    expect(controller.events, hasLength(1));
    expect(controller.events.single.title, '新年');
    expect(controller.events.single.repeatRule, RepeatRule.yearly);
    expect(controller.events.single.isPinned, isTrue);
    expect(await repository.load(), controller.events);
  });

  test('keeps an intentionally empty store empty', () async {
    final controller = CountdownController(
      repository: MemoryCountdownRepository(initialEvents: const []),
      clock: () => DateTime(2026, 8, 21),
    );

    await controller.initialize();

    expect(controller.events, isEmpty);
  });

  test('adds, edits, pins, and deletes an event persistently', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21, 8),
    );
    await controller.initialize();

    await controller.add(
      title: '  旅行  ',
      targetAt: DateTime(2026, 10, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '✈️',
      colorValue: 0xFF0061A4,
    );
    final created = controller.events.single;
    expect(created.title, '旅行');

    await controller.update(created.copyWith(title: '国庆旅行'));
    await controller.togglePinned(created.id);
    expect(controller.events.single.title, '国庆旅行');
    expect(controller.events.single.isPinned, isTrue);

    final reloaded = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21, 8),
    );
    await reloaded.initialize();
    expect(reloaded.events.single.title, '国庆旅行');
    expect(reloaded.events.single.isPinned, isTrue);

    await reloaded.delete(created.id);
    expect(reloaded.events, isEmpty);
    expect(await repository.load(), isEmpty);
  });

  test('adds an event with a managed cover image', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final coverImageStore = MemoryCoverImageStore();
    final controller = CountdownController(
      repository: repository,
      coverImageStore: coverImageStore,
      clock: () => DateTime(2026, 8, 21, 8),
    );
    await controller.initialize();

    await controller.add(
      title: '旅行',
      targetAt: DateTime(2026, 10, 1),
      allDay: false,
      repeatRule: RepeatRule.none,
      emoji: '✈️',
      colorValue: 0xFF0061A4,
      coverBytes: <int>[1, 2, 3, 4],
      coverExtension: '.PNG',
    );

    final event = controller.events.single;
    expect(event.coverImagePath, isNotNull);
    expect(coverImageStore.images, hasLength(1));
    expect(coverImageStore.images.keys.single, event.coverImagePath);
    expect(
      coverImageStore.images.values.single,
      orderedEquals(<int>[1, 2, 3, 4]),
    );
    expect(
      (await repository.load())!.single.coverImagePath,
      event.coverImagePath,
    );
  });

  test('adds an event with a managed custom sound', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final audioFileStore = MemoryAudioFileStore();
    final controller = CountdownController(
      repository: repository,
      audioFileStore: audioFileStore,
      clock: () => DateTime(2026, 8, 21, 8),
    );
    await controller.initialize();

    await controller.add(
      title: '有声音的旅行',
      targetAt: DateTime(2026, 10, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🎵',
      colorValue: 0xFF0061A4,
      soundBytes: <int>[1, 2, 3],
      soundExtension: 'ogg',
      soundName: '暮春（自定义音频）',
    );

    final event = controller.events.single;
    expect(event.soundPath, isNotNull);
    expect(event.soundName, '暮春（自定义音频）');
    expect(audioFileStore.sounds[event.soundPath], <int>[1, 2, 3]);
  });

  test('replacing and removing a sound cleans up managed files', () async {
    final audioFileStore = MemoryAudioFileStore();
    final oldSoundPath = await audioFileStore.save(
      eventId: 'old_sound',
      bytes: <int>[1],
      extension: 'ogg',
    );
    final original = _event(
      id: 'sound-event',
      targetAt: DateTime(2026, 10, 1),
      soundPath: oldSoundPath,
      soundName: '旧声音',
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[original],
      ),
      audioFileStore: audioFileStore,
    );
    await controller.initialize();

    await controller.update(
      original,
      soundBytes: <int>[2, 3],
      soundExtension: 'wav',
      soundName: '新声音',
    );
    final replacementPath = controller.events.single.soundPath;
    expect(replacementPath, isNot(oldSoundPath));
    expect(audioFileStore.sounds[replacementPath], <int>[2, 3]);
    expect(audioFileStore.sounds, isNot(contains(oldSoundPath)));

    await controller.update(controller.events.single, removeSound: true);
    expect(controller.events.single.soundPath, isNull);
    expect(controller.events.single.soundName, isNull);
    expect(audioFileStore.sounds, isEmpty);
  });

  test('deleting an event cleans up its custom sound', () async {
    final audioFileStore = MemoryAudioFileStore();
    final soundPath = await audioFileStore.save(
      eventId: 'deleted_sound',
      bytes: <int>[4],
      extension: 'mp3',
    );
    final event = _event(
      id: 'deleted',
      targetAt: DateTime(2026, 8, 1),
      soundPath: soundPath,
      soundName: '删除测试',
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[event],
      ),
      audioFileStore: audioFileStore,
    );
    await controller.initialize();

    await controller.delete(event.id);

    expect(audioFileStore.sounds, isEmpty);
  });

  test('replacing a cover deletes the old image after persistence', () async {
    final coverImageStore = MemoryCoverImageStore();
    final oldCoverPath = await coverImageStore.save(
      eventId: 'old_cover',
      bytes: <int>[1, 1, 1],
      extension: 'jpg',
    );
    final original = _event(
      id: 'trip',
      targetAt: DateTime(2026, 10, 1),
      coverImagePath: oldCoverPath,
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[original],
      ),
      coverImageStore: coverImageStore,
      clock: () => DateTime(2026, 8, 21, 8),
    );
    await controller.initialize();

    await controller.update(
      original,
      coverBytes: <int>[2, 2, 2],
      coverExtension: 'webp',
    );

    final replacementPath = controller.events.single.coverImagePath;
    expect(replacementPath, isNotNull);
    expect(replacementPath, isNot(oldCoverPath));
    expect(coverImageStore.images, isNot(contains(oldCoverPath)));
    expect(coverImageStore.images.keys, contains(replacementPath));
    expect(
      coverImageStore.images[replacementPath],
      orderedEquals(<int>[2, 2, 2]),
    );
  });

  test('removing a cover clears the event and deletes its image', () async {
    final coverImageStore = MemoryCoverImageStore();
    final coverPath = await coverImageStore.save(
      eventId: 'removable_cover',
      bytes: <int>[3, 3, 3],
      extension: 'png',
    );
    final original = _event(
      id: 'anniversary',
      targetAt: DateTime(2026, 11, 1),
      coverImagePath: coverPath,
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[original],
      ),
      coverImageStore: coverImageStore,
    );
    await controller.initialize();

    await controller.update(original, removeCover: true);

    expect(controller.events.single.coverImagePath, isNull);
    expect(coverImageStore.images, isEmpty);
  });

  test('deleting an event cleans up its cover after persistence', () async {
    final coverImageStore = MemoryCoverImageStore();
    final coverPath = await coverImageStore.save(
      eventId: 'deleted_event_cover',
      bytes: <int>[4, 4, 4],
      extension: 'jpeg',
    );
    final original = _event(
      id: 'finished',
      targetAt: DateTime(2026, 8, 1),
      coverImagePath: coverPath,
    );
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[original],
    );
    final controller = CountdownController(
      repository: repository,
      coverImageStore: coverImageStore,
    );
    await controller.initialize();

    await controller.delete(original.id);

    expect(controller.events, isEmpty);
    expect(await repository.load(), isEmpty);
    expect(coverImageStore.images, isEmpty);
  });

  test(
    'a failed replacement rolls back the event and only deletes the new cover',
    () async {
      final coverImageStore = MemoryCoverImageStore();
      final oldCoverPath = await coverImageStore.save(
        eventId: 'retained_cover',
        bytes: <int>[5, 5, 5],
        extension: 'jpg',
      );
      final original = _event(
        id: 'rollback',
        targetAt: DateTime(2026, 12, 31),
        coverImagePath: oldCoverPath,
      );
      final controller = CountdownController(
        repository: _FailingSaveRepository(<CountdownEvent>[original]),
        coverImageStore: coverImageStore,
      );
      await controller.initialize();

      await expectLater(
        controller.update(
          original.copyWith(title: '不应保存'),
          coverBytes: <int>[9, 9, 9],
          coverExtension: 'png',
        ),
        throwsA(isA<StateError>()),
      );

      expect(controller.events.single, original);
      expect(controller.errorMessage, '保存失败，刚才的更改没有写入本地。');
      expect(coverImageStore.images, hasLength(1));
      expect(coverImageStore.images.keys.single, oldCoverPath);
      expect(
        coverImageStore.images[oldCoverPath],
        orderedEquals(<int>[5, 5, 5]),
      );
    },
  );

  test('a failed sound replacement rolls back the old sound', () async {
    final audioFileStore = MemoryAudioFileStore();
    final oldSoundPath = await audioFileStore.save(
      eventId: 'retained_sound',
      bytes: <int>[5],
      extension: 'ogg',
    );
    final original = _event(
      id: 'sound-rollback',
      targetAt: DateTime(2026, 12, 31),
      soundPath: oldSoundPath,
      soundName: '保留声音',
    );
    final controller = CountdownController(
      repository: _FailingSaveRepository(<CountdownEvent>[original]),
      audioFileStore: audioFileStore,
    );
    await controller.initialize();

    await expectLater(
      controller.update(
        original,
        soundBytes: <int>[9],
        soundExtension: 'wav',
        soundName: '不应保存',
      ),
      throwsA(isA<StateError>()),
    );

    expect(controller.events.single, original);
    expect(audioFileStore.sounds, hasLength(1));
    expect(audioFileStore.sounds[oldSoundPath], <int>[5]);
  });

  test('sorts pinned, upcoming, and past events predictably', () async {
    final now = DateTime(2026, 8, 21);
    final events = <CountdownEvent>[
      _event(id: 'past', targetAt: DateTime(2026, 8, 1)),
      _event(id: 'later', targetAt: DateTime(2026, 10, 1)),
      _event(id: 'next', targetAt: DateTime(2026, 8, 22)),
      _event(id: 'pinned', targetAt: DateTime(2027), isPinned: true),
    ];
    final controller = CountdownController(
      repository: MemoryCountdownRepository(initialEvents: events),
      clock: () => now,
    );

    await controller.initialize();

    expect(controller.events.map((event) => event.id), <String>[
      'pinned',
      'next',
      'later',
      'past',
    ]);
  });

  test('waits for a slow initial load before applying a mutation', () async {
    final repository = _ControlledRepository();
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21),
    );
    final initialization = controller.initialize();
    final addition = controller.add(
      title: '加载期间创建',
      targetAt: DateTime(2026, 9, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '📅',
      colorValue: 0xFF65558F,
    );

    await Future<void>.delayed(Duration.zero);
    expect(repository.saveCount, 0);
    repository.loadCompleter.complete(<CountdownEvent>[
      _event(id: 'existing', targetAt: DateTime(2026, 8, 30)),
    ]);
    await initialization;
    await addition;

    expect(controller.events, hasLength(2));
    expect(repository.saveCount, 1);
    expect(repository.storedEvents, hasLength(2));
  });

  test('enters read-only recovery mode after a load failure', () async {
    final repository = _BrokenRepository();
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21),
    );

    await controller.initialize();

    expect(controller.hasReadError, isTrue);
    expect(controller.canMutate, isFalse);
    await expectLater(
      controller.add(
        title: '不应保存',
        targetAt: DateTime(2026, 9, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '📅',
        colorValue: 0xFF65558F,
      ),
      throwsStateError,
    );
    expect(repository.saveCount, 0);
  });

  test('does not notify after disposal when loading completes late', () async {
    final repository = _ControlledRepository();
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21),
    );
    final initialization = controller.initialize();

    controller.dispose();
    repository.loadCompleter.complete(const <CountdownEvent>[]);

    await expectLater(initialization, completes);
  });

  test('imported events with non-ASCII IDs can save managed media', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final coverImageStore = MemoryCoverImageStore();
    final audioFileStore = MemoryAudioFileStore();
    final controller = CountdownController(
      repository: repository,
      coverImageStore: coverImageStore,
      audioFileStore: audioFileStore,
      clock: () => DateTime(2026, 8, 21, 8),
    );
    await controller.initialize();

    final imported = CountdownEvent(
      id: '生日/2027 🎂',
      title: '生日',
      targetAt: DateTime(2027, 1, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🎂',
      colorValue: 0xFFE91E63,
      isPinned: false,
      createdAt: DateTime(2026, 8, 1),
    );
    await controller.importEvents(<CountdownEvent>[
      imported,
    ], mode: CountdownImportMode.replace);
    final saved = controller.events.single;
    expect(saved.id, '生日/2027 🎂');

    await controller.update(
      saved,
      coverBytes: const <int>[0x89, 0x50, 0x4E, 0x47],
      coverExtension: 'png',
      soundBytes: const <int>[1, 2, 3],
      soundExtension: 'ogg',
      soundName: '提醒.ogg',
    );

    final updated = controller.events.single;
    expect(controller.errorMessage, isNull);
    expect(updated.coverImagePath, isNotNull);
    expect(updated.soundPath, isNotNull);
    expect(
      coverImageStore.images[updated.coverImagePath],
      orderedEquals(<int>[0x89, 0x50, 0x4E, 0x47]),
    );
    expect(
      audioFileStore.sounds[updated.soundPath],
      orderedEquals(<int>[1, 2, 3]),
    );
    expect(
      (await repository.load())!.single.coverImagePath,
      updated.coverImagePath,
    );
  });
}

CountdownEvent _event({
  required String id,
  required DateTime targetAt,
  bool isPinned = false,
  String? coverImagePath,
  String? soundPath,
  String? soundName,
}) {
  return CountdownEvent(
    id: id,
    title: id,
    targetAt: targetAt,
    isPinned: isPinned,
    coverImagePath: coverImagePath,
    soundPath: soundPath,
    soundName: soundName,
    createdAt: DateTime(2026, 1, 1),
  );
}

class _FailingSaveRepository implements CountdownRepository {
  _FailingSaveRepository(this.initialEvents);

  final List<CountdownEvent> initialEvents;

  @override
  Future<List<CountdownEvent>?> load() async {
    return List<CountdownEvent>.of(initialEvents);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async {
    return 'memory://countdown_days/$reason.json';
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {
    throw StateError('save failed');
  }
}

class _ControlledRepository implements CountdownRepository {
  final loadCompleter = Completer<List<CountdownEvent>?>();
  List<CountdownEvent>? storedEvents;
  int saveCount = 0;

  @override
  Future<List<CountdownEvent>?> load() => loadCompleter.future;

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async {
    return 'memory://countdown_days/$reason.json';
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {
    saveCount += 1;
    storedEvents = List<CountdownEvent>.of(events);
  }
}

class _BrokenRepository implements CountdownRepository {
  int saveCount = 0;

  @override
  Future<List<CountdownEvent>?> load() async {
    throw const FormatException('broken store');
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async {
    return 'memory://countdown_days/$reason.json';
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {
    saveCount += 1;
  }
}
