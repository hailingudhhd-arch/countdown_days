import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory temporaryRoot;
  late JsonFileCountdownRepository repository;
  late DataHealthCheckService service;

  setUp(() async {
    temporaryRoot = await Directory.systemTemp.createTemp(
      'countdown_health_check_test_',
    );
    repository = JsonFileCountdownRepository(
      directoryProvider: () async => temporaryRoot,
    );
    service = DataHealthCheckService(
      directoryProvider: () async => temporaryRoot,
      clock: () => DateTime(2026, 12, 28, 10, 30),
    );
  });

  tearDown(() async {
    if (await temporaryRoot.exists()) {
      await temporaryRoot.delete(recursive: true);
    }
  });

  test('reports a healthy store with valid backup and references', () async {
    final coverStore = FileCoverImageStore(
      directoryProvider: () async => temporaryRoot,
    );
    final coverPath = await coverStore.save(
      eventId: 'media_cover_1',
      bytes: <int>[1, 2, 3],
      extension: 'png',
    );
    final events = <CountdownEvent>[
      _event(
        id: 'event-1',
        title: '健康事件',
        targetAt: DateTime(2027, 1, 1),
        coverImagePath: coverPath,
      ),
    ];
    await repository.save(events);
    await repository.save(events);
    await repository.createBackupSnapshot(events);

    final report = await service.check(events: events);

    expect(report.checkedAt, DateTime(2026, 12, 28, 10, 30));
    expect(report.isHealthy, isTrue);
    expect(report.errorCount, 0);
    expect(report.warningCount, 0);
    expect(report.eventCount, 1);
    expect(report.backupFileCount, 1);
    expect(report.checkedBackupFileCount, 1);
    expect(report.managedResourceCount, 1);
    expect(report.referencedResourceCount, 1);
    expect(report.orphanResourceCount, 0);
    expect(report.missingResourceCount, 0);
    expect(report.temporaryFileCount, 0);
    expect(report.stagingDirectoryCount, 0);
  });

  test('reports corrupt primary while confirming valid .bak', () async {
    final first = <CountdownEvent>[_event(id: 'first', title: '第一版')];
    final second = <CountdownEvent>[_event(id: 'second', title: '第二版')];
    await repository.save(first);
    await repository.save(second);
    await _primaryFile(temporaryRoot).writeAsString('{broken json');

    final report = await service.check(events: first);

    expect(report.isHealthy, isFalse);
    final issue = report.issues.singleWhere(
      (candidate) => candidate.code == 'primary_corrupt',
    );
    expect(issue.severity, DataHealthSeverity.error);
    expect(issue.detail, contains('备份文件 .bak 校验有效'));
    expect(issue.recommendation, contains('不要手动覆盖'));
  });

  test('reports corrupt .bak as a warning when primary is valid', () async {
    final first = <CountdownEvent>[_event(id: 'first', title: '第一版')];
    final second = <CountdownEvent>[_event(id: 'second', title: '第二版')];
    await repository.save(first);
    await repository.save(second);
    await File('${_primaryFile(temporaryRoot).path}.bak').writeAsString(
      '{"schemaVersion":2,"events":[],"integrity":{"algorithm":"sha256","digest":"bad"}}',
    );

    final report = await service.check(events: second);

    expect(report.isHealthy, isFalse);
    expect(report.errorCount, 0);
    final issue = report.issues.singleWhere(
      (candidate) => candidate.code == 'backup_corrupt',
    );
    expect(issue.severity, DataHealthSeverity.warning);
  });

  test('reports missing primary when a valid .bak is available', () async {
    final first = <CountdownEvent>[_event(id: 'first', title: '第一版')];
    final second = <CountdownEvent>[_event(id: 'second', title: '第二版')];
    await repository.save(first);
    await repository.save(second);
    await _primaryFile(temporaryRoot).delete();

    final report = await service.check(events: first);

    final issue = report.issues.singleWhere(
      (candidate) => candidate.code == 'primary_missing_backup_available',
    );
    expect(issue.detail, contains('1 条事件'));
    expect(issue.severity, DataHealthSeverity.warning);
  });

  test('reports in-memory events that were never persisted', () async {
    final report = await service.check(
      events: <CountdownEvent>[_event(id: 'memory', title: '未落盘')],
    );

    expect(
      report.issues.map((issue) => issue.code),
      contains('event_file_missing'),
    );
  });

  test(
    'detects valid and corrupt temporary files without touching them',
    () async {
      final events = <CountdownEvent>[_event(id: 'saved', title: '已保存')];
      await repository.save(events);
      final primary = _primaryFile(temporaryRoot);
      final temporary = File('${primary.path}.tmp');
      await temporary.writeAsString(
        CountdownStoreCodec.encode(<CountdownEvent>[
          _event(id: 'pending', title: '待恢复'),
        ]),
      );

      final validReport = await service.check(events: events);
      expect(
        validReport.issues.map((issue) => issue.code),
        contains('temporary_valid_pending'),
      );
      expect(validReport.temporaryFileCount, 1);
      expect(await temporary.exists(), isTrue);

      await temporary.writeAsString('{not valid json');
      final invalidReport = await service.check(events: events);
      final issue = invalidReport.issues.singleWhere(
        (candidate) => candidate.code == 'temporary_invalid_leftover',
      );
      expect(issue.recommendation, contains('不会自动删除'));
      expect(await temporary.exists(), isTrue);
    },
  );

  test(
    'validates schemaVersion 1 stores without requiring integrity metadata',
    () async {
      final event = _event(id: 'legacy', title: '旧版事件');
      await _primaryFile(temporaryRoot).parent.create(recursive: true);
      await _primaryFile(temporaryRoot).writeAsString(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[event.toJson()],
        }),
      );

      final report = await service.check(events: <CountdownEvent>[event]);

      expect(report.isHealthy, isTrue);
    },
  );

  test(
    'checks backup snapshots and reports corrupt or stale backup files',
    () async {
      final events = <CountdownEvent>[_event(id: 'saved', title: '已保存')];
      await repository.save(events);
      await repository.createBackupSnapshot(events);
      final backups = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}backups',
      );
      await File('${backups.path}${Platform.pathSeparator}broken.json')
          .writeAsString('{broken');
      await File('${backups.path}${Platform.pathSeparator}stale.json.tmp')
          .writeAsString('partial');

      final report = await service.check(events: events);

      expect(report.backupFileCount, 2);
      expect(report.checkedBackupFileCount, 1);
      expect(report.temporaryFileCount, 1);
      expect(
        report.issues.map((issue) => issue.code),
        containsAll(<String>[
          'backup_file_corrupt',
          'backup_temporary_leftover',
        ]),
      );
      expect(
        await File('${backups.path}${Platform.pathSeparator}broken.json')
            .exists(),
        isTrue,
      );
    },
  );

  test('reports pending import journal and staging leftovers without deleting them', () async {
    final workspace = Directory(
      '${temporaryRoot.path}${Platform.pathSeparator}countdown_days',
    );
    final backups = Directory(
      '${workspace.path}${Platform.pathSeparator}backups',
    );
    final staging = Directory(
      '${workspace.path}${Platform.pathSeparator}staging'
      '${Platform.pathSeparator}tx-1',
    );
    await backups.create(recursive: true);
    await staging.create(recursive: true);
    final journal = File(
      '${backups.path}${Platform.pathSeparator}full-import-journal.json',
    );
    await journal.writeAsString('{}');
    await File('${staging.path}${Platform.pathSeparator}staged.bin')
        .writeAsBytes(<int>[1]);

    final report = await service.check(events: const <CountdownEvent>[]);

    expect(report.stagingDirectoryCount, 1);
    expect(
      report.issues.map((issue) => issue.code),
      containsAll(<String>['import_journal_pending', 'staging_leftover']),
    );
    expect(
      report.issues
          .singleWhere((issue) => issue.code == 'import_journal_pending')
          .severity,
      DataHealthSeverity.error,
    );
    expect(await journal.exists(), isTrue);
    expect(await staging.exists(), isTrue);
  });

  test(
    'reports missing media references and orphan managed files read-only',
    () async {
      final coversDirectory = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}covers',
      );
      await coversDirectory.create(recursive: true);
      final validCover = File(
        '${coversDirectory.path}${Platform.pathSeparator}media_valid.png',
      );
      await validCover.writeAsBytes(<int>[1, 2]);
      final orphanCover = File(
        '${coversDirectory.path}${Platform.pathSeparator}media_orphan.png',
      );
      await orphanCover.writeAsBytes(<int>[3, 4]);
      final missingAudio = File(
        '${temporaryRoot.path}${Platform.pathSeparator}missing.ogg',
      );
      final events = <CountdownEvent>[
        _event(
          id: 'with-media',
          title: '带资源事件',
          coverImagePath: validCover.path,
          soundPath: missingAudio.path,
        ),
      ];
      await repository.save(events);

      final report = await service.check(events: events);

      expect(report.referencedResourceCount, 2);
      expect(report.missingResourceCount, 1);
      expect(report.managedResourceCount, 2);
      expect(report.orphanResourceCount, 1);
      expect(
        report.issues.map((issue) => issue.code),
        containsAll(<String>['missing_audio_references', 'orphan_resources']),
      );
      expect(await orphanCover.exists(), isTrue);
      expect(await validCover.exists(), isTrue);
    },
  );

  test(
    'skips resource reference scan when event data failed to load',
    () async {
      final coversDirectory = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}covers',
      );
      await coversDirectory.create(recursive: true);
      final orphan = File(
        '${coversDirectory.path}${Platform.pathSeparator}media_orphan.png',
      );
      await orphan.writeAsBytes(<int>[1]);

      final report = await service.check(
        events: const <CountdownEvent>[],
        hasReadError: true,
        readErrorMessage: '无法读取本地倒数日',
      );

      final issue = report.issues.singleWhere(
        (candidate) => candidate.code == 'resource_check_skipped',
      );
      expect(issue.detail, contains('无法读取本地倒数日'));
      expect(report.orphanResourceCount, 0);
      expect(report.managedResourceCount, 0);
      expect(await orphan.exists(), isTrue);
    },
  );

  test('does not treat a temporary symlink as a valid pending store', () async {
    final events = <CountdownEvent>[_event(id: 'saved', title: '已保存')];
    await repository.save(events);
    final primary = _primaryFile(temporaryRoot);
    final outside = File(
      '${temporaryRoot.path}${Platform.pathSeparator}outside-valid.json',
    );
    await outside.writeAsString(CountdownStoreCodec.encode(events));
    final temporary = File('${primary.path}.tmp');
    await Link(temporary.path).create(outside.path);

    final report = await service.check(events: events);

    expect(
      report.issues.map((issue) => issue.code),
      contains('temporary_unexpected_entry'),
    );
    expect(
      report.issues.map((issue) => issue.code),
      isNot(contains('temporary_valid_pending')),
    );
    expect(report.temporaryFileCount, 1);
    expect(report.status, DataHealthStatus.warning);
    expect(
      await FileSystemEntity.type(temporary.path, followLinks: false),
      FileSystemEntityType.link,
    );
    expect(await outside.exists(), isTrue);
    expect((await repository.load())!.single.id, 'saved');
  });

  test('derives normal, warning and error diagnostic status', () async {
    final events = <CountdownEvent>[_event(id: 'status', title: '状态')];
    await repository.save(events);
    await repository.save(events);
    expect(
      (await service.check(events: events)).status,
      DataHealthStatus.normal,
    );

    await File('${_primaryFile(temporaryRoot).path}.tmp').writeAsString('{bad');
    expect(
      (await service.check(events: events)).status,
      DataHealthStatus.warning,
    );

    await _primaryFile(temporaryRoot).writeAsString('{bad primary');
    expect(
      (await service.check(events: events)).status,
      DataHealthStatus.error,
    );
  });

  test(
    'reports preserved corrupt archives as warnings without hiding valid data',
    () async {
      final events = <CountdownEvent>[_event(id: 'live', title: '当前有效数据')];
      await repository.save(events);
      await repository.save(events);
      final primary = _primaryFile(temporaryRoot);
      await File('${primary.path}.corrupt').writeAsString('{old damage');
      await File('${primary.path}.corrupt.1').writeAsString('{second damage');
      await File('${primary.path}.bak.corrupt')
          .writeAsString('{old bak damage');

      final report = await service.check(events: events);

      expect(report.status, DataHealthStatus.warning);
      expect(report.errorCount, 0);
      expect(report.preservedArchiveCount, 3);
      final archiveIssue = report.issues.singleWhere(
        (issue) => issue.code == 'preserved_corrupt_archives',
      );
      expect(archiveIssue.severity, DataHealthSeverity.warning);
      expect(archiveIssue.fileState, contains('3'));
      expect(archiveIssue.hasUsableBackup, isTrue);
      expect(archiveIssue.impact, contains('不影响正常使用'));
      expect(
        report.issues.map((issue) => issue.code),
        isNot(contains('primary_corrupt')),
      );
      expect(
        report.issues.map((issue) => issue.code),
        isNot(contains('backup_corrupt')),
      );
      expect((await repository.load())!.single.id, 'live');
    },
  );

  test(
    'diagnostic export omits private event content and media names',
    () async {
      final events = <CountdownEvent>[
        CountdownEvent(
          id: 'private-1',
          title: '绝密标题内容',
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 1, 1),
          note: '私密个人备注',
          coverImagePath: '/tmp/private-secret-cover-name.png',
        ),
      ];
      await repository.save(events);

      final report = await service.check(events: events);
      final jsonText = jsonEncode(report.toDiagnosticJson());
      final plainText = report.toDiagnosticText();

      expect(report.missingResourceCount, 1);
      for (final exported in <String>[jsonText, plainText]) {
        expect(exported, contains(countdownAppVersion));
        expect(exported, contains('2'));
        expect(exported, isNot(contains('绝密标题内容')));
        expect(exported, isNot(contains('私密个人备注')));
        expect(exported, isNot(contains('private-secret-cover-name')));
        expect(exported, isNot(contains('private-1')));
      }
      final decoded = jsonDecode(
        jsonEncode(report.toDiagnosticJson()),
      ) as Map<String, dynamic>;
      expect(decoded['appVersion'], countdownAppVersion);
      expect(decoded['dataSchemaVersion'], 2);
      expect(decoded['issues'], isA<List<dynamic>>());
    },
  );

  test('reports unavailable directory provider without throwing', () async {
    final failing = DataHealthCheckService(
      directoryProvider: () async => throw StateError('no storage'),
    );

    final report = await failing.check(events: const <CountdownEvent>[]);

    expect(report.isHealthy, isFalse);
    expect(report.issues.single.code, 'health_check_unavailable');
    expect(report.issues.single.severity, DataHealthSeverity.error);
  });

  test(
    'backup snapshot diagnostics point at the failing snapshot file',
    () async {
      final events = <CountdownEvent>[_event(id: 'saved', title: '已保存')];
      await repository.save(events);
      await repository.createBackupSnapshot(events);
      final primary = _primaryFile(temporaryRoot);
      final backup = File('${primary.path}.bak');
      final backups = Directory(
        '${temporaryRoot.path}${Platform.pathSeparator}countdown_days'
        '${Platform.pathSeparator}backups',
      );
      final broken = File(
        '${backups.path}${Platform.pathSeparator}broken.json',
      );
      await broken.writeAsString('{broken');
      final oversized = File(
        '${backups.path}${Platform.pathSeparator}oversized.json',
      );
      final handle = await oversized.open(mode: FileMode.write);
      try {
        await handle.truncate(maximumHealthCheckBackupBytes + 1);
      } finally {
        await handle.close();
      }

      final report = await service.check(events: events);
      final corruptIssue = report.issues.singleWhere(
        (issue) => issue.code == 'backup_file_corrupt',
      );
      final oversizedIssue = report.issues.singleWhere(
        (issue) => issue.code == 'backup_unchecked_too_large',
      );

      expect(corruptIssue.filePath, broken.path);
      expect(oversizedIssue.filePath, oversized.path);
      expect(corruptIssue.filePath, isNot(backup.path));
      expect(oversizedIssue.filePath, isNot(backup.path));
      final decoded = jsonDecode(
        jsonEncode(report.toDiagnosticJson()),
      ) as Map<String, dynamic>;
      final issues = (decoded['issues'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        issues.singleWhere(
          (issue) => issue['code'] == 'backup_file_corrupt',
        )['location'],
        broken.path,
      );
      expect(
        issues.singleWhere(
          (issue) => issue['code'] == 'backup_unchecked_too_large',
        )['location'],
        oversized.path,
      );
    },
  );
}

File _primaryFile(Directory root) => File(
  '${root.path}${Platform.pathSeparator}countdown_days'
  '${Platform.pathSeparator}countdowns.v1.json',
);

CountdownEvent _event({
  required String id,
  required String title,
  DateTime? targetAt,
  String? coverImagePath,
  String? soundPath,
}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: targetAt ?? DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
    coverImagePath: coverImagePath,
    soundPath: soundPath,
  );
}
