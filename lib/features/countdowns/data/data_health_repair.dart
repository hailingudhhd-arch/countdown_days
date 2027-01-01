import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:crypto/crypto.dart';

const int _maximumRepairStoreBytes = 64 * 1024 * 1024;
const int _maximumRepairHistoryEntries = 50;
const int _maximumRepairSafetySnapshots = 10;
const int _maximumRepairSafetySnapshotBytes =
    _maximumRepairStoreBytes * 3 + 1024 * 1024;
const String _repairSnapshotsDirectoryName = 'repair-snapshots';
const int _repairSafetySnapshotVersion = 1;

/// Thrown by test hooks to model an abrupt process exit at a specific repair
/// boundary. [DataHealthRepairService.executeRepair] deliberately rethrows it
/// without rollback so tests can drive restart recovery paths.
class DataHealthRepairSimulatedProcessExit implements Exception {
  const DataHealthRepairSimulatedProcessExit([this.reason = 'simulated exit']);

  final String reason;

  @override
  String toString() => 'DataHealthRepairSimulatedProcessExit: $reason';
}

class DataHealthRepairException implements Exception {
  const DataHealthRepairException(this.message);

  final String message;

  @override
  String toString() => message;
}

class DataHealthRepairBusyException extends DataHealthRepairException {
  const DataHealthRepairBusyException(super.message);
}

class DataHealthRepairStalePlanException extends DataHealthRepairException {
  const DataHealthRepairStalePlanException(super.message);
}

enum DataHealthRepairKind {
  restorePrimaryFromBackup,
  rebuildBackupFromPrimary,
  promoteTemporaryToPrimary,
  restorePrimaryFromSnapshot,
}

extension DataHealthRepairKindLabel on DataHealthRepairKind {
  String get operationName => switch (this) {
    DataHealthRepairKind.restorePrimaryFromBackup => '从有效备份恢复主事件文件',
    DataHealthRepairKind.rebuildBackupFromPrimary => '用有效主文件重建损坏备份',
    DataHealthRepairKind.promoteTemporaryToPrimary => '将有效临时文件提升为主事件文件',
    DataHealthRepairKind.restorePrimaryFromSnapshot => '从所选恢复源恢复主事件文件',
  };
}

enum DataHealthRecoverySourceKind { temporary, backup, snapshot }

extension DataHealthRecoverySourceKindLabel on DataHealthRecoverySourceKind {
  String get label => switch (this) {
    DataHealthRecoverySourceKind.temporary => '临时文件（.tmp）',
    DataHealthRecoverySourceKind.backup => '上一版本备份（.bak）',
    DataHealthRecoverySourceKind.snapshot => '历史备份快照（backups/）',
  };
}

/// A validated, read-only local file that can restore a missing or corrupt
/// primary event store. Paths are limited to the managed workspace.
class DataHealthRecoverySource {
  const DataHealthRecoverySource({
    required this.path,
    required this.kind,
    required this.eventCount,
    required this.sha256,
    required this.modifiedAt,
  });

  final String path;
  final DataHealthRecoverySourceKind kind;
  final int eventCount;
  final String sha256;
  final DateTime modifiedAt;

  String get fileName {
    final separator = Platform.pathSeparator;
    final index = path.lastIndexOf(separator);
    return index < 0 ? path : path.substring(index + 1);
  }

  String get label => kind.label;
}

class DataHealthRepairStep {
  const DataHealthRepairStep({
    required this.stepId,
    required this.diagnosticId,
    required this.kind,
    required this.affectedFile,
    required this.sourceFile,
    required this.sourceEventCount,
    required this.sourceSha256,
    required this.targetWasPresent,
    required this.possibleLoss,
    required this.failureHandling,
    this.targetBeforeSha256,
    this.preservedOriginalPath,
  });

  final String stepId;
  final String diagnosticId;
  final DataHealthRepairKind kind;
  final String affectedFile;
  final String sourceFile;
  final int sourceEventCount;
  final String sourceSha256;
  final bool targetWasPresent;
  final String? targetBeforeSha256;
  final String? preservedOriginalPath;
  final String possibleLoss;
  final String failureHandling;

  String get title => kind.operationName;
}

class DataHealthRepairPlan {
  const DataHealthRepairPlan({
    required this.planId,
    required this.generatedAt,
    required this.report,
    required this.steps,
    required this.unrecoverableIssues,
    required this.dataFingerprint,
  });

  final String planId;
  final DateTime generatedAt;
  final DataHealthReport report;
  final List<DataHealthRepairStep> steps;
  final List<DataHealthIssue> unrecoverableIssues;
  final String dataFingerprint;

  bool get canExecute => steps.isNotEmpty;
  List<String> get sourceFiles =>
      List<String>.unmodifiable(steps.map((step) => step.sourceFile));
  List<String> get targetFiles =>
      List<String>.unmodifiable(steps.map((step) => step.affectedFile));
  List<String> get preservedFiles => List<String>.unmodifiable(
    steps.map((step) => step.preservedOriginalPath).whereType<String>(),
  );
}

class DataHealthRepairFileRecord {
  const DataHealthRepairFileRecord({
    required this.path,
    required this.role,
    required this.beforeSha256,
    required this.afterSha256,
  });

  final String path;
  final String role;
  final String? beforeSha256;
  final String? afterSha256;

  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'role': role,
    'beforeSha256': beforeSha256,
    'afterSha256': afterSha256,
  };
}

class DataHealthRepairResult {
  const DataHealthRepairResult({
    required this.taskId,
    required this.planId,
    required this.success,
    required this.verified,
    required this.rolledBack,
    required this.message,
    required this.logPath,
    this.snapshotPath,
    this.postRepairReport,
  });

  final String taskId;
  final String planId;
  final bool success;
  final bool verified;
  final bool rolledBack;
  final String message;
  final String logPath;
  final String? snapshotPath;
  final DataHealthReport? postRepairReport;
}

class DataHealthRepairRecoveryResult {
  const DataHealthRepairRecoveryResult({
    this.handled = false,
    this.taskId,
    this.message = '',
  });

  final bool handled;
  final String? taskId;
  final String message;
}

class DataHealthRepairService {
  DataHealthRepairService({
    required this.directoryProvider,
    DateTime Function()? clock,
    this.afterStepCommitted,
    this.beforeSafetySnapshotWritten,
    this.afterStepWritten,
    this.afterPromotedTemporaryRemoved,
    this.afterCommitPoint,
  }) : _clock = clock ?? DateTime.now;

  static const String _storeFileName = 'countdowns.v1.json';

  final CountdownDirectoryProvider directoryProvider;
  final DateTime Function() _clock;

  /// Optional test hook invoked after a step is committed and journaled.
  final Future<void> Function(DataHealthRepairStep step)? afterStepCommitted;

  /// Optional test hook invoked immediately before the pre-repair safety
  /// snapshot is written. Throwing here models a snapshot persistence failure.
  final Future<void> Function(String snapshotPath)? beforeSafetySnapshotWritten;

  /// Optional test hook invoked after a target was replaced and read back, but
  /// before the journal marks the operation completed.
  final Future<void> Function(DataHealthRepairStep step)? afterStepWritten;

  /// Optional test hook invoked after a promoted temporary source is removed,
  /// before the mandatory post-repair verification.
  final Future<void> Function(DataHealthRepairStep step)?
  afterPromotedTemporaryRemoved;

  /// Optional test hook invoked after the committed journal is durable but
  /// before history/cleanup. Throwing models a crash after the commit point.
  final Future<void> Function()? afterCommitPoint;
  int _planSequence = 0;
  int _taskSequence = 0;
  bool _busy = false;

  /// Lists validated recovery sources without modifying or deleting any file.
  /// Includes a valid `.tmp`, a valid `.bak`, and valid JSON snapshots under
  /// `backups/`. Invalid, oversized, journal, and history files are omitted.
  Future<List<DataHealthRecoverySource>> listRecoverySources() async {
    final workspace = await _workspaceDirectory(create: false);
    final primary = File(_join(workspace.path, _storeFileName));
    final temporary = File('${primary.path}.tmp');
    final backup = File('${primary.path}.bak');
    final sources = <DataHealthRecoverySource>[];

    Future<void> addIfValid(
      File file,
      DataHealthRecoverySourceKind kind,
    ) async {
      final probe = await _probe(file);
      if (probe.state != _ProbeState.valid || probe.sha256 == null) {
        return;
      }
      sources.add(
        DataHealthRecoverySource(
          path: file.path,
          kind: kind,
          eventCount: probe.eventCount,
          sha256: probe.sha256!,
          modifiedAt:
              probe.modifiedAt ?? DateTime.fromMillisecondsSinceEpoch(0),
        ),
      );
    }

    await addIfValid(temporary, DataHealthRecoverySourceKind.temporary);
    await addIfValid(backup, DataHealthRecoverySourceKind.backup);

    final backupsDirectory = Directory(_join(workspace.path, 'backups'));
    if (await backupsDirectory.exists()) {
      try {
        await for (final entity in backupsDirectory.list(followLinks: false)) {
          if (entity is! File) {
            continue;
          }
          final name = _baseName(entity.path);
          if (!name.endsWith('.json') ||
              name == dataHealthRepairJournalFileName ||
              name == dataHealthRepairHistoryFileName ||
              name == 'full-import-journal.json') {
            continue;
          }
          await addIfValid(entity, DataHealthRecoverySourceKind.snapshot);
        }
      } on FileSystemException {
        // A missing/unreadable backups directory simply yields no snapshots;
        // the health report separately surfaces permission problems.
      }
    }

    int priority(DataHealthRecoverySource source) => switch (source.kind) {
      DataHealthRecoverySourceKind.temporary => 0,
      DataHealthRecoverySourceKind.backup => 1,
      DataHealthRecoverySourceKind.snapshot => 2,
    };
    sources.sort((left, right) {
      final byKind = priority(left).compareTo(priority(right));
      if (byKind != 0) {
        return byKind;
      }
      final byTime = right.modifiedAt.compareTo(left.modifiedAt);
      if (byTime != 0) {
        return byTime;
      }
      return left.fileName.compareTo(right.fileName);
    });
    return List<DataHealthRecoverySource>.unmodifiable(sources);
  }

