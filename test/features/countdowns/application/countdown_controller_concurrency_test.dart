import 'dart:async';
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

  test(
    'stale edit is rejected after full backup restore bumps data epoch',
    () async {
      final tempRoot = Directory.systemTemp.createTempSync(
        'countdown_epoch_restore_',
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
        clock: () => DateTime(2026, 12, 29, 9),
      );
      final original = CountdownEvent(
        id: 'original',
        title: '原始事件',
        targetAt: DateTime(2027, 1, 1),
        createdAt: DateTime(2026, 12, 1),
      );
      final restored = CountdownEvent(
        id: 'restored',
        title: '备份中的事件',
        targetAt: DateTime(2027, 2, 1),
        createdAt: DateTime(2026, 12, 2),
      );
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[original],
      );
      final controller = CountdownController(
        repository: repository,
        coverImageStore: coverStore,
        audioFileStore: audioStore,
        fullBackupService: service,
        clock: () => DateTime(2026, 12, 29, 9),
      );
      await controller.initialize();
      final bytes = (await service.exportBackup(<CountdownEvent>[restored]))
          .bytes;
      final staleEpoch = controller.dataEpoch;
      final staleEvent = original.copyWith(title: '恢复前的过期编辑');

      final outcome = await controller.importFullBackup(
        bytes,
        mode: CountdownImportMode.replace,
      );
      expect(outcome.importedCount, 1);
      expect(controller.dataEpoch, staleEpoch + 1);
      expect(controller.events.single.id, 'restored');

      await expectLater(
        controller.update(staleEvent, expectedDataEpoch: staleEpoch),
        throwsA(isA<CountdownDataChangedException>()),
      );
      expect(controller.errorMessage, contains('数据已从备份恢复或导入'));
      expect(controller.events.single.id, 'restored');
      expect(controller.events.single.title, '备份中的事件');
      expect((await repository.load())!.single.id, 'restored');

      await controller.update(
        controller.events.single.copyWith(title: '恢复后重新编辑'),
        expectedDataEpoch: controller.dataEpoch,
      );
      expect(controller.events.single.title, '恢复后重新编辑');
      expect((await repository.load())!.single.title, '恢复后重新编辑');
    },
  );

  test(
    'import queues behind an in-flight edit and exposes a consistent snapshot',
    () async {
      final repository = _GatedCountdownRepository(
        initialEvents: <CountdownEvent>[
          CountdownEvent(
            id: 'existing',
            title: '原事件',
            targetAt: DateTime(2027, 3, 1),
            createdAt: DateTime(2026, 1, 1),
          ),
        ],
      );
      final controller = CountdownController(
        repository: repository,
        coverImageStore: MemoryCoverImageStore(),
        audioFileStore: MemoryAudioFileStore(),
        clock: () => DateTime(2026, 12, 29, 9),
      );
      await controller.initialize();
      // Prime the sorted cache before concurrent edits/imports.
      expect(controller.events.map((e) => e.id), <String>['existing']);

      repository.gateNextSave = true;
      final edit = controller.update(
        controller.events.single.copyWith(title: '编辑中的事件'),
      );
      await repository.saveStarted.future;
      final import = controller.importEvents(<CountdownEvent>[
        CountdownEvent(
          id: 'imported',
          title: '并发导入',
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 1, 2),
        ),
      ], mode: CountdownImportMode.merge);
      // The import must not touch disk or backup while the edit save is open.
      expect(repository.backupSnapshots, isEmpty);
      repository.releaseSave();
      await edit;
      final outcome = await import;

      expect(outcome.importedCount, 1);
      expect(repository.backupSnapshots, hasLength(1));
      expect(repository.backupSnapshots.single.map((e) => e.title), <String>[
        '编辑中的事件',
      ]);
      expect(controller.events.map((e) => e.id).toSet(), <String>{
        'existing',
        'imported',
      });
      expect(
        controller.events.singleWhere((e) => e.id == 'existing').title,
        '编辑中的事件',
      );
      // The sorted cache must reflect imported events immediately.
      expect(controller.events.map((e) => e.id), <String>[
        'imported',
        'existing',
      ]);
      expect((await repository.load())!.length, 2);
    },
  );

  test('reloadAfterRepair clears read error, loads repaired events and bumps epoch', () async {
    final repository = _FailThenRepairRepository(
      storedEvents: <CountdownEvent>[
        CountdownEvent(
          id: 'old',
          title: '恢复前',
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 1, 1),
        ),
      ],
    );
    final controller = CountdownController(
      repository: repository,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 29, 9),
    );
    await controller.initialize();
    expect(controller.hasReadError, isTrue);
    expect(controller.events, isEmpty);
    final staleEpoch = controller.dataEpoch;

    // Repair replaces the primary store; repository now loads repaired data.
    repository
      ..failLoad = false
      ..storedEvents = <CountdownEvent>[
        CountdownEvent(
          id: 'repaired',
          title: '修复后的事件',
          targetAt: DateTime(2027, 2, 1),
          createdAt: DateTime(2026, 1, 2),
        ),
      ];
    await controller.reloadAfterRepair();

    expect(controller.hasReadError, isFalse);
    expect(controller.errorMessage, isNull);
    expect(controller.events.single.id, 'repaired');
    expect(controller.canMutate, isTrue);
    expect(controller.dataEpoch, staleEpoch + 1);
    await expectLater(
      controller.update(
        CountdownEvent(
          id: 'repaired',
          title: '修复前打开的旧编辑器',
          targetAt: DateTime(2027, 2, 1),
          createdAt: DateTime(2026, 1, 2),
        ),
        expectedDataEpoch: staleEpoch,
      ),
      throwsA(isA<CountdownDataChangedException>()),
    );
    expect(controller.events.single.title, '修复后的事件');
  });
}

class _FailThenRepairRepository extends MemoryCountdownRepository {
  _FailThenRepairRepository({required List<CountdownEvent> storedEvents})
    : storedEvents = List<CountdownEvent>.of(storedEvents);

  List<CountdownEvent> storedEvents;
  bool failLoad = true;

  @override
  Future<List<CountdownEvent>?> load() async {
    if (failLoad) {
      throw const FileSystemException('simulated corrupt primary store');
    }
    return List<CountdownEvent>.of(storedEvents);
  }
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
