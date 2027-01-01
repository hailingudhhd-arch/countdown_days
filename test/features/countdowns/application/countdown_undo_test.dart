import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

class _FailNextSaveRepository implements CountdownRepository {
  _FailNextSaveRepository(this._inner);

  final MemoryCountdownRepository _inner;
  bool failNextSave = false;

  @override
  Future<List<CountdownEvent>?> load() => _inner.load();

  @override
  Future<void> save(List<CountdownEvent> events) async {
    if (failNextSave) {
      failNextSave = false;
      throw StateError('injected save failure');
    }
    await _inner.save(events);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) {
    return _inner.createBackupSnapshot(events, reason: reason);
  }
}

void main() {
  test('undo restores a deleted event and its managed media', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final covers = MemoryCoverImageStore();
    final sounds = MemoryAudioFileStore();
    final controller = CountdownController(
      repository: repository,
      coverImageStore: covers,
      audioFileStore: sounds,
      clock: () => DateTime(2026, 12, 30, 9),
    );
    await controller.initialize();

    await controller.add(
      title: '带媒体的倒数日',
      targetAt: DateTime(2027, 1, 1, 9),
      allDay: false,
      repeatRule: RepeatRule.yearly,
      emoji: '🎉',
      colorValue: 0xFF0061A4,
      note: '保留全部字段',
      coverBytes: <int>[1, 2, 3],
      coverExtension: 'png',
      soundBytes: <int>[4, 5, 6],
      soundExtension: 'wav',
      soundName: '提示音.wav',
    );
    final created = controller.events.single;
    expect(created.coverImagePath, isNotNull);
    expect(created.soundPath, isNotNull);
    expect(covers.images, hasLength(1));
    expect(sounds.sounds, hasLength(1));

    final token = await controller.deleteWithUndo(created.id);
    expect(controller.events, isEmpty);
    expect(await repository.load(), isEmpty);
    expect(controller.canUndoDelete, isTrue);
    expect(token.event.id, created.id);
    expect(covers.images, isEmpty);
    expect(sounds.sounds, isEmpty);

    expect(await controller.undoDelete(), isTrue);
    expect(controller.canUndoDelete, isFalse);
    final restored = controller.events.single;
    expect(restored.id, created.id);
    expect(restored.title, created.title);
    expect(restored.note, created.note);
    expect(restored.repeatRule, created.repeatRule);
    expect(restored.targetAt, created.targetAt);
    expect(restored.coverImagePath, isNotNull);
    expect(restored.soundPath, isNotNull);
    expect(restored.soundName, '提示音.wav');
    expect(covers.images.values.single, <int>[1, 2, 3]);
    expect(sounds.sounds.values.single, <int>[4, 5, 6]);
    expect((await repository.load())!.single, restored);

    // The single-level token is consumed; a second undo is a harmless no-op.
    expect(await controller.undoDelete(), isFalse);
  });

  test(
    'a newer deletion or import invalidates the previous undo token',
    () async {
      final repository = MemoryCountdownRepository(initialEvents: const []);
      final controller = CountdownController(
        repository: repository,
        clock: () => DateTime(2026, 12, 30, 9),
      );
      await controller.initialize();
      await controller.add(
        title: '第一条',
        targetAt: DateTime(2027, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '1️⃣',
        colorValue: 0xFF0061A4,
      );
      await controller.add(
        title: '第二条',
        targetAt: DateTime(2027, 1, 2),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '2️⃣',
        colorValue: 0xFF0061A4,
      );
      final first = controller.events.firstWhere(
        (event) => event.title == '第一条',
      );
      final second = controller.events.firstWhere(
        (event) => event.title == '第二条',
      );

      await controller.deleteWithUndo(first.id);
      expect(controller.lastDeletion?.event.id, first.id);
      await controller.deleteWithUndo(second.id);
      expect(controller.events, isEmpty);
      expect(controller.lastDeletion?.event.id, second.id);
      expect(await controller.undoDelete(), isTrue);
      expect(controller.events.single.id, second.id);
      expect(await controller.undoDelete(), isFalse);

      await controller.deleteWithUndo(second.id);
      expect(controller.canUndoDelete, isTrue);
      await controller.importEvents(<CountdownEvent>[
        CountdownEvent(
          id: 'imported',
          title: '导入事件',
          targetAt: DateTime(2027, 2, 1),
          createdAt: DateTime(2026, 12, 30, 9),
        ),
      ], mode: CountdownImportMode.replace);
      expect(controller.canUndoDelete, isFalse);
      expect(await controller.undoDelete(), isFalse);
      expect(controller.events.single.id, 'imported');
    },
  );

  test(
    'failed undo rolls back restored media and keeps the token retryable',
    () async {
      final inner = MemoryCountdownRepository(initialEvents: const []);
      final repository = _FailNextSaveRepository(inner);
      final covers = MemoryCoverImageStore();
      final controller = CountdownController(
        repository: repository,
        coverImageStore: covers,
        clock: () => DateTime(2026, 12, 30, 9),
      );
      await controller.initialize();
      await controller.add(
        title: '失败后重试',
        targetAt: DateTime(2027, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '🔁',
        colorValue: 0xFF0061A4,
        coverBytes: <int>[7, 8, 9],
        coverExtension: 'png',
      );
      final created = controller.events.single;
      await controller.deleteWithUndo(created.id);
      expect(controller.canUndoDelete, isTrue);
      expect(covers.images, isEmpty);

      repository.failNextSave = true;
      await expectLater(controller.undoDelete(), throwsA(isA<StateError>()));
      expect(controller.events, isEmpty);
      expect(covers.images, isEmpty);
      expect(await inner.load(), isEmpty);
      expect(controller.canUndoDelete, isTrue);

      expect(await controller.undoDelete(), isTrue);
      expect(controller.events.single.id, created.id);
      expect(covers.images.values.single, <int>[7, 8, 9]);
      expect(controller.canUndoDelete, isFalse);
    },
  );

  test('deleteWithUndo tolerates imported unmanaged media paths and undo drops them', () async {
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[
        CountdownEvent(
          id: 'imported-local-media',
          title: '带本机路径的导入事件',
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 12, 30, 9),
          coverImagePath: '/local/covers/cover.png',
          soundPath: '/local/sounds/alert.mp3',
          soundName: 'alert.mp3',
        ),
      ],
    );
    final controller = CountdownController(
      repository: repository,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 30, 9),
    );
    await controller.initialize();

    final token = await controller.deleteWithUndo('imported-local-media');

    expect(controller.events, isEmpty);
    expect(await repository.load(), isEmpty);
    expect(token.coverBytes, isNull);
    expect(token.soundBytes, isNull);
    expect(controller.canUndoDelete, isTrue);

    expect(await controller.undoDelete(), isTrue);
    final restored = controller.events.single;
    expect(restored.id, 'imported-local-media');
    expect(restored.coverImagePath, isNull);
    expect(restored.soundPath, isNull);
    expect(restored.soundName, isNull);
  });
}
