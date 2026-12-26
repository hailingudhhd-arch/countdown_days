import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('merges new events, skips duplicates, and snapshots first', () async {
    final existing = _event(id: 'existing', title: '已有事件');
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[existing],
    );
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 12, 26, 12),
    );
    await controller.initialize();
    final incoming = <CountdownEvent>[
      _event(id: 'existing', title: '重复 ID'),
      _event(id: 'new', title: '导入事件'),
    ];

    final outcome = await controller.importEvents(
      incoming,
      mode: CountdownImportMode.merge,
    );

    expect(outcome.mode, CountdownImportMode.merge);
    expect(outcome.importedCount, 1);
    expect(outcome.skippedDuplicateCount, 1);
    expect(outcome.totalCount, 2);
    expect(outcome.backupPath, isNotNull);
    expect(repository.backupSnapshots, hasLength(1));
    expect(repository.backupSnapshots.single, <CountdownEvent>[existing]);
    expect((await repository.load())!.map((event) => event.id), <String>[
      'existing',
      'new',
    ]);
  });

  test(
    'replaces all events only after snapshotting the previous set',
    () async {
      final existing = _event(id: 'existing', title: '已有事件');
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[existing],
      );
      final controller = CountdownController(repository: repository);
      await controller.initialize();
      final incoming = <CountdownEvent>[
        _event(id: 'replacement-1', title: '替换一'),
        _event(id: 'replacement-2', title: '替换二'),
      ];

      final outcome = await controller.importEvents(
        incoming,
        mode: CountdownImportMode.replace,
      );

      expect(outcome.importedCount, 2);
      expect(outcome.totalCount, 2);
      expect(repository.backupSnapshots.single, <CountdownEvent>[existing]);
      expect(await repository.load(), incoming);
    },
  );

  test('does not create a snapshot for a no-op merge', () async {
    final existing = _event(id: 'existing', title: '已有事件');
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[existing],
    );
    final controller = CountdownController(repository: repository);
    await controller.initialize();

    final outcome = await controller.importEvents(<CountdownEvent>[
      _event(id: 'existing', title: '已有事件'),
    ], mode: CountdownImportMode.merge);

    expect(outcome.importedCount, 0);
    expect(outcome.skippedDuplicateCount, 1);
    expect(outcome.backupPath, isNull);
    expect(repository.backupSnapshots, isEmpty);
    expect(controller.events.single, existing);
  });

  test('rolls back in-memory events when saving fails mid-import', () async {
    final existing = _event(id: 'existing', title: '已有事件');
    final repository = _FailableImportRepository(<CountdownEvent>[existing])
      ..failNextSave = true;
    final controller = CountdownController(repository: repository);
    await controller.initialize();

    await expectLater(
      controller.importEvents(<CountdownEvent>[
        _event(id: 'new', title: '导入事件'),
      ], mode: CountdownImportMode.merge),
      throwsA(isA<StateError>()),
    );

    expect(controller.events, <CountdownEvent>[existing]);
    expect(controller.errorMessage, '导入失败，已回滚到导入前的数据。');
    expect(repository.backupSnapshots.single, <CountdownEvent>[existing]);
    expect(repository.storedEvents, <CountdownEvent>[existing]);
    expect(repository.saveCount, 2);

    repository.failNextSave = false;
    final retry = await controller.importEvents(<CountdownEvent>[
      _event(id: 'new', title: '导入事件'),
    ], mode: CountdownImportMode.merge);
    expect(retry.importedCount, 1);
    expect(controller.events, hasLength(2));
    expect(controller.errorMessage, isNull);
  });

  test('aborts without changing data when pre-import backup fails', () async {
    final existing = _event(id: 'existing', title: '已有事件');
    final repository = _FailableImportRepository(<CountdownEvent>[existing])
      ..failBackup = true;
    final controller = CountdownController(repository: repository);
    await controller.initialize();

    await expectLater(
      controller.importEvents(<CountdownEvent>[
        _event(id: 'new', title: '导入事件'),
      ], mode: CountdownImportMode.replace),
      throwsA(isA<StateError>()),
    );

    expect(controller.events, <CountdownEvent>[existing]);
    expect(controller.errorMessage, '导入前自动备份失败，未修改本地数据。');
    expect(repository.saveCount, 0);
    expect(repository.storedEvents, <CountdownEvent>[existing]);
  });

  test('reports when the automatic disk rollback write also fails', () async {
    final existing = _event(id: 'existing', title: '已有事件');
    final repository = _FailableImportRepository(<CountdownEvent>[existing])
      ..failNextSave = true
      ..failRollbackSave = true;
    final controller = CountdownController(repository: repository);
    await controller.initialize();

    await expectLater(
      controller.importEvents(<CountdownEvent>[
        _event(id: 'new', title: '导入事件'),
      ], mode: CountdownImportMode.merge),
      throwsA(isA<StateError>()),
    );

    expect(controller.events, <CountdownEvent>[existing]);
    expect(controller.errorMessage, contains('自动回滚写入也失败'));
    expect(repository.backupSnapshots.single, <CountdownEvent>[existing]);
    expect(repository.storedEvents, <CountdownEvent>[existing]);
    expect(repository.saveCount, 2);
  });

  test(
    'rejects replacing non-empty data with an empty file before backup',
    () async {
      final existing = _event(id: 'existing', title: '已有事件');
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[existing],
      );
      final controller = CountdownController(repository: repository);
      await controller.initialize();

      await expectLater(
        controller.importEvents(
          const <CountdownEvent>[],
          mode: CountdownImportMode.replace,
        ),
        throwsFormatException,
      );

      expect(repository.backupSnapshots, isEmpty);
      expect(controller.events, <CountdownEvent>[existing]);
      expect(controller.errorMessage, isNull);
    },
  );

  test('rejects invalid imported fields before creating a backup', () async {
    final existing = _event(id: 'existing', title: '已有事件');
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[existing],
    );
    final controller = CountdownController(repository: repository);
    await controller.initialize();

    await expectLater(
      controller.importEvents(<CountdownEvent>[
        CountdownEvent(
          id: 'bad-color',
          title: '颜色越界',
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 1, 1),
          colorValue: 0x1FFFFFFFF,
        ),
      ], mode: CountdownImportMode.merge),
      throwsFormatException,
    );

    expect(repository.backupSnapshots, isEmpty);
    expect(controller.events, <CountdownEvent>[existing]);
  });

  test('rejects duplicated IDs before writing a snapshot', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final controller = CountdownController(repository: repository);
    await controller.initialize();

    await expectLater(
      controller.importEvents(<CountdownEvent>[
        _event(id: 'dup', title: '一'),
        _event(id: 'dup', title: '二'),
      ], mode: CountdownImportMode.replace),
      throwsFormatException,
    );

    expect(repository.backupSnapshots, isEmpty);
    expect(controller.events, isEmpty);
  });
}

CountdownEvent _event({required String id, required String title}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime(2027, 5, 1),
    createdAt: DateTime(2026, 1, 1),
  );
}

class _FailableImportRepository implements CountdownRepository {
  _FailableImportRepository(List<CountdownEvent> initialEvents)
    : storedEvents = List<CountdownEvent>.of(initialEvents);

  List<CountdownEvent> storedEvents;
  final List<List<CountdownEvent>> backupSnapshots = <List<CountdownEvent>>[];
  bool failNextSave = false;
  bool failBackup = false;
  bool failRollbackSave = false;
  int saveCount = 0;

  @override
  Future<List<CountdownEvent>?> load() async {
    return List<CountdownEvent>.of(storedEvents);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async {
    if (failBackup) {
      throw StateError('backup failed');
    }
    backupSnapshots.add(List<CountdownEvent>.of(events));
    return 'memory://countdown_days/backups/$reason.json';
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {
    saveCount += 1;
    if (failNextSave) {
      failNextSave = false;
      throw StateError('save failed');
    }
    if (failRollbackSave) {
      failRollbackSave = false;
      throw StateError('rollback save failed');
    }
    storedEvents = List<CountdownEvent>.of(events);
  }
}
