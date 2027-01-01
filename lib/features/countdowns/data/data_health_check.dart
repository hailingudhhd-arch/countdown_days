import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/platform_io.dart';

/// Upper bound for JSON backup snapshots validated during a health check.
/// Larger snapshots are reported as unchecked instead of being loaded into
/// memory on startup.
const int maximumHealthCheckBackupBytes = 20 * 1024 * 1024;
const String countdownAppVersion = '0.1.2+3';
const String dataHealthRepairJournalFileName = 'health-repair-journal.json';
const String dataHealthRepairHistoryFileName = 'health-repair-history.json';
const String dataHealthRepairLockFileName = 'health-repair.lock';

enum DataHealthSeverity { warning, error }

/// Unified diagnostic categories shared by health checks, repair planning and
/// support reports.
enum DataHealthCategory {
  primaryData,
  backupData,
  jsonFormat,
  digestVerification,
  resourceMissing,
  resourceReferenceInvalid,
  temporaryResidue,
  dataVersionCompatibility,
  storagePermission,
  transactionRecovery,
  other,
}

extension DataHealthCategoryLabel on DataHealthCategory {
  String get label => switch (this) {
    DataHealthCategory.primaryData => '主数据异常',
    DataHealthCategory.backupData => '备份数据异常',
    DataHealthCategory.jsonFormat => 'JSON 格式异常',
    DataHealthCategory.digestVerification => 'SHA-256 校验异常',
    DataHealthCategory.resourceMissing => '资源缺失',
    DataHealthCategory.resourceReferenceInvalid => '资源引用失效',
    DataHealthCategory.temporaryResidue => '临时文件残留',
    DataHealthCategory.dataVersionCompatibility => '数据版本兼容问题',
    DataHealthCategory.storagePermission => '存储权限异常',
    DataHealthCategory.transactionRecovery => '事务恢复未完成',
    DataHealthCategory.other => '其他异常',
  };
}

enum DataHealthStatus { normal, warning, error }

class DataHealthIssue {
  const DataHealthIssue({
    required this.code,
    required this.severity,
    required this.title,
    required this.detail,
    required this.recommendation,
    this.filePath,
    this.fileState,
    this.hasUsableBackup,
    this.hasValidTemporary,
    this.impact,
    this.recoveryPath,
    this.detectedAt,
    DataHealthCategory? category,
    bool? recoverable,
    String? recoverySource,
  }) : _categoryOverride = category,
       _recoverableOverride = recoverable,
       _recoverySourceOverride = recoverySource;

  final String code;
  final DataHealthSeverity severity;
  final String title;
  final String detail;
  final String recommendation;

  /// Optional structured diagnostic location/effect fields. When omitted the
  /// human-readable [detail] and [recommendation] still carry the guidance.
  final String? filePath;
  final String? fileState;
  final bool? hasUsableBackup;
  final bool? hasValidTemporary;
  final String? impact;
  final String? recoveryPath;
  final DateTime? detectedAt;
  final DataHealthCategory? _categoryOverride;
  final bool? _recoverableOverride;
  final String? _recoverySourceOverride;

  String get diagnosticId => code;
  String get description => detail;

  /// Shareable description used by diagnostic exports. Some internal detail
  /// strings intentionally name affected event titles or managed media files
  /// for the in-app report; those must never leave the device through copied
  /// diagnostics.
  String get diagnosticDescription {
    if (code.startsWith('missing_') && code.endsWith('_references')) {
      return '$title。涉及的事件名称与媒体文件名已省略，请在应用内查看详情。';
    }
    if (code == 'orphan_resources') {
      return '发现未被事件引用的受管资源；文件明细已省略，请在应用内运行资源清理预览。';
    }
    return detail;
  }

  String? get affectedFile => filePath;
  String get suggestedAction => recommendation;
  DataHealthCategory get category =>
      _categoryOverride ?? DataHealthDiagnostics.categoryForCode(code);
  bool get recoverable =>
      _recoverableOverride ?? DataHealthDiagnostics.defaultRecoverable(code);
  String get recoverySource =>
      _recoverySourceOverride ??
      DataHealthDiagnostics.defaultRecoverySource(code);

  DataHealthIssue stamped(DateTime time) => DataHealthIssue(
    code: code,
    severity: severity,
    title: title,
    detail: detail,
    recommendation: recommendation,
    filePath: filePath,
    fileState: fileState,
    hasUsableBackup: hasUsableBackup,
    hasValidTemporary: hasValidTemporary,
    impact: impact,
    recoveryPath: recoveryPath,
    detectedAt: detectedAt ?? time,
    category: _categoryOverride,
    recoverable: _recoverableOverride,
    recoverySource: _recoverySourceOverride,
  );
}

class DataHealthDiagnostics {
  const DataHealthDiagnostics._();

