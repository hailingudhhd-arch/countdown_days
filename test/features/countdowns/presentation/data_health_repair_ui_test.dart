import 'dart:async';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_data_health_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('repair dialog previews plan, confirms, executes and rechecks', (
    tester,
  ) async {
    final report = _report(issues: <DataHealthIssue>[_primaryCorruptIssue()]);
    final healthyReport = _report();
    final service = _FakeRepairService(
      plan: _plan(report),
      result: _result(success: true, verified: true, post: healthyReport),
    );
    var recheckCalls = 0;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownDataHealthReportDialog(
            report: report,
            repairService: service,
            onRepairCompleted: (result) async {
              recheckCalls += 1;
              return result.postRepairReport;
            },
          ),
        ),
      ),
    );

    expect(find.text('数据健康检查发现 1 项提示'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('data-health-build-plan')),
      findsOneWidget,
    );
    expect(find.textContaining('确认修复计划后才会执行经过校验的修复'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('data-health-build-plan')));
    await tester.pumpAndSettle();

    expect(service.buildPlanCalls, 1);
    expect(find.text('修复前计划预览'), findsOneWidget);
    expect(find.textContaining('当前检测到 1 项问题，计划执行 1 个修复步骤'), findsOneWidget);
    expect(find.text('修复计划（需确认后执行）'), findsOneWidget);
    expect(find.text('从有效备份恢复主事件文件'), findsOneWidget);
    expect(find.textContaining('可用来源：'), findsOneWidget);
    expect(find.textContaining('预计恢复文件：'), findsOneWidget);
    expect(find.textContaining('将保留的原始文件：'), findsOneWidget);
    expect(find.textContaining('可能丢失的内容：'), findsOneWidget);
    expect(find.textContaining('失败时的处理：'), findsOneWidget);
    expect(find.text('本次不会自动修复的问题'), findsOneWidget);
    expect(service.executeCalls, 0);

    // Cancel returns to the original report without touching data.
    await tester.tap(find.byKey(const ValueKey('data-health-plan-cancel')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('data-health-report-close')),
      findsOneWidget,
    );
    expect(service.executeCalls, 0);

    await tester.tap(find.byKey(const ValueKey('data-health-build-plan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('data-health-confirm-repair')));
    await tester.pump();
    expect(service.executeCalls, 1);
    expect(find.text('正在修复数据'), findsOneWidget);
    expect(find.text('正在执行修复并重新校验数据…'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('data-health-confirm-repair')),
      findsNothing,
    );

    service.executeCompleter!.complete(
      _result(success: true, verified: true, post: healthyReport),
    );
    await tester.pumpAndSettle();

    expect(recheckCalls, 1);
    expect(find.text('修复完成并通过复验'), findsOneWidget);
    expect(find.textContaining('复验状态：已通过健康检查复验'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('data-health-repair-result')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('data-health-post-report')),
      findsOneWidget,
    );
    expect(find.textContaining('状态：正常（警告 0 · 错误 0）'), findsOneWidget);
    expect(find.text('数据健康检查发现 1 项提示'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('data-health-result-close')));
    await tester.pumpAndSettle();
  });

  testWidgets('repair plan without steps disables confirmation', (
    tester,
  ) async {
    final report = _report(issues: <DataHealthIssue>[_primaryCorruptIssue()]);
    final plan = DataHealthRepairPlan(
      planId: 'plan-empty',
      generatedAt: DateTime(2026, 12, 29),
      report: report,
      steps: const <DataHealthRepairStep>[],
      unrecoverableIssues: report.issues,
      dataFingerprint: 'fp',
    );
    final service = _FakeRepairService(
      plan: plan,
      result: _result(success: false, verified: false, post: report),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownDataHealthReportDialog(
            report: report,
            repairService: service,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('data-health-build-plan')));
    await tester.pumpAndSettle();

    expect(find.text('当前没有可以自动执行的修复步骤，请使用完整备份恢复或手动处理。'), findsOneWidget);
    final confirm = tester.widget<FilledButton>(
      find.byKey(const ValueKey('data-health-confirm-repair')),
    );
    expect(confirm.onPressed, isNull);
  });

  testWidgets('repair failure displays message and allows retrying plan', (
    tester,
  ) async {
    final report = _report(issues: <DataHealthIssue>[_primaryCorruptIssue()]);
    final service = _FakeRepairService(
      plan: _plan(report),
      result: _result(success: false, verified: false, post: report),
      executeError: const DataHealthRepairStalePlanException('数据文件已变化，请重新检查'),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownDataHealthReportDialog(
            report: report,
            repairService: service,
          ),
        ),
      ),
    );
    await tester.tap(find.byKey(const ValueKey('data-health-build-plan')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('data-health-confirm-repair')));
    await tester.pumpAndSettle();

    expect(find.text('修复前计划预览'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('data-health-repair-error')),
      findsOneWidget,
    );
    expect(find.text('数据文件已变化，请重新检查'), findsOneWidget);
    // User can go back and rebuild a fresh plan instead of using stale data.
    await tester.tap(find.byKey(const ValueKey('data-health-plan-cancel')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('data-health-build-plan')));
    await tester.pumpAndSettle();
    expect(service.buildPlanCalls, 2);
  });
  testWidgets('repair dialog lets user choose a validated recovery source', (
    tester,
  ) async {
    final report = _report(issues: <DataHealthIssue>[_primaryCorruptIssue()]);
    final source = DataHealthRecoverySource(
      path: '/data/countdown_days/backups/pre-import-2026.json',
      kind: DataHealthRecoverySourceKind.snapshot,
      eventCount: 3,
      sha256: 'c' * 64,
      modifiedAt: DateTime(2026, 12, 28, 18),
    );
    final plan = _plan(report, snapshotSource: source);
    final service = _FakeRepairService(
      plan: plan,
      result: _result(success: true, verified: true, post: _report()),
      sources: <DataHealthRecoverySource>[source],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownDataHealthReportDialog(
            report: report,
            repairService: service,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('data-health-choose-source')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('data-health-source-dialog')),
      findsOneWidget,
    );
    expect(find.text('历史备份快照（backups/）'), findsOneWidget);
    expect(find.textContaining('pre-import-2026.json'), findsOneWidget);
    expect(find.textContaining('3 条事件'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('data-health-source-0')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('data-health-source-confirm')));
    await tester.pumpAndSettle();

    expect(service.buildPlanCalls, 1);
    expect(service.lastRecoverySource, same(source));
    expect(find.text('修复前计划预览'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('data-health-selected-source-summary')),
      findsOneWidget,
    );
    expect(find.textContaining('pre-import-2026.json'), findsWidgets);
    expect(find.text('从所选恢复源恢复主事件文件'), findsOneWidget);
  });
}

