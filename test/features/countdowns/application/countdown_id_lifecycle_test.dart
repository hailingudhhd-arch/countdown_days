import 'dart:io';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final fixedNow = DateTime(2026, 12, 29, 10);

  test('duplicating events creates a fresh unique ID for every copy', () async {
    final repository = MemoryCountdownRepository(
      initialEvents: const <CountdownEvent>[],
    );
    final controller = CountdownController(
      repository: repository,
      clock: () => fixedNow,
    );
    await controller.initialize();

    await controller.add(
      title: '原始事件',
      targetAt: DateTime(2027, 1, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '⏳',
      colorValue: 0xFF5E5CE6,
    );
    final original = controller.events.single;
    await controller.duplicate(original.id);
    await controller.duplicate(original.id);

    final ids = controller.events.map((event) => event.id).toList();
    expect(ids.toSet(), hasLength(3));
    expect(ids.where((id) => id == original.id), hasLength(1));
    final copies = controller.events.where((e) => e.id != original.id);
    expect(copies.map((e) => e.title), everyElement('原始事件 副本'));
    expect(copies.map((e) => e.isPinned), everyElement(isFalse));
    expect(copies.map((e) => e.coverImagePath), everyElement(isNull));
    expect(copies.map((e) => e.soundPath), everyElement(isNull));
    expect((await repository.load())!.map((e) => e.id).toSet(), ids.toSet());
  });

  test(
    'deleting and recreating never reuses the deleted ID, even after restart',
    () async {
      final repository = MemoryCountdownRepository(
        initialEvents: const <CountdownEvent>[],
      );
      final controller = CountdownController(
        repository: repository,
        clock: () => fixedNow,
      );
      await controller.initialize();

      await controller.add(
        title: '第一次创建',
        targetAt: DateTime(2027, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '⏳',
        colorValue: 0xFF5E5CE6,
      );
      final firstId = controller.events.single.id;
      await controller.delete(firstId);
      await controller.add(
        title: '同一控制器重建',
        targetAt: DateTime(2027, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '⏳',
        colorValue: 0xFF5E5CE6,
      );
      final secondId = controller.events.single.id;
      expect(secondId, isNot(firstId));

      await controller.delete(secondId);
      // A new controller restarted with the exact same fixed clock must not
      // derive the same ID from timestamp + sequence alone.
      final restarted = CountdownController(
        repository: repository,
        clock: () => fixedNow,
      );
      await restarted.initialize();
      await restarted.add(
        title: '重启后重建',
        targetAt: DateTime(2027, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '⏳',
        colorValue: 0xFF5E5CE6,
      );
      final thirdId = restarted.events.single.id;
      expect(thirdId, isNot(firstId));
      expect(thirdId, isNot(secondId));
    },
  );

  test(
    'import merge skips ID conflicts while replace keeps incoming IDs',
    () async {
      final existing = _event(id: 'shared-id', title: '本地事件');
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[existing],
      );
      final controller = CountdownController(
        repository: repository,
        clock: () => fixedNow,
      );
      await controller.initialize();

      final merge = await controller.importEvents(<CountdownEvent>[
        _event(id: 'shared-id', title: '导入冲突事件'),
        _event(id: 'fresh-id', title: '新导入事件'),
      ], mode: CountdownImportMode.merge);
      expect(merge.importedCount, 1);
      expect(merge.skippedDuplicateCount, 1);
      expect(controller.events.map((e) => e.id), <String>[
        'shared-id',
        'fresh-id',
      ]);
      expect(controller.events.first.title, '本地事件');
      expect(controller.events.map((e) => e.id).toSet(), hasLength(2));

      final replace = await controller.importEvents(<CountdownEvent>[
        _event(id: 'imported-id', title: '替换事件'),
        _event(id: 'imported-two', title: '替换事件二'),
      ], mode: CountdownImportMode.replace);
      expect(replace.importedCount, 2);
      expect(controller.events.map((e) => e.id), <String>[
        'imported-id',
        'imported-two',
      ]);
      expect((await repository.load())!.map((e) => e.id), <String>[
        'imported-id',
        'imported-two',
      ]);
    },
  );

  test('full backup restore preserves original event IDs', () async {
    final tempRoot = Directory.systemTemp.createTempSync(
      'countdown_id_restore_',
    );
    addTearDown(() {
      if (tempRoot.existsSync()) {
        tempRoot.deleteSync(recursive: true);
      }
    });
    final coverStore = MemoryCoverImageStore();
    final audioStore = MemoryAudioFileStore();
    final service = FullBackupService(
      directoryProvider: () async => tempRoot,
      coverImageStore: coverStore,
      audioFileStore: audioStore,
      clock: () => fixedNow,
    );
    final sourceEvents = <CountdownEvent>[
      _event(id: 'keep-id-1', title: '保留一'),
      _event(id: 'keep-id-2', title: '保留二'),
    ];
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[_event(id: 'old', title: '旧事件')],
    );
    final controller = CountdownController(
      repository: repository,
      coverImageStore: coverStore,
      audioFileStore: audioStore,
      fullBackupService: service,
      clock: () => fixedNow,
    );
    await controller.initialize();
    final bytes = (await service.exportBackup(sourceEvents)).bytes;

    final outcome = await controller.importFullBackup(
      bytes,
      mode: CountdownImportMode.replace,
    );

    expect(outcome.importedCount, 2);
    expect(controller.events.map((e) => e.id), <String>[
      'keep-id-1',
      'keep-id-2',
    ]);
    expect((await repository.load())!.map((e) => e.id), <String>[
      'keep-id-1',
      'keep-id-2',
    ]);
  });
}

CountdownEvent _event({required String id, required String title}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );
}