  static DataHealthCategory categoryForCode(String code) {
    if (code.startsWith('missing_')) {
      return DataHealthCategory.resourceMissing;
    }
    if (code == 'orphan_resources' ||
        code == 'resource_check_skipped' ||
        code == 'resource_scan_failed') {
      return DataHealthCategory.resourceReferenceInvalid;
    }
    if (code.startsWith('primary_') || code == 'event_file_missing') {
      return DataHealthCategory.primaryData;
    }
    if (code.startsWith('backup_') ||
        code.startsWith('preserved_') ||
        code == 'corrupt_archive_scan_failed') {
      return DataHealthCategory.backupData;
    }
    if (code.startsWith('temporary_') || code == 'staging_leftover') {
      return DataHealthCategory.temporaryResidue;
    }
    if (code == 'health_check_unavailable') {
      return DataHealthCategory.storagePermission;
    }
    if (code == 'import_journal_pending' || code == 'repair_journal_pending') {
      return DataHealthCategory.transactionRecovery;
    }
    return DataHealthCategory.other;
  }

  static bool defaultRecoverable(String code) {
    return const <String>{
      'primary_corrupt',
      'primary_missing_backup_available',
      'backup_corrupt',
      'temporary_valid_pending',
    }.contains(code);
  }

  static String defaultRecoverySource(String code) {
    return switch (code) {
      'primary_corrupt' => '有效 .bak 备份或有效 .tmp 临时文件',
      'primary_missing_backup_available' => '有效 .bak 备份',
      'backup_corrupt' => '当前有效主文件',
      'temporary_valid_pending' => '当前有效 .tmp 临时文件',
      'primary_unreadable' ||
      'backup_unreadable' ||
      'temporary_unreadable' => '需要先恢复文件读取权限，自动修复不可用',
      'import_journal_pending' || 'repair_journal_pending' => '重新启动应用执行未完成事务恢复',
      _ => '无自动修复来源，需人工处理或使用完整备份恢复',
    };
  }
}

class DataHealthReport {
  const DataHealthReport({
    required this.checkedAt,
    required this.eventCount,
    required this.backupFileCount,
    required this.checkedBackupFileCount,
    required this.managedResourceCount,
    required this.referencedResourceCount,
    required this.orphanResourceCount,
    required this.missingResourceCount,
    required this.temporaryFileCount,
    required this.stagingDirectoryCount,
    required this.issues,
    this.preservedArchiveCount = 0,
  });

  final DateTime checkedAt;
  final int eventCount;
  final int backupFileCount;
  final int checkedBackupFileCount;
  final int managedResourceCount;
  final int referencedResourceCount;
  final int orphanResourceCount;
  final int missingResourceCount;
  final int temporaryFileCount;
  final int stagingDirectoryCount;
  final List<DataHealthIssue> issues;
  final int preservedArchiveCount;

  /// Exportable diagnostic report safe to share for support: it deliberately
  /// omits event titles, notes, media filenames and other user content.
  Map<String, Object> toDiagnosticJson({
    String appVersion = countdownAppVersion,
  }) {
    return <String, Object>{
      'app': 'Countdown Days',
      'appVersion': appVersion,
      'dataSchemaVersion': CountdownStoreCodec.currentSchemaVersion,
      'generatedAt': checkedAt.toUtc().toIso8601String(),
      'status': status.name,
      'summary': <String, Object>{
        'eventCount': eventCount,
        'backupFileCount': backupFileCount,
        'checkedBackupFileCount': checkedBackupFileCount,
        'managedResourceCount': managedResourceCount,
        'referencedResourceCount': referencedResourceCount,
        'orphanResourceCount': orphanResourceCount,
        'missingResourceCount': missingResourceCount,
        'temporaryFileCount': temporaryFileCount,
        'stagingDirectoryCount': stagingDirectoryCount,
        'preservedArchiveCount': preservedArchiveCount,
        'warningCount': warningCount,
        'errorCount': errorCount,
      },
      'issues': <Map<String, Object>>[
        for (final issue in issues)
          <String, Object>{
            'diagnosticId': issue.diagnosticId,
            'code': issue.code,
            'severity': issue.severity.name,
            'category': issue.category.name,
            'categoryLabel': issue.category.label,
            'title': issue.title,
            'description': issue.diagnosticDescription,
            'affectedFile': issue.affectedFile ?? 'managed storage',
            'detectedAt': (issue.detectedAt ?? checkedAt)
                .toUtc()
                .toIso8601String(),
            'recoverable': issue.recoverable,
            'recoverySource': issue.recoverySource,
            'suggestedAction': issue.suggestedAction,
            'location': issue.filePath ?? 'managed storage',
            'state': issue.fileState ?? 'inspected',
            if (issue.hasUsableBackup != null)
              'hasUsableBackup': issue.hasUsableBackup!,
            if (issue.hasValidTemporary != null)
              'hasValidTemporary': issue.hasValidTemporary!,
            'impact': issue.impact ?? 'see in-app health check details',
            'recoveryPath': issue.recoveryPath ?? issue.recommendation,
            'recommendation': issue.recommendation,
          },
      ],
    };
  }