  Future<DataHealthRepairPlan> buildPlan({
    required DataHealthReport report,
    DataHealthRecoverySource? recoverySource,
  }) async {
    final workspace = await _workspaceDirectory(create: false);
    final primary = File(_join(workspace.path, _storeFileName));
    final backup = File('${primary.path}.bak');
    final temporary = File('${primary.path}.tmp');
    final primaryProbe = await _probe(primary);
    final backupProbe = await _probe(backup);
    final temporaryProbe = await _probe(temporary);

    final generatedAt = _clock();
    _planSequence += 1;
    final planId =
        'plan-${generatedAt.toUtc().microsecondsSinceEpoch}-$_planSequence';
    final issuesByCode = <String, DataHealthIssue>{
      for (final issue in report.issues) issue.code: issue,
    };
    final steps = <DataHealthRepairStep>[];

    if (recoverySource != null) {
      if (primaryProbe.state == _ProbeState.valid) {
        throw const DataHealthRepairException(
          '当前主事件文件校验有效，不需要用历史恢复源覆盖；如需回退到旧快照，请先备份当前数据后再手动处理。',
        );
      }
      if (primaryProbe.state == _ProbeState.unsupportedVersion) {
        throw const DataHealthRepairException(
          '当前主事件文件由当前应用不支持的数据版本写入，不能生成覆盖修复计划；'
          '请升级应用后再处理，不要用旧备份覆盖该文件。',
        );
      }
      if (primaryProbe.state == _ProbeState.unreadable) {
        throw const DataHealthRepairException(
          '当前主事件文件无法读取，不能生成覆盖修复计划；请先检查文件权限、磁盘状态或是否被其他程序占用。',
        );
      }
      final selectedFile = File(recoverySource.path);
      _validateRecoverySourcePath(selectedFile, workspace);
      final selectedProbe = await _probe(selectedFile);
      if (selectedProbe.state != _ProbeState.valid ||
          selectedProbe.sha256 != recoverySource.sha256) {
        throw const DataHealthRepairStalePlanException(
          '所选恢复源已变化或不再通过完整性校验，请重新选择恢复源。',
        );
      }
      final selectedAbs = selectedFile.absolute.path;
      final selectedKind = selectedAbs == temporary.absolute.path
          ? DataHealthRepairKind.promoteTemporaryToPrimary
          : selectedAbs == backup.absolute.path
          ? DataHealthRepairKind.restorePrimaryFromBackup
          : DataHealthRepairKind.restorePrimaryFromSnapshot;
      final diagnosticId = _firstPresentCode(issuesByCode, const <String>[
        'primary_corrupt',
        'primary_missing_backup_available',
        'event_file_missing',
        'temporary_valid_pending',
      ], fallback: 'primary_corrupt');
      final possibleLoss = switch (selectedKind) {
        DataHealthRepairKind.promoteTemporaryToPrimary =>
          '所选临时文件将提升为主事件文件（${selectedProbe.eventCount} 条事件）；'
              '原主文件内容如存在会保留为 .corrupt 归档，临时文件在复验通过后清理。',
        DataHealthRepairKind.restorePrimaryFromBackup =>
          '主文件中无法通过完整性校验的内容不会进入正式数据，原始主文件会保留为 .corrupt 归档；'
              '正式事件将恢复为所选 .bak 备份中的 ${selectedProbe.eventCount} 条。',
        DataHealthRepairKind.restorePrimaryFromSnapshot =>
          '主文件中无法通过完整性校验的内容不会进入正式数据，原始主文件会保留为 .corrupt 归档；'
              '正式事件将恢复为所选历史快照中的 ${selectedProbe.eventCount} 条，所选快照文件本身不会被修改或删除。',
        DataHealthRepairKind.rebuildBackupFromPrimary => '',
      };
      steps.add(
        DataHealthRepairStep(
          stepId: 'restore-primary-from-selected-source',
          diagnosticId: diagnosticId,
          kind: selectedKind,
          affectedFile: primary.path,
          sourceFile: selectedFile.path,
          sourceEventCount: selectedProbe.eventCount,
          sourceSha256: selectedProbe.sha256!,
          targetWasPresent: primaryProbe.state == _ProbeState.corrupt,
          targetBeforeSha256: primaryProbe.sha256,
          preservedOriginalPath: primaryProbe.state == _ProbeState.corrupt
              ? await _nextCorruptArchivePath(primary)
              : null,
          possibleLoss: possibleLoss,
          failureHandling:
              '任一步骤失败会恢复修复前的主文件；若回滚失败则保留 .corrupt 归档、所选恢复源与修复日志，'
              '可重新选择其他有效恢复源或使用完整备份恢复。',
        ),
      );
    } else if (primaryProbe.state == _ProbeState.corrupt ||
        primaryProbe.state == _ProbeState.missing) {
      // A corrupt/missing primary is restored from the most authoritative valid
      // source (valid temporary first, matching repository crash recovery,
      // otherwise the valid .bak).
      if (temporaryProbe.state == _ProbeState.valid) {
        final diagnosticId = _firstPresentCode(issuesByCode, const <String>[
          'primary_corrupt',
          'primary_missing_backup_available',
          'temporary_valid_pending',
        ], fallback: 'temporary_valid_pending');
        steps.add(
          DataHealthRepairStep(
            stepId: 'promote-temp-primary',
            diagnosticId: diagnosticId,
            kind: DataHealthRepairKind.promoteTemporaryToPrimary,
            affectedFile: primary.path,
            sourceFile: temporary.path,
            sourceEventCount: temporaryProbe.eventCount,
            sourceSha256: temporaryProbe.sha256!,
            targetWasPresent: primaryProbe.state == _ProbeState.corrupt,
            targetBeforeSha256: primaryProbe.sha256,
            preservedOriginalPath: primaryProbe.state == _ProbeState.corrupt
                ? await _nextCorruptArchivePath(primary)
                : null,
            possibleLoss:
                '未完成写入的临时文件将提升为主事件文件（${temporaryProbe.eventCount} 条事件）；'
                '原主文件内容如存在会保留为 .corrupt 归档，临时文件在复验通过后清理。',
            failureHandling:
                '任一步骤失败会恢复修复前的主文件；若回滚失败则保留 .corrupt 归档、临时文件与修复日志，可手动使用完整备份恢复。',
          ),
        );
      } else if (backupProbe.state == _ProbeState.valid) {
        final diagnosticId = _firstPresentCode(issuesByCode, const <String>[
          'primary_corrupt',
          'primary_missing_backup_available',
        ], fallback: 'primary_corrupt');
        steps.add(
          DataHealthRepairStep(
            stepId: 'restore-primary-from-backup',
            diagnosticId: diagnosticId,
            kind: DataHealthRepairKind.restorePrimaryFromBackup,
            affectedFile: primary.path,
            sourceFile: backup.path,
            sourceEventCount: backupProbe.eventCount,
            sourceSha256: backupProbe.sha256!,
            targetWasPresent: primaryProbe.state == _ProbeState.corrupt,
            targetBeforeSha256: primaryProbe.sha256,
            preservedOriginalPath: primaryProbe.state == _ProbeState.corrupt
                ? await _nextCorruptArchivePath(primary)
                : null,
            possibleLoss:
                '主文件中无法通过完整性校验的内容不会进入正式数据，原始主文件会保留为 .corrupt 归档；'
                '正式事件将恢复为 .bak 备份中的 ${backupProbe.eventCount} 条。',
            failureHandling: '任一步骤失败会把原始主文件恢复回原位；若回滚失败则保留 .corrupt 归档与修复日志，可手动用 .bak 或完整备份恢复。',
          ),
        );
      }
    } else if (primaryProbe.state == _ProbeState.valid &&
        backupProbe.state == _ProbeState.corrupt) {
      if (issuesByCode.containsKey('backup_corrupt')) {
        steps.add(
          DataHealthRepairStep(
            stepId: 'rebuild-backup-from-primary',
            diagnosticId: 'backup_corrupt',
            kind: DataHealthRepairKind.rebuildBackupFromPrimary,
            affectedFile: backup.path,
            sourceFile: primary.path,
            sourceEventCount: primaryProbe.eventCount,
            sourceSha256: primaryProbe.sha256!,
            targetWasPresent: true,
            targetBeforeSha256: backupProbe.sha256,
            preservedOriginalPath: await _nextCorruptArchivePath(backup),
            possibleLoss:
                '损坏的 .bak 会被替换为当前有效主文件的副本（${primaryProbe.eventCount} 条事件）；'
                '原损坏备份会先保留为 .corrupt 归档，不会彻底丢弃。',
            failureHandling: '重建失败会把原 .bak 恢复回原位；若回滚失败则保留 .corrupt 归档与修复日志，可手动复制主文件或使用完整备份恢复。',
          ),
        );
      }
    }

    final plannedIds = steps.map((step) => step.diagnosticId).toSet();
    final unrecoverable = report.issues
        .where((issue) => !plannedIds.contains(issue.code))
        .toList(growable: false);
    return DataHealthRepairPlan(
      planId: planId,
      generatedAt: generatedAt,
      report: report,
      steps: List<DataHealthRepairStep>.unmodifiable(steps),
      unrecoverableIssues: unrecoverable,
      dataFingerprint: _fingerprint(
        primary: primaryProbe,
        backup: backupProbe,
        temporary: temporaryProbe,
      ),
    );
  }