class _FakeRepairService extends DataHealthRepairService {
  _FakeRepairService({
    required this.plan,
    required this.result,
    this.executeError,
    this.sources = const <DataHealthRecoverySource>[],
  }) : super(directoryProvider: () async => Directory.systemTemp);

  final DataHealthRepairPlan plan;
  final DataHealthRepairResult result;
  final Object? executeError;
  final List<DataHealthRecoverySource> sources;
  int buildPlanCalls = 0;
  int executeCalls = 0;
  DataHealthRecoverySource? lastRecoverySource;
  Completer<DataHealthRepairResult>? executeCompleter;

  @override
  Future<List<DataHealthRecoverySource>> listRecoverySources() async => sources;

  @override
  Future<DataHealthRepairPlan> buildPlan({
    required DataHealthReport report,
    DataHealthRecoverySource? recoverySource,
  }) async {
    buildPlanCalls += 1;
    lastRecoverySource = recoverySource;
    return plan;
  }

  @override
  Future<DataHealthRepairResult> executeRepair({
    required DataHealthRepairPlan plan,
  }) async {
    executeCalls += 1;
    if (executeError != null) {
      throw executeError!;
    }
    executeCompleter ??= Completer<DataHealthRepairResult>();
    return executeCompleter!.future;
  }
}

DataHealthReport _report({List<DataHealthIssue> issues = const []}) {
  return DataHealthReport(
    checkedAt: DateTime(2026, 12, 29, 9, 30),
    eventCount: 1,
    backupFileCount: 1,
    checkedBackupFileCount: 1,
    managedResourceCount: 0,
    referencedResourceCount: 0,
    orphanResourceCount: 0,
    missingResourceCount: 0,
    temporaryFileCount: 0,
    stagingDirectoryCount: 0,
    issues: issues,
  );
}

DataHealthIssue _primaryCorruptIssue() {
  return DataHealthIssue(
    code: 'primary_corrupt',
    severity: DataHealthSeverity.error,
    title: '主事件文件无法通过完整性校验',
    detail: '主文件校验失败，备份文件 .bak 可用。',
    recommendation: '不要手动覆盖文件，先导出可用备份。',
  );
}

DataHealthRepairPlan _plan(
  DataHealthReport report, {
  DataHealthRecoverySource? snapshotSource,
}) {
  return DataHealthRepairPlan(
    planId: 'plan-1',
    generatedAt: DateTime(2026, 12, 29, 9, 31),
    report: report,
    steps: <DataHealthRepairStep>[
      DataHealthRepairStep(
        stepId: snapshotSource == null
            ? 'restore-primary-from-backup'
            : 'restore-primary-from-selected-source',
        diagnosticId: 'primary_corrupt',
        kind: snapshotSource == null
            ? DataHealthRepairKind.restorePrimaryFromBackup
            : DataHealthRepairKind.restorePrimaryFromSnapshot,
        affectedFile: '/data/countdown_days/countdowns.v1.json',
        sourceFile:
            snapshotSource?.path ??
            '/data/countdown_days/countdowns.v1.json.bak',
        sourceEventCount: snapshotSource?.eventCount ?? 2,
        sourceSha256: snapshotSource?.sha256 ?? 'a' * 64,
        targetWasPresent: true,
        targetBeforeSha256: 'b' * 64,
        preservedOriginalPath:
            '/data/countdown_days/countdowns.v1.json.corrupt',
        possibleLoss: snapshotSource == null
            ? '损坏主文件会保留为 .corrupt 归档。'
            : '所选历史快照只会被读取，原主文件会保留为 .corrupt 归档。',
        failureHandling: '失败时会恢复原始文件，回滚失败则保留现场。',
      ),
    ],
    unrecoverableIssues: <DataHealthIssue>[
      DataHealthIssue(
        code: 'preserved_corrupt_archives',
        severity: DataHealthSeverity.warning,
        title: '存在已保留的损坏文件归档',
        detail: '历史归档不会自动删除。',
        recommendation: '保留归档供排查。',
      ),
    ],
    dataFingerprint: 'fingerprint',
  );
}

DataHealthRepairResult _result({
  required bool success,
  required bool verified,
  required DataHealthReport post,
}) {
  return DataHealthRepairResult(
    taskId: 'repair-task-1',
    planId: 'plan-1',
    success: success,
    verified: verified,
    rolledBack: false,
    message: success ? '数据修复完成，且重新运行的健康检查确认相关异常已消除。' : '修复失败，已恢复修复前文件。',
    logPath: '/data/countdown_days/backups/health-repair-history.json',
    postRepairReport: post,
  );
}