  String toDiagnosticText({String appVersion = countdownAppVersion}) {
    final lines = <String>[
      'Countdown Days 诊断报告',
      '应用版本：$appVersion',
      '数据格式版本：${CountdownStoreCodec.currentSchemaVersion}',
      '检查时间：${checkedAt.toUtc().toIso8601String()}',
      '状态：${status.name}（警告 $warningCount，错误 $errorCount）',
      '事件数量：$eventCount',
      '备份文件：$backupFileCount（已校验 $checkedBackupFileCount）',
      '资源：受管 $managedResourceCount，引用 $referencedResourceCount，'
          '缺失 $missingResourceCount，无引用 $orphanResourceCount',
      '临时文件：$temporaryFileCount，暂存目录：$stagingDirectoryCount，'
          '损坏归档：$preservedArchiveCount',
    ];
    if (issues.isEmpty) {
      lines.add('异常列表：无');
    } else {
      lines.add('异常列表：');
      for (final issue in issues) {
        lines.add(
          '- [${issue.severity.name}] ${issue.code} · ${issue.title}'
          ' | 位置：${issue.filePath ?? '受管存储'}'
          ' | 状态：${issue.fileState ?? '已检查'}'
          ' | 影响：${issue.impact ?? '详见应用内健康检查说明'}'
          ' | 建议：${issue.recommendation}',
        );
      }
    }
    lines.add('说明：本报告不包含事件标题、备注或媒体文件名。');
    return lines.join('\n');
  }

  DataHealthStatus get status {
    if (issues.any((issue) => issue.severity == DataHealthSeverity.error)) {
      return DataHealthStatus.error;
    }
    if (issues.isNotEmpty) {
      return DataHealthStatus.warning;
    }
    return DataHealthStatus.normal;
  }

  bool get isHealthy => status == DataHealthStatus.normal;

  int get errorCount => issues
      .where((issue) => issue.severity == DataHealthSeverity.error)
      .length;

  int get warningCount => issues
      .where((issue) => issue.severity == DataHealthSeverity.warning)
      .length;
}

abstract interface class DataHealthChecker {
  Future<DataHealthReport> check({
    required List<CountdownEvent> events,
    bool hasReadError = false,
    String? readErrorMessage,
  });
}

