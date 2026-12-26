import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';

enum CountdownImportMode { merge, replace }

enum CountdownExportCategory { all, pinned, repeating, oneOff }

extension CountdownExportCategoryLabel on CountdownExportCategory {
  String get label => switch (this) {
    CountdownExportCategory.all => '全部事件',
    CountdownExportCategory.pinned => '置顶事件',
    CountdownExportCategory.repeating => '重复事件',
    CountdownExportCategory.oneOff => '单次事件',
  };
}

class CountdownExportFilter {
  const CountdownExportFilter({
    this.category = CountdownExportCategory.all,
    this.startDate,
    this.endDate,
  });

  final CountdownExportCategory category;
  final DateTime? startDate;
  final DateTime? endDate;

  bool get isFiltered =>
      category != CountdownExportCategory.all ||
      startDate != null ||
      endDate != null;

  /// Returns a user-facing error when the date range is inverted.
  String? validate() {
    if (startDate != null &&
        endDate != null &&
        _dateOnly(startDate!).isAfter(_dateOnly(endDate!))) {
      return '开始日期不能晚于结束日期。';
    }
    return null;
  }

  bool matches(CountdownEvent event) {
    final categoryMatches = switch (category) {
      CountdownExportCategory.all => true,
      CountdownExportCategory.pinned => event.isPinned,
      CountdownExportCategory.repeating => event.repeatRule != RepeatRule.none,
      CountdownExportCategory.oneOff => event.repeatRule == RepeatRule.none,
    };
    if (!categoryMatches) {
      return false;
    }

    final target = _dateOnly(event.targetAt);
    if (startDate != null && target.isBefore(_dateOnly(startDate!))) {
      return false;
    }
    if (endDate != null && target.isAfter(_dateOnly(endDate!))) {
      return false;
    }
    return true;
  }

  List<CountdownEvent> apply(Iterable<CountdownEvent> events) {
    return events.where(matches).toList(growable: false);
  }

  static DateTime _dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }
}

enum CountdownImportIssueSeverity { error, warning }

class CountdownImportIssue {
  const CountdownImportIssue({
    required this.severity,
    required this.message,
    this.eventIndex,
  });

  final CountdownImportIssueSeverity severity;
  final String message;

  /// Zero-based index in the source `events` array, when applicable.
  final int? eventIndex;
}

class CountdownImportPlan {
  const CountdownImportPlan({
    required this.result,
    required this.addedCount,
    required this.skippedDuplicateCount,
  });

  final List<CountdownEvent> result;

  /// Number of incoming events that will be written by this plan.
  final int addedCount;

  /// Incoming events skipped because their ID or content already exists.
  final int skippedDuplicateCount;
}

class CountdownImportPreview {
  const CountdownImportPreview({
    required this.schemaVersion,
    required this.integrityVerified,
    required this.isLegacy,
    required this.sourceEventCount,
    required this.events,
    required this.errors,
    required this.warnings,
    required this.duplicateWithExistingCount,
    required this.duplicateInFileCount,
    required this.mergeAddedCount,
    required this.mergeSkippedCount,
    required this.mergeResultCount,
    required this.replaceCount,
    required this.existingCount,
  });

  final int? schemaVersion;
  final bool integrityVerified;
  final bool isLegacy;
  final int sourceEventCount;
  final List<CountdownEvent> events;
  final List<CountdownImportIssue> errors;
  final List<CountdownImportIssue> warnings;
  final int duplicateWithExistingCount;
  final int duplicateInFileCount;
  final int mergeAddedCount;
  final int mergeSkippedCount;
  final int mergeResultCount;
  final int replaceCount;
  final int existingCount;

  bool get canImport => errors.isEmpty;

  List<CountdownImportIssue> get allIssues => <CountdownImportIssue>[
    ...errors,
    ...warnings,
  ];
}

class CountdownExchange {
  const CountdownExchange._();

  static String encodeForExport(List<CountdownEvent> events) {
    return CountdownStoreCodec.encode(events);
  }

