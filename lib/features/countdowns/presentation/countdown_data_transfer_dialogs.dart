import 'dart:convert';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/mobile_file_export.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

const int countdownImportMaxBytes = 20 * 1024 * 1024;
const String countdownImportSizeErrorMessage = 'JSON 文件不能超过 20 MB';
const String countdownImportEmptyErrorMessage = '所选 JSON 文件是空文件';
const String countdownImportEncodingErrorMessage = '所选文件不是有效的 UTF-8 文本';
const int countdownFullBackupMaxBytes = 256 * 1024 * 1024;
const String countdownFullBackupSizeErrorMessage = '完整备份文件不能超过 256 MB';
const String countdownFullBackupEmptyErrorMessage = '所选完整备份文件是空文件';

class CountdownFullBackupFile {
  const CountdownFullBackupFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

typedef CountdownFullBackupPicker = Future<CountdownFullBackupFile?> Function();

typedef CountdownFullBackupSaver = Future<String?> Function({
  required String suggestedName,
  required Uint8List bytes,
});

class CountdownImportFile {
  const CountdownImportFile({required this.name, required this.content});

  final String name;
  final String content;
}

typedef CountdownImportFilePicker = Future<CountdownImportFile?> Function();

typedef CountdownExportFileSaver = Future<String?> Function({
  required String suggestedName,
  required String content,
});

class CountdownExportSuccess {
  const CountdownExportSuccess({
    required this.path,
    required this.suggestedName,
    required this.exportedCount,
  });

  final String path;
  final String suggestedName;
  final int exportedCount;
}

const XTypeGroup _jsonTypeGroup = XTypeGroup(
  label: 'JSON 数据文件',
  extensions: <String>['json'],
  mimeTypes: <String>['application/json'],
  uniformTypeIdentifiers: <String>['public.json'],
);

const XTypeGroup _fullBackupTypeGroup = XTypeGroup(
  label: '倒数日完整备份',
  extensions: <String>[fullBackupFileExtension],
  mimeTypes: <String>['application/zip'],
  uniformTypeIdentifiers: <String>['public.data'],
);

Future<CountdownImportFile?> pickCountdownJsonFile() async {
  final selected = await openFile(
    acceptedTypeGroups: const <XTypeGroup>[_jsonTypeGroup],
  );
  if (selected == null) {
    return null;
  }
  final length = await selected.length();
  if (length > countdownImportMaxBytes) {
    throw const FormatException(countdownImportSizeErrorMessage);
  }
  final bytes = await selected.readAsBytes();
  return decodeCountdownImportBytes(name: selected.name, bytes: bytes);
}

/// Validates size and UTF-8 encoding before the JSON parser sees the file.
CountdownImportFile decodeCountdownImportBytes({
  required String name,
  required List<int> bytes,
  int maximumBytes = countdownImportMaxBytes,
}) {
  if (bytes.isEmpty) {
    throw const FormatException(countdownImportEmptyErrorMessage);
  }
  if (bytes.length > maximumBytes) {
    throw const FormatException(countdownImportSizeErrorMessage);
  }
  final String content;
  try {
    content = utf8.decode(bytes);
  } on FormatException {
    throw const FormatException(countdownImportEncodingErrorMessage);
  }
  return CountdownImportFile(name: name, content: content);
}

CountdownFullBackupFile decodeCountdownFullBackupBytes({
  required String name,
  required List<int> bytes,
  int maximumBytes = countdownFullBackupMaxBytes,
}) {
  if (bytes.isEmpty) {
    throw const FormatException(countdownFullBackupEmptyErrorMessage);
  }
  if (bytes.length > maximumBytes) {
    throw const FormatException(countdownFullBackupSizeErrorMessage);
  }
  return CountdownFullBackupFile(name: name, bytes: Uint8List.fromList(bytes));
}

Future<CountdownFullBackupFile?> pickCountdownFullBackupFile() async {
  final selected = await openFile(
    acceptedTypeGroups: const <XTypeGroup>[_fullBackupTypeGroup],
  );
  if (selected == null) {
    return null;
  }
  final length = await selected.length();
  if (length > countdownFullBackupMaxBytes) {
    throw const FormatException(countdownFullBackupSizeErrorMessage);
  }
  if (length == 0) {
    throw const FormatException(countdownFullBackupEmptyErrorMessage);
  }
  final bytes = await selected.readAsBytes();
  return decodeCountdownFullBackupBytes(name: selected.name, bytes: bytes);
}

Future<String?> saveCountdownFullBackupFile({
  required String suggestedName,
  required Uint8List bytes,
}) async {
  var targetName = suggestedName;
  if (!targetName.toLowerCase().endsWith('.$fullBackupFileExtension')) {
    targetName = '$targetName.$fullBackupFileExtension';
  }
  if (Platform.isAndroid || Platform.isIOS) {
    return _saveMobileCountdownExport(
      suggestedName: targetName,
      bytes: bytes,
      mimeType: 'application/zip',
    );
  }

  final location = await getSaveLocation(
    suggestedName: targetName,
    acceptedTypeGroups: const <XTypeGroup>[_fullBackupTypeGroup],
  );
  if (location == null) {
    return null;
  }
  final selectedPath = location.path;
  final normalizedPath =
      selectedPath.toLowerCase().endsWith('.$fullBackupFileExtension')
      ? selectedPath
      : '$selectedPath.$fullBackupFileExtension';
  final file = File(normalizedPath);
  await writeCountdownExportBytes(file, bytes);
  return file.path;
}

Future<String?> saveCountdownJsonFile({
  required String suggestedName,
  required String content,
}) async {
  if (Platform.isAndroid || Platform.isIOS) {
    return _saveMobileCountdownExport(
      suggestedName: suggestedName,
      bytes: Uint8List.fromList(utf8.encode(content)),
      mimeType: 'application/json',
    );
  }

  final location = await getSaveLocation(
    suggestedName: suggestedName,
    acceptedTypeGroups: const <XTypeGroup>[_jsonTypeGroup],
  );
  if (location == null) {
    return null;
  }
  final file = File(location.path);
  await writeCountdownExportFile(file, content);
  return file.path;
}

/// Replaces [target] via a same-directory temporary file so an interrupted or
/// failed export never leaves a truncated file at the destination.
Future<void> writeCountdownExportFile(File target, String content) {
  return writeCountdownExportBytes(target, utf8.encode(content));
}

Future<void> writeCountdownExportBytes(
  File target,
  List<int> bytes, {
  Future<void> Function(File target)? afterTargetReplaced,
}) async {
  final parent = target.parent;
  await parent.create(recursive: true);
  final temporary = File('${target.path}.tmp');
  final backup = File('${target.path}.bak');
  var targetReplaced = false;
  try {
    await temporary.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      if (await backup.exists()) {
        await backup.delete();
      }
      await target.rename(backup.path);
    }
    try {
      await temporary.rename(target.path);
      targetReplaced = true;
      await afterTargetReplaced?.call(target);
      final written = await target.readAsBytes();
      if (!_sameBytes(written, bytes)) {
        throw FileSystemException('导出文件写入回读校验失败。', target.path);
      }
    } on Object {
      if (targetReplaced) {
        try {
          if (await target.exists()) {
            await target.delete();
          }
          if (await backup.exists()) {
            await backup.rename(target.path);
          }
        } on FileSystemException {
          // Keep the original failure; the backup remains beside the target.
        }
      } else {
        try {
          if (!await target.exists() && await backup.exists()) {
            await backup.copy(target.path);
          }
        } on FileSystemException {
          // Keep the original failure; the backup remains beside the target.
        }
      }
      rethrow;
    }
    if (await backup.exists()) {
      try {
        await backup.delete();
      } on FileSystemException {
        // A stale backup after a successful export is harmless.
      }
    }
  } on Object {
    await deleteTemporaryArtifactQuietly(temporary);
    rethrow;
  }
}