/// Read-only integrity inspection of event data, backup files, temporary
/// artifacts and managed media references. It never repairs, moves or deletes
/// files; recovery remains in the repository and full-backup recovery paths.
class DataHealthCheckService implements DataHealthChecker {
  DataHealthCheckService({
    required this.directoryProvider,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  static const String _storeFileName = 'countdowns.v1.json';
  static const String _journalFileName = 'full-import-journal.json';
  static final RegExp _safeResourceStem = RegExp(r'^[A-Za-z0-9_-]+$');

  final CountdownDirectoryProvider directoryProvider;
  final DateTime Function() _clock;

  @override
  Future<DataHealthReport> check({
    required List<CountdownEvent> events,
    bool hasReadError = false,
    String? readErrorMessage,
  }) async {
    final checkedAt = _clock();
    final eventSnapshot = List<CountdownEvent>.of(events);
    final issues = <DataHealthIssue>[];

    final Directory workspace;
    try {
      final root = await directoryProvider();
      workspace = Directory(
        '${root.path}${Platform.pathSeparator}countdown_days',
      );
    } on Object catch (error) {
      return DataHealthReport(
        checkedAt: checkedAt,
        eventCount: eventSnapshot.length,
        backupFileCount: 0,
        checkedBackupFileCount: 0,
        managedResourceCount: 0,
        referencedResourceCount: 0,
        orphanResourceCount: 0,
        missingResourceCount: 0,
        temporaryFileCount: 0,
        stagingDirectoryCount: 0,
        issues: <DataHealthIssue>[
          DataHealthIssue(
            code: 'health_check_unavailable',
            severity: DataHealthSeverity.error,
            title: '无法定位应用数据目录',
            detail: '数据健康检查未能解析本地存储目录：${_brief(error)}',
            recommendation: '请确认应用具有本地存储访问权限后重新检查；本检查未修改任何文件。',
            category: DataHealthCategory.storagePermission,
          ).stamped(checkedAt),
        ],
      );
    }

    final primary = File(
      '${workspace.path}${Platform.pathSeparator}$_storeFileName',
    );
    final backup = File('${primary.path}.bak');
    final temporary = File('${primary.path}.tmp');

    final primaryState = await _inspectStoreFile(primary);
    final backupState = await _inspectStoreFile(backup);

    if (primaryState.state == _StoreFileState.corrupt) {
      final versionUnsupported =
          primaryState.failureCategory ==
          DataHealthCategory.dataVersionCompatibility;
      issues.add(
        DataHealthIssue(
          code: 'primary_corrupt',
          filePath: primary.path,
          severity: DataHealthSeverity.error,
          category:
              primaryState.failureCategory ?? DataHealthCategory.primaryData,
          title: versionUnsupported ? '主事件文件版本不受当前应用支持' : '主事件文件无法通过完整性校验',
          detail: versionUnsupported
              ? '$_storeFileName 的 schemaVersion 不受当前应用支持'
                    '（${primaryState.reason}）。为避免较新版本数据被旧版本覆盖或归档，'
                    '当前应用不会读取、覆盖或回退该文件。'
              : '$_storeFileName 无法按 schemaVersion 1/2 或 SHA-256 校验解析'
                    '（${primaryState.reason}）。'
                    '${backupState.state == _StoreFileState.valid ? '备份文件 .bak 校验有效，可作为恢复来源。' : '未找到可用的 .bak 备份。'}',
          recommendation: versionUnsupported
              ? '请升级到支持该数据版本的应用版本后再打开；不要用 .bak 或旧备份覆盖该文件。'
              : '不要手动覆盖现有文件；先保留现场并导出可用备份。若应用已从 .bak 恢复读取，下次正常保存会重建主文件；否则请使用有效备份恢复。',
          recoverable: versionUnsupported ? false : null,
          recoverySource: versionUnsupported ? '当前应用不支持该数据版本，自动修复不可用' : null,
        ),
      );
    } else if (primaryState.state == _StoreFileState.unreadable) {
      issues.add(
        DataHealthIssue(
          code: 'primary_unreadable',
          filePath: primary.path,
          severity: DataHealthSeverity.error,
          category: DataHealthCategory.storagePermission,
          title: '主事件文件无法读取',
          detail: '读取 $_storeFileName 失败：${primaryState.reason}',
          recommendation: '检查文件权限、磁盘状态或是否被其他程序占用后重新启动应用；不要删除原文件。',
        ),
      );
    } else if (primaryState.state == _StoreFileState.missing) {
      if (backupState.state == _StoreFileState.valid) {
        issues.add(
          DataHealthIssue(
            code: 'primary_missing_backup_available',
            filePath: primary.path,
            severity: DataHealthSeverity.warning,
            category: DataHealthCategory.primaryData,
            title: '主事件文件缺失，备份文件可用',
            detail:
                '未找到 $_storeFileName，但 .bak 可通过校验，应用会优先使用备份内容。'
                '备份包含 ${backupState.eventCount} 条事件。',
            recommendation: '正常读取后进行一次保存即可重建主文件；在此之前不要删除 .bak 备份。',
          ),
        );
      } else if (eventSnapshot.isNotEmpty) {
        issues.add(
          const DataHealthIssue(
            code: 'event_file_missing',
            severity: DataHealthSeverity.error,
            category: DataHealthCategory.primaryData,
            title: '内存中的事件尚未落盘',
            detail: '当前已读取到事件，但磁盘上既没有主事件文件，也没有可用备份。',
            recommendation: '请先导出 JSON 或完整备份保存当前事件，再排查存储目录权限或磁盘空间。',
          ),
        );
      }
    }

    if (backupState.state == _StoreFileState.corrupt) {
      final versionUnsupported =
          backupState.failureCategory ==
          DataHealthCategory.dataVersionCompatibility;
      issues.add(
        DataHealthIssue(
          code: 'backup_corrupt',
          filePath: backup.path,
          category:
              backupState.failureCategory ?? DataHealthCategory.backupData,
          severity: primaryState.state == _StoreFileState.valid
              ? DataHealthSeverity.warning
              : DataHealthSeverity.error,
          title: versionUnsupported
              ? '.bak 备份版本不受当前应用支持'
              : '.bak 备份文件无法通过完整性校验',
          detail: versionUnsupported
              ? '.bak 的 schemaVersion 不受当前应用支持（${backupState.reason}）；'
                    '当前应用不会覆盖或归档该备份。'
              : '.bak 无法按 schemaVersion 1/2 或 SHA-256 校验解析（${backupState.reason}）。',
          recommendation: versionUnsupported
              ? '请升级到支持该数据版本的应用版本；不要用旧主文件重建或覆盖该备份。'
              : '不要依赖这份损坏的备份；若主文件当前有效，请尽快导出 JSON/完整备份。下次成功保存会轮换并更新 .bak。',
          recoverable: versionUnsupported ? false : null,
          recoverySource: versionUnsupported ? '当前应用不支持该数据版本，自动修复不可用' : null,
        ),
      );
    } else if (backupState.state == _StoreFileState.unreadable) {
      issues.add(
        DataHealthIssue(
          code: 'backup_unreadable',
          filePath: backup.path,
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.storagePermission,
          title: '.bak 备份文件无法读取',
          detail: '读取 .bak 失败：${backupState.reason}',
          recommendation: '检查文件权限或磁盘状态；先保留该文件，不要直接覆盖。',
        ),
      );
    }

    var temporaryFileCount = 0;
    FileSystemEntityType temporaryType = FileSystemEntityType.notFound;
    try {
      temporaryType = await FileSystemEntity.type(
        temporary.path,
        followLinks: false,
      );
    } on FileSystemException catch (error) {
      temporaryFileCount += 1;
      issues.add(
        DataHealthIssue(
          code: 'temporary_unreadable',
          filePath: temporary.path,
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.storagePermission,
          title: '遗留临时文件无法读取',
          detail: '读取 $_storeFileName.tmp 状态失败：${_brief(error.message)}',
          recommendation: '检查文件占用与权限；检查器不会自动删除该文件。',
        ),
      );
    }
    if (temporaryType != FileSystemEntityType.notFound &&
        temporaryType != FileSystemEntityType.file) {
      temporaryFileCount += 1;
      issues.add(
        DataHealthIssue(
          code: 'temporary_unexpected_entry',
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.temporaryResidue,
          title: '临时路径不是普通文件',
          detail:
              '$_storeFileName.tmp 是目录或符号链接，不是普通临时文件；'
              '现有恢复流程会忽略它，不会把它提升为正式数据。',
          recommendation: '请保留现场并手动确认该路径来源；检查器不会跟随链接、修改或删除它。',
        ),
      );
    } else if (temporaryType == FileSystemEntityType.file) {
      temporaryFileCount += 1;
      final temporaryState = await _inspectStoreFile(temporary);
      if (temporaryState.state == _StoreFileState.valid) {
        issues.add(
          DataHealthIssue(
            code: 'temporary_valid_pending',
            filePath: temporary.path,
            severity: DataHealthSeverity.warning,
            category: DataHealthCategory.temporaryResidue,
            title: '检测到有效的未完成写入临时文件',
            detail:
                '$_storeFileName.tmp 内容有效（${temporaryState.eventCount} 条事件），'
                '说明上次写入可能在替换主文件前中断。',
            recommendation: '不要手动删除该临时文件；重新启动或重新载入数据，由现有恢复流程完成提升。',
          ),
        );
      } else if (temporaryState.state == _StoreFileState.corrupt) {
        issues.add(
          DataHealthIssue(
            code: 'temporary_invalid_leftover',
            filePath: temporary.path,
            severity: DataHealthSeverity.warning,
            category:
                temporaryState.failureCategory ?? DataHealthCategory.jsonFormat,
            title: '存在损坏的遗留临时文件',
            detail:
                '$_storeFileName.tmp 无法通过校验（${temporaryState.reason}），不会覆盖主文件或备份。',
            recommendation: '确认主文件或备份有效后，可由你手动保留排查或清理该临时文件；检查器不会自动删除。',
          ),
        );
      } else if (temporaryState.state == _StoreFileState.unreadable) {
        issues.add(
          DataHealthIssue(
            code: 'temporary_unreadable',
            severity: DataHealthSeverity.warning,
            title: '遗留临时文件无法读取',
            detail: '读取 $_storeFileName.tmp 失败：${temporaryState.reason}',
            recommendation: '检查文件占用与权限；检查器不会自动删除该文件。',
          ),
        );
      }
    }

    var preservedArchiveCount = 0;
    final preservedArchiveNames = <String>[];
    try {
      await for (final entity in workspace.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = _baseName(entity.path);
        final isPrimaryArchive =
            name == '$_storeFileName.corrupt' ||
            name.startsWith('$_storeFileName.corrupt.');
        final isBackupArchive =
            name == '$_storeFileName.bak.corrupt' ||
            name.startsWith('$_storeFileName.bak.corrupt.');
        if (isPrimaryArchive || isBackupArchive) {
          preservedArchiveCount += 1;
          preservedArchiveNames.add(name);
        }
      }
    } on FileSystemException catch (error) {
      issues.add(
        DataHealthIssue(
          code: 'corrupt_archive_scan_failed',
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.storagePermission,
          title: '损坏归档文件扫描失败',
          detail: '无法列出数据目录中的 .corrupt 归档：${_brief(error.message)}',
          recommendation: '检查数据目录权限；该情况不影响当前主文件与备份的独立校验。',
        ),
      );
    }
    if (preservedArchiveCount > 0) {
      // Preserved corrupt archives are forensic evidence only; their presence
      // does not downgrade a valid primary/backup pair to unusable.
      issues.add(
        DataHealthIssue(
          code: 'preserved_corrupt_archives',
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.backupData,
          title: '存在已保留的损坏文件归档',
          detail:
              '检测到 $preservedArchiveCount 个历史损坏归档'
              '（${_samples(preservedArchiveNames)}）。'
              '当前主文件和备份的有效性仍按各自校验结果独立判断。',
          recommendation: '保留归档供排查；确认当前数据正常后可手动备份归档，检查器不会自动删除。',
          filePath: workspace.path,
          fileState: '已归档 $preservedArchiveCount 个 .corrupt 文件',
          hasUsableBackup: backupState.state == _StoreFileState.valid,
          hasValidTemporary:
              temporaryType == FileSystemEntityType.file &&
              temporaryFileCount > 0,
          impact: primaryState.state == _StoreFileState.valid
              ? '当前主文件校验有效，不影响正常使用'
              : '需结合主文件与备份校验状态处理',
          recoveryPath: '当前有效主文件与 .bak 优先；归档仅用于人工排查，不会自动修改或删除',
        ),
      );
    }

    var backupFileCount = 0;
    var checkedBackupFileCount = 0;
    final staleBackupNames = <String>[];
    var hasImportJournal = false;
    var hasRepairJournal = false;
    final backupsDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}backups',
    );
    if (await backupsDirectory.exists()) {
      try {
        await for (final entity in backupsDirectory.list(followLinks: false)) {
          if (entity is! File) {
            continue;
          }
          final name = _baseName(entity.path);
          if (name == _journalFileName) {
            hasImportJournal = true;
            continue;
          }
          if (name == dataHealthRepairJournalFileName) {
            hasRepairJournal = true;
            continue;
          }
          if (name.endsWith('.tmp')) {
            temporaryFileCount += 1;
            staleBackupNames.add(name);
            continue;
          }
          if (!name.endsWith('.json')) {
            continue;
          }
          backupFileCount += 1;
          final FileStat stat;
          try {
            stat = await entity.stat();
          } on FileSystemException catch (error) {
            issues.add(
              DataHealthIssue(
                code: 'backup_unreadable',
                severity: DataHealthSeverity.warning,
                category: DataHealthCategory.storagePermission,
                title: '备份快照无法读取',
                detail: '$name 无法读取状态：${error.message}',
                recommendation: '检查文件权限或磁盘状态；先保留该文件，不要直接覆盖。',
              ),
            );
            continue;
          }
          if (stat.size > maximumHealthCheckBackupBytes) {
            issues.add(
              DataHealthIssue(
                code: 'backup_unchecked_too_large',
                filePath: entity.path,
                severity: DataHealthSeverity.warning,
                category: DataHealthCategory.backupData,
                title: '备份快照超过检查大小上限',
                detail: '$name 超过 20 MB，本次未加载校验。',
                recommendation: '可手动确认该备份是否仍需要；检查器不会自动删除或修改它。',
              ),
            );
            continue;
          }
          final state = await _inspectStoreFile(entity);
          if (state.state == _StoreFileState.valid) {
            checkedBackupFileCount += 1;
          } else {
            issues.add(
              DataHealthIssue(
                code: 'backup_file_corrupt',
                filePath: entity.path,
                severity: DataHealthSeverity.warning,
                category:
                    state.failureCategory ?? DataHealthCategory.backupData,
                title: '备份快照无法通过完整性校验',
                detail:
                    '$name 校验失败：${state.reason.isEmpty ? '文件无法解析' : state.reason}',
                recommendation: '其他备份与主文件不受影响；请保留主文件并确认仍有可用备份，检查器不会自动删除损坏快照。',
              ),
            );
          }
        }
      } on FileSystemException catch (error) {
        issues.add(
          DataHealthIssue(
            code: 'backups_scan_failed',
            severity: DataHealthSeverity.warning,
            category: DataHealthCategory.storagePermission,
            title: '备份目录扫描失败',
            detail: '无法列出 backups 目录：${error.message}',
            recommendation: '检查数据目录权限或磁盘状态后重新检查。',
          ),
        );
      }
    }

    if (hasRepairJournal) {
      issues.add(
        const DataHealthIssue(
          code: 'repair_journal_pending',
          severity: DataHealthSeverity.error,
          category: DataHealthCategory.transactionRecovery,
          title: '检测到未完成的数据修复任务',
          detail: '检测到 $dataHealthRepairJournalFileName，说明上次健康修复在完成前中断。',
          recommendation: '请重新启动应用：应用会自动依据修复事务日志完成收尾；未到达提交点的修复会从恢复前安全快照回滚，已提交的修复不会回滚。若仍持续存在，请保留现场并检查健康报告。',
        ),
      );
    }
    if (hasImportJournal) {
      issues.add(
        const DataHealthIssue(
          code: 'import_journal_pending',
          severity: DataHealthSeverity.error,
          category: DataHealthCategory.transactionRecovery,
          title: '存在未完成的完整备份导入恢复日志',
          detail: '检测到 $_journalFileName，说明上次完整备份导入中断或自动恢复尚未完成。',
          recommendation: '请勿删除日志、暂存目录或备份文件；重新启动应用触发自动恢复。若持续存在，先保留现场并检查存储权限，以及封面/音频资源是否缺失或损坏。',
        ),
      );
    }
    if (staleBackupNames.isNotEmpty) {
      issues.add(
        DataHealthIssue(
          code: 'backup_temporary_leftover',
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.temporaryResidue,
          title: '备份目录存在遗留临时文件',
          detail:
              'backups 目录中有 ${staleBackupNames.length} 个 .tmp 文件'
              '（${_samples(staleBackupNames)}）。',
          recommendation: '应用会在后续备份或启动恢复流程中按需清理；检查器只报告，不会自动删除。',
        ),
      );
    }

    var stagingDirectoryCount = 0;
    final stagingRoot = Directory(
      '${workspace.path}${Platform.pathSeparator}staging',
    );
    if (await stagingRoot.exists()) {
      try {
        await for (final entity in stagingRoot.list(followLinks: false)) {
          if (entity is Directory) {
            stagingDirectoryCount += 1;
          }
        }
      } on FileSystemException catch (error) {
        issues.add(
          DataHealthIssue(
            code: 'staging_scan_failed',
            severity: DataHealthSeverity.warning,
            category: DataHealthCategory.storagePermission,
            title: '导入暂存目录扫描失败',
            detail: '无法列出 staging 目录：${error.message}',
            recommendation: '检查数据目录权限或磁盘状态后重新检查。',
          ),
        );
      }
    }
    if (stagingDirectoryCount > 0) {
      issues.add(
        DataHealthIssue(
          code: 'staging_leftover',
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.temporaryResidue,
          title: '存在遗留的导入暂存目录',
          detail: 'staging 目录中有 $stagingDirectoryCount 个未清理的暂存子目录。',
          recommendation: '重新启动应用会尝试自动清理；若持续累积，请检查目录权限。检查器不会自动删除。',
        ),
      );
    }

    var managedResourceCount = 0;
    var referencedResourceCount = 0;
    var orphanResourceCount = 0;
    var missingResourceCount = 0;

    if (hasReadError) {
      issues.add(
        DataHealthIssue(
          code: 'resource_check_skipped',
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.resourceReferenceInvalid,
          title: '资源引用检查已跳过',
          detail:
              '事件数据当前未能成功读取，无法可靠判断封面/音频引用与孤儿资源，'
              '为避免把仍被引用的文件误判为无用资源，本次不执行资源扫描。'
              '${readErrorMessage == null || readErrorMessage.trim().isEmpty ? '' : '当前读取错误：$readErrorMessage'}',
          recommendation: '先解决事件读取问题并重新载入数据，再重新运行数据健康检查。',
        ),
      );
    } else {
      final coverReferences = <String, _MediaReference>{};
      final soundReferences = <String, _MediaReference>{};
      for (final event in eventSnapshot) {
        _addReference(event.coverImagePath, event.title, coverReferences);
        _addReference(event.soundPath, event.title, soundReferences);
      }
      referencedResourceCount = coverReferences.length + soundReferences.length;

      missingResourceCount += await _checkMissingReferences(
        coverReferences,
        kindLabel: '封面',
        issueCode: 'missing_cover_references',
        issues: issues,
      );
      missingResourceCount += await _checkMissingReferences(
        soundReferences,
        kindLabel: '音频',
        issueCode: 'missing_audio_references',
        issues: issues,
      );

      final coverScan = await _scanManagedDirectory(
        Directory('${workspace.path}${Platform.pathSeparator}covers'),
        allowedExtensions: allowedCoverImageExtensions,
        referenced: coverReferences,
      );
      final soundScan = await _scanManagedDirectory(
        Directory('${workspace.path}${Platform.pathSeparator}sounds'),
        allowedExtensions: allowedAudioFileExtensions,
        referenced: soundReferences,
      );
      managedResourceCount = coverScan.managedCount + soundScan.managedCount;
      orphanResourceCount =
          coverScan.orphanNames.length + soundScan.orphanNames.length;
      for (final error in <String?>[coverScan.error, soundScan.error]) {
        if (error != null) {
          issues.add(
            DataHealthIssue(
              code: 'resource_scan_failed',
              severity: DataHealthSeverity.warning,
              category: DataHealthCategory.storagePermission,
              title: '资源目录扫描失败',
              detail: error,
              recommendation: '检查数据目录权限或磁盘状态后重新检查。',
            ),
          );
        }
      }
      if (orphanResourceCount > 0) {
        final samples = <String>[
          ...coverScan.orphanNames,
          ...soundScan.orphanNames,
        ];
        issues.add(
          DataHealthIssue(
            code: 'orphan_resources',
            severity: DataHealthSeverity.warning,
            category: DataHealthCategory.resourceReferenceInvalid,
            title: '发现未被事件引用的受管资源',
            detail:
                '共发现 $orphanResourceCount 个无引用文件'
                '（封面 ${coverScan.orphanNames.length} 个、音频 ${soundScan.orphanNames.length} 个：'
                '${_samples(samples)}）。',
            recommendation: '在设置中运行“扫描无用资源”并在确认后再清理，或先导出完整备份；本检查不会删除任何文件。',
          ),
        );
      }
    }

    return DataHealthReport(
      checkedAt: checkedAt,
      eventCount: eventSnapshot.length,
      backupFileCount: backupFileCount,
      checkedBackupFileCount: checkedBackupFileCount,
      managedResourceCount: managedResourceCount,
      referencedResourceCount: referencedResourceCount,
      orphanResourceCount: orphanResourceCount,
      missingResourceCount: missingResourceCount,
      temporaryFileCount: temporaryFileCount,
      stagingDirectoryCount: stagingDirectoryCount,
      issues: List<DataHealthIssue>.unmodifiable(
        issues.map((issue) => issue.stamped(checkedAt)),
      ),
      preservedArchiveCount: preservedArchiveCount,
    );
  }

