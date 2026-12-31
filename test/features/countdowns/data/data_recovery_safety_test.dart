import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

late String _rootPath;

DateTime _clock() => DateTime(2026, 12, 29, 9, 30);

void main() {
  late Directory temporaryRoot;
  late JsonFileCountdownRepository repository;
  late DataHealthCheckService checker;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_recovery_safety_test_',
    );
    _rootPath = temporaryRoot.path;
    repository = JsonFileCountdownRepository(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
    );
    checker = DataHealthCheckService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
    );
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  Future<void> corruptPrimaryWithValidBackup() async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    await _primaryFile().writeAsString('{broken json');
  }

  Future<DataHealthRepairPlan> planRestoreFromBackup(
    DataHealthRepairService repair,
  ) async {
    final report = await checker.check(
      events: <CountdownEvent>[_event('second', '第二版')],
    );
    expect(
      report.issues.map((issue) => issue.code),
      contains('primary_corrupt'),
    );
    return repair.buildPlan(report: report);
  }

  test(
    'snapshot failure aborts repair without touching data or journal',
    () async {
      await corruptPrimaryWithValidBackup();
      final primaryBefore = await _primaryFile().readAsBytes();
      final backupBefore = await _backupFile().readAsBytes();
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
        beforeSafetySnapshotWritten: (path) async {
          throw FileSystemException('simulated disk full', path);
        },
      );
      final plan = await planRestoreFromBackup(repair);

      await expectLater(
        repair.executeRepair(plan: plan),
        throwsA(
          isA<DataHealthRepairException>().having(
            (error) => error.message,
            'message',
            contains('安全快照'),
          ),
        ),
      );

      expect(await _primaryFile().readAsBytes(), primaryBefore);
      expect(await _backupFile().readAsBytes(), backupBefore);
      expect(await _repairJournalFile().exists(), isFalse);
      expect(await _repairLockFile().exists(), isFalse);
      final snapshotsDirectory = _snapshotsDirectory();
      if (await snapshotsDirectory.exists()) {
        final leftovers = await snapshotsDirectory
            .list()
            .where((entity) => entity is File)
            .toList();
        expect(leftovers, isEmpty);
      }
    },
  );

  test(
    'successful repair verifies snapshot content and records its digest',
    () async {
      await corruptPrimaryWithValidBackup();
      final originalBytes = await _primaryFile().readAsBytes();
      final originalSha = sha256.convert(originalBytes).toString();
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );
      final plan = await planRestoreFromBackup(repair);

      final result = await repair.executeRepair(plan: plan);

      expect(result.success, isTrue);
      expect(result.verified, isTrue);
      expect(result.snapshotPath, isNotNull);
      final snapshotFile = File(result.snapshotPath!);
      expect(await snapshotFile.exists(), isTrue);
      final snapshotBytes = await snapshotFile.readAsBytes();
      final snapshotSha = sha256.convert(snapshotBytes).toString();
      final decoded =
          jsonDecode(utf8.decode(snapshotBytes)) as Map<String, dynamic>;
      expect(decoded['snapshotVersion'], 1);
      expect(decoded['taskId'], result.taskId);
      expect(decoded['planId'], result.planId);
      expect(decoded['reason'], 'health_repair_pre_commit');
      final steps = decoded['steps'] as List<dynamic>;
      expect(steps, hasLength(1));
      final step = steps.single as Map<String, dynamic>;
      expect(step['targetPath'], _primaryFile().path);
      expect(step['afterSha256'], plan.steps.single.sourceSha256);
      final files = decoded['files'] as List<dynamic>;
      expect(files, hasLength(1));
      final file = files.single as Map<String, dynamic>;
      expect(file['path'], _primaryFile().path);
      expect(file['role'], 'target');
      expect(file['existed'], isTrue);
      expect(file['size'], originalBytes.length);
      expect(file['sha256'], originalSha);
      final storedBytes = base64Decode(file['bytesBase64'] as String);
      expect(storedBytes, originalBytes);

      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      final entry = history.first as Map<String, dynamic>;
      expect(entry['result'], 'completed');
      expect(entry['snapshotPath'], result.snapshotPath);
      expect(entry['snapshotSha256'], snapshotSha);
    },
  );

  test(
    'crash after step write is rolled back from snapshot on restart',
    () async {
      await corruptPrimaryWithValidBackup();
      final originalBytes = await _primaryFile().readAsBytes();
      final crashing = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
        afterStepWritten: (step) async {
          throw const DataHealthRepairSimulatedProcessExit('after step write');
        },
      );
      final plan = await planRestoreFromBackup(crashing);

      await expectLater(
        crashing.executeRepair(plan: plan),
        throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
      );

      expect(await _repairJournalFile().exists(), isTrue);
      expect(
        await _primaryFile().readAsString(),
        isNot(utf8.decode(originalBytes)),
      );
      final snapshotFiles = await _snapshotJsonFiles();
      expect(snapshotFiles, hasLength(1));
      final beforeReport = await checker.check(
        events: <CountdownEvent>[_event('first', '第一版')],
      );
      expect(
        beforeReport.issues.map((issue) => issue.code),
        contains('repair_journal_pending'),
      );

      final repaired = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );
      final recovery = await repaired.recoverInterruptedRepair();

      expect(recovery.handled, isTrue);
      expect(recovery.message, contains('回滚'));
      expect(await _primaryFile().readAsBytes(), originalBytes);
      expect(await _repairJournalFile().exists(), isFalse);
      expect(await _repairLockFile().exists(), isFalse);
      expect(await snapshotFiles.single.exists(), isTrue);
      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      final entry = history.first as Map<String, dynamic>;
      expect(entry['taskId'], recovery.taskId);
      expect(entry['result'], 'interrupted_rolled_back');
      expect(entry['snapshotPath'], snapshotFiles.single.path);
      final afterReport = await checker.check(
        events: <CountdownEvent>[_event('first', '第一版')],
      );
      expect(
        afterReport.issues.map((issue) => issue.code),
        isNot(contains('repair_journal_pending')),
      );
      final again = await repaired.recoverInterruptedRepair();
      expect(again.handled, isFalse);
    },
  );

  test('crash after promoted temporary removal restores missing primary and temporary source', () async {
    final events = <CountdownEvent>[_event('temp', '临时有效')];
    await _primaryFile().parent.create(recursive: true);
    final temporaryBytes = Uint8List.fromList(
      utf8.encode(CountdownStoreCodec.encode(events)),
    );
    await File('${_primaryFile().path}.tmp').writeAsBytes(temporaryBytes);
    final report = await checker.check(events: events);
    final crashing = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
      afterPromotedTemporaryRemoved: (step) async {
        throw const DataHealthRepairSimulatedProcessExit('after temp removal');
      },
    );
    final plan = await crashing.buildPlan(report: report);
    expect(
      plan.steps.single.kind,
      DataHealthRepairKind.promoteTemporaryToPrimary,
    );

    await expectLater(
      crashing.executeRepair(plan: plan),
      throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
    );
    expect(await _primaryFile().exists(), isTrue);
    expect(await File('${_primaryFile().path}.tmp').exists(), isFalse);
    expect(await _repairJournalFile().exists(), isTrue);
    final snapshotFiles = await _snapshotJsonFiles();
    final snapshot = jsonDecode(
      await snapshotFiles.single.readAsString(),
    ) as Map<String, dynamic>;
    final files = (snapshot['files'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    expect(
      files.map((file) => file['role']),
      containsAll(<String>['target', 'promoted_temporary_source']),
    );
    expect(
      files.singleWhere((file) => file['role'] == 'target')['existed'],
      isFalse,
    );

    final recovered = await DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
    ).recoverInterruptedRepair();

    expect(recovered.handled, isTrue);
    expect(await _primaryFile().exists(), isFalse);
    expect(
      await File('${_primaryFile().path}.tmp').readAsBytes(),
      temporaryBytes,
    );
    expect(await _repairJournalFile().exists(), isFalse);
    expect(await _repairLockFile().exists(), isFalse);
    final history =
        jsonDecode(await _repairHistoryFile().readAsString()) as List<dynamic>;
    expect(
      (history.first as Map<String, dynamic>)['result'],
      'interrupted_rolled_back',
    );
  });

  test('committed repair is never rolled back on restart', () async {
    await corruptPrimaryWithValidBackup();
    final crashing = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
      afterCommitPoint: () async {
        throw const DataHealthRepairSimulatedProcessExit('after commit');
      },
    );
    final plan = await planRestoreFromBackup(crashing);

    await expectLater(
      crashing.executeRepair(plan: plan),
      throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
    );
    final journal = jsonDecode(
      await _repairJournalFile().readAsString(),
    ) as Map<String, dynamic>;
    expect(journal['status'], 'committed');
    expect(journal['commitPoint'], isTrue);
    final repairedBytes = await _primaryFile().readAsBytes();
    expect(
      CountdownStoreCodec.decode(utf8.decode(repairedBytes)).events.single.id,
      'first',
    );

    final recovered = await DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
    ).recoverInterruptedRepair();

    expect(recovered.handled, isTrue);
    expect(recovered.message, contains('已提交'));
    expect(await _primaryFile().readAsBytes(), repairedBytes);
    expect(await _repairJournalFile().exists(), isFalse);
    expect(await _repairLockFile().exists(), isFalse);
    final history =
        jsonDecode(await _repairHistoryFile().readAsString()) as List<dynamic>;
    expect(
      (history.first as Map<String, dynamic>)['result'],
      'completed_after_restart',
    );
    expect(await _snapshotJsonFiles(), hasLength(1));
  });

  test('history write failure after commit keeps committed journal and reconciles on restart', () async {
    await corruptPrimaryWithValidBackup();
    await Directory(_repairHistoryFile().path).create(recursive: true);
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
    );
    final plan = await planRestoreFromBackup(repair);

    final result = await repair.executeRepair(plan: plan);

    expect(result.success, isTrue);
    expect(result.verified, isTrue);
    expect(result.message, contains('修复历史记录写入失败'));
    expect(await _repairJournalFile().exists(), isTrue);
    final journal = jsonDecode(
      await _repairJournalFile().readAsString(),
    ) as Map<String, dynamic>;
    expect(journal['status'], 'committed');
    final repairedBytes = await _primaryFile().readAsBytes();
    expect(await _repairLockFile().exists(), isFalse);

    await Directory(_repairHistoryFile().path).delete(recursive: true);
    final recovered = await repair.recoverInterruptedRepair();

    expect(recovered.handled, isTrue);
    expect(await _repairJournalFile().exists(), isFalse);
    expect(await _primaryFile().readAsBytes(), repairedBytes);
    final history =
        jsonDecode(await _repairHistoryFile().readAsString()) as List<dynamic>;
    expect(
      (history.first as Map<String, dynamic>)['result'],
      'completed_after_restart',
    );
    final again = await repair.recoverInterruptedRepair();
    expect(again.handled, isFalse);
  });

  test(
    'tampered snapshot blocks automatic rollback and preserves evidence',
    () async {
      await corruptPrimaryWithValidBackup();
      final crashing = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
        afterStepWritten: (step) async {
          throw const DataHealthRepairSimulatedProcessExit('after step write');
        },
      );
      final plan = await planRestoreFromBackup(crashing);
      await expectLater(
        crashing.executeRepair(plan: plan),
        throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
      );
      final snapshotFile = (await _snapshotJsonFiles()).single;
      await snapshotFile.writeAsString('{bad snapshot');
      final primaryAfterCrash = await _primaryFile().readAsBytes();

      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );
      await expectLater(
        repair.recoverInterruptedRepair(),
        throwsA(isA<DataHealthRepairException>()),
      );

      expect(await _primaryFile().readAsBytes(), primaryAfterCrash);
      expect(await _repairJournalFile().exists(), isTrue);
      expect(await snapshotFile.readAsString(), '{bad snapshot');
    },
  );

  test(
    'external newer content blocks rollback instead of being overwritten',
    () async {
      await corruptPrimaryWithValidBackup();
      final crashing = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
        afterStepWritten: (step) async {
          throw const DataHealthRepairSimulatedProcessExit('after step write');
        },
      );
      final plan = await planRestoreFromBackup(crashing);
      await expectLater(
        crashing.executeRepair(plan: plan),
        throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
      );
      final externalPayload = CountdownStoreCodec.encode(<CountdownEvent>[
        _event('external', '外部新数据'),
      ]);
      await _primaryFile().writeAsString(externalPayload);
      final snapshotFile = (await _snapshotJsonFiles()).single;

      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );
      await expectLater(
        repair.recoverInterruptedRepair(),
        throwsA(
          isA<DataHealthRepairException>().having(
            (error) => error.message,
            'message',
            contains('新内容'),
          ),
        ),
      );

      expect(await _primaryFile().readAsString(), externalPayload);
      expect(await _repairJournalFile().exists(), isTrue);
      expect(await snapshotFile.exists(), isTrue);
    },
  );

  test(
    'fixed-clock repeated repairs rotate safety snapshots to a bounded count',
    () async {
      await repository.save(<CountdownEvent>[_event('first', '第一版')]);
      await repository.save(<CountdownEvent>[_event('second', '第二版')]);
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );

      for (var index = 0; index < 11; index++) {
        await _primaryFile().writeAsString('{broken json $index');
        final report = await checker.check(
          events: <CountdownEvent>[_event('second', '第二版')],
        );
        final plan = await repair.buildPlan(report: report);
        final result = await repair.executeRepair(plan: plan);
        expect(result.success, isTrue, reason: 'iteration $index');
        expect(result.snapshotPath, isNotNull);
      }

      expect(await _snapshotJsonFiles(), hasLength(10));
      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      expect(history, hasLength(11));
      expect(
        history.every(
          (entry) => (entry as Map<String, dynamic>)['result'] == 'completed',
        ),
        isTrue,
      );
    },
  );

  test('controller startup automatically recovers an uncommitted repair before load', () async {
    await corruptPrimaryWithValidBackup();
    final originalBytes = await _primaryFile().readAsBytes();
    final crashing = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
      afterStepWritten: (step) async {
        throw const DataHealthRepairSimulatedProcessExit('after step write');
      },
    );
    final plan = await planRestoreFromBackup(crashing);
    await expectLater(
      crashing.executeRepair(plan: plan),
      throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
    );
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: _clock,
    );
    final controller = CountdownController(
      repository: repository,
      dataHealthRepairService: repair,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: _clock,
    );
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.hasReadError, isFalse);
    expect(controller.errorMessage, isNull);
    expect(controller.events.single.id, 'first');
    expect(await _primaryFile().readAsBytes(), originalBytes);
    expect(await _repairJournalFile().exists(), isFalse);
    expect(await _repairLockFile().exists(), isFalse);
  });

  test(
    'controller startup archives a committed repair and loads repaired data',
    () async {
      await corruptPrimaryWithValidBackup();
      final crashing = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
        afterCommitPoint: () async {
          throw const DataHealthRepairSimulatedProcessExit('after commit');
        },
      );
      final plan = await planRestoreFromBackup(crashing);
      await expectLater(
        crashing.executeRepair(plan: plan),
        throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
      );
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );
      final controller = CountdownController(
        repository: repository,
        dataHealthRepairService: repair,
        coverImageStore: MemoryCoverImageStore(),
        audioFileStore: MemoryAudioFileStore(),
        clock: _clock,
      );
      addTearDown(controller.dispose);

      await controller.initialize();

      expect(controller.hasReadError, isFalse);
      expect(controller.errorMessage, isNull);
      expect(controller.events.single.id, 'first');
      expect(await _repairJournalFile().exists(), isFalse);
      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      expect(
        (history.first as Map<String, dynamic>)['result'],
        'completed_after_restart',
      );
    },
  );

  test(
    'controller pauses editing when startup recovery evidence is invalid',
    () async {
      await corruptPrimaryWithValidBackup();
      final crashing = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
        afterStepWritten: (step) async {
          throw const DataHealthRepairSimulatedProcessExit('after step write');
        },
      );
      final plan = await planRestoreFromBackup(crashing);
      await expectLater(
        crashing.executeRepair(plan: plan),
        throwsA(isA<DataHealthRepairSimulatedProcessExit>()),
      );
      final snapshotFile = (await _snapshotJsonFiles()).single;
      await snapshotFile.writeAsString('{tampered');
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: _clock,
      );
      final controller = CountdownController(
        repository: repository,
        dataHealthRepairService: repair,
        coverImageStore: MemoryCoverImageStore(),
        audioFileStore: MemoryAudioFileStore(),
        clock: _clock,
      );
      addTearDown(controller.dispose);

      await controller.initialize();

      expect(controller.hasReadError, isTrue);
      expect(controller.errorMessage, contains('数据修复自动恢复失败'));
      expect(controller.events, isEmpty);
      expect(await _repairJournalFile().exists(), isTrue);
      expect(await snapshotFile.readAsString(), '{tampered');
    },
  );
}

File _primaryFile() => File(
  '$_rootPath${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}countdowns.v1.json',
);

File _backupFile() => File('${_primaryFile().path}.bak');

File _repairJournalFile() => File(
  '$_rootPath${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}backups'
  '${Platform.pathSeparator}$dataHealthRepairJournalFileName',
);

File _repairHistoryFile() => File(
  '$_rootPath${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}backups'
  '${Platform.pathSeparator}$dataHealthRepairHistoryFileName',
);

File _repairLockFile() => File(
  '$_rootPath${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}backups'
  '${Platform.pathSeparator}$dataHealthRepairLockFileName',
);

Directory _snapshotsDirectory() => Directory(
  '$_rootPath${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}backups'
  '${Platform.pathSeparator}repair-snapshots',
);

Future<List<File>> _snapshotJsonFiles() async {
  final directory = _snapshotsDirectory();
  if (!await directory.exists()) {
    return <File>[];
  }
  final files = await directory
      .list(followLinks: false)
      .where((entity) => entity is File && entity.path.endsWith('.json'))
      .cast<File>()
      .toList();
  files.sort((left, right) => left.path.compareTo(right.path));
  return files;
}

CountdownEvent _event(String id, String title) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );
}