bool _sameBytes(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

Future<String?> _saveMobileCountdownExport({
  required String suggestedName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  try {
    return await saveCountdownMobileExportFile(
      suggestedName: suggestedName,
      bytes: bytes,
      mimeType: mimeType,
    );
  } on MissingPluginException {
    // Older native shells without the export channel keep the previous
    // private exports directory as a non-blocking fallback.
    final root = await getCountdownApplicationSupportDirectory();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}exports',
    );
    final file = File(
      '${directory.path}${Platform.pathSeparator}$suggestedName',
    );
    await writeCountdownExportBytes(file, bytes);
    return file.path;
  }
}

Future<void> showCountdownImportFlow(
  BuildContext context,
  CountdownController controller, {
  CountdownImportFilePicker picker = pickCountdownJsonFile,
}) async {
  final CountdownImportFile? file;
  try {
    file = await picker();
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '无法读取导入文件',
        message: error is FormatException ? error.message : '$error',
        isError: true,
      );
    }
    return;
  }
  if (file == null || !context.mounted) {
    return;
  }

  final preview = CountdownExchange.inspect(
    file.content,
    existing: controller.events,
  );
  final mode = await showDialog<CountdownImportMode>(
    context: context,
    builder: (dialogContext) =>
        CountdownImportPreviewDialog(fileName: file!.name, preview: preview),
  );
  if (mode == null || !context.mounted) {
    return;
  }

  try {
    final outcome = await controller.importEvents(preview.events, mode: mode);
    if (!context.mounted) {
      return;
    }
    final summary = outcome.mode == CountdownImportMode.merge
        ? '已合并导入 ${outcome.importedCount} 条事件，跳过 ${outcome.skippedDuplicateCount} 条重复事件。\n当前共 ${outcome.totalCount} 条事件。'
        : '已用 ${outcome.importedCount} 条事件完整替换原有数据。\n当前共 ${outcome.totalCount} 条事件。';
    final backup = outcome.backupPath == null
        ? ''
        : '\n\n导入前自动备份：\n${outcome.backupPath}';
    await _showMessageDialog(
      context,
      title: '导入完成',
      message: '$summary$backup',
    );
  } on Object {
    if (!context.mounted) {
      return;
    }
    final message = controller.errorMessage ?? '导入失败，已回滚到导入前的数据。';
    await _showMessageDialog(
      context,
      title: '导入失败',
      message: '$message\n原有数据未被破坏，请检查文件或存储权限后重试。',
      isError: true,
    );
  }
}

Future<void> showCountdownExportFlow(
  BuildContext context,
  CountdownController controller, {
  CountdownExportFileSaver saver = saveCountdownJsonFile,
  DateTime Function()? clock,
}) async {
  final result = await showDialog<CountdownExportSuccess>(
    context: context,
    builder: (dialogContext) => CountdownExportDialog(
      controller: controller,
      saver: saver,
      clock: clock ?? DateTime.now,
    ),
  );
  if (result == null || !context.mounted) {
    return;
  }
  await _showMessageDialog(
    context,
    title: '导出成功',
    message:
        '已导出 ${result.exportedCount} 条事件到：\n${describeCountdownExportLocation(result.path)}\n\n文件名：${result.suggestedName}',
  );
}

