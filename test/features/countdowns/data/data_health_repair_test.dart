import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

late String _rootPath;

void main() {
  late Directory temporaryRoot;
  late Directory workspace;
  late JsonFileCountdownRepository repository;
  late DataHealthCheckService checker;

  DateTime clock() => DateTime(2026, 12, 29, 9, 30);

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_health_repair_test_',
    );
    _rootPath = temporaryRoot.path;
    workspace = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}countdown_days',
    );
    repository = JsonFileCountdownRepository(
      directoryProvider: () async => temporaryRoot,
    );
    checker = DataHealthCheckService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test('unified diagnostics expose classification and JSON fields', () async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    await _primaryFile().writeAsString('{broken json');

    final report = await checker.check(
      events: <CountdownEvent>[_event('first', '第一版')],
    );
    final issue = report.issues.singleWhere(
      (candidate) => candidate.code == 'primary_corrupt',
    );

    expect(issue.diagnosticId, 'primary_corrupt');
    expect(issue.category, DataHealthCategory.jsonFormat);
    expect(issue.category.label, 'JSON 格式异常');
    expect(issue.recoverable, isTrue);
    expect(issue.recoverySource, contains('.bak'));
    expect(issue.detectedAt, clock());
    expect(issue.affectedFile, _primaryFile().path);
    expect(issue.suggestedAction, issue.recommendation);
    expect(issue.description, issue.detail);
    final decoded = jsonDecode(
      jsonEncode(report.toDiagnosticJson()),
    ) as Map<String, dynamic>;
    final jsonIssue =
        (decoded['issues'] as List<dynamic>).single as Map<String, dynamic>;
    expect(jsonIssue['diagnosticId'], 'primary_corrupt');
    expect(jsonIssue['code'], 'primary_corrupt');
    expect(jsonIssue['category'], 'jsonFormat');
    expect(jsonIssue['categoryLabel'], 'JSON 格式异常');
    expect(jsonIssue['description'], issue.detail);
    expect(jsonIssue['affectedFile'], _primaryFile().path);
    expect(jsonIssue['detectedAt'], clock().toUtc().toIso8601String());
    expect(jsonIssue['recoverable'], isTrue);
    expect(jsonIssue['recoverySource'], contains('.bak'));
    expect(jsonIssue['suggestedAction'], issue.recommendation);
    expect(
      DataHealthDiagnostics.categoryForCode('backup_corrupt'),
      DataHealthCategory.backupData,
    );
    expect(
      DataHealthDiagnostics.categoryForCode('missing_cover_references'),
      DataHealthCategory.resourceMissing,
    );
    expect(
      DataHealthDiagnostics.categoryForCode('repair_journal_pending'),
      DataHealthCategory.transactionRecovery,
    );
    expect(
      DataHealthDiagnostics.categoryForCode('primary_unreadable'),
      DataHealthCategory.primaryData,
    );
  });

  test(
    'plans and restores corrupt primary from valid backup with verification',
    () async {
      await repository.save(<CountdownEvent>[_event('first', '第一版')]);
      await repository.save(<CountdownEvent>[_event('second', '第二版')]);
      await _primaryFile().writeAsString('{broken json');
      final originalCorrupt = await _primaryFile().readAsString();
      final report = await checker.check(
        events: <CountdownEvent>[_event('first', '第一版')],
      );
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
      );

      final plan = await repair.buildPlan(report: report);

      expect(plan.canExecute, isTrue);
      expect(plan.steps, hasLength(1));
      final step = plan.steps.single;
      expect(step.kind, DataHealthRepairKind.restorePrimaryFromBackup);
      expect(step.diagnosticId, 'primary_corrupt');
      expect(step.affectedFile, _primaryFile().path);
      expect(step.sourceFile, '${_primaryFile().path}.bak');
      expect(step.sourceEventCount, 1);
      expect(step.targetWasPresent, isTrue);
      expect(step.targetBeforeSha256, isNotEmpty);
      expect(step.preservedOriginalPath, '${_primaryFile().path}.corrupt');
      expect(step.possibleLoss, contains('原始主文件会保留为 .corrupt 归档'));
      expect(step.failureHandling, contains('失败'));
      expect(
        plan.unrecoverableIssues.map((issue) => issue.code),
        isNot(contains('primary_corrupt')),
      );

      final result = await repair.executeRepair(plan: plan);

      expect(result.success, isTrue);
      expect(result.verified, isTrue);
      expect(result.rolledBack, isFalse);
      expect(result.message, contains('健康检查'));
      expect(result.postRepairReport, isNotNull);
      expect(
        result.postRepairReport!.issues.map((issue) => issue.code),
        isNot(contains('primary_corrupt')),
      );
      final restored = CountdownStoreCodec.decode(
        await _primaryFile().readAsString(),
      );
      expect(restored.events.map((event) => event.id), <String>['first']);
      expect(
        await File('${_primaryFile().path}.corrupt').readAsString(),
        originalCorrupt,
      );
      final history = File(
        '${workspace.path}${Platform.pathSeparator}'
        'backups${Platform.pathSeparator}$dataHealthRepairHistoryFileName',
      );
      expect(await history.exists(), isTrue);
      final historyRaw = await history.readAsString();
      expect(historyRaw, isNot(contains('第一版')));
      expect(historyRaw, isNot(contains('第二版')));
      final entries = jsonDecode(historyRaw) as List<dynamic>;
      final entry = entries.first as Map<String, dynamic>;
      expect(entry['taskId'], result.taskId);
      expect(entry['result'], 'completed');
      expect(entry['operationType'], 'health_repair');
      expect(entry['startedAt'], clock().toUtc().toIso8601String());
      expect(entry['completedAt'], clock().toUtc().toIso8601String());
      final fileRecord =
          (entry['files'] as List<dynamic>).single as Map<String, dynamic>;
      expect(fileRecord['role'], 'target');
      expect(fileRecord['beforeSha256'], isNotEmpty);
      expect(fileRecord['afterSha256'], step.sourceSha256);
      expect(await _repairJournalFile().exists(), isFalse);
      expect(await _repairLockFile().exists(), isFalse);
    },
  );

  test('promotes valid temporary file when primary is missing', () async {
    final events = <CountdownEvent>[_event('temp', '临时有效')];
    await _primaryFile().parent.create(recursive: true);
    await File('${_primaryFile().path}.tmp')
        .writeAsString(CountdownStoreCodec.encode(events));
    final report = await checker.check(events: events);
    expect(
      report.issues.map((issue) => issue.code),
      contains('temporary_valid_pending'),
    );
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );

    final plan = await repair.buildPlan(report: report);
    expect(
      plan.steps.single.kind,
      DataHealthRepairKind.promoteTemporaryToPrimary,
    );
    final result = await repair.executeRepair(plan: plan);

    expect(result.success, isTrue);
    expect(result.verified, isTrue);
    expect(
      CountdownStoreCodec.decode(await _primaryFile().readAsString())
          .events
          .single
          .id,
      'temp',
    );
    expect(await File('${_primaryFile().path}.tmp').exists(), isFalse);
    expect(
      result.postRepairReport!.issues.map((issue) => issue.code),
      isNot(contains('temporary_valid_pending')),
    );
  });

  test(
    'rebuilds corrupt backup from valid primary and preserves old archive',
    () async {
      await repository.save(<CountdownEvent>[_event('first', '第一版')]);
      await repository.save(<CountdownEvent>[_event('second', '第二版')]);
      final backupFile = File('${_primaryFile().path}.bak');
      await backupFile.writeAsString(
        '{"schemaVersion":2,"events":[],"integrity":{"algorithm":"sha256","digest":"bad"}}',
      );
      final corruptBackup = await backupFile.readAsString();
      final report = await checker.check(
        events: <CountdownEvent>[_event('second', '第二版')],
      );
      expect(
        report.issues.map((issue) => issue.code),
        contains('backup_corrupt'),
      );
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
      );

      final plan = await repair.buildPlan(report: report);
      expect(
        plan.steps.single.kind,
        DataHealthRepairKind.rebuildBackupFromPrimary,
      );
      final result = await repair.executeRepair(plan: plan);

      expect(result.success, isTrue);
      expect(result.verified, isTrue);
      expect(
        await backupFile.readAsString(),
        await _primaryFile().readAsString(),
      );
      expect(
        await File('${backupFile.path}.bak.corrupt').readAsString(),
        corruptBackup,
      );
      expect(
        result.postRepairReport!.issues.map((issue) => issue.code),
        isNot(contains('backup_corrupt')),
      );
    },
  );

  test('stale plan is rejected without modifying any file', () async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    await _primaryFile().writeAsString('{broken json');
    final report = await checker.check(events: <CountdownEvent>[]);
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
    final plan = await repair.buildPlan(report: report);
    final before = await _primaryFile().readAsString();
    // Another module/user writes new valid data after the plan was previewed.
    await repository.save(<CountdownEvent>[_event('third', '第三版')]);
    final changedPrimary = await _primaryFile().readAsString();

    await expectLater(
      repair.executeRepair(plan: plan),
      throwsA(isA<DataHealthRepairStalePlanException>()),
    );

    expect(before, '{broken json');
    expect(await _primaryFile().readAsString(), changedPrimary);
    expect(
      CountdownStoreCodec.decode(changedPrimary).events.single.id,
      'third',
    );
    expect(await _repairJournalFile().exists(), isFalse);
    expect(await _repairLockFile().exists(), isFalse);
  });

  test('file lock prevents concurrent repairs and repeated clicks', () async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    await _primaryFile().writeAsString('{broken json');
    final report = await checker.check(events: <CountdownEvent>[]);
    final stepStarted = Completer<void>();
    final releaseStep = Completer<void>();
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
      afterStepCommitted: (step) async {
        stepStarted.complete();
        await releaseStep.future;
      },
    );
    final plan = await repair.buildPlan(report: report);

    final first = repair.executeRepair(plan: plan);
    await stepStarted.future;
    expect(await _repairLockFile().exists(), isTrue);
    expect(await _repairJournalFile().exists(), isTrue);
    await expectLater(
      repair.executeRepair(plan: plan),
      throwsA(isA<DataHealthRepairBusyException>()),
    );
    final otherService = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
    final otherPlan = await otherService.buildPlan(report: report);
    await expectLater(
      otherService.executeRepair(plan: otherPlan),
      throwsA(isA<DataHealthRepairBusyException>()),
    );
    releaseStep.complete();
    final firstResult = await first;
    expect(firstResult.success, isTrue);
    expect(await _repairLockFile().exists(), isFalse);
  });

  test(
    'step failure rolls back originals and records failed transaction',
    () async {
      await repository.save(<CountdownEvent>[_event('first', '第一版')]);
      await repository.save(<CountdownEvent>[_event('second', '第二版')]);
      await _primaryFile().writeAsString('{broken json');
      final report = await checker.check(events: <CountdownEvent>[]);
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
        afterStepCommitted: (step) async {
          throw StateError('simulated disk failure');
        },
      );
      final plan = await repair.buildPlan(report: report);

      final result = await repair.executeRepair(plan: plan);

      expect(result.success, isFalse);
      expect(result.verified, isFalse);
      expect(result.rolledBack, isTrue);
      expect(result.message, contains('已恢复修复前文件'));
      expect(await _primaryFile().readAsString(), '{broken json');
      expect(await _repairJournalFile().exists(), isFalse);
      expect(await _repairLockFile().exists(), isFalse);
      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      expect(
        (history.first as Map<String, dynamic>)['result'],
        'failed_rolled_back',
      );
    },
  );

  test(
    'external overwrite during repair is detected without clobbering',
    () async {
      await repository.save(<CountdownEvent>[_event('first', '第一版')]);
      await repository.save(<CountdownEvent>[_event('second', '第二版')]);
      await _primaryFile().writeAsString('{broken json');
      final report = await checker.check(events: <CountdownEvent>[]);
      late final DataHealthRepairService repair;
      repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
        afterStepCommitted: (step) async {
          await _primaryFile().writeAsString('{external overwrite');
        },
      );
      final plan = await repair.buildPlan(report: report);

      final result = await repair.executeRepair(plan: plan);

      expect(result.success, isFalse);
      expect(result.verified, isFalse);
      expect(result.rolledBack, isFalse);
      expect(result.message, contains('覆盖'));
      expect(await _primaryFile().readAsString(), '{external overwrite');
      expect(await _repairJournalFile().exists(), isFalse);
      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      expect(
        (history.first as Map<String, dynamic>)['result'],
        'verification_failed_rollback_incomplete',
      );
    },
  );

  test(
    'interrupted repair journal is detected and archived on restart',
    () async {
      await repository.save(<CountdownEvent>[_event('first', '第一版')]);
      final backups = Directory(
        '${workspace.path}${Platform.pathSeparator}backups',
      );
      await backups.create(recursive: true);
      await _repairJournalFile().writeAsString(
        jsonEncode(<String, Object?>{
          'journalVersion': 1,
          'taskId': 'repair-interrupted-1',
          'planId': 'plan-1',
          'operationType': 'health_repair',
          'status': 'inProgress',
          'startedAt': '2026-12-29T01:00:00.000Z',
          'completedAt': null,
          'result': 'inProgress',
          'files': <Object?>[],
          'operations': <Object?>[
            <String, Object?>{
              'stepId': 'restore-primary-from-backup',
              'targetPath': _primaryFile().path,
              'beforeSha256': 'aaa',
              'afterSha256': 'bbb',
              'completed': true,
            },
          ],
        }),
      );
      await _repairLockFile().writeAsString(
        '{"taskId":"repair-interrupted-1"}',
      );
      final before = await _primaryFile().readAsString();

      final report = await checker.check(
        events: <CountdownEvent>[_event('first', '第一版')],
      );
      final pending = report.issues.singleWhere(
        (issue) => issue.code == 'repair_journal_pending',
      );
      expect(pending.severity, DataHealthSeverity.error);
      expect(pending.category, DataHealthCategory.transactionRecovery);
      expect(pending.title, contains('未完成的数据修复任务'));
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
      );

      final recovered = await repair.recoverInterruptedRepair();

      expect(recovered.handled, isTrue);
      expect(recovered.taskId, 'repair-interrupted-1');
      expect(recovered.message, contains('未自动修改当前数据文件'));
      expect(await _primaryFile().readAsString(), before);
      expect(await _repairJournalFile().exists(), isFalse);
      expect(await _repairLockFile().exists(), isFalse);
      final history = jsonDecode(
        await _repairHistoryFile().readAsString(),
      ) as List<dynamic>;
      final entry = history.first as Map<String, dynamic>;
      expect(entry['taskId'], 'repair-interrupted-1');
      expect(entry['result'], 'interrupted');
      expect(entry['files'], hasLength(1));
      final after = await checker.check(
        events: <CountdownEvent>[_event('first', '第一版')],
      );
      expect(
        after.issues.map((issue) => issue.code),
        isNot(contains('repair_journal_pending')),
      );
      final again = await repair.recoverInterruptedRepair();
      expect(again.handled, isFalse);
    },
  );

  test(
    'unparseable repair journal fails safely without deleting evidence',
    () async {
      final backups = Directory(
        '${workspace.path}${Platform.pathSeparator}backups',
      );
      await backups.create(recursive: true);
      await _repairJournalFile().writeAsString('{not json');
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
      );

      await expectLater(
        repair.recoverInterruptedRepair(),
        throwsA(isA<DataHealthRepairException>()),
      );
      expect(await _repairJournalFile().readAsString(), '{not json');
    },
  );

  test(
    'lists valid recovery sources and restores primary from selected snapshot',
    () async {
      final snapshotEvents = <CountdownEvent>[_event('snapshot', '历史快照')];
      await repository.save(<CountdownEvent>[_event('live', '当前版本')]);
      final snapshotPath = await repository.createBackupSnapshot(
        snapshotEvents,
        reason: 'pre-import',
      );
      expect(snapshotPath, isNotNull);
      await _primaryFile().writeAsString('{broken json');
      final report = await checker.check(
        events: <CountdownEvent>[_event('live', '当前版本')],
      );
      expect(
        report.issues.map((issue) => issue.code),
        contains('primary_corrupt'),
      );
      final repair = DataHealthRepairService(
        directoryProvider: () async => temporaryRoot,
        clock: clock,
      );

      final sources = await repair.listRecoverySources();
      final snapshot = sources.singleWhere(
        (source) => source.path == snapshotPath,
      );
      expect(snapshot.kind, DataHealthRecoverySourceKind.snapshot);
      expect(snapshot.eventCount, 1);
      expect(snapshot.sha256, hasLength(64));
      final snapshotBytesBefore = await File(snapshotPath!).readAsBytes();

      final plan = await repair.buildPlan(
        report: report,
        recoverySource: snapshot,
      );
      expect(plan.canExecute, isTrue);
      final step = plan.steps.single;
      expect(step.kind, DataHealthRepairKind.restorePrimaryFromSnapshot);
      expect(step.sourceFile, snapshotPath);
      expect(step.diagnosticId, 'primary_corrupt');
      expect(
        plan.unrecoverableIssues.map((issue) => issue.code),
        isNot(contains('primary_corrupt')),
      );

      final result = await repair.executeRepair(plan: plan);
      expect(result.success, isTrue);
      expect(result.verified, isTrue);
      final restored = CountdownStoreCodec.decode(
        await _primaryFile().readAsString(),
      );
      expect(restored.events.single.id, 'snapshot');
      expect(
        await File('${_primaryFile().path}.corrupt').readAsString(),
        '{broken json',
      );
      expect(await File(snapshotPath).readAsBytes(), snapshotBytesBefore);
    },
  );

  test('rejects selected recovery source changed after listing', () async {
    await repository.save(<CountdownEvent>[_event('live', '当前版本')]);
    final snapshotPath = await repository.createBackupSnapshot(<CountdownEvent>[
      _event('snapshot', '历史快照'),
    ], reason: 'pre-import');
    await _primaryFile().writeAsString('{broken json');
    final report = await checker.check(
      events: <CountdownEvent>[_event('live', '当前版本')],
    );
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
    final selected = (await repair.listRecoverySources()).singleWhere(
      (source) => source.path == snapshotPath,
    );
    await File(snapshotPath!).writeAsString(
      CountdownStoreCodec.encode(<CountdownEvent>[_event('changed', '已改动')]),
    );

    await expectLater(
      repair.buildPlan(report: report, recoverySource: selected),
      throwsA(isA<DataHealthRepairStalePlanException>()),
    );
  });

  test('rejects recovery source paths outside the managed workspace', () async {
    await repository.save(<CountdownEvent>[_event('live', '当前版本')]);
    await _primaryFile().writeAsString('{broken json');
    final report = await checker.check(
      events: <CountdownEvent>[_event('live', '当前版本')],
    );
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
    final outside = File(
      '${temporaryRoot.path}${Platform.pathSeparator}outside.json',
    );
    await outside.writeAsString(
      CountdownStoreCodec.encode(<CountdownEvent>[_event('outside', '外部')]),
    );

    final stale = DataHealthRecoverySource(
      path: outside.path,
      kind: DataHealthRecoverySourceKind.snapshot,
      eventCount: 1,
      sha256: 'a' * 64,
      modifiedAt: clock(),
    );
    await expectLater(
      repair.buildPlan(report: report, recoverySource: stale),
      throwsA(isA<DataHealthRepairException>()),
    );
  });

  test('healthy store produces an empty non-executable plan', () async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    await repository.createBackupSnapshot(<CountdownEvent>[
      _event('first', '第一版'),
    ]);
    final report = await checker.check(
      events: <CountdownEvent>[_event('second', '第二版')],
    );
    expect(report.isHealthy, isTrue);
    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );

    final plan = await repair.buildPlan(report: report);

    expect(plan.canExecute, isFalse);
    expect(plan.steps, isEmpty);
    await expectLater(
      repair.executeRepair(plan: plan),
      throwsA(isA<DataHealthRepairException>()),
    );
  });

  test('future schema primary is protected from repair and never overwritten or archived', () async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    final primary = _primaryFile();
    final backup = File('${primary.path}.bak');
    final futurePayload = jsonEncode(<String, Object?>{
      'schemaVersion': 99,
      'events': <Object?>[_event('future', '未来版本').toJson()],
    });
    await primary.writeAsString(futurePayload, flush: true);
    final backupBefore = await backup.readAsString();
    final report = await checker.check(
      events: <CountdownEvent>[_event('second', '第二版')],
    );
    final issue = report.issues.singleWhere(
      (candidate) => candidate.code == 'primary_corrupt',
    );

    expect(issue.category, DataHealthCategory.dataVersionCompatibility);
    expect(issue.recoverable, isFalse);
    expect(issue.recoverySource, contains('不支持'));
    expect(issue.recommendation, contains('不要用 .bak'));

    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
    final plan = await repair.buildPlan(report: report);

    expect(plan.canExecute, isFalse);
    expect(plan.steps, isEmpty);
    expect(
      plan.unrecoverableIssues.map((candidate) => candidate.code),
      contains('primary_corrupt'),
    );
    await expectLater(
      repair.buildPlan(
        report: report,
        recoverySource: DataHealthRecoverySource(
          path: backup.path,
          kind: DataHealthRecoverySourceKind.backup,
          eventCount: 1,
          sha256: 'a' * 64,
          modifiedAt: clock(),
        ),
      ),
      throwsA(
        isA<DataHealthRepairException>().having(
          (error) => error.message,
          'message',
          contains('不支持的数据版本'),
        ),
      ),
    );
    expect(await primary.readAsString(), futurePayload);
    expect(await backup.readAsString(), backupBefore);
    expect(await File('${primary.path}.corrupt').exists(), isFalse);
  });

  test('future schema backup is protected from rebuild plan', () async {
    await repository.save(<CountdownEvent>[_event('first', '第一版')]);
    await repository.save(<CountdownEvent>[_event('second', '第二版')]);
    final primary = _primaryFile();
    final backup = File('${primary.path}.bak');
    final futurePayload = jsonEncode(<String, Object?>{
      'schemaVersion': 99,
      'events': <Object?>[],
    });
    await backup.writeAsString(futurePayload, flush: true);
    final primaryBefore = await primary.readAsString();
    final report = await checker.check(
      events: <CountdownEvent>[_event('second', '第二版')],
    );
    final issue = report.issues.singleWhere(
      (candidate) => candidate.code == 'backup_corrupt',
    );

    expect(issue.category, DataHealthCategory.dataVersionCompatibility);
    expect(issue.recoverable, isFalse);
    expect(issue.recoverySource, contains('不支持'));
    expect(issue.recommendation, contains('不要用旧主文件重建'));

    final repair = DataHealthRepairService(
      directoryProvider: () async => temporaryRoot,
      clock: clock,
    );
    final plan = await repair.buildPlan(report: report);

    expect(plan.canExecute, isFalse);
    expect(plan.steps, isEmpty);
    expect(
      plan.unrecoverableIssues.map((candidate) => candidate.code),
      contains('backup_corrupt'),
    );
    expect(await backup.readAsString(), futurePayload);
    expect(await primary.readAsString(), primaryBefore);
    expect(await File('${backup.path}.corrupt').exists(), isFalse);
  });
}

File _primaryFile() => File(
  '$_rootPath${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}countdowns.v1.json',
);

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

CountdownEvent _event(String id, String title) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );
}