  /// Stable, descriptive export file names:
  /// `countdown-days-backup-YYYYMMDD-HHmmss.json` for an unfiltered full
  /// backup, and `countdown-days-export-YYYYMMDD-HHmmss.json` when filtered.
  static String exportFileName(DateTime time, {required bool filtered}) {
    final local = time.toLocal();
    final stamp =
        '${local.year.toString().padLeft(4, '0')}'
        '${local.month.toString().padLeft(2, '0')}'
        '${local.day.toString().padLeft(2, '0')}-'
        '${local.hour.toString().padLeft(2, '0')}'
        '${local.minute.toString().padLeft(2, '0')}'
        '${local.second.toString().padLeft(2, '0')}';
    final kind = filtered ? 'export' : 'backup';
    return 'countdown-days-$kind-$stamp.json';
  }

  static CountdownImportPlan buildPlan({
    required List<CountdownEvent> existing,
    required List<CountdownEvent> incoming,
    required CountdownImportMode mode,
  }) {
    if (mode == CountdownImportMode.replace) {
      return CountdownImportPlan(
        result: List<CountdownEvent>.unmodifiable(incoming),
        addedCount: incoming.length,
        skippedDuplicateCount: 0,
      );
    }

    final ids = existing.map((event) => event.id).toSet();
    final signatures = existing.map(_contentSignature).toSet();
    final added = <CountdownEvent>[];
    var skipped = 0;
    for (final event in incoming) {
      final signature = _contentSignature(event);
      if (ids.contains(event.id) || signatures.contains(signature)) {
        skipped += 1;
        continue;
      }
      ids.add(event.id);
      signatures.add(signature);
      added.add(event);
    }
    return CountdownImportPlan(
      result: List<CountdownEvent>.unmodifiable(<CountdownEvent>[
        ...existing,
        ...added,
      ]),
      addedCount: added.length,
      skippedDuplicateCount: skipped,
    );
  }