Future<void> showCountdownFullBackupImportFlow(
  BuildContext context,
  CountdownController controller, {
  CountdownFullBackupPicker picker = pickCountdownFullBackupFile,
}) async {
  if (!controller.supportsFullBackup) {
    await _showMessageDialog(
      context,
      title: '完整备份不可用',
      message: '当前运行模式未启用完整备份导入。',
      isError: true,
    );
    return;
  }
  final CountdownFullBackupFile? picked;
  try {
    picked = await picker();
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '无法读取完整备份文件',
        message: error is FormatException ? error.message : '$error',
        isError: true,
      );
    }
    return;
  }
  if (picked == null || !context.mounted) {
    return;
  }
  final selected = picked;

  final FullBackupInspection inspection;
  try {
    inspection = await controller.inspectFullBackup(picked.bytes);
  } on FullBackupException catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '完整备份校验未通过',
        message: error.message,
        isError: true,
      );
    }
    return;
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '完整备份校验未通过',
        message: '$error',
        isError: true,
      );
    }
    return;
  }
  if (!context.mounted) {
    return;
  }

  final mode = await showDialog<CountdownImportMode>(
    context: context,
    builder: (dialogContext) => CountdownFullBackupImportPreviewDialog(
      fileName: selected.name,
      inspection: inspection,
    ),
  );
  if (mode == null || !context.mounted) {
    return;
  }

  try {
    final outcome = await controller.importFullBackup(
      selected.bytes,
      mode: mode,
    );
    if (!context.mounted) {
      return;
    }
    final summary = outcome.mode == CountdownImportMode.merge
        ? '已合并导入 ${outcome.importedCount} 条事件，跳过 ${outcome.skippedDuplicateCount} 条重复事件。\n当前共 ${outcome.totalCount} 条事件。'
        : '已用 ${outcome.importedCount} 条事件完整替换原有数据。\n当前共 ${outcome.totalCount} 条事件。';
    final modules = outcome.formatVersion >= 2
        ? outcome.mode == CountdownImportMode.replace
              ? '\n已恢复宠物存档、应用设置、Liquid Glass 配置'
                    '${outcome.restoredBackground ? '和背景图片' : ''}。'
              : '\n已保留当前宠物存档、应用设置与背景配置。'
        : '';
    final resources =
        '\n已恢复封面 ${outcome.restoredCoverCount} 个、音频 ${outcome.restoredAudioCount} 个。';
    final backup = outcome.backupPath == null
        ? ''
        : '\n\n导入前自动备份：\n${outcome.backupPath}';
    final warnings = outcome.cleanupWarnings.isEmpty
        ? ''
        : '\n\n提示：\n${outcome.cleanupWarnings.join('\n')}';
    await _showMessageDialog(
      context,
      title: '完整备份导入完成',
      message: '$summary$modules$resources$backup$warnings',
    );
  } on Object {
    if (!context.mounted) {
      return;
    }
    final message = controller.errorMessage ?? '完整备份导入失败，原有数据未被破坏。';
    await _showMessageDialog(
      context,
      title: '完整备份导入失败',
      message: message,
      isError: true,
    );
  }
}

Future<void> showCountdownFullBackupExportFlow(
  BuildContext context,
  CountdownController controller, {
  CountdownFullBackupSaver saver = saveCountdownFullBackupFile,
}) async {
  if (!controller.supportsFullBackup) {
    await _showMessageDialog(
      context,
      title: '完整备份不可用',
      message: '当前运行模式未启用完整备份导出。',
      isError: true,
    );
    return;
  }
  final FullBackupExportResult result;
  try {
    result = await controller.exportFullBackup();
  } on FullBackupException catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '无法导出完整备份',
        message: error.message,
        isError: true,
      );
    }
    return;
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '无法导出完整备份',
        message: '$error',
        isError: true,
      );
    }
    return;
  }
  if (!context.mounted) {
    return;
  }

  final String? path;
  try {
    path = await saver(suggestedName: result.fileName, bytes: result.bytes);
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '保存完整备份失败',
        message: '$error',
        isError: true,
      );
    }
    return;
  }
  if (path == null || !context.mounted) {
    return;
  }
  await _showMessageDialog(
    context,
    title: '完整备份导出成功',
    message:
        '已导出 ${result.manifest.eventCount} 条事件、'
        '宠物存档、应用设置与 Liquid Glass 配置、'
        '${result.manifest.coverCount} 个封面、'
        '${result.manifest.audioCount} 个自定义音频'
        '${result.manifest.resourceFiles.any((entry) => entry.role == 'background') ? '、背景图片' : ''}。\n\n'
        '文件名：${result.fileName}\n'
        '保存位置：\n${describeCountdownExportLocation(path)}\n\n'
        '备份包格式版本：${result.manifest.formatVersion}\n'
        '统一 Manifest 已记录全部数据与资源的大小、SHA-256、引用关系及快照版本。',
  );
}

