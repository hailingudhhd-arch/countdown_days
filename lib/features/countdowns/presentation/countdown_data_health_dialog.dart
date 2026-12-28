import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

Future<void> showCountdownDataHealthReport(
  BuildContext context,
  DataHealthReport report,
) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => CountdownDataHealthReportDialog(report: report),
  );
}

class CountdownDataHealthReportDialog extends StatelessWidget {
  const CountdownDataHealthReportDialog({required this.report, super.key});

  final DataHealthReport report;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final healthy = report.isHealthy;
    final statusLabel = switch (report.status) {
      DataHealthStatus.normal => '正常',
      DataHealthStatus.warning => '警告',
      DataHealthStatus.error => '错误',
    };
    final summary = <String>[
      '状态：$statusLabel（警告 ${report.warningCount} · 错误 ${report.errorCount}）',
      '事件 ${report.eventCount} 条',
      '备份 ${report.backupFileCount} 个（已校验 ${report.checkedBackupFileCount} 个）',
      '受管资源 ${report.managedResourceCount} 个',
      '引用资源 ${report.referencedResourceCount} 个',
      '缺失引用 ${report.missingResourceCount} 个',
      '无引用资源 ${report.orphanResourceCount} 个',
      '临时文件 ${report.temporaryFileCount} 个',
      '暂存目录 ${report.stagingDirectoryCount} 个',
    ].join(' · ');

    return AlertDialog(
      key: const ValueKey('data-health-report-dialog'),
      icon: Icon(
        healthy
            ? Icons.health_and_safety_outlined
            : Icons.warning_amber_rounded,
        color: healthy ? Colors.green : theme.colorScheme.error,
      ),
      title: Text(
        healthy ? '数据健康检查通过' : '数据健康检查发现 ${report.issues.length} 项提示',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 540),
        child: SingleChildScrollView(
          child: Column(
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
                for (final issue in report.issues)
                  _DataHealthIssueCard(issue: issue),
              const SizedBox(height: 10),
              Text(
                '修复前预览：以上列出所有异常、影响与处理建议，任何修复都需要你显式确认。'
                '本检查仅只读核对，不会修改、修复或删除任何文件。'
                '需要恢复或清理时，请使用完整的备份恢复流程或确认后的资源清理功能。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          key: const ValueKey('data-health-copy-diagnostic'),
          onPressed: () async {
            await Clipboard.setData(
              ClipboardData(text: report.toDiagnosticText()),
            );
            if (!context.mounted) {
              return;
            }
            ScaffoldMessenger.maybeOf(context)?.showSnackBar(
              const SnackBar(content: Text('诊断报告已复制，不包含事件标题、备注或媒体文件名')),
            );
          },
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('复制诊断'),
        ),
        FilledButton(
          key: const ValueKey('data-health-report-close'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('知道了'),
        ),
      ],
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
