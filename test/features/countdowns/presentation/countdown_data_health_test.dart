import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('settings health check shows a healthy read-only report', (
    tester,
  ) async {
    final checker = _FakeDataHealthChecker(_report());

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 28),
        repository: MemoryCountdownRepository(
          initialEvents: const <CountdownEvent>[],
        ),
        dataHealthChecker: checker,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('data-health-check-button'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(checker.calls, greaterThanOrEqualTo(2));
    expect(
      find.byKey(const ValueKey('data-health-report-dialog')),
      findsOneWidget,
    );
    expect(find.text('数据健康检查通过'), findsOneWidget);
    expect(find.textContaining('状态：正常（警告 0 · 错误 0）'), findsOneWidget);
    expect(find.textContaining('事件 0 条'), findsOneWidget);
    expect(find.textContaining('修复前预览：以上列出所有异常、影响与处理建议'), findsOneWidget);
    expect(find.textContaining('不会修改、修复或删除任何文件'), findsOneWidget);

    final close = find.byKey(const ValueKey('data-health-report-close'));
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('data-health-report-dialog')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('startup health findings surface a report without auto repair', (
    tester,
  ) async {
    final checker = _FakeDataHealthChecker(
      _report(
        issues: const <DataHealthIssue>[
          DataHealthIssue(
            code: 'primary_corrupt',
            severity: DataHealthSeverity.error,
            title: '主事件文件无法通过完整性校验',
            detail: '主文件校验失败，备份文件 .bak 可用。',
            recommendation: '不要手动覆盖文件，先导出可用备份。',
          ),
          DataHealthIssue(
            code: 'backup_temporary_leftover',
            severity: DataHealthSeverity.warning,
            title: '备份目录存在遗留临时文件',
            detail: 'backups 目录中有 1 个 .tmp 文件。',
            recommendation: '检查器只报告，不会自动删除。',
          ),
        ],
      ),
    );

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 28),
        repository: MemoryCountdownRepository(
          initialEvents: const <CountdownEvent>[],
        ),
        dataHealthChecker: checker,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('数据健康检查发现 2 项提示'), findsOneWidget);
    await tester.tap(find.text('查看'));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('data-health-report-dialog')),
      findsOneWidget,
    );
    expect(find.text('数据健康检查发现 2 项提示'), findsOneWidget);
    expect(find.textContaining('状态：错误（警告 1 · 错误 1）'), findsOneWidget);
    expect(find.textContaining('错误 · 主事件文件无法通过完整性校验'), findsOneWidget);
    expect(find.textContaining('处理建议：不要手动覆盖文件'), findsOneWidget);
    expect(find.textContaining('提示 · 备份目录存在遗留临时文件'), findsOneWidget);
    expect(find.textContaining('处理建议：检查器只报告，不会自动删除。'), findsOneWidget);
    expect(checker.calls, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('startup health check failure does not block the home screen', (
    tester,
  ) async {
    final checker = _FakeDataHealthChecker(_report(), throwOnCheck: true);

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 28),
        repository: MemoryCountdownRepository(
          initialEvents: const <CountdownEvent>[],
        ),
        dataHealthChecker: checker,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('倒数日'), findsOneWidget);
    expect(find.text('数据健康检查未能完成，可在设置中重试'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('settings health check failure shows a snackbar', (tester) async {
    final checker = _FakeDataHealthChecker(_report(), failAfterCalls: 1);
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 28),
        repository: MemoryCountdownRepository(
          initialEvents: const <CountdownEvent>[],
        ),
        dataHealthChecker: checker,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final button = find.byKey(const ValueKey('data-health-check-button'));
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();

    expect(
      find.textContaining('数据健康检查失败：Bad state: check failed'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _FakeDataHealthChecker implements DataHealthChecker {
  _FakeDataHealthChecker(
    this.report, {
    this.throwOnCheck = false,
    this.failAfterCalls,
  });

  final DataHealthReport report;
  final bool throwOnCheck;
  final int? failAfterCalls;
  int calls = 0;

  @override
  Future<DataHealthReport> check({
    required List<CountdownEvent> events,
    bool hasReadError = false,
    String? readErrorMessage,
  }) async {
    calls += 1;
    if (throwOnCheck || (failAfterCalls != null && calls > failAfterCalls!)) {
      throw StateError('check failed');
    }
    return report;
  }
}

DataHealthReport _report({List<DataHealthIssue> issues = const []}) {
  return DataHealthReport(
    checkedAt: DateTime(2026, 12, 28, 10, 30),
    eventCount: 0,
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