  Future<DataHealthRepairResult> executeRepair({
    required DataHealthRepairPlan plan,
  }) async {
    if (_busy) {
      throw const DataHealthRepairBusyException(
        '已有数据修复任务正在进行，请等待当前任务完成，不要连续点击修复。',
      );
    }
    _busy = true;
    final startedAt = _clock();
    _taskSequence += 1;
    final taskId =
        'repair-${startedAt.toUtc().microsecondsSinceEpoch}-$_taskSequence';
    final workspace = await _workspaceDirectory(create: true);
    final backupsDirectory = Directory(_join(workspace.path, 'backups'));
    final snapshotsDirectory = Directory(
      _join(backupsDirectory.path, _repairSnapshotsDirectoryName),
    );
    final journalFile = File(
      _join(backupsDirectory.path, dataHealthRepairJournalFileName),
    );
    final lockFile = File(
      _join(backupsDirectory.path, dataHealthRepairLockFileName),
    );
    final historyFile = File(
      _join(backupsDirectory.path, dataHealthRepairHistoryFileName),
    );
    File? acquiredLock;
    try {
      await backupsDirectory.create(recursive: true);
      try {
        await lockFile.create(exclusive: true);
        await lockFile.writeAsString(
          jsonEncode(<String, Object>{
            'taskId': taskId,
            'startedAt': startedAt.toUtc().toIso8601String(),
          }),
          flush: true,
        );
        acquiredLock = lockFile;
      } on Object {
        throw const DataHealthRepairBusyException(
          '检测到另一个数据修复任务正在运行，请等待其结束后重新检查。',
        );
      }
      if (!plan.canExecute) {
        throw const DataHealthRepairException('当前健康检查结果没有可自动执行的修复步骤。');
      }
      if (await journalFile.exists() ||
          await _pendingReplaceBackup(journalFile).exists()) {
        throw const DataHealthRepairStalePlanException(
          '检测到上次未完成的数据修复日志，请先重新启动应用完成识别后再试。',
        );
      }

      final primary = File(_join(workspace.path, _storeFileName));
      final backup = File('${primary.path}.bak');
      final temporary = File('${primary.path}.tmp');
      final currentFingerprint = _fingerprint(
        primary: await _probe(primary),
        backup: await _probe(backup),
        temporary: await _probe(temporary),
      );
      if (currentFingerprint != plan.dataFingerprint) {
        throw const DataHealthRepairStalePlanException(
          '数据文件在生成修复计划后已经发生变化，旧修复计划已失效，请重新运行健康检查并确认新的修复计划。',
        );
      }

      final originals = <String, Uint8List?>{};
      final plannedSteps = <_PreparedStep>[];
      for (final step in plan.steps) {
        final target = File(step.affectedFile);
        final targetType = await FileSystemEntity.type(
          target.path,
          followLinks: false,
        );
        if (targetType != FileSystemEntityType.notFound &&
            targetType != FileSystemEntityType.file) {
          throw DataHealthRepairException(
            '修复目标不是普通文件，已拒绝修复：${step.affectedFile}',
          );
        }
        final source = File(step.sourceFile);
        final sourceBytes = await _readRepairFile(source, step.sourceFile);
        if (_sha256Hex(sourceBytes) != step.sourceSha256) {
          throw const DataHealthRepairStalePlanException(
            '修复来源文件内容已变化，旧修复计划已失效，请重新检查。',
          );
        }
        try {
          CountdownStoreCodec.decode(utf8.decode(sourceBytes));
        } on Object {
          throw DataHealthRepairException('修复来源文件无法通过完整性校验：${step.sourceFile}');
        }
        final existingTarget = targetType == FileSystemEntityType.file;
        if (existingTarget != step.targetWasPresent) {
          throw const DataHealthRepairStalePlanException(
            '修复目标文件状态与计划不一致，旧修复计划已失效，请重新检查。',
          );
        }
        final originalBytes = existingTarget
            ? await _readRepairFile(target, target.path)
            : null;
        originals[step.stepId] = originalBytes;
        plannedSteps.add(_PreparedStep(step: step, sourceBytes: sourceBytes));
      }

      // Persist and verify an independent pre-repair safety snapshot before
      // any journal or target mutation. A snapshot failure aborts the repair
      // with every original file still untouched.
      final _RepairSafetySnapshot snapshot;
      try {
        snapshot = await _writeRepairSafetySnapshot(
          workspace: workspace,
          taskId: taskId,
          plan: plan,
          plannedSteps: plannedSteps,
          originals: originals,
          snapshotsDirectory: snapshotsDirectory,
          capturedAt: startedAt,
          onBeforeWrite: beforeSafetySnapshotWritten,
        );
      } on DataHealthRepairException {
        rethrow;
      } on Object catch (error) {
        throw DataHealthRepairException(
          '无法创建恢复前安全快照，已取消修复且未修改任何数据：${_describe(error)}',
        );
      }

      final journal = <String, Object?>{
        'journalVersion': 2,
        'taskId': taskId,
        'planId': plan.planId,
        'operationType': 'health_repair',
        'status': 'inProgress',
        'phase': 'prepared',
        'commitPoint': false,
        'startedAt': startedAt.toUtc().toIso8601String(),
        'completedAt': null,
        'committedAt': null,
        'result': 'inProgress',
        'snapshotPath': snapshot.path,
        'snapshotSha256': snapshot.sha256,
        'files': <Map<String, Object?>>[
          for (final step in plan.steps)
            DataHealthRepairFileRecord(
              path: step.affectedFile,
              role: 'target',
              beforeSha256: step.targetBeforeSha256,
              afterSha256: step.sourceSha256,
            ).toJson(),
        ],
        'operations': <Map<String, Object?>>[
          for (final step in plan.steps)
            <String, Object?>{
              'stepId': step.stepId,
              'kind': step.kind.name,
              'diagnosticId': step.diagnosticId,
              'targetPath': step.affectedFile,
              'sourcePath': step.sourceFile,
              'preservedOriginalPath': step.preservedOriginalPath,
              'beforeSha256': step.targetBeforeSha256,
              'afterSha256': step.sourceSha256,
              'completed': false,
            },
        ],
      };
      await _writeJsonAtomically(journalFile, journal);

      final touchedSteps = <DataHealthRepairStep>[];
      final afterDigests = <String, String>{};
      final promotedTemps = <String, Uint8List>{};
      var commitPointReached = false;
      DataHealthReport? postReport;
      try {
        for (final prepared in plannedSteps) {
          final step = prepared.step;
          final target = File(step.affectedFile);
          if (step.targetWasPresent) {
            final preserved = await preserveDamagedRegularFile(
              target,
              suffix: target.path.endsWith('.bak')
                  ? '.bak.corrupt'
                  : '.corrupt',
            );
            if (!preserved) {
              throw DataHealthRepairException(
                '无法保留修复前的原始文件，已停止修复：${step.affectedFile}',
              );
            }
          }
          touchedSteps.add(step);
          await _atomicReplaceBytes(target, prepared.sourceBytes, taskId);
          final written = await target.readAsBytes();
          final digest = _sha256Hex(written);
          if (digest != step.sourceSha256) {
            throw DataHealthRepairException('写入后校验失败：${step.affectedFile}');
          }
          try {
            CountdownStoreCodec.decode(utf8.decode(written));
          } on Object {
            throw DataHealthRepairException(
              '写入后的文件无法通过数据校验：${step.affectedFile}',
            );
          }
          final afterWritten = afterStepWritten;
          if (afterWritten != null) {
            await afterWritten(step);
          }
          afterDigests[step.stepId] = digest;
          _markJournalOperationCompleted(journal, step.stepId, digest);
          journal['phase'] = 'applying';
          await _writeJsonAtomically(journalFile, journal);
          if (afterStepCommitted != null) {
            await afterStepCommitted!(step);
          }
        }

        // Promoted temporary files are superseded once written to primary;
        // remove them before the re-check so temporary_valid_pending can be
        // verified as resolved. They are restored from memory or the safety
        // snapshot if verification fails or the app exits before commit.
        for (final prepared in plannedSteps) {
          if (prepared.step.kind ==
              DataHealthRepairKind.promoteTemporaryToPrimary) {
            promotedTemps[prepared.step.stepId] = prepared.sourceBytes;
            await _deleteFileQuietly(File(prepared.step.sourceFile));
            final afterRemoved = afterPromotedTemporaryRemoved;
            if (afterRemoved != null) {
              await afterRemoved(prepared.step);
            }
          }
        }

        // Mandatory re-check: a successful write alone never declares repair
        // success. The planned diagnostics must disappear from a fresh check.
        postReport = await _runHealthCheck(workspace);
        final remainingCodes = postReport.issues
            .map((issue) => issue.code)
            .toSet();
        final plannedIds = plan.steps.map((step) => step.diagnosticId).toSet();
        var filesStillMatch = true;
        for (final step in plan.steps) {
          final target = File(step.affectedFile);
          try {
            final bytes = await target.readAsBytes();
            if (_sha256Hex(bytes) != step.sourceSha256) {
              filesStillMatch = false;
            }
          } on Object {
            filesStillMatch = false;
          }
        }
        final verified =
            filesStillMatch && remainingCodes.intersection(plannedIds).isEmpty;
        if (!verified) {
          var rolledBack = await _rollbackSteps(
            steps: touchedSteps,
            originals: originals,
            afterDigests: afterDigests,
            taskId: taskId,
          );
          if (!await _restorePromotedTemporaryFiles(
            plan.steps,
            promotedTemps,
            taskId,
          )) {
            rolledBack = false;
          }
          final completedAt = _clock();
          final message = filesStillMatch
              ? '写入已完成，但重新运行健康检查后问题仍存在，已回滚本次修复。'
              : '修复过程中目标文件被其他模块或外部程序覆盖，已停止并尝试恢复修复前状态。';
          try {
            await _recordHistory(
              historyFile: historyFile,
              taskId: taskId,
              planId: plan.planId,
              startedAt: startedAt,
              completedAt: completedAt,
              result: rolledBack
                  ? 'verification_failed'
                  : 'verification_failed_rollback_incomplete',
              message: message,
              steps: plan.steps,
              afterDigests: afterDigests,
              snapshotPath: snapshot.path,
              snapshotSha256: snapshot.sha256,
            );
            await _deleteFileQuietly(journalFile);
          } on Object {
            // Keep the journal and snapshot for restart recovery rather than
            // masking the verification failure.
          }
          await _pruneRepairSafetySnapshots(
            snapshotsDirectory,
            keepPath: snapshot.path,
          );
          return DataHealthRepairResult(
            taskId: taskId,
            planId: plan.planId,
            success: false,
            verified: false,
            rolledBack: rolledBack,
            message: message,
            logPath: historyFile.path,
            snapshotPath: snapshot.path,
            postRepairReport: postReport,
          );
        }

        final completedAt = _clock();
        journal['status'] = 'committed';
        journal['phase'] = 'committed';
        journal['commitPoint'] = true;
        journal['committedAt'] = completedAt.toUtc().toIso8601String();
        journal['result'] = 'completed';
        await _writeJsonAtomically(journalFile, journal);
        // From here on the repair is committed. History persistence, snapshot
        // pruning and cleanup failures must never roll back verified data.
        commitPointReached = true;
        final afterCommit = afterCommitPoint;
        if (afterCommit != null) {
          await afterCommit();
        }
        var historyRecorded = true;
        String? historyError;
        try {
          await _recordHistory(
            historyFile: historyFile,
            taskId: taskId,
            planId: plan.planId,
            startedAt: startedAt,
            completedAt: completedAt,
            result: 'completed',
            message: '修复完成并已通过健康检查复验。',
            steps: plan.steps,
            afterDigests: afterDigests,
            snapshotPath: snapshot.path,
            snapshotSha256: snapshot.sha256,
          );
        } on Object catch (error) {
          historyRecorded = false;
          historyError = _describe(error);
        }
        if (historyRecorded) {
          await _deleteFileQuietly(journalFile);
          await _deleteFileQuietly(_pendingReplaceBackup(journalFile));
        }
        await _pruneRepairSafetySnapshots(
          snapshotsDirectory,
          keepPath: snapshot.path,
        );
        final message = historyRecorded
            ? '数据修复完成，且重新运行的健康检查确认相关异常已消除；恢复前安全快照已保留。'
            : '数据修复已提交并通过健康检查复验，但修复历史记录写入失败（${historyError ?? '未知错误'}）；已保留提交日志供下次启动归档。';
        return DataHealthRepairResult(
          taskId: taskId,
          planId: plan.planId,
          success: true,
          verified: true,
          rolledBack: false,
          message: message,
          logPath: historyFile.path,
          snapshotPath: snapshot.path,
          postRepairReport: postReport,
        );
      } on DataHealthRepairSimulatedProcessExit {
        rethrow;
      } on Object catch (error) {
        if (commitPointReached) {
          // A post-commit hook or cleanup error cannot invalidate committed
          // data; retain the committed journal for the next startup to finish.
          return DataHealthRepairResult(
            taskId: taskId,
            planId: plan.planId,
            success: true,
            verified: true,
            rolledBack: false,
            message:
                '数据修复已提交并通过健康检查复验，但提交后处理出现异常（${_describe(error)}）；已保留提交日志与安全快照供下次启动收尾。',
            logPath: historyFile.path,
            snapshotPath: snapshot.path,
            postRepairReport: postReport,
          );
        }
        var rolledBack = await _rollbackSteps(
          steps: touchedSteps,
          originals: originals,
          afterDigests: afterDigests,
          taskId: taskId,
        );
        if (!await _restorePromotedTemporaryFiles(
          plan.steps,
          promotedTemps,
          taskId,
        )) {
          rolledBack = false;
        }
        final completedAt = _clock();
        final message =
            '数据修复失败，${rolledBack ? '已恢复修复前文件。' : '自动回滚未完全成功，请保留修复日志并使用完整备份恢复。'}'
            '原因：${_describe(error)}';
        try {
          await _recordHistory(
            historyFile: historyFile,
            taskId: taskId,
            planId: plan.planId,
            startedAt: startedAt,
            completedAt: completedAt,
            result: rolledBack
                ? 'failed_rolled_back'
                : 'failed_rollback_incomplete',
            message: message,
            steps: plan.steps,
            afterDigests: afterDigests,
            snapshotPath: snapshot.path,
            snapshotSha256: snapshot.sha256,
          );
          await _deleteFileQuietly(journalFile);
        } on Object {
          // Keep journal + safety snapshot for the next startup to recover.
        }
        await _pruneRepairSafetySnapshots(
          snapshotsDirectory,
          keepPath: snapshot.path,
        );
        return DataHealthRepairResult(
          taskId: taskId,
          planId: plan.planId,
          success: false,
          verified: false,
          rolledBack: rolledBack,
          message: message,
          logPath: historyFile.path,
          snapshotPath: snapshot.path,
          postRepairReport: postReport,
        );
      }
    } on DataHealthRepairException {
      // Before a journal exists no target has been mutated, so rethrowing is
      // safe. Once a journal exists all errors are handled by the transaction
      // block above and the journal is retained for restart recovery.
      rethrow;
    } finally {
      if (acquiredLock != null) {
        await _deleteFileQuietly(acquiredLock);
      }
      _busy = false;
    }
  }