Future<void> showCountdownOrphanResourceCleanupFlow(
  BuildContext context,
  CountdownController controller,
) async {
  if (!controller.supportsFullBackup) {
    await _showMessageDialog(
      context,
      title: '资源清理不可用',
      message: '当前运行模式未启用本地资源目录扫描。',
      isError: true,
    );
    return;
  }
  final OrphanResourceScanResult scan;
  try {
    scan = await controller.scanOrphanResources();
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '无法扫描本地资源',
        message: '$error',
        isError: true,
      );
    }
    return;
  }
  if (!context.mounted) {
    return;
  }
  if (scan.isEmpty) {
    final ignored = scan.ignoredFileCount == 0
        ? ''
        : '\n\n已忽略 ${scan.ignoredFileCount} 个非受管文件（临时文件、未知扩展名或子目录等），不会被删除。';
    await _showMessageDialog(
      context,
      title: '没有发现无用资源',
      message:
          '已扫描 ${scan.scannedFileCount} 个受管封面和音频文件，'
          '全部正在被事件引用。$ignored',
    );
    return;
  }

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (_) => CountdownOrphanCleanupPreviewDialog(scan: scan),
  );
  if (confirmed != true || !context.mounted) {
    return;
  }

  final OrphanResourceCleanupResult result;
  try {
    result = await controller.cleanupOrphanResources(scan.orphans);
  } on Object catch (error) {
    if (context.mounted) {
      await _showMessageDialog(
        context,
        title: '清理无用资源失败',
        message: '$error\n\n未完成的删除不会回滚已删除的其他无用文件；可重新扫描确认剩余项。',
        isError: true,
      );
    }
    return;
  }
  if (!context.mounted) {
    return;
  }
  final failureLines = result.failures
      .take(5)
      .map(
        (failure) => '• ${failure.resource.relativeLabel}：${failure.message}',
      )
      .join('\n');
  final remainingFailures = result.failedCount > 5
      ? '\n… 还有 ${result.failedCount - 5} 个失败项'
      : '';
  final lines = <String>[
    '已删除 ${result.deletedCount} 个无用文件，释放 ${_formatByteSize(result.deletedBytes)}。',
    if (result.skippedCount > 0)
      '跳过 ${result.skippedCount} 个文件（已被事件引用、已不存在或重复提交）。',
    if (result.hasFailures)
      '删除失败 ${result.failedCount} 个：\n$failureLines$remainingFailures',
  ];
  await _showMessageDialog(
    context,
    title: result.hasFailures ? '部分无用资源清理失败' : '无用资源清理完成',
    message: lines.join('\n\n'),
    isError: result.hasFailures,
  );
}

class CountdownOrphanCleanupPreviewDialog extends StatelessWidget {
  const CountdownOrphanCleanupPreviewDialog({required this.scan, super.key});

  final OrphanResourceScanResult scan;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _TransferDialogFrame(
      key: const ValueKey('orphan-cleanup-preview-dialog'),
      icon: Icons.cleaning_services_outlined,
      title: '无用资源清理预览',
      subtitle: '只删除当前没有被任何事件引用的受管封面和音频',
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            key: const ValueKey('cancel-orphan-cleanup-button'),
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const ValueKey('confirm-orphan-cleanup-button'),
            style: FilledButton.styleFrom(
              backgroundColor: theme.colorScheme.error,
              foregroundColor: theme.colorScheme.onError,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: Text('确认删除 ${scan.totalCount} 个文件'),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatusBadge(
                icon: Icons.cleaning_services_outlined,
                label: '共 ${scan.totalCount} 个无引用文件',
                color: theme.colorScheme.error,
              ),
              _StatusBadge(
                icon: Icons.sd_storage_outlined,
                label: '可释放 ${_formatByteSize(scan.totalBytes)}',
                color: Colors.teal,
              ),
              _StatusBadge(
                icon: Icons.fact_check_outlined,
                label: '已扫描 ${scan.scannedFileCount} 个受管文件',
                color: Colors.blueGrey,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatChip(label: '无引用封面', value: '${scan.coverCount}'),
              _StatChip(label: '无引用音频', value: '${scan.audioCount}'),
              _StatChip(label: '无引用文件', value: '${scan.totalCount}'),
              _StatChip(
                label: '可释放空间',
                value: _formatByteSize(scan.totalBytes),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            '确认前不会删除任何文件。清理时会重新扫描当前事件引用：'
            '如果某个文件在预览后被事件引用、已被移动或删除，会自动跳过。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (scan.ignoredFileCount > 0) ...[
            const SizedBox(height: 6),
            Text(
              '已忽略 ${scan.ignoredFileCount} 个非受管文件（临时文件、未知扩展名、非受管文件名或子目录等），不会被删除。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '待清理文件',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          for (final orphan in scan.orphans.take(30))
            _OrphanResourceRow(resource: orphan),
          if (scan.orphans.length > 30)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '仅展示前 30 个，共 ${scan.orphans.length} 个无引用文件。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Text(
            '删除后无法恢复；如果仍需保留这些文件，请先取消并导出完整备份。'
            '应用不会在未经你确认的情况下自动清理任何资源。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.error,
            ),
          ),
        ],
      ),
    );
  }
}

class _OrphanResourceRow extends StatelessWidget {
  const _OrphanResourceRow({required this.resource});

