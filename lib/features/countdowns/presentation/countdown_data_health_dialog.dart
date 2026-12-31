import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> showCountdownDataHealthReport(
  BuildContext context,
  DataHealthReport report, {
  DataHealthRepairService? repairService,
  Future<DataHealthReport?> Function(DataHealthRepairResult result)?
  onRepairCompleted,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => CountdownDataHealthReportDialog(
      report: report,
      repairService: repairService,
      onRepairCompleted: onRepairCompleted,
    ),
  );
}

/// Reloads events from the repaired store and re-runs the health check so the
/// UI always verifies the result instead of trusting a successful file write.
Future<DataHealthReport> recheckCountdownDataHealthAfterRepair({
  required CountdownController controller,
  required DataHealthChecker checker,
}) async {
  await controller.reloadAfterRepair();
  return checker.check(
    events: controller.events,
    hasReadError: controller.hasReadError,
    readErrorMessage: controller.errorMessage,
  );
}

class CountdownDataHealthReportDialog extends StatefulWidget {
  const CountdownDataHealthReportDialog({
    required this.report,
    this.repairService,
    this.onRepairCompleted,
    super.key,
  });

  final DataHealthReport report;
  final DataHealthRepairService? repairService;
  final Future<DataHealthReport?> Function(DataHealthRepairResult result)?
  onRepairCompleted;

  @override
  State<CountdownDataHealthReportDialog> createState() =>
      _CountdownDataHealthReportDialogState();
}

enum _HealthDialogStage { report, planning, plan, executing, result }

