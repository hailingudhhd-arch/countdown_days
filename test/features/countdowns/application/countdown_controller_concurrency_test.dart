import 'dart:async';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    '25 overlapping controller additions persist every event exactly once',
    () async {
      final repository = MemoryCountdownRepository(
        initialEvents: const <CountdownEvent>[],
      );
      final controller = CountdownController(
        repository: repository,
        coverImageStore: MemoryCoverImageStore(),
        audioFileStore: MemoryAudioFileStore(),
        clock: () => DateTime(2026, 12, 28, 10, 0),
      );
      await controller.initialize();

      await Future.wait<void>(<Future<void>>[
        for (var index = 0; index < 25; index += 1)
          controller.add(
            title: '并发事件 $index',
            targetAt: DateTime(2027, 1, 1 + index),
            allDay: true,
            repeatRule: RepeatRule.none,
            emoji: '⏳',
            colorValue: 0xFF5E5CE6,
          ),
      ]);

      expect(controller.events, hasLength(25));
      expect(controller.events.map((event) => event.id).toSet(), hasLength(25));
      expect(
        controller.events.map((event) => event.title).toSet(),
        hasLength(25),
      );

      final persisted = await repository.load();
      expect(persisted, hasLength(25));
      expect(
        persisted!.map((event) => event.title).toSet(),
        controller.events.map((event) => event.title).toSet(),
      );
      expect(repository.backupSnapshots, isEmpty);
      expect(controller.hasReadError, isFalse);
    },
  );

  test('a save in flight still commits when the page disposes without late UI notifications', () async {
    final repository = _GatedCountdownRepository(
      initialEvents: const <CountdownEvent>[],
    );
    final controller = CountdownController(
      repository: repository,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 28, 10, 0),
    );
    await controller.initialize();
    var notifications = 0;
    controller.addListener(() => notifications++);

    repository.gateNextSave = true;
    final save = controller.add(
      title: '退出前保存',
      targetAt: DateTime(2027, 1, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '⏳',
      colorValue: 0xFF5E5CE6,
    );
    await repository.saveStarted.future;
    final beforeDispose = notifications;

    controller.dispose();
    repository.releaseSave();
    await save;

    expect(notifications, beforeDispose);
    final persisted = await repository.load();
    expect(persisted, hasLength(1));
    expect(persisted!.single.title, '退出前保存');
  });
}

class _GatedCountdownRepository extends MemoryCountdownRepository {
  _GatedCountdownRepository({required super.initialEvents});

  final Completer<void> saveStarted = Completer<void>();
  final Completer<void> _saveGate = Completer<void>();
  bool gateNextSave = false;

  void releaseSave() {
    if (!_saveGate.isCompleted) {
      _saveGate.complete();
    }
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {
    if (gateNextSave) {
      gateNextSave = false;
      if (!saveStarted.isCompleted) {
        saveStarted.complete();
      }
      await _saveGate.future;
    }
    await super.save(events);
  }
}