  final OrphanResource resource;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isCover = resource.kind == OrphanResourceKind.cover;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(
            isCover ? Icons.image_outlined : Icons.audio_file_outlined,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  resource.relativeLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${resource.kindLabel} · ${_formatByteSize(resource.byteSize)} · '
                  '${_formatBackupDateTime(resource.modifiedAt)}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class CountdownFullBackupImportPreviewDialog extends StatefulWidget {
  const CountdownFullBackupImportPreviewDialog({
    required this.fileName,
    required this.inspection,
    super.key,
  });

  final String fileName;
  final FullBackupInspection inspection;

  @override
  State<CountdownFullBackupImportPreviewDialog> createState() =>
      _CountdownFullBackupImportPreviewDialogState();
}

class _CountdownFullBackupImportPreviewDialogState
    extends State<CountdownFullBackupImportPreviewDialog> {
  CountdownImportMode _mode = CountdownImportMode.merge;

  bool get _canConfirm {
    final preview = widget.inspection.preview;
    if (!preview.canImport) {
      return false;
    }
    if (_mode == CountdownImportMode.merge) {
      return preview.mergeAddedCount > 0;
    }
    return preview.replaceCount > 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inspection = widget.inspection;
    final manifest = inspection.manifest;
    final preview = inspection.preview;
    final confirmLabel = switch (_mode) {
      CountdownImportMode.merge => '确认合并 ${preview.mergeAddedCount} 条',
      CountdownImportMode.replace => '确认替换为 ${preview.replaceCount} 条',
    };

    return _TransferDialogFrame(
      key: const ValueKey('full-backup-import-preview-dialog'),
      icon: Icons.inventory_2_outlined,
      title: '完整备份导入预览',
      subtitle: widget.fileName,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            key: const ValueKey('cancel-full-backup-import-button'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const ValueKey('confirm-full-backup-import-button'),
            onPressed: _canConfirm
                ? () => Navigator.of(context).pop(_mode)
                : null,
            icon: const Icon(Icons.file_download_done_rounded),
            label: Text(confirmLabel),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatusBadge(
                icon: Icons.inventory_2_outlined,
                label: '完整备份 formatVersion ${manifest.formatVersion}',
                color: theme.colorScheme.primary,
              ),
              _StatusBadge(
                icon: Icons.verified_user_outlined,
                label: manifest.isV2
                    ? 'Manifest 已校验全部数据与资源'
                    : '事件、封面、音频 SHA-256 已验证',
                color: Colors.green,
              ),
              _StatusBadge(
                icon: Icons.schema_outlined,
                label: preview.schemaVersion == null
                    ? '未知事件版本'
                    : 'schemaVersion ${preview.schemaVersion}',
                color: preview.isLegacy ? Colors.orange : Colors.blueGrey,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${manifest.appName}'
            '${manifest.appVersion.isEmpty ? '' : ' ${manifest.appVersion}'}'
            ' · 创建于 ${_formatBackupDateTime(manifest.createdAt)} · '
            '${_formatByteSize(inspection.archiveByteCount)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatChip(label: '文件事件', value: '${preview.sourceEventCount}'),
              _StatChip(label: '有效事件', value: '${preview.events.length}'),
              _StatChip(label: '现有事件', value: '${preview.existingCount}'),
              _StatChip(label: '封面资源', value: '${manifest.coverCount}'),
              _StatChip(label: '音频资源', value: '${manifest.audioCount}'),
              if (manifest.isV2) ...[
                _StatChip(label: '宠物存档', value: inspection.petSummary ?? '已包含'),
                _StatChip(
                  label: '设置/玻璃配置',
                  value: inspection.hasSettings ? '已包含' : '未包含',
                ),
                _StatChip(
                  label: '背景图片',
                  value: inspection.backgroundIncluded ? '已包含' : '无',
                ),
              ],
              _StatChip(
                label: '与现有重复',
                value: '${preview.duplicateWithExistingCount}',
              ),
              _StatChip(
                label: '文件内重复',
                value: '${preview.duplicateInFileCount}',
              ),
            ],
          ),
          if (preview.errors.isNotEmpty) ...[
            const SizedBox(height: 12),
            _IssueList(
              title: '无法导入（${preview.errors.length} 项错误）',
              issues: preview.errors,
              color: Colors.red,
              icon: Icons.error_outline_rounded,
            ),
          ],
          if (preview.warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _IssueList(
              title: '提示（${preview.warnings.length} 项）',
              issues: preview.warnings,
              color: Colors.orange,
              icon: Icons.info_outline_rounded,
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '导入方式',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          _ImportModeTile(
            key: const ValueKey('full-backup-import-mode-merge'),
            selected: _mode == CountdownImportMode.merge,
            icon: Icons.merge_type_rounded,
            title: '合并导入（推荐）',
            description:
                '保留现有 ${preview.existingCount} 条事件，新增 ${preview.mergeAddedCount} 条，'
                '跳过 ${preview.mergeSkippedCount} 条重复事件；导入后共 ${preview.mergeResultCount} 条。'
                '恢复备份中的封面、自定义音频及无引用音频；保留当前宠物、设置与背景。',
            onTap: () => setState(() => _mode = CountdownImportMode.merge),
          ),
          const SizedBox(height: 8),
          _ImportModeTile(
            key: const ValueKey('full-backup-import-mode-replace'),
            selected: _mode == CountdownImportMode.replace,
            icon: Icons.swap_horiz_rounded,
            title: '完整替换',
            description:
                '用备份包中的 ${preview.replaceCount} 条事件及资源替换当前 ${preview.existingCount} 条事件。'
                '${manifest.isV2 ? '同时恢复宠物存档、应用设置、Liquid Glass 配置、背景图片和全部自定义音频；' : ''}'
                '导入前自动备份原数据；成功后清理不再被引用的旧封面和音频。',
            onTap: () => setState(() => _mode = CountdownImportMode.replace),
          ),
          if (preview.canImport &&
              _mode == CountdownImportMode.merge &&
              preview.mergeAddedCount == 0) ...[
            const SizedBox(height: 10),
            Text(
              '备份包中没有可新增的事件，无需合并。',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.orange),
            ),
          ],
          if (preview.canImport &&
              _mode == CountdownImportMode.replace &&
              preview.events.isEmpty &&
              preview.existingCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              '备份包为空，已阻止覆盖现有的 ${preview.existingCount} 条事件。',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
            ),
          ],
          const SizedBox(height: 10),
          Text(
            manifest.isV2
                ? '导入过程先生成完整暂存状态并校验统一 Manifest；事件、宠物、设置、背景与资源'
                      '全部写入并复验后才完成。恢复期间会暂停宠物奖励写入，任一步骤失败会整体回滚。'
                : '导入过程使用暂存与事务日志：事件 JSON 写入并回读校验成功后才完成；'
                      '任一步骤失败会回滚，原有事件和资源不会被破坏。',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          if (preview.events.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '事件预览',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            for (final event in preview.events.take(12))
              _ImportEventRow(
                event: event,
                duplicateWithExisting: preview.duplicateWithExistingIds
                    .contains(event.id),
                duplicateInFile: preview.duplicateInFileIds.contains(event.id),
              ),
            if (preview.events.length > 12)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '仅展示前 12 条，共 ${preview.events.length} 条有效事件。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class CountdownImportPreviewDialog extends StatefulWidget {
  const CountdownImportPreviewDialog({
    required this.fileName,
    required this.preview,
    super.key,
  });

  final String fileName;
  final CountdownImportPreview preview;

  @override
  State<CountdownImportPreviewDialog> createState() =>
      _CountdownImportPreviewDialogState();
}

class _CountdownImportPreviewDialogState
    extends State<CountdownImportPreviewDialog> {
  CountdownImportMode _mode = CountdownImportMode.merge;

  bool get _canConfirm {
    final preview = widget.preview;
    if (!preview.canImport) {
      return false;
    }
    if (_mode == CountdownImportMode.merge) {
      return preview.mergeAddedCount > 0;
    }
    return preview.replaceCount > 0;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = widget.preview;
    final confirmLabel = switch (_mode) {
      CountdownImportMode.merge => '确认合并 ${preview.mergeAddedCount} 条',
      CountdownImportMode.replace => '确认替换为 ${preview.replaceCount} 条',
    };

    return _TransferDialogFrame(
      key: const ValueKey('import-preview-dialog'),
      icon: Icons.fact_check_outlined,
      title: '导入预览',
      subtitle: widget.fileName,
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            key: const ValueKey('cancel-import-button'),
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const ValueKey('confirm-import-button'),
            onPressed: _canConfirm
                ? () => Navigator.of(context).pop(_mode)
                : null,
            icon: const Icon(Icons.file_download_done_rounded),
            label: Text(confirmLabel),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatusBadge(
                icon: Icons.schema_outlined,
                label: preview.schemaVersion == null
                    ? '未知版本'
                    : 'schemaVersion ${preview.schemaVersion}',
                color: theme.colorScheme.primary,
              ),
              if (preview.integrityVerified)
                const _StatusBadge(
                  icon: Icons.verified_user_outlined,
                  label: 'SHA-256 摘要已验证',
                  color: Colors.green,
                )
              else if (preview.isLegacy)
                const _StatusBadge(
                  icon: Icons.history_rounded,
                  label: '旧版 v1 · 无摘要',
                  color: Colors.orange,
                )
              else if (!preview.canImport)
                const _StatusBadge(
                  icon: Icons.gpp_bad_outlined,
                  label: '校验未通过',
                  color: Colors.red,
                ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _StatChip(label: '文件事件', value: '${preview.sourceEventCount}'),
              _StatChip(label: '有效事件', value: '${preview.events.length}'),
              _StatChip(label: '现有事件', value: '${preview.existingCount}'),
              _StatChip(
                label: '与现有重复',
                value: '${preview.duplicateWithExistingCount}',
              ),
              _StatChip(
                label: '文件内重复',
                value: '${preview.duplicateInFileCount}',
              ),
              _StatChip(label: '错误', value: '${preview.errors.length}'),
            ],
          ),
          if (preview.errors.isNotEmpty) ...[
            const SizedBox(height: 12),
            _IssueList(
              title: '无法导入（${preview.errors.length} 项错误）',
              issues: preview.errors,
              color: Colors.red,
              icon: Icons.error_outline_rounded,
            ),
          ],
          if (preview.warnings.isNotEmpty) ...[
            const SizedBox(height: 12),
            _IssueList(
              title: '提示（${preview.warnings.length} 项）',
              issues: preview.warnings,
              color: Colors.orange,
              icon: Icons.info_outline_rounded,
            ),
          ],
          const SizedBox(height: 14),
          Text(
            '导入方式',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          _ImportModeTile(
            key: const ValueKey('import-mode-merge'),
            selected: _mode == CountdownImportMode.merge,
            icon: Icons.merge_type_rounded,
            title: '合并导入（推荐）',
            description:
                '保留现有 ${preview.existingCount} 条事件，新增 ${preview.mergeAddedCount} 条，'
                '跳过 ${preview.mergeSkippedCount} 条重复事件；导入后共 ${preview.mergeResultCount} 条。',
            onTap: () => setState(() => _mode = CountdownImportMode.merge),
          ),
          const SizedBox(height: 8),
          _ImportModeTile(
            key: const ValueKey('import-mode-replace'),
            selected: _mode == CountdownImportMode.replace,
            icon: Icons.swap_horiz_rounded,
            title: '完整替换',
            description:
                '用文件中的 ${preview.replaceCount} 条事件替换当前 ${preview.existingCount} 条事件；'
                '文件内重复内容会按原样保留。导入前会自动备份原数据。',
            onTap: () => setState(() => _mode = CountdownImportMode.replace),
          ),
          if (preview.canImport &&
              _mode == CountdownImportMode.merge &&
              preview.mergeAddedCount == 0) ...[
            const SizedBox(height: 10),
            Text(
              '文件中没有可新增的事件，无需合并。',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.orange),
            ),
          ],
          if (preview.canImport &&
              _mode == CountdownImportMode.replace &&
              preview.events.isEmpty &&
              preview.existingCount > 0) ...[
            const SizedBox(height: 10),
            Text(
              '文件为空，已阻止覆盖现有的 ${preview.existingCount} 条事件。',
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
            ),
          ],
          if (preview.events.isNotEmpty) ...[
            const SizedBox(height: 14),
            Text(
              '事件预览',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            for (final event in preview.events.take(12))
              _ImportEventRow(
                event: event,
                duplicateWithExisting: preview.duplicateWithExistingIds
                    .contains(event.id),
                duplicateInFile: preview.duplicateInFileIds.contains(event.id),
              ),
            if (preview.events.length > 12)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  '仅展示前 12 条，共 ${preview.events.length} 条有效事件。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

class CountdownExportDialog extends StatefulWidget {
  const CountdownExportDialog({
    required this.controller,
    required this.saver,
    required this.clock,
    super.key,
  });

  final CountdownController controller;
  final CountdownExportFileSaver saver;
  final DateTime Function() clock;

  @override
  State<CountdownExportDialog> createState() => _CountdownExportDialogState();
}

class _CountdownExportDialogState extends State<CountdownExportDialog> {
  CountdownExportCategory _category = CountdownExportCategory.all;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isSaving = false;
  String? _errorMessage;

  CountdownExportFilter get _filter => CountdownExportFilter(
    category: _category,
    startDate: _startDate,
    endDate: _endDate,
  );

  Future<void> _pickStartDate() async {
    final picked = await _pickDate(_startDate);
    if (picked != null && mounted) {
      setState(() => _startDate = picked);
    }
  }

  Future<void> _pickEndDate() async {
    final picked = await _pickDate(_endDate);
    if (picked != null && mounted) {
      setState(() => _endDate = picked);
    }
  }

  Future<DateTime?> _pickDate(DateTime? initial) {
    final now = widget.clock();
    final initialDate = initial ?? DateTime(now.year, now.month, now.day);
    return showDatePicker(
      context: context,
      initialDate: initialDate,
      firstDate: DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
      helpText: '选择目标日期范围',
    );
  }

  Future<void> _export(List<CountdownEvent> events) async {
    final validation = _filter.validate();
    if (validation != null || events.isEmpty || _isSaving) {
      return;
    }
    final now = widget.clock();
    final suggestedName = CountdownExchange.exportFileName(
      now,
      filtered: _filter.isFiltered,
    );
    final content = CountdownExchange.encodeForExport(events);
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });
    try {
      final path = await widget.saver(
        suggestedName: suggestedName,
        content: content,
      );
      if (!mounted) {
        return;
      }
      if (path == null) {
        setState(() => _isSaving = false);
        return;
      }
      Navigator.of(context).pop(
        CountdownExportSuccess(
          path: path,
          suggestedName: suggestedName,
          exportedCount: events.length,
        ),
      );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _errorMessage = '导出失败：$error';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final allEvents = widget.controller.events;
    final filtered = _filter.apply(allEvents);
    final validation = _filter.validate();
    final now = widget.clock();
    final suggestedName = CountdownExchange.exportFileName(
      now,
      filtered: _filter.isFiltered,
    );
    final canExport = !_isSaving && validation == null && filtered.isNotEmpty;

    return _TransferDialogFrame(
      key: const ValueKey('export-dialog'),
      icon: Icons.file_download_outlined,
      title: '导出 JSON 数据',
      subtitle: '保留 schemaVersion、SHA-256 摘要和完整事件结构',
      footer: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            key: const ValueKey('cancel-export-button'),
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const ValueKey('export-json-button'),
            onPressed: canExport ? () => _export(filtered) : null,
            icon: _isSaving
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.save_alt_rounded),
            label: Text(_isSaving ? '正在导出…' : '导出 ${filtered.length} 条'),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '分类筛选',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final category in CountdownExportCategory.values)
                _CategoryPill(
                  key: ValueKey('export-category-${category.name}'),
                  label: category.label,
                  selected: _category == category,
                  onTap: () => setState(() => _category = category),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            '目标日期范围（可选）',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _DateFilterButton(
                key: const ValueKey('export-start-date'),
                label: '开始日期',
                value: _startDate,
                onTap: _pickStartDate,
                onClear: _startDate == null
                    ? null
                    : () => setState(() => _startDate = null),
              ),
              const Icon(Icons.arrow_forward_rounded, size: 18),
              _DateFilterButton(
                key: const ValueKey('export-end-date'),
                label: '结束日期',
                value: _endDate,
                onTap: _pickEndDate,
                onClear: _endDate == null
                    ? null
                    : () => setState(() => _endDate = null),
              ),
            ],
          ),
          if (validation != null) ...[
            const SizedBox(height: 8),
            Text(
              validation,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.22),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '将导出 ${filtered.length} / 共 ${allEvents.length} 条事件',
                  key: const ValueKey('export-summary-count'),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '建议文件名：$suggestedName',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                if (filtered.isEmpty) ...[
                  const SizedBox(height: 6),
                  Text(
                    '没有符合条件的事件可导出。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: Colors.orange,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (_errorMessage != null) ...[
            const SizedBox(height: 10),
            Text(
              _errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(color: Colors.red),
            ),
          ],
        ],
      ),
    );
  }
}

class _TransferDialogFrame extends StatelessWidget {
  const _TransferDialogFrame({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.child,
    required this.footer,
    super.key,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget child;
  final Widget footer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final size = MediaQuery.sizeOf(context);
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: 580,
          maxHeight: size.height * 0.86,
        ),
        child: Material(
          color: theme.colorScheme.surface.withValues(alpha: 0.97),
          elevation: 12,
          borderRadius: BorderRadius.circular(28),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 12, 10),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primary.withValues(
                          alpha: 0.14,
                        ),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: theme.colorScheme.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: '关闭',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                  child: child,
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: footer,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.65,
        ),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$label $value',
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _IssueList extends StatelessWidget {
  const _IssueList({
    required this.title,
    required this.issues,
    required this.color,
    required this.icon,
  });

  final String title;
  final List<CountdownImportIssue> issues;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = issues.take(8).toList(growable: false);
    final hidden = issues.length - visible.length;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 4),
          for (final issue in visible)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 15, color: color),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      issue.message,
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
                ],
              ),
            ),
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '另有 $hidden 项问题未展开。',
                style: theme.textTheme.bodySmall?.copyWith(color: color),
              ),
            ),
        ],
      ),
    );
  }
}