  Future<_StoreFileInspection> _inspectStoreFile(File file) async {
    try {
      if (!await file.exists()) {
        return const _StoreFileInspection(_StoreFileState.missing);
      }
      final decoded = CountdownStoreCodec.decode(await file.readAsString());
      return _StoreFileInspection(
        _StoreFileState.valid,
        eventCount: decoded.events.length,
      );
    } on FormatException catch (error) {
      final message = error.message;
      final category = message == CountdownStoreCodec.integrityFailedMessage
          ? DataHealthCategory.digestVerification
          : message.startsWith('Unsupported countdown schema version')
          ? DataHealthCategory.dataVersionCompatibility
          : DataHealthCategory.jsonFormat;
      return _StoreFileInspection(
        _StoreFileState.corrupt,
        reason: _brief(message),
        failureCategory: category,
      );
    } on FileSystemException catch (error) {
      return _StoreFileInspection(
        _StoreFileState.unreadable,
        reason: _brief(error.message),
        failureCategory: DataHealthCategory.storagePermission,
      );
    } on Object catch (error) {
      return _StoreFileInspection(
        _StoreFileState.corrupt,
        reason: _brief(error),
        failureCategory: DataHealthCategory.jsonFormat,
      );
    }
  }

  static void _addReference(
    String? rawPath,
    String eventTitle,
    Map<String, _MediaReference> target,
  ) {
    final path = rawPath?.trim();
    if (path == null || path.isEmpty) {
      return;
    }
    target.putIfAbsent(
      _pathKey(path),
      () => _MediaReference(path: path, eventTitle: eventTitle),
    );
  }