class _CountdownDataHealthReportDialogState
    extends State<CountdownDataHealthReportDialog> {
  _HealthDialogStage _stage = _HealthDialogStage.report;
  DataHealthRepairPlan? _plan;
  DataHealthRepairResult? _result;
  DataHealthReport? _latestReport;
  String? _errorMessage;
  DataHealthRecoverySource? _selectedRecoverySource;
  bool _loadingRecoverySources = false;

  DataHealthReport get _currentReport => _latestReport ?? widget.report;

  Future<void> _buildPlan({DataHealthRecoverySource? recoverySource}) async {
    final service = widget.repairService;
    if (service == null || _stage == _HealthDialogStage.planning) {
      return;
    }
    setState(() {
      _stage = _HealthDialogStage.planning;
      _errorMessage = null;
      _selectedRecoverySource = recoverySource;
    });
    try {
      final plan = await service.buildPlan(
        report: _currentReport,
        recoverySource: recoverySource,
      );
      if (!mounted) {
        return;
      }
      setState(() {
        _plan = plan;
        _stage = _HealthDialogStage.plan;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _HealthDialogStage.report;
        _errorMessage = error is DataHealthRepairException
            ? error.message
            : '生成修复计划失败：$error';
      });
    }
  }

  Future<void> _chooseRecoverySource() async {
    final service = widget.repairService;
    if (service == null || _loadingRecoverySources) {
      return;
    }
    setState(() {
      _loadingRecoverySources = true;
      _errorMessage = null;
    });
    List<DataHealthRecoverySource> sources;
    try {
      sources = await service.listRecoverySources();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _loadingRecoverySources = false;
        _errorMessage = error is DataHealthRepairException
            ? error.message
            : '读取恢复源失败：$error';
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() => _loadingRecoverySources = false);
    if (sources.isEmpty) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('未找到通过完整性校验的恢复源；请使用完整备份恢复或检查数据目录。')),
      );
      return;
    }
    final selected = await showDialog<DataHealthRecoverySource>(
      context: context,
      builder: (dialogContext) => _RecoverySourceDialog(sources: sources),
    );
    if (selected == null || !mounted) {
      return;
    }
    await _buildPlan(recoverySource: selected);
  }

  Future<void> _confirmRepair() async {
    final service = widget.repairService;
    final plan = _plan;
    if (service == null ||
        plan == null ||
        _stage == _HealthDialogStage.executing) {
      return;
    }
    setState(() {
      _stage = _HealthDialogStage.executing;
      _errorMessage = null;
    });
    try {
      final result = await service.executeRepair(plan: plan);
      DataHealthReport? latest = result.postRepairReport;
      if (widget.onRepairCompleted != null) {
        try {
          latest = await widget.onRepairCompleted!(result) ?? latest;
        } on Object {
          // The engine's own post-repair report remains a valid fallback.
        }
      }
      if (!mounted) {
        return;
      }
      setState(() {
        _result = result;
        _latestReport = latest ?? _currentReport;
        _stage = _HealthDialogStage.result;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _stage = _HealthDialogStage.plan;
        _errorMessage = error is DataHealthRepairException
            ? error.message
            : '执行数据修复失败：$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final report = _currentReport;
    final healthy = report.isHealthy;
    return AlertDialog(
      key: const ValueKey('data-health-report-dialog'),
      icon: Icon(
        healthy
            ? Icons.health_and_safety_outlined
            : Icons.warning_amber_rounded,
        color: healthy ? Colors.green : theme.colorScheme.error,
      ),
      title: Text(_titleForStage(healthy, report)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          child: switch (_stage) {
            _HealthDialogStage.report => _buildReportBody(theme, report),
            _HealthDialogStage.planning => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('正在校验数据文件并生成修复计划…'),
                ],
              ),
            ),
            _HealthDialogStage.plan => _buildPlanBody(theme),
            _HealthDialogStage.executing => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 12),
                  Text('正在执行修复并重新校验数据…'),
                ],
              ),
            ),
            _HealthDialogStage.result => _buildResultBody(theme, report),
          },
        ),
      ),
      actions: _buildActions(report),
    );
  }

  String _titleForStage(bool healthy, DataHealthReport report) {
    return switch (_stage) {
      _HealthDialogStage.report =>
        healthy ? '数据健康检查通过' : '数据健康检查发现 ${report.issues.length} 项提示',
      _HealthDialogStage.planning => '生成修复计划',
      _HealthDialogStage.plan => '修复前计划预览',
      _HealthDialogStage.executing => '正在修复数据',
      _HealthDialogStage.result =>
        _result?.success == true ? '修复完成并通过复验' : '数据修复未完成',
    };
  }

  Widget _buildReportBody(ThemeData theme, DataHealthReport report) {
    final healthy = report.isHealthy;
    final summary = <String>[
      '状态：${_statusLabel(report.status)}（警告 ${report.warningCount} · 错误 ${report.errorCount}）',
      '事件 ${report.eventCount} 条',
      '备份 ${report.backupFileCount} 个（已校验 ${report.checkedBackupFileCount} 个）',
      '受管资源 ${report.managedResourceCount} 个',
      '引用资源 ${report.referencedResourceCount} 个',
      '缺失引用 ${report.missingResourceCount} 个',
      '无引用资源 ${report.orphanResourceCount} 个',
      '临时文件 ${report.temporaryFileCount} 个',
      '暂存目录 ${report.stagingDirectoryCount} 个',
    ].join(' · ');
    final hasRepair = widget.repairService != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          summary,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        if (healthy)
          const SelectableText('未发现数据文件、备份、临时文件或资源引用异常。')
        else
          for (final issue in report.issues) _DataHealthIssueCard(issue: issue),
        if (_errorMessage != null) ...[
          const SizedBox(height: 6),
          SelectableText(
            _errorMessage!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Text(
          hasRepair
              ? '修复前预览：以上列出所有异常、影响与处理建议，任何修复都需要你显式确认。'
                    '本检查本身只读核对，不会修改文件；确认修复计划后才会执行经过校验的修复，并在修复后重新运行健康检查。'
                    '主文件异常时可直接点击“查看修复计划”使用默认来源，或先点击“选择恢复源”从通过校验的 .tmp、.bak 或 backups/ 历史快照中指定恢复源。'
                    '对未纳入计划的问题，仍可使用完整备份恢复或确认后的资源清理功能。'
              : '修复前预览：以上列出所有异常、影响与处理建议，任何修复都需要你显式确认。'
                    '本检查仅只读核对，不会修改、修复或删除任何文件。'
                    '需要恢复或清理时，请使用完整的备份恢复流程或确认后的资源清理功能。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildPlanBody(ThemeData theme) {
    final plan = _plan!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          '当前检测到 ${plan.report.issues.length} 项问题，计划执行 ${plan.steps.length} 个修复步骤。'
          '执行前会再次校验文件指纹，计划生成后文件有变化时旧计划会自动失效。',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        if (_selectedRecoverySource != null) ...[
          const SizedBox(height: 4),
          SelectableText(
            '已选恢复源：${_selectedRecoverySource!.label} · '
            '${_selectedRecoverySource!.fileName}'
            '（${_selectedRecoverySource!.eventCount} 条事件）',
            key: const ValueKey('data-health-selected-source-summary'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.primary,
            ),
          ),
        ],
        const SizedBox(height: 8),
        _sectionTitle(theme, '当前检测到的问题'),
        for (final issue in plan.report.issues)
          _DataHealthIssueCard(issue: issue),
        if (plan.steps.isNotEmpty) ...[
          const SizedBox(height: 8),
          _sectionTitle(theme, '修复计划（需确认后执行）'),
          for (final step in plan.steps) _RepairStepCard(step: step),
        ] else
          const SelectableText('当前没有可以自动执行的修复步骤，请使用完整备份恢复或手动处理。'),
        if (plan.unrecoverableIssues.isNotEmpty) ...[
          const SizedBox(height: 8),
          _sectionTitle(theme, '本次不会自动修复的问题'),
          for (final issue in plan.unrecoverableIssues)
            SelectableText(
              '· ${issue.title}（${issue.code}）：${issue.recommendation}',
              style: theme.textTheme.bodySmall,
            ),
        ],
        if (_errorMessage != null) ...[
          const SizedBox(height: 8),
          SelectableText(
            _errorMessage!,
            key: const ValueKey('data-health-repair-error'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildResultBody(ThemeData theme, DataHealthReport report) {
    final result = _result!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          result.message,
          key: const ValueKey('data-health-repair-result'),
          style: theme.textTheme.bodyMedium?.copyWith(
            color: result.success
                ? Colors.green.shade800
                : theme.colorScheme.error,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        SelectableText(
          '复验状态：${result.verified ? '已通过健康检查复验' : '未通过复验'}'
          ' · 事务编号：${result.taskId}'
          '${result.rolledBack ? ' · 已回滚修复前文件' : ''}',
          key: const ValueKey('data-health-repair-verified'),
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        _sectionTitle(theme, '复验后的健康检查'),
        _ReportSummaryAndIssues(
          report: result.postRepairReport ?? report,
          key: const ValueKey('data-health-post-report'),
        ),
      ],
    );
  }

  List<Widget> _buildActions(DataHealthReport report) {
    switch (_stage) {
      case _HealthDialogStage.report:
        return <Widget>[
          TextButton.icon(
            key: const ValueKey('data-health-copy-diagnostic'),
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(text: report.toDiagnosticText()),
              );
              if (!mounted) {
                return;
              }
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(content: Text('诊断报告已复制，不包含事件标题、备注或媒体文件名')),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('复制诊断'),
          ),
          if (widget.repairService != null && !report.isHealthy)
            OutlinedButton.icon(
              key: const ValueKey('data-health-choose-source'),
              onPressed: _loadingRecoverySources ? null : _chooseRecoverySource,
              icon: const Icon(Icons.restore_rounded, size: 18),
              label: Text(_loadingRecoverySources ? '读取恢复源…' : '选择恢复源'),
            ),
          if (widget.repairService != null && !report.isHealthy)
            OutlinedButton.icon(
              key: const ValueKey('data-health-build-plan'),
              onPressed: _buildPlan,
              icon: const Icon(Icons.build_circle_outlined, size: 18),
              label: const Text('查看修复计划'),
            ),
          FilledButton(
            key: const ValueKey('data-health-report-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ];
      case _HealthDialogStage.planning:
      case _HealthDialogStage.executing:
        return <Widget>[
          TextButton(
            onPressed: null,
            child: Text(
              _stage == _HealthDialogStage.planning ? '生成计划中…' : '修复中…',
            ),
          ),
        ];
      case _HealthDialogStage.plan:
        final canExecute = _plan?.canExecute == true;
        return <Widget>[
          TextButton(
            key: const ValueKey('data-health-plan-cancel'),
            onPressed: () => setState(() {
              _stage = _HealthDialogStage.report;
              _errorMessage = null;
            }),
            child: const Text('返回报告'),
          ),
          FilledButton(
            key: const ValueKey('data-health-confirm-repair'),
            onPressed: canExecute ? _confirmRepair : null,
            child: const Text('确认执行修复'),
          ),
        ];
      case _HealthDialogStage.result:
        return <Widget>[
          FilledButton(
            key: const ValueKey('data-health-result-close'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ];
    }
  }

  static String _statusLabel(DataHealthStatus status) {
    return switch (status) {
      DataHealthStatus.normal => '正常',
      DataHealthStatus.warning => '警告',
      DataHealthStatus.error => '错误',
    };
  }

  static Widget _sectionTitle(ThemeData theme, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _ReportSummaryAndIssues extends StatelessWidget {
  const _ReportSummaryAndIssues({required this.report, super.key});

  final DataHealthReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final summary = <String>[
      '状态：${_CountdownDataHealthReportDialogState._statusLabel(report.status)}'
          '（警告 ${report.warningCount} · 错误 ${report.errorCount}）',
      '事件 ${report.eventCount} 条',
      '备份 ${report.backupFileCount} 个（已校验 ${report.checkedBackupFileCount} 个）',
      '缺失引用 ${report.missingResourceCount} 个',
      '无引用资源 ${report.orphanResourceCount} 个',
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SelectableText(
          summary,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 6),
        if (report.isHealthy)
          const SelectableText('未发现数据文件、备份、临时文件或资源引用异常。')
        else
          for (final issue in report.issues) _DataHealthIssueCard(issue: issue),
      ],
    );
  }
}

class _RepairStepCard extends StatelessWidget {
  const _RepairStepCard({required this.step});

  final DataHealthRepairStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: ValueKey('data-health-repair-step-${step.stepId}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: theme.colorScheme.primary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            step.title,
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          SelectableText(
            '可用来源：${step.sourceFile}（${step.sourceEventCount} 条事件，SHA-256 ${step.sourceSha256.substring(0, 12)}…）',
            style: theme.textTheme.bodySmall,
          ),
          SelectableText(
            '预计恢复文件：${step.affectedFile}',
            style: theme.textTheme.bodySmall,
          ),
          SelectableText(
            step.preservedOriginalPath == null
                ? '将保留的原始文件：目标当前不存在，无需保留原文件'
                : '将保留的原始文件：${step.preservedOriginalPath}',
            style: theme.textTheme.bodySmall,
          ),
          SelectableText(
            '可能丢失的内容：${step.possibleLoss}',
            style: theme.textTheme.bodySmall,
          ),
          SelectableText(
            '失败时的处理：${step.failureHandling}',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _DataHealthIssueCard extends StatelessWidget {
  const _DataHealthIssueCard({required this.issue});

  final DataHealthIssue issue;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isError = issue.severity == DataHealthSeverity.error;
    final color = isError ? theme.colorScheme.error : Colors.orange.shade800;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${isError ? '错误' : '提示'} · ${issue.title}',
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (issue.filePath != null || issue.fileState != null) ...[
            const SizedBox(height: 4),
            SelectableText(
              '位置：${issue.filePath ?? '受管存储'}'
              '${issue.fileState == null ? '' : ' · 状态：${issue.fileState}'}'
              '${issue.impact == null ? '' : ' · 影响：${issue.impact}'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 4),
          SelectableText(issue.detail, style: theme.textTheme.bodySmall),
          const SizedBox(height: 4),
          SelectableText(
            '处理建议：${issue.recommendation}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _RecoverySourceDialog extends StatefulWidget {
  const _RecoverySourceDialog({required this.sources});

  final List<DataHealthRecoverySource> sources;

  @override
  State<_RecoverySourceDialog> createState() => _RecoverySourceDialogState();
}

class _RecoverySourceDialogState extends State<_RecoverySourceDialog> {
  DataHealthRecoverySource? _selected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      key: const ValueKey('data-health-source-dialog'),
      icon: const Icon(Icons.restore_rounded),
      title: const Text('选择恢复源'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                '仅列出通过完整性校验的本地文件；所选文件只读，不会修改或删除。'
                '指定来源后仍需在修复计划页确认才会执行，执行前会再次校验文件指纹。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              for (var index = 0; index < widget.sources.length; index++)
                _RecoverySourceTile(
                  key: ValueKey('data-health-source-$index'),
                  source: widget.sources[index],
                  selected: identical(_selected, widget.sources[index]),
                  onTap: () =>
                      setState(() => _selected = widget.sources[index]),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('data-health-source-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton(
          key: const ValueKey('data-health-source-confirm'),
          onPressed: _selected == null
              ? null
              : () => Navigator.of(context).pop(_selected),
          child: const Text('生成修复计划'),
        ),
      ],
    );
  }
}

class _RecoverySourceTile extends StatelessWidget {
  const _RecoverySourceTile({
    super.key,
    required this.source,
    required this.selected,
    required this.onTap,
  });

  final DataHealthRecoverySource source;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          selected
              ? Icons.radio_button_checked_rounded
              : Icons.radio_button_unchecked_rounded,
          color: selected ? theme.colorScheme.primary : null,
        ),
        title: Text(source.label),
        subtitle: Text(
          '${source.fileName} · ${source.eventCount} 条事件 · '
          'SHA-256 ${source.sha256.substring(0, 12)}…',
        ),
        onTap: onTap,
      ),
    );
  }
}