class _ImportModeTile extends StatelessWidget {
  const _ImportModeTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.description,
    required this.onTap,
    super.key,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String description;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.10)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.45,
                  ),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
              width: selected ? 1.4 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_off_rounded,
                color: selected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(icon, size: 18, color: theme.colorScheme.primary),
                        const SizedBox(width: 6),
                        Text(
                          title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(description, style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ImportEventRow extends StatelessWidget {
  const _ImportEventRow({
    required this.event,
    required this.duplicateWithExisting,
    required this.duplicateInFile,
  });

  final CountdownEvent event;
  final bool duplicateWithExisting;
  final bool duplicateInFile;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repeat = switch (event.repeatRule) {
      RepeatRule.none => '单次',
      RepeatRule.weekly => '每周',
      RepeatRule.monthly => '每月',
      RepeatRule.yearly => '每年',
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(event.emoji, style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (duplicateWithExisting || duplicateInFile) ...[
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      if (duplicateWithExisting)
                        _DuplicateTag(
                          key: ValueKey('duplicate-existing-${event.id}'),
                          label: '现有重复',
                          color: Colors.deepOrange,
                        ),
                      if (duplicateInFile)
                        _DuplicateTag(
                          key: ValueKey('duplicate-in-file-${event.id}'),
                          label: '文件内重复',
                          color: Colors.purple,
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${_formatDateTime(event.targetAt, allDay: event.allDay)} · $repeat',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _DuplicateTag extends StatelessWidget {
  const _DuplicateTag({required this.label, required this.color, super.key});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall
            ?.copyWith(color: color, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _CategoryPill extends StatelessWidget {
  const _CategoryPill({
    required this.label,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? theme.colorScheme.primary.withValues(alpha: 0.16)
                : theme.colorScheme.surfaceContainerHighest.withValues(
                    alpha: 0.55,
                  ),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
            ),
          ),
          child: Text(
            label,
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
              color: selected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

class _DateFilterButton extends StatelessWidget {
  const _DateFilterButton({
    required this.label,
    required this.value,
    required this.onTap,
    required this.onClear,
    super.key,
  });

  final String label;
  final DateTime? value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final text = value == null ? '$label：不限' : '$label：${_formatDate(value!)}';
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton.icon(
          onPressed: onTap,
          icon: const Icon(Icons.calendar_month_outlined, size: 17),
          label: Text(text),
        ),
        if (onClear != null)
          IconButton(
            tooltip: '清除$label',
            visualDensity: VisualDensity.compact,
            onPressed: onClear,
            icon: const Icon(Icons.close_rounded, size: 17),
          ),
      ],
    );
  }
}

Future<void> _showMessageDialog(
  BuildContext context, {
  required String title,
  required String message,
  bool isError = false,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      key: const ValueKey('data-transfer-result-dialog'),
      icon: Icon(
        isError ? Icons.error_outline_rounded : Icons.check_circle_outline,
        color: isError ? Colors.red : Colors.green,
      ),
      title: Text(title),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(child: SelectableText(message)),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('data-transfer-result-ok'),
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('知道了'),
        ),
      ],
    ),
  );
}

String _formatDate(DateTime value) {
  String two(int part) => part.toString().padLeft(2, '0');
  return '${value.year}-${two(value.month)}-${two(value.day)}';
}

String _formatDateTime(DateTime value, {required bool allDay}) {
  if (allDay) {
    return _formatDate(value);
  }
  String two(int part) => part.toString().padLeft(2, '0');
  return '${_formatDate(value)} ${two(value.hour)}:${two(value.minute)}';
}

String _formatBackupDateTime(DateTime value) {
  final local = value.toLocal();
  String two(int part) => part.toString().padLeft(2, '0');
  return '${local.year}-${two(local.month)}-${two(local.day)} '
      '${two(local.hour)}:${two(local.minute)}:${two(local.second)}';
}

String _formatByteSize(int bytes) {
  if (bytes < 1024) {
    return '$bytes B';
  }
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