  static Future<int> _checkMissingReferences(
    Map<String, _MediaReference> references, {
    required String kindLabel,
    required String issueCode,
    required List<DataHealthIssue> issues,
  }) async {
    var missing = 0;
    final samples = <String>[];
    for (final reference in references.values) {
      var available = false;
      try {
        final file = File(reference.path);
        if (await file.exists()) {
          final stat = await file.stat();
          available = stat.type == FileSystemEntityType.file && stat.size > 0;
        }
      } on FileSystemException {
        available = false;
      }
      if (!available) {
        missing += 1;
        samples.add(
          _preview(
            reference.eventTitle.isEmpty ? '未命名事件' : reference.eventTitle,
          ),
        );
      }
    }
    if (missing > 0) {
      issues.add(
        DataHealthIssue(
          code: issueCode,
          severity: DataHealthSeverity.warning,
          category: DataHealthCategory.resourceMissing,
          title: '有事件的$kindLabel资源缺失或为空',
          detail:
              '$missing 个被引用的$kindLabel文件不存在或为空（涉及事件：${_samples(samples)}）。',
          recommendation: '从包含这些资源的完整备份恢复，或在编辑事件时重新选择$kindLabel；检查器不会自动移除事件引用。',
        ),
      );
    }
    return missing;
  }