  /// Recognizes a repair that was interrupted by an app exit or process crash.
  ///
  /// Version 2 journals carry a verified pre-repair safety snapshot. An
  /// uncommitted repair is rolled back to that snapshot before the journal is
  /// archived; a committed repair is never rolled back and only finishes
  /// history/cleanup. Legacy version 1 journals without a snapshot are
  /// archived without touching current data, matching older behavior.
  Future<DataHealthRepairRecoveryResult> recoverInterruptedRepair() async {
    final workspace = await _workspaceDirectory(create: false);
    final backupsDirectory = Directory(_join(workspace.path, 'backups'));
    final journalFile = File(
      _join(backupsDirectory.path, dataHealthRepairJournalFileName),
    );
    final lockFile = File(
      _join(backupsDirectory.path, dataHealthRepairLockFileName),
    );
    final historyFile = File(
      _join(backupsDirectory.path, dataHealthRepairHistoryFileName),
    );
    await _restorePendingReplaceBackupIfNeeded(journalFile);
    if (!await journalFile.exists()) {
      return const DataHealthRepairRecoveryResult();
    }
    final String raw;
    try {
      raw = await journalFile.readAsString();
    } on Object catch (error) {
      throw DataHealthRepairException('无法读取数据修复日志，已保留现场：${_describe(error)}');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object {
      throw const DataHealthRepairException('数据修复日志无法解析，已保留现场，请勿删除该日志并检查存储状态。');
    }
    if (decoded is! Map<String, dynamic> ||
        (decoded['journalVersion'] != 1 && decoded['journalVersion'] != 2) ||
        decoded['taskId'] is! String) {
      throw const DataHealthRepairException('数据修复日志格式无效，已保留现场，请勿删除该日志。');
    }
    final taskId = decoded['taskId']! as String;
    final planId = decoded['planId'] is String
        ? decoded['planId']! as String
        : '';
    final startedAt =
        DateTime.tryParse(decoded['startedAt'] as String? ?? '')?.toUtc() ??
        _clock().toUtc();
    final completedAt = _clock();
    if (decoded['journalVersion'] == 1) {
      return _recoverLegacyV1Repair(
        decoded: decoded,
        taskId: taskId,
        planId: planId,
        startedAt: startedAt,
        completedAt: completedAt,
        backupsDirectory: backupsDirectory,
        journalFile: journalFile,
        lockFile: lockFile,
        historyFile: historyFile,
      );
    }
    if (decoded['status'] == 'committed') {
      return _recoverCommittedRepair(
        decoded: decoded,
        taskId: taskId,
        planId: planId,
        startedAt: startedAt,
        completedAt: completedAt,
        backupsDirectory: backupsDirectory,
        journalFile: journalFile,
        lockFile: lockFile,
        historyFile: historyFile,
      );
    }
    return _recoverInProgressRepairV2(
      workspace: workspace,
      decoded: decoded,
      taskId: taskId,
      planId: planId,
      startedAt: startedAt,
      backupsDirectory: backupsDirectory,
      journalFile: journalFile,
      lockFile: lockFile,
      historyFile: historyFile,
    );
  }

  Future<DataHealthRepairRecoveryResult> _recoverLegacyV1Repair({
    required Map<String, dynamic> decoded,
    required String taskId,
    required String planId,
    required DateTime startedAt,
    required DateTime completedAt,
    required Directory backupsDirectory,
    required File journalFile,
    required File lockFile,
    required File historyFile,
  }) async {
    final files = <DataHealthRepairFileRecord>[];
    final rawOperations = decoded['operations'];
    if (rawOperations is List<dynamic>) {
      for (final item in rawOperations) {
        if (item is! Map<String, dynamic>) {
          continue;
        }
        final targetPath = item['targetPath'];
        if (targetPath is! String) {
          continue;
        }
        files.add(
          DataHealthRepairFileRecord(
            path: targetPath,
            role: 'target',
            beforeSha256: item['beforeSha256'] is String
                ? item['beforeSha256']! as String
                : null,
            afterSha256: item['afterSha256'] is String
                ? item['afterSha256']! as String
                : null,
          ),
        );
      }
    }
    await _appendHistoryEntry(historyFile, <String, Object?>{
      'taskId': taskId,
      'planId': planId,
      'operationType': 'health_repair',
      'startedAt': startedAt.toIso8601String(),
      'completedAt': completedAt.toIso8601String(),
      'result': 'interrupted',
      'message': '检测到上次数据修复未完成，已识别并归档任务；旧日志不含安全快照，未自动改动当前数据文件。',
      'files': files.map((record) => record.toJson()).toList(growable: false),
    });
    await _deleteFileQuietly(journalFile);
    await _deleteFileQuietly(_pendingReplaceBackup(journalFile));
    await _deleteFileQuietly(lockFile);
    return DataHealthRepairRecoveryResult(
      handled: true,
      taskId: taskId,
      message: '已识别未完成的数据修复任务并归档修复日志，未自动修改当前数据文件。',
    );
  }

  Future<DataHealthRepairRecoveryResult> _recoverCommittedRepair({
    required Map<String, dynamic> decoded,
    required String taskId,
    required String planId,
    required DateTime startedAt,
    required DateTime completedAt,
    required Directory backupsDirectory,
    required File journalFile,
    required File lockFile,
    required File historyFile,
  }) async {
    final files = _journalFileRecords(decoded);
    final snapshotPath = decoded['snapshotPath'] is String
        ? decoded['snapshotPath']! as String
        : null;
    var historyOk = true;
    String? historyError;
    if (!await _historyHasCompletedTask(historyFile, taskId)) {
      try {
        await _appendHistoryEntry(historyFile, <String, Object?>{
          'taskId': taskId,
          'planId': planId,
          'operationType': 'health_repair',
          'startedAt': startedAt.toIso8601String(),
          'completedAt': completedAt.toIso8601String(),
          'result': 'completed_after_restart',
          'message': '上次数据修复已到达提交点并通过健康检查验证；启动恢复仅归档残留日志并清理，未回滚已提交数据。',
          'snapshotPath': snapshotPath,
          'files': files
              .map((record) => record.toJson())
              .toList(growable: false),
        });
      } on Object catch (error) {
        historyOk = false;
        historyError = _describe(error);
      }
    }
    if (historyOk) {
      await _deleteFileQuietly(journalFile);
      await _deleteFileQuietly(_pendingReplaceBackup(journalFile));
      await _deleteFileQuietly(lockFile);
    }
    if (snapshotPath != null) {
      await _pruneRepairSafetySnapshots(
        Directory(_join(backupsDirectory.path, _repairSnapshotsDirectoryName)),
        keepPath: snapshotPath,
      );
    }
    return DataHealthRepairRecoveryResult(
      handled: true,
      taskId: taskId,
      message: historyOk
          ? '上次数据修复已提交并通过验证，已清理残留的提交日志；未回滚任何已提交数据。'
          : '上次数据修复已提交并通过验证；归档恢复历史失败（${historyError ?? '未知错误'}），已保留提交日志供下次启动重试。',
    );
  }

  Future<DataHealthRepairRecoveryResult> _recoverInProgressRepairV2({
    required Directory workspace,
    required Map<String, dynamic> decoded,
    required String taskId,
    required String planId,
    required DateTime startedAt,
    required Directory backupsDirectory,
    required File journalFile,
    required File lockFile,
    required File historyFile,
  }) async {
    final snapshotPathRaw = decoded['snapshotPath'];
    final snapshotSha = decoded['snapshotSha256'];
    if (snapshotPathRaw is! String ||
        snapshotSha is! String ||
        snapshotSha.length != 64) {
      throw const DataHealthRepairException(
        '数据修复日志缺少有效的恢复前安全快照信息，已保留现场，请勿删除日志或快照文件。',
      );
    }
    final snapshotsDirectory = Directory(
      _join(backupsDirectory.path, _repairSnapshotsDirectoryName),
    );
    final snapshotFile = File(snapshotPathRaw);
    _validateSafetySnapshotPath(snapshotFile, snapshotsDirectory);
    final entries = await _readRepairSafetySnapshot(
      snapshotFile: snapshotFile,
      expectedSha256: snapshotSha,
      taskId: taskId,
      planId: planId,
      workspace: workspace,
      journal: decoded,
    );
    final operations = _journalOperations(decoded);
    final expectedAfterByPath = <String, Set<String>>{};
    for (final operation in operations) {
      final targetPath = operation['targetPath'];
      final afterSha = operation['afterSha256'];
      if (targetPath is! String || afterSha is! String) {
        continue;
      }
      final allowed = expectedAfterByPath.putIfAbsent(
        targetPath,
        () => <String>{},
      );
      allowed.add(afterSha);
      final actual = operation['actualAfterSha256'];
      if (actual is String && actual.isNotEmpty) {
        allowed.add(actual);
      }
    }

    // Preflight every file before changing anything. Unknown external content
    // is never clobbered; journal + snapshot are kept for manual resolution.
    final restoreTargets = <_SafetySnapshotEntry>[];
    final deleteTargets = <_SafetySnapshotEntry>[];
    final restoreSources = <_SafetySnapshotEntry>[];
    for (final entry in entries) {
      final type = await FileSystemEntity.type(entry.path, followLinks: false);
      if (entry.role == 'target') {
        if (type == FileSystemEntityType.notFound) {
          if (entry.existed) {
            restoreTargets.add(entry);
          }
          continue;
        }
        if (type != FileSystemEntityType.file) {
          throw DataHealthRepairException(
            '未完成修复的目标文件不是普通文件，已保留现场与恢复前安全快照：${entry.path}',
          );
        }
        final current = await _readRepairFile(File(entry.path), entry.path);
        final currentSha = _sha256Hex(current);
        if (entry.existed && currentSha == entry.sha256) {
          continue;
        }
        final expectedAfter =
            expectedAfterByPath[entry.path] ?? const <String>{};
        if (!expectedAfter.contains(currentSha)) {
          throw DataHealthRepairException(
            '检测到未完成修复的目标包含非本次事务写入的新内容，已保留现场与恢复前安全快照，未自动覆盖：${entry.path}',
          );
        }
        if (entry.existed) {
          restoreTargets.add(entry);
        } else {
          deleteTargets.add(entry);
        }
      } else if (entry.role == 'promoted_temporary_source') {
        if (type == FileSystemEntityType.notFound) {
          restoreSources.add(entry);
        } else if (type != FileSystemEntityType.file) {
          throw DataHealthRepairException(
            '未完成修复的临时来源路径不是普通文件，已保留现场与恢复前安全快照：${entry.path}',
          );
        } else {
          final current = await _readRepairFile(File(entry.path), entry.path);
          if (_sha256Hex(current) != entry.sha256) {
            throw DataHealthRepairException(
              '检测到未完成修复的临时来源已被其他内容替换，已保留现场与恢复前安全快照：${entry.path}',
            );
          }
        }
      }
    }

    for (final entry in restoreTargets) {
      await _atomicReplaceBytes(
        File(entry.path),
        entry.bytes!,
        '$taskId-restart-target',
      );
    }
    for (final entry in deleteTargets) {
      await _deleteFileQuietly(File(entry.path));
      if (await FileSystemEntity.type(entry.path, followLinks: false) !=
          FileSystemEntityType.notFound) {
        throw DataHealthRepairException(
          '回滚未完成修复时无法删除新建目标，已保留恢复前安全快照：${entry.path}',
        );
      }
    }
    for (final entry in restoreSources) {
      await _atomicReplaceBytes(
        File(entry.path),
        entry.bytes!,
        '$taskId-restart-source',
      );
    }
    for (final entry in entries) {
      await _cleanupRepairTemporaryArtifacts(File(entry.path), taskId);
    }

    // Mandatory post-recovery verification against the safety snapshot.
    for (final entry in entries) {
      final type = await FileSystemEntity.type(entry.path, followLinks: false);
      if (!entry.existed) {
        if (type != FileSystemEntityType.notFound) {
          throw DataHealthRepairException(
            '回滚后原本不存在的目标仍被占用，已保留恢复前安全快照与事务日志：${entry.path}',
          );
        }
        continue;
      }
      if (type != FileSystemEntityType.file) {
        throw DataHealthRepairException(
          '回滚后原文件缺失或类型异常，已保留恢复前安全快照与事务日志：${entry.path}',
        );
      }
      final bytes = await _readRepairFile(File(entry.path), entry.path);
      if (_sha256Hex(bytes) != entry.sha256) {
        throw DataHealthRepairException(
          '回滚后原文件校验失败，已保留恢复前安全快照与事务日志：${entry.path}',
        );
      }
    }

    for (final entry in entries) {
      await _deleteFileQuietly(_pendingReplaceBackup(File(entry.path)));
    }
    await _deleteFileQuietly(_pendingReplaceBackup(journalFile));

    final completedAt = _clock();
    final files = _journalFileRecords(decoded);
    var historyOk = true;
    String? historyError;
    try {
      await _appendHistoryEntry(historyFile, <String, Object?>{
        'taskId': taskId,
        'planId': planId,
        'operationType': 'health_repair',
        'startedAt': startedAt.toIso8601String(),
        'completedAt': completedAt.toIso8601String(),
        'result': 'interrupted_rolled_back',
        'message': '检测到上次数据修复未到达提交点，已使用恢复前安全快照回滚原数据并清理未完成操作；快照文件继续保留。',
        'snapshotPath': snapshotPathRaw,
        'snapshotSha256': snapshotSha,
        'files': files.map((record) => record.toJson()).toList(growable: false),
      });
    } on Object catch (error) {
      historyOk = false;
      historyError = _describe(error);
    }
    if (historyOk) {
      await _deleteFileQuietly(journalFile);
      await _deleteFileQuietly(lockFile);
    }
    await _pruneRepairSafetySnapshots(
      snapshotsDirectory,
      keepPath: snapshotPathRaw,
    );
    return DataHealthRepairRecoveryResult(
      handled: true,
      taskId: taskId,
      message: historyOk
          ? '已从恢复前安全快照回滚未完成的数据修复并清理事务日志。'
          : '已从恢复前安全快照回滚未完成的数据修复，但写入恢复历史失败（${historyError ?? '未知错误'}）；已保留事务日志供下次启动重试。',
    );
  }

  List<DataHealthRepairFileRecord> _journalFileRecords(
    Map<String, dynamic> decoded,
  ) {
    final files = <DataHealthRepairFileRecord>[];
    final rawFiles = decoded['files'];
    if (rawFiles is List<dynamic>) {
      for (final item in rawFiles) {
        if (item is! Map<String, dynamic> || item['path'] is! String) {
          continue;
        }
        files.add(
          DataHealthRepairFileRecord(
            path: item['path']! as String,
            role: item['role'] is String ? item['role']! as String : 'target',
            beforeSha256: item['beforeSha256'] is String
                ? item['beforeSha256']! as String
                : null,
            afterSha256: item['afterSha256'] is String
                ? item['afterSha256']! as String
                : null,
          ),
        );
      }
    }
    return files;
  }

  List<Map<String, dynamic>> _journalOperations(Map<String, dynamic> decoded) {
    final raw = decoded['operations'];
    if (raw is! List<dynamic>) {
      return const <Map<String, dynamic>>[];
    }
    return raw.whereType<Map<String, dynamic>>().toList(growable: false);
  }

  Future<bool> _historyHasCompletedTask(File historyFile, String taskId) async {
    try {
      if (!await historyFile.exists()) {
        return false;
      }
      final decoded = jsonDecode(await historyFile.readAsString());
      if (decoded is! List<dynamic>) {
        return false;
      }
      for (final item in decoded) {
        if (item is Map<String, dynamic> &&
            item['taskId'] == taskId &&
            (item['result'] == 'completed' ||
                item['result'] == 'completed_after_restart')) {
          return true;
        }
      }
    } on Object {
      return false;
    }
    return false;
  }

  Future<void> _cleanupRepairTemporaryArtifacts(
    File target,
    String taskId,
  ) async {
    final prefix = '${_baseName(target.path)}.repair-$taskId';
    try {
      final parent = target.parent;
      if (!await parent.exists()) {
        return;
      }
      await for (final entity in parent.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = _baseName(entity.path);
        if (name.startsWith(prefix) && name.endsWith('.tmp')) {
          await _deleteFileQuietly(entity);
        }
      }
    } on Object {
      // Best-effort cleanup only; snapshot + journal remain authoritative.
    }
  }

  File _pendingReplaceBackup(File file) => File('${file.path}.replace.bak');

  Future<void> _restorePendingReplaceBackupIfNeeded(File file) async {
    final pending = _pendingReplaceBackup(file);
    if (await file.exists() ||
        await FileSystemEntity.type(pending.path, followLinks: false) !=
            FileSystemEntityType.file) {
      return;
    }
    try {
      final bytes = await _readRepairFile(pending, pending.path);
      await _writeNewFileAtomically(file, bytes, suffix: 'recover-replace');
      await _deleteFileQuietly(pending);
    } on Object catch (error) {
      throw DataHealthRepairException(
        '检测到未完成的原子替换回滚副本，但自动恢复失败，已保留现场：${_describe(error)}',
      );
    }
  }

  Future<bool> _rollbackSteps({
    required List<DataHealthRepairStep> steps,
    required Map<String, Uint8List?> originals,
    required Map<String, String> afterDigests,
    required String taskId,
  }) async {
    var ok = true;
    for (final step in steps.reversed) {
      final target = File(step.affectedFile);
      final expectedAfter = afterDigests[step.stepId];
      try {
        if (expectedAfter != null && await target.exists()) {
          final current = _sha256Hex(await target.readAsBytes());
          if (current != expectedAfter) {
            // Another module or external process changed the target; never
            // clobber that newer data with our rollback snapshot.
            ok = false;
            continue;
          }
        }
        final original = originals[step.stepId];
        if (original != null) {
          await _atomicReplaceBytes(
            target,
            original,
            '$taskId-rollback-${step.stepId}',
          );
        } else {
          await _deleteFileQuietly(target);
        }
      } on Object {
        ok = false;
      }
    }
    return ok;
  }

  Future<bool> _restorePromotedTemporaryFiles(
    List<DataHealthRepairStep> steps,
    Map<String, Uint8List> promotedTemps,
    String taskId,
  ) async {
    var ok = true;
    for (final step in steps) {
      final bytes = promotedTemps[step.stepId];
      if (bytes == null) {
        continue;
      }
      final sourceFile = File(step.sourceFile);
      try {
        if (await sourceFile.exists()) {
          final current = _sha256Hex(await sourceFile.readAsBytes());
          if (current != step.sourceSha256) {
            ok = false;
            continue;
          }
        } else {
          await _atomicReplaceBytes(
            sourceFile,
            bytes,
            '$taskId-restore-temp-${step.stepId}',
          );
        }
      } on Object {
        ok = false;
      }
    }
    return ok;
  }

  Future<DataHealthReport> _runHealthCheck(Directory workspace) async {
    final primary = File(_join(workspace.path, _storeFileName));
    var events = const <CountdownEvent>[];
    var hasReadError = false;
    try {
      final bytes = await _readRepairFile(primary, primary.path);
      events = CountdownStoreCodec.decode(utf8.decode(bytes)).events;
    } on Object {
      hasReadError = true;
    }
    final checker = DataHealthCheckService(
      directoryProvider: directoryProvider,
      clock: _clock,
    );
    return checker.check(
      events: events,
      hasReadError: hasReadError,
      readErrorMessage: hasReadError ? '修复后主事件文件仍无法读取' : null,
    );
  }

  Future<void> _recordHistory({
    required File historyFile,
    required String taskId,
    required String planId,
    required DateTime startedAt,
    required DateTime completedAt,
    required String result,
    required String message,
    required List<DataHealthRepairStep> steps,
    required Map<String, String> afterDigests,
    String? snapshotPath,
    String? snapshotSha256,
  }) {
    return _appendHistoryEntry(historyFile, <String, Object?>{
      'taskId': taskId,
      'planId': planId,
      'operationType': 'health_repair',
      'startedAt': startedAt.toUtc().toIso8601String(),
      'completedAt': completedAt.toUtc().toIso8601String(),
      'result': result,
      'message': message,
      'snapshotPath': ?snapshotPath,
      'snapshotSha256': ?snapshotSha256,
      'files': <Map<String, Object?>>[
        for (final step in steps)
          DataHealthRepairFileRecord(
            path: step.affectedFile,
            role: 'target',
            beforeSha256: step.targetBeforeSha256,
            afterSha256: afterDigests[step.stepId] ?? step.sourceSha256,
          ).toJson(),
      ],
    });
  }

  Future<void> _appendHistoryEntry(
    File historyFile,
    Map<String, Object?> entry,
  ) async {
    final entries = <Object?>[];
    if (await historyFile.exists()) {
      try {
        final decoded = jsonDecode(await historyFile.readAsString());
        if (decoded is List<dynamic>) {
          entries.addAll(decoded);
        }
      } on Object {
        // Keep a fresh log rather than blocking repair on a damaged history
        // file; the active journal remains the safety-critical artifact.
      }
    }
    entries.insert(0, entry);
    if (entries.length > _maximumRepairHistoryEntries) {
      entries.removeRange(_maximumRepairHistoryEntries, entries.length);
    }
    await _writeJsonAtomically(historyFile, entries);
  }

  static void _markJournalOperationCompleted(
    Map<String, Object?> journal,
    String stepId,
    String digest,
  ) {
    final operations = journal['operations'];
    if (operations is! List<Map<String, Object?>>) {
      return;
    }
    for (final operation in operations) {
      if (operation['stepId'] == stepId) {
        operation['completed'] = true;
        operation['actualAfterSha256'] = digest;
      }
    }
  }

  Future<void> _writeJsonAtomically(File file, Object? value) async {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(value)));
    await _replaceFileAtomically(file, bytes, tempSuffix: 'json');
  }

  /// Writes [bytes] into a fresh regular file at [file]. The final name never
  /// exists before the rename, so a crash leaves either no file or a complete
  /// verified file.
  Future<void> _writeNewFileAtomically(
    File file,
    List<int> bytes, {
    required String suffix,
  }) async {
    await file.parent.create(recursive: true);
    final temporary = File(
      '${file.path}.$suffix.${DateTime.now().microsecondsSinceEpoch}.tmp',
    );
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      final persisted = await temporary.readAsBytes();
      if (persisted.length != bytes.length ||
          _sha256Hex(persisted) != _sha256Hex(bytes)) {
        throw DataHealthRepairException('写入临时文件后回读校验失败：${file.path}');
      }
      await temporary.rename(file.path);
    } on Object {
      await _deleteFileQuietly(temporary);
      rethrow;
    }
  }

  /// Atomically replaces [target] on POSIX via same-directory rename over the
  /// existing name (no delete-before-rename window). On Windows, where rename
  /// over an existing file can fail, the old bytes are first saved beside the
  /// target as `.replace.bak`; a failure restores that copy and leaves the
  /// snapshot/journal as the final recovery source.
  Future<void> _replaceFileAtomically(
    File target,
    List<int> bytes, {
    required String tempSuffix,
  }) async {
    await target.parent.create(recursive: true);
    final temporary = File('${target.path}.repair-$tempSuffix.tmp');
    await _deleteFileQuietly(temporary);
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      final persisted = await temporary.readAsBytes();
      if (persisted.length != bytes.length ||
          _sha256Hex(persisted) != _sha256Hex(bytes)) {
        throw DataHealthRepairException('写入临时修复文件校验失败：${target.path}');
      }
      try {
        await temporary.rename(target.path);
      } on FileSystemException {
        if (!Platform.isWindows ||
            await FileSystemEntity.type(target.path, followLinks: false) !=
                FileSystemEntityType.file) {
          rethrow;
        }
        final fallback = _pendingReplaceBackup(target);
        await _deleteFileQuietly(fallback);
        final oldBytes = await target.readAsBytes();
        await fallback.writeAsBytes(oldBytes, flush: true);
        final persistedOld = await fallback.readAsBytes();
        if (persistedOld.length != oldBytes.length ||
            _sha256Hex(persistedOld) != _sha256Hex(oldBytes)) {
          throw DataHealthRepairException('写入替换回滚副本校验失败：${target.path}');
        }
        await target.delete();
        try {
          await temporary.rename(target.path);
        } on Object {
          try {
            await fallback.copy(target.path);
          } on Object {
            // Keep original failure; fallback remains beside the target.
          }
          rethrow;
        }
        await _deleteFileQuietly(fallback);
      }
    } on Object {
      await _deleteFileQuietly(temporary);
      rethrow;
    }
  }

  Future<void> _atomicReplaceBytes(
    File target,
    Uint8List bytes,
    String suffix,
  ) {
    return _replaceFileAtomically(target, bytes, tempSuffix: suffix);
  }

  Future<_RepairSafetySnapshot> _writeRepairSafetySnapshot({
    required Directory workspace,
    required String taskId,
    required DataHealthRepairPlan plan,
    required List<_PreparedStep> plannedSteps,
    required Map<String, Uint8List?> originals,
    required Directory snapshotsDirectory,
    required DateTime capturedAt,
    Future<void> Function(String snapshotPath)? onBeforeWrite,
  }) async {
    await snapshotsDirectory.create(recursive: true);
    final snapshotFile = await _nextRepairSafetySnapshotFile(
      snapshotsDirectory,
      taskId,
    );
    final hook = onBeforeWrite;
    if (hook != null) {
      await hook(snapshotFile.path);
    }
    final expectedFiles = <String, _ExpectedSnapshotFile>{};
    final filePayloads = <Map<String, Object?>>[];
    void addFile({
      required String path,
      required String role,
      required Uint8List? bytes,
    }) {
      if (expectedFiles.containsKey(path)) {
        throw DataHealthRepairException('恢复前安全快照包含重复文件路径：$path');
      }
      final sha = bytes == null ? null : _sha256Hex(bytes);
      expectedFiles[path] = _ExpectedSnapshotFile(
        role: role,
        existed: bytes != null,
        sha256: sha,
      );
      filePayloads.add(<String, Object?>{
        'path': path,
        'role': role,
        'existed': bytes != null,
        'size': bytes?.length ?? 0,
        'sha256': sha,
        'bytesBase64': bytes == null ? null : base64Encode(bytes),
      });
    }

    for (final prepared in plannedSteps) {
      final step = prepared.step;
      final originalBytes = originals[step.stepId];
      addFile(path: step.affectedFile, role: 'target', bytes: originalBytes);
      if (step.kind == DataHealthRepairKind.promoteTemporaryToPrimary) {
        if (_sha256Hex(prepared.sourceBytes) != step.sourceSha256) {
          throw const DataHealthRepairException('临时来源文件内容与修复计划不一致，无法创建安全快照。');
        }
        addFile(
          path: step.sourceFile,
          role: 'promoted_temporary_source',
          bytes: prepared.sourceBytes,
        );
      }
    }

    final payload = <String, Object?>{
      'snapshotVersion': _repairSafetySnapshotVersion,
      'taskId': taskId,
      'planId': plan.planId,
      'capturedAt': capturedAt.toUtc().toIso8601String(),
      'reason': 'health_repair_pre_commit',
      'steps': <Map<String, Object?>>[
        for (final prepared in plannedSteps)
          <String, Object?>{
            'stepId': prepared.step.stepId,
            'kind': prepared.step.kind.name,
            'diagnosticId': prepared.step.diagnosticId,
            'targetPath': prepared.step.affectedFile,
            'sourcePath': prepared.step.sourceFile,
            'beforeSha256': prepared.step.targetBeforeSha256,
            'afterSha256': prepared.step.sourceSha256,
            'sourceEventCount': prepared.step.sourceEventCount,
          },
      ],
      'files': filePayloads,
    };
    final encoded = Uint8List.fromList(utf8.encode(jsonEncode(payload)));
    await _writeNewFileAtomically(
      snapshotFile,
      encoded,
      suffix: 'snapshot-$taskId',
    );
    final persisted = await _readRepairFile(snapshotFile, snapshotFile.path);
    final persistedSha = _sha256Hex(persisted);
    final decodedEntries = _decodeRepairSafetySnapshotBytes(
      persisted,
      snapshotPath: snapshotFile.path,
      expectedTaskId: taskId,
      expectedPlanId: plan.planId,
      workspace: workspace,
    );
    if (decodedEntries.length != expectedFiles.length) {
      throw const DataHealthRepairException('恢复前安全快照写入后条目校验失败。');
    }
    for (final entry in decodedEntries) {
      final expected = expectedFiles[entry.path];
      if (expected == null ||
          expected.role != entry.role ||
          expected.existed != entry.existed ||
          expected.sha256 != entry.sha256) {
        throw const DataHealthRepairException('恢复前安全快照写入后内容校验失败。');
      }
    }
    return _RepairSafetySnapshot(path: snapshotFile.path, sha256: persistedSha);
  }

  Future<File> _nextRepairSafetySnapshotFile(
    Directory snapshotsDirectory,
    String taskId,
  ) async {
    for (var index = 0; index < 10000; index++) {
      final name = index == 0 ? '$taskId.json' : '$taskId-$index.json';
      final candidate = File(_join(snapshotsDirectory.path, name));
      if (await FileSystemEntity.type(candidate.path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return candidate;
      }
    }
    throw const DataHealthRepairException('无法分配恢复前安全快照文件名。');
  }

  Future<List<_SafetySnapshotEntry>> _readRepairSafetySnapshot({
    required File snapshotFile,
    required String expectedSha256,
    required String taskId,
    required String planId,
    required Directory workspace,
    required Map<String, dynamic> journal,
  }) async {
    final type = await FileSystemEntity.type(
      snapshotFile.path,
      followLinks: false,
    );
    if (type != FileSystemEntityType.file) {
      throw const DataHealthRepairException(
        '恢复前安全快照缺失或不是普通文件，已保留事务日志与现场，未自动修改数据。',
      );
    }
    final bytes = await _readRepairFile(snapshotFile, snapshotFile.path);
    if (bytes.length > _maximumRepairSafetySnapshotBytes ||
        _sha256Hex(bytes) != expectedSha256) {
      throw const DataHealthRepairException(
        '恢复前安全快照完整性校验失败，已保留事务日志与现场，未自动修改数据。',
      );
    }
    final entries = _decodeRepairSafetySnapshotBytes(
      bytes,
      snapshotPath: snapshotFile.path,
      expectedTaskId: taskId,
      expectedPlanId: planId,
      workspace: workspace,
    );
    final operations = _journalOperations(journal);
    final primaryPath = File(_join(workspace.path, _storeFileName))
        .absolute
        .path;
    final managedTargets = <String>{
      primaryPath,
      '$primaryPath.bak',
      '$primaryPath.tmp',
    };
    final allowedTargets = <String>{};
    final allowedPromotedSources = <String>{};
    final beforeByTarget = <String, String?>{};
    final afterBySource = <String, String>{};
    for (final operation in operations) {
      final targetPath = operation['targetPath'];
      final kind = operation['kind'];
      if (targetPath is! String ||
          !managedTargets.contains(File(targetPath).absolute.path) ||
          kind is! String) {
        throw const DataHealthRepairException(
          '恢复前安全快照或事务日志包含不受支持的修复目标，已拒绝自动回滚并保留现场。',
        );
      }
      final normalizedTarget = File(targetPath).absolute.path;
      allowedTargets.add(normalizedTarget);
      beforeByTarget[normalizedTarget] = operation['beforeSha256'] is String
          ? operation['beforeSha256']! as String
          : null;
      if (kind == DataHealthRepairKind.promoteTemporaryToPrimary.name) {
        final sourcePath = operation['sourcePath'];
        if (sourcePath is! String ||
            File(sourcePath).absolute.path != '$primaryPath.tmp') {
          throw const DataHealthRepairException('事务日志中的临时提升来源无效，已拒绝自动回滚并保留现场。');
        }
        allowedPromotedSources.add('$primaryPath.tmp');
        final afterSha = operation['afterSha256'];
        if (afterSha is String) {
          afterBySource['$primaryPath.tmp'] = afterSha;
        }
      }
    }
    final seenTargets = <String>{};
    for (final entry in entries) {
      final normalizedEntryPath = File(entry.path).absolute.path;
      if (entry.role == 'target') {
        if (!allowedTargets.contains(normalizedEntryPath)) {
          throw const DataHealthRepairException(
            '恢复前安全快照与事务日志的目标不一致，已拒绝自动回滚并保留现场。',
          );
        }
        final expectedBefore = beforeByTarget[normalizedEntryPath];
        if (expectedBefore != null && expectedBefore != entry.sha256) {
          throw const DataHealthRepairException(
            '恢复前安全快照的目标摘要与事务日志不一致，已拒绝自动回滚并保留现场。',
          );
        }
        seenTargets.add(normalizedEntryPath);
      } else if (entry.role == 'promoted_temporary_source') {
        if (!allowedPromotedSources.contains(normalizedEntryPath)) {
          throw const DataHealthRepairException(
            '恢复前安全快照的临时来源与事务日志不一致，已拒绝自动回滚并保留现场。',
          );
        }
        if (!entry.existed || entry.bytes == null) {
          throw const DataHealthRepairException(
            '恢复前安全快照的临时来源缺少原始内容，已拒绝自动回滚并保留现场。',
          );
        }
        final expectedAfter = afterBySource[normalizedEntryPath];
        if (expectedAfter != null && expectedAfter != entry.sha256) {
          throw const DataHealthRepairException(
            '恢复前安全快照的临时来源摘要与事务日志不一致，已拒绝自动回滚并保留现场。',
          );
        }
      } else {
        throw const DataHealthRepairException('恢复前安全快照包含未知的文件角色，已拒绝自动回滚并保留现场。');
      }
    }
    if (!allowedTargets.every(seenTargets.contains)) {
      throw const DataHealthRepairException('恢复前安全快照缺少事务目标，已拒绝自动回滚并保留现场。');
    }
    return entries;
  }

  List<_SafetySnapshotEntry> _decodeRepairSafetySnapshotBytes(
    List<int> bytes, {
    required String snapshotPath,
    required String expectedTaskId,
    required String expectedPlanId,
    required Directory workspace,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on Object {
      throw const DataHealthRepairException('恢复前安全快照无法解析，已保留现场。');
    }
    if (decoded is! Map<String, dynamic> ||
        decoded['snapshotVersion'] != _repairSafetySnapshotVersion ||
        decoded['taskId'] != expectedTaskId ||
        decoded['planId'] != expectedPlanId) {
      throw const DataHealthRepairException('恢复前安全快照格式或任务标识无效，已保留现场。');
    }
    final rawFiles = decoded['files'];
    if (rawFiles is! List<dynamic> || rawFiles.isEmpty) {
      throw const DataHealthRepairException('恢复前安全快照缺少文件记录，已保留现场。');
    }
    final entries = <_SafetySnapshotEntry>[];
    final seen = <String>{};
    for (final item in rawFiles) {
      if (item is! Map<String, dynamic>) {
        throw const DataHealthRepairException('恢复前安全快照文件记录无效，已保留现场。');
      }
      final path = item['path'];
      final role = item['role'];
      final existed = item['existed'];
      final size = item['size'];
      final sha = item['sha256'];
      final rawBase64 = item['bytesBase64'];
      if (path is! String ||
          !_isPathWithinDirectory(path, workspace) ||
          (role != 'target' && role != 'promoted_temporary_source') ||
          existed is! bool ||
          size is! int ||
          !seen.add(path)) {
        throw const DataHealthRepairException('恢复前安全快照文件路径或角色无效，已保留现场。');
      }
      Uint8List? fileBytes;
      if (existed) {
        if (size < 0 ||
            size > _maximumRepairStoreBytes ||
            sha is! String ||
            sha.length != 64 ||
            rawBase64 is! String) {
          throw const DataHealthRepairException('恢复前安全快照文件校验字段无效，已保留现场。');
        }
        try {
          fileBytes = base64Decode(rawBase64);
        } on Object {
          throw const DataHealthRepairException('恢复前安全快照文件内容编码无效，已保留现场。');
        }
        if (fileBytes.length != size || _sha256Hex(fileBytes) != sha) {
          throw const DataHealthRepairException('恢复前安全快照文件内容校验失败，已保留现场。');
        }
      } else if (size != 0 || sha != null || rawBase64 != null) {
        throw const DataHealthRepairException('恢复前安全快照缺失文件记录无效，已保留现场。');
      }
      entries.add(
        _SafetySnapshotEntry(
          path: path,
          role: role as String,
          existed: existed,
          sha256: existed ? sha as String : null,
          bytes: fileBytes,
        ),
      );
    }
    return entries;
  }

  void _validateSafetySnapshotPath(File file, Directory snapshotsDirectory) {
    final separator = Platform.pathSeparator;
    final root = snapshotsDirectory.absolute.path;
    final path = file.absolute.path;
    if (!path.startsWith('$root$separator') ||
        !path.endsWith('.json') ||
        path
            .substring(root.length + 1)
            .split(separator)
            .any(
              (segment) => segment.isEmpty || segment == '.' || segment == '..',
            )) {
      throw const DataHealthRepairException('事务日志中的恢复前安全快照路径无效，已保留现场。');
    }
  }

  static bool _isPathWithinDirectory(String path, Directory directory) {
    final separator = Platform.pathSeparator;
    final root = directory.absolute.path;
    final absolute = File(path).absolute.path;
    if (!absolute.startsWith('$root$separator')) {
      return false;
    }
    final relative = absolute.substring(root.length + 1);
    final segments = relative.split(separator);
    return segments.isNotEmpty &&
        segments.every(
          (segment) => segment.isNotEmpty && segment != '.' && segment != '..',
        );
  }

  Future<void> _pruneRepairSafetySnapshots(
    Directory snapshotsDirectory, {
    required String keepPath,
  }) async {
    try {
      if (!await snapshotsDirectory.exists()) {
        return;
      }
      final snapshots = <({File file, DateTime modified})>[];
      await for (final entity in snapshotsDirectory.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = _baseName(entity.path);
        if (name.endsWith('.tmp')) {
          await _deleteFileQuietly(entity);
          continue;
        }
        if (!name.endsWith('.json')) {
          continue;
        }
        try {
          snapshots.add((
            file: entity,
            modified: (await entity.stat()).modified,
          ));
        } on FileSystemException {
          // Leave an unreadable snapshot for health diagnostics.
        }
      }
      snapshots.sort((left, right) {
        final byTime = right.modified.compareTo(left.modified);
        if (byTime != 0) {
          return byTime;
        }
        return right.file.path.compareTo(left.file.path);
      });
      var kept = 0;
      for (final snapshot in snapshots) {
        if (snapshot.file.absolute.path == File(keepPath).absolute.path) {
          kept += 1;
          continue;
        }
        if (kept < _maximumRepairSafetySnapshots) {
          kept += 1;
          continue;
        }
        await _deleteFileQuietly(snapshot.file);
      }
    } on Object {
      // Retention cleanup is best-effort and never affects committed data.
    }
  }

  Future<Directory> _workspaceDirectory({required bool create}) async {
    final root = await directoryProvider();
    final directory = Directory(_join(root.path, 'countdown_days'));
    if (create) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<_FileProbe> _probe(File file) async {
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type == FileSystemEntityType.notFound) {
        return const _FileProbe(_ProbeState.missing);
      }
      if (type != FileSystemEntityType.file) {
        return const _FileProbe(_ProbeState.unreadable);
      }
      final stat = await file.stat();
      if (stat.size > _maximumRepairStoreBytes) {
        return const _FileProbe(_ProbeState.unreadable);
      }
      final bytes = await file.readAsBytes();
      final sha = _sha256Hex(bytes);
      try {
        final decoded = CountdownStoreCodec.decode(utf8.decode(bytes));
        return _FileProbe(
          _ProbeState.valid,
          eventCount: decoded.events.length,
          sha256: sha,
          modifiedAt: stat.modified,
        );
      } on FormatException catch (error) {
        if (CountdownStoreCodec.isUnsupportedSchemaVersionError(error)) {
          return _FileProbe(
            _ProbeState.unsupportedVersion,
            sha256: sha,
            modifiedAt: stat.modified,
          );
        }
        return _FileProbe(
          _ProbeState.corrupt,
          sha256: sha,
          modifiedAt: stat.modified,
        );
      } on Object {
        return _FileProbe(
          _ProbeState.corrupt,
          sha256: sha,
          modifiedAt: stat.modified,
        );
      }
    } on Object {
      return const _FileProbe(_ProbeState.unreadable);
    }
  }

  Future<Uint8List> _readRepairFile(File file, String label) async {
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type != FileSystemEntityType.file) {
        throw DataHealthRepairException('修复文件不存在或不是普通文件：$label');
      }
      final stat = await file.stat();
      if (stat.size > _maximumRepairStoreBytes) {
        throw DataHealthRepairException('修复文件超过允许大小：$label');
      }
      return await file.readAsBytes();
    } on DataHealthRepairException {
      rethrow;
    } on Object catch (error) {
      throw DataHealthRepairException('读取修复文件失败：$label（$error）');
    }
  }

  void _validateRecoverySourcePath(File selected, Directory workspace) {
    final separator = Platform.pathSeparator;
    final workspaceAbs = workspace.absolute.path;
    final selectedAbs = selected.absolute.path;
    if (!selectedAbs.startsWith('$workspaceAbs$separator')) {
      throw DataHealthRepairException('所选恢复源不在当前应用数据目录内：${selected.path}');
    }
    final relative = selectedAbs.substring(workspaceAbs.length + 1);
    final segments = relative.split(separator);
    if (segments.any(
      (segment) => segment.isEmpty || segment == '.' || segment == '..',
    )) {
      throw DataHealthRepairException('所选恢复源路径无效：${selected.path}');
    }
    final isDirectStoreFile =
        relative == '$_storeFileName.tmp' || relative == '$_storeFileName.bak';
    final isSnapshot =
        segments.length == 2 &&
        segments[0] == 'backups' &&
        segments[1].endsWith('.json') &&
        segments[1] != dataHealthRepairJournalFileName &&
        segments[1] != dataHealthRepairHistoryFileName &&
        segments[1] != 'full-import-journal.json';
    if (!isDirectStoreFile && !isSnapshot) {
      throw DataHealthRepairException(
        '所选恢复源必须是当前主文件的 .tmp/.bak 或 backups 目录下的历史快照：${selected.path}',
      );
    }
  }

  static String _baseName(String path) {
    final separator = Platform.pathSeparator;
    final index = path.lastIndexOf(separator);
    return index < 0 ? path : path.substring(index + 1);
  }

  Future<String?> _nextCorruptArchivePath(File target) async {
    final suffix = target.path.endsWith('.bak') ? '.bak.corrupt' : '.corrupt';
    for (var index = 0; index < 10000; index++) {
      final path = index == 0
          ? '${target.path}$suffix'
          : '${target.path}$suffix.$index';
      if (await FileSystemEntity.type(path, followLinks: false) ==
          FileSystemEntityType.notFound) {
        return path;
      }
    }
    return null;
  }

  static String _fingerprint({
    required _FileProbe primary,
    required _FileProbe backup,
    required _FileProbe temporary,
  }) {
    String describe(_FileProbe probe) =>
        '${probe.state.name}:${probe.eventCount}:${probe.sha256 ?? '-'}';
    return _sha256Hex(
      utf8.encode(
        'primary=${describe(primary)}|backup=${describe(backup)}|'
        'temp=${describe(temporary)}',
      ),
    );
  }

  static String _firstPresentCode(
    Map<String, DataHealthIssue> issues,
    List<String> candidates, {
    required String fallback,
  }) {
    for (final code in candidates) {
      if (issues.containsKey(code)) {
        return code;
      }
    }
    return fallback;
  }

  static String _join(String parent, String child) =>
      '$parent${Platform.pathSeparator}$child';

  static Future<void> _deleteFileQuietly(File file) async {
    await deleteTemporaryArtifactQuietly(file);
  }

  static String _sha256Hex(List<int> bytes) => sha256.convert(bytes).toString();

  static String _describe(Object error) =>
      error is DataHealthRepairException ? error.message : '$error';
}

class _RepairSafetySnapshot {
  const _RepairSafetySnapshot({required this.path, required this.sha256});

  final String path;
  final String sha256;
}

class _ExpectedSnapshotFile {
  const _ExpectedSnapshotFile({
    required this.role,
    required this.existed,
    required this.sha256,
  });

  final String role;
  final bool existed;
  final String? sha256;
}

class _SafetySnapshotEntry {
  const _SafetySnapshotEntry({
    required this.path,
    required this.role,
    required this.existed,
    required this.sha256,
    required this.bytes,
  });

  final String path;
  final String role;
  final bool existed;
  final String? sha256;
  final Uint8List? bytes;
}

class _PreparedStep {
  const _PreparedStep({required this.step, required this.sourceBytes});

  final DataHealthRepairStep step;
  final Uint8List sourceBytes;
}

enum _ProbeState { missing, valid, corrupt, unsupportedVersion, unreadable }

class _FileProbe {
  const _FileProbe(
    this.state, {
    this.eventCount = 0,
    this.sha256,
    this.modifiedAt,
  });

  final _ProbeState state;
  final int eventCount;
  final String? sha256;
  final DateTime? modifiedAt;
}