  /// Validates an import file without modifying any state.
  static CountdownImportPreview inspect(
    String source, {
    required List<CountdownEvent> existing,
  }) {
    final errors = <CountdownImportIssue>[];
    final warnings = <CountdownImportIssue>[];

    CountdownStoreEnvelope? envelope;
    try {
      envelope = CountdownStoreCodec.parseEnvelope(source);
    } on FormatException catch (error) {
      errors.add(
        CountdownImportIssue(
          severity: CountdownImportIssueSeverity.error,
          message: _friendlyEnvelopeError(error),
        ),
      );
    }

    if (envelope == null) {
      return CountdownImportPreview(
        schemaVersion: null,
        integrityVerified: false,
        isLegacy: false,
        sourceEventCount: 0,
        events: const <CountdownEvent>[],
        errors: List<CountdownImportIssue>.unmodifiable(errors),
        warnings: List<CountdownImportIssue>.unmodifiable(warnings),
        duplicateWithExistingCount: 0,
        duplicateInFileCount: 0,
        mergeAddedCount: 0,
        mergeSkippedCount: 0,
        mergeResultCount: existing.length,
        replaceCount: 0,
        existingCount: existing.length,
      );
    }

    final events = <CountdownEvent>[];
    final seenIds = <String>{};
    final seenSignatures = <String>{};
    var duplicateInFileCount = 0;
    final rawEvents = envelope.rawEvents;
    for (var index = 0; index < rawEvents.length; index++) {
      final rawEvent = rawEvents[index];
      if (rawEvent is! Map<String, dynamic>) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message: '第 ${index + 1} 条事件不是 JSON 对象。',
            eventIndex: index,
          ),
        );
        continue;
      }

      final CountdownEvent parsed;
      try {
        parsed = CountdownEvent.fromJson(rawEvent);
      } on FormatException catch (error) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message: '第 ${index + 1} 条事件字段或日期格式无效：${error.message}',
            eventIndex: index,
          ),
        );
        continue;
      }

      final eventErrors = _validateEventFields(parsed);
      for (final message in eventErrors) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message: '第 ${index + 1} 条事件：$message',
            eventIndex: index,
          ),
        );
      }

      final id = parsed.id.trim();
      if (id.isNotEmpty && !seenIds.add(id)) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message: '第 ${index + 1} 条事件：事件 ID「$id」在文件内重复。',
            eventIndex: index,
          ),
        );
      }
      final signature = _contentSignature(parsed);
      if (parsed.title.trim().isNotEmpty && !seenSignatures.add(signature)) {
        duplicateInFileCount += 1;
      }
      // Only fully valid events become import candidates.
      if (eventErrors.isEmpty) {
        events.add(parsed);
      }
    }

    final validUniqueIdEvents = <CountdownEvent>[];
    final seenValidIds = <String>{};
    for (final event in events) {
      if (seenValidIds.add(event.id.trim())) {
        validUniqueIdEvents.add(event);
      }
    }

    final existingIds = existing.map((event) => event.id).toSet();
    final existingSignatures = existing.map(_contentSignature).toSet();
    final duplicateWithExistingCount = validUniqueIdEvents.where((event) {
      return existingIds.contains(event.id) ||
          existingSignatures.contains(_contentSignature(event));
    }).length;
    final mergePlan = buildPlan(
      existing: existing,
      incoming: validUniqueIdEvents,
      mode: CountdownImportMode.merge,
    );

    if (envelope.schemaVersion == CountdownStoreCodec.legacySchemaVersion) {
      warnings.add(
        const CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message: '旧版 schemaVersion 1 文件不含 SHA-256 摘要，已通过结构与日期校验。',
        ),
      );
    }
    if (duplicateInFileCount > 0) {
      warnings.add(
        CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message: '文件内有 $duplicateInFileCount 条内容相同的事件（名称、目标时间与重复规则一致）。',
        ),
      );
    }
    if (duplicateWithExistingCount > 0) {
      warnings.add(
        CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message:
              '有 $duplicateWithExistingCount 条事件与现有数据重复；合并导入时会跳过，完整替换会按文件覆盖。',
        ),
      );
    }
    if (rawEvents.isEmpty) {
      warnings.add(
        const CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message: '文件中没有事件；合并导入不会改变数据，完整替换会清空当前所有事件。',
        ),
      );
    }

    return CountdownImportPreview(
      schemaVersion: envelope.schemaVersion,
      integrityVerified: envelope.integrityVerified,
      isLegacy:
          envelope.schemaVersion == CountdownStoreCodec.legacySchemaVersion,
      sourceEventCount: rawEvents.length,
      events: List<CountdownEvent>.unmodifiable(validUniqueIdEvents),
      errors: List<CountdownImportIssue>.unmodifiable(errors),
      warnings: List<CountdownImportIssue>.unmodifiable(warnings),
      duplicateWithExistingCount: duplicateWithExistingCount,
      duplicateInFileCount: duplicateInFileCount,
      mergeAddedCount: mergePlan.addedCount,
      mergeSkippedCount: mergePlan.skippedDuplicateCount,
      mergeResultCount: mergePlan.result.length,
      replaceCount: validUniqueIdEvents.length,
      existingCount: existing.length,
    );
  }

  static List<String> _validateEventFields(CountdownEvent event) {
    final messages = <String>[];
    if (event.id.trim().isEmpty) {
      messages.add('id 不能为空。');
    }
    if (event.title.trim().isEmpty) {
      messages.add('标题不能为空。');
    }
    if (event.colorValue < 0 || event.colorValue > 0xFFFFFFFF) {
      messages.add('颜色值超出有效范围。');
    }
    return messages;
  }

  static String _contentSignature(CountdownEvent event) {
    return <Object>[
      event.title.trim().toLowerCase(),
      event.targetAt.microsecondsSinceEpoch,
      event.allDay,
      event.repeatRule.name,
    ].join('|');
  }

  static String _friendlyEnvelopeError(FormatException error) {
    final message = error.message;
    if (message == CountdownStoreCodec.integrityFailedMessage) {
      return 'SHA-256 完整性摘要不匹配，文件可能被修改或损坏。';
    }
    if (message.startsWith('Unsupported countdown schema version')) {
      return '不支持的文件版本：${message.split(':').last.trim()}（仅支持 schemaVersion 1 和 2）。';
    }
    if (message == 'Countdown store must be a JSON object.') {
      return 'JSON 顶层必须是对象，且包含 schemaVersion 与 events。';
    }
    if (message == 'Countdown store events must be a list.') {
      return 'events 字段必须是数组。';
    }
    if (message == 'Countdown store integrity metadata is missing.') {
      return 'schemaVersion 2 文件缺少 integrity 完整性摘要。';
    }
    if (message.startsWith('Unsupported countdown integrity algorithm')) {
      return '文件使用了不支持的完整性算法：${message.split(':').last.trim()}。';
    }
    if (message == 'Countdown store integrity digest is malformed.') {
      return 'SHA-256 摘要格式不正确；应为 64 位小写十六进制字符串。';
    }
    return '不是有效的 JSON 文件：$message';
  }
}