  static Future<_ManagedScanResult> _scanManagedDirectory(
    Directory directory, {
    required Set<String> allowedExtensions,
    required Map<String, _MediaReference> referenced,
  }) async {
    final orphanNames = <String>[];
    var managedCount = 0;
    if (!await directory.exists()) {
      return const _ManagedScanResult();
    }
    try {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is! File) {
          continue;
        }
        final name = _baseName(entity.path);
        if (!_isManagedResourceFileName(name, allowedExtensions)) {
          continue;
        }
        final FileStat stat;
        try {
          stat = await entity.stat();
        } on FileSystemException {
          continue;
        }
        if (stat.type != FileSystemEntityType.file) {
          continue;
        }
        managedCount += 1;
        if (!referenced.containsKey(_pathKey(entity.path))) {
          orphanNames.add(name);
        }
      }
      orphanNames.sort();
      return _ManagedScanResult(
        managedCount: managedCount,
        orphanNames: orphanNames,
      );
    } on FileSystemException catch (error) {
      return _ManagedScanResult(
        managedCount: managedCount,
        orphanNames: orphanNames,
        error: '无法扫描资源目录 ${_baseName(directory.path)}：${error.message}',
      );
    }
  }

  static bool _isManagedResourceFileName(
    String fileName,
    Set<String> allowedExtensions,
  ) {
    final separator = fileName.lastIndexOf('.');
    if (separator <= 0 || separator == fileName.length - 1) {
      return false;
    }
    final stem = fileName.substring(0, separator);
    if (!_safeResourceStem.hasMatch(stem)) {
      return false;
    }
    final extension = fileName.substring(separator + 1).toLowerCase();
    return allowedExtensions.contains(extension);
  }

  static String _baseName(String path) =>
      path.split(Platform.pathSeparator).last;

  static String _pathKey(String path) {
    final normalized = Uri.file(
      File(path).absolute.path,
      windows: Platform.isWindows,
    ).normalizePath().toFilePath(windows: Platform.isWindows);
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static String _samples(List<String> values) {
    final unique = <String>[];
    for (final value in values) {
      if (!unique.contains(value)) {
        unique.add(value);
      }
    }
    final shown = unique.take(5).join('、');
    return unique.length > 5 ? '$shown 等' : shown;
  }

  static String _preview(String value) {
    final singleLine = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (singleLine.length <= 24) {
      return singleLine;
    }
    return '${singleLine.substring(0, 24)}…';
  }

  static String _brief(Object error) {
    final text = error.toString().replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.length <= 160) {
      return text;
    }
    return '${text.substring(0, 160)}…';
  }
}

enum _StoreFileState { missing, valid, corrupt, unreadable }

class _StoreFileInspection {
  const _StoreFileInspection(
    this.state, {
    this.eventCount = 0,
    this.reason = '',
    this.failureCategory,
  });

  final _StoreFileState state;
  final int eventCount;
  final String reason;
  final DataHealthCategory? failureCategory;
}

class _MediaReference {
  const _MediaReference({required this.path, required this.eventTitle});

  final String path;
  final String eventTitle;
}

class _ManagedScanResult {
  const _ManagedScanResult({
    this.managedCount = 0,
    this.orphanNames = const <String>[],
    this.error,
  });

  final int managedCount;
  final List<String> orphanNames;
  final String? error;
}
