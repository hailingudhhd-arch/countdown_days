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
    required this.duplicateWithExistingIds,
    required this.duplicateInFileIds,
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

  /// Incoming event IDs whose ID or content signature already exists locally.
  final Set<String> duplicateWithExistingIds;

  /// Incoming event IDs that repeat an earlier content signature in the file.
  final Set<String> duplicateInFileIds;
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

  static final RegExp _isoDateTimePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})'
    r'(?::(\d{2})(?:\.(\d{1,6}))?)?'
    r'(Z|[+-]\d{2}:\d{2})?$',
  );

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
        duplicateWithExistingIds: const <String>{},
        duplicateInFileIds: const <String>{},
        mergeAddedCount: 0,
        mergeSkippedCount: 0,
        mergeResultCount: existing.length,
        replaceCount: 0,
        existingCount: existing.length,
      );
    }

    final events = <CountdownEvent>[];
    final seenIds = <String>{};
    final rawEvents = envelope.rawEvents;
    var localMediaReferenceCount = 0;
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

      final dateErrors = _validateRawEventDates(rawEvent);
      if (dateErrors.isNotEmpty) {
        for (final message in dateErrors) {
          errors.add(
            CountdownImportIssue(
              severity: CountdownImportIssueSeverity.error,
              message: '第 ${index + 1} 条事件字段或日期格式无效：$message',
              eventIndex: index,
            ),
          );
        }
        continue;
      }

      final CountdownEvent parsed;
      try {
        parsed = CountdownEvent.fromImportedJson(rawEvent);
      } on FormatException catch (error) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message:
                '第 ${index + 1} 条事件字段或日期格式无效：'
                '${_friendlyEventParseError(error)}',
            eventIndex: index,
          ),
        );
        continue;
      }

      final eventErrors = validateEventFields(parsed);
      for (final message in eventErrors) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message: '第 ${index + 1} 条事件：$message',
            eventIndex: index,
          ),
        );
      }

      final id = parsed.id;
      if (id.isNotEmpty && !seenIds.add(id)) {
        errors.add(
          CountdownImportIssue(
            severity: CountdownImportIssueSeverity.error,
            message: '第 ${index + 1} 条事件：事件 ID「$id」在文件内重复。',
            eventIndex: index,
          ),
        );
      }
      // Only fully valid events become import candidates.
      if (eventErrors.isEmpty) {
        events.add(parsed);
        final hasLocalMedia =
            (parsed.coverImagePath?.isNotEmpty ?? false) ||
            (parsed.soundPath?.isNotEmpty ?? false);
        if (hasLocalMedia) {
          localMediaReferenceCount += 1;
        }
      }
    }

    final validUniqueIdEvents = <CountdownEvent>[];
    final seenValidIds = <String>{};
    for (final event in events) {
      if (seenValidIds.add(event.id)) {
        validUniqueIdEvents.add(event);
      }
    }

    final existingIds = existing.map((event) => event.id).toSet();
    final existingSignatures = existing.map(_contentSignature).toSet();
    final duplicateWithExistingIds = <String>{};
    final duplicateInFileIds = <String>{};
    final seenFileSignatures = <String>{};
    for (final event in validUniqueIdEvents) {
      final signature = _contentSignature(event);
      if (!seenFileSignatures.add(signature)) {
        duplicateInFileIds.add(event.id);
      }
      if (existingIds.contains(event.id) ||
          existingSignatures.contains(signature)) {
        duplicateWithExistingIds.add(event.id);
      }
    }
    final duplicateWithExistingCount = duplicateWithExistingIds.length;
    final duplicateInFileCount = duplicateInFileIds.length;
    final mergePlan = buildPlan(
      existing: existing,
      incoming: validUniqueIdEvents,
      mode: CountdownImportMode.merge,
    );

    if (localMediaReferenceCount > 0) {
      warnings.add(
        CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message:
              '有 $localMediaReferenceCount 条事件引用了本机封面或音频路径；'
              '纯 JSON 导入会原样保留这些路径但不包含媒体文件，跨设备或文件移动后可能无法显示或播放。'
              '如需连同媒体迁移，请使用完整备份（.cdbak）。',
        ),
      );
    }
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
          message:
              '文件内有 $duplicateInFileCount 条内容相同的事件（名称、目标时间与重复规则一致）；'
              '合并导入时跳过重复项，完整替换时按文件保留。',
        ),
      );
    }
    if (duplicateWithExistingCount > 0) {
      warnings.add(
        CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message:
              '有 $duplicateWithExistingCount 条事件与现有数据重复；合并导入时会跳过，完整替换会以文件内容为准。',
        ),
      );
    }
    if (rawEvents.isEmpty) {
      warnings.add(
        const CountdownImportIssue(
          severity: CountdownImportIssueSeverity.warning,
          message: '文件中没有事件；合并导入不会改变数据，完整替换不会清空现有事件。',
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
      duplicateWithExistingIds: Set<String>.unmodifiable(
        duplicateWithExistingIds,
      ),
      duplicateInFileIds: Set<String>.unmodifiable(duplicateInFileIds),
      mergeAddedCount: mergePlan.addedCount,
      mergeSkippedCount: mergePlan.skippedDuplicateCount,
      mergeResultCount: mergePlan.result.length,
      replaceCount: validUniqueIdEvents.length,
      existingCount: existing.length,
    );
  }

  /// Field validation shared by import previews and controller-side imports.
  static List<String> validateEventFields(CountdownEvent event) {
    final messages = <String>[];
    if (event.id.trim().isEmpty) {
      messages.add('id 不能为空。');
    } else if (event.id != event.id.trim()) {
      messages.add('id 不能包含首尾空白。');
    } else if (event.id.runes.length > 128) {
      messages.add('id 不能超过 128 个字符。');
    }
    if (event.title.trim().isEmpty) {
      messages.add('标题不能为空。');
    } else if (event.title.runes.length > 240) {
      messages.add('标题不能超过 240 个字符。');
    }
    if (event.emoji.trim().isEmpty) {
      messages.add('图标不能为空。');
    } else if (event.emoji.runes.length > 32) {
      messages.add('图标不能超过 32 个字符。');
    }
    if (event.coverImagePath != null && event.coverImagePath!.isEmpty) {
      messages.add('封面路径不能为空字符串。');
    }
    if (event.soundPath != null && event.soundPath!.isEmpty) {
      messages.add('音频路径不能为空字符串。');
    }
    if (event.soundName != null && event.soundName!.isEmpty) {
      messages.add('音频名称不能为空字符串。');
    }
    if (event.milestones.any((milestone) => milestone.label.isEmpty)) {
      messages.add('里程碑名称不能为空。');
    }
    if (event.colorValue < 0 || event.colorValue > 0xFFFFFFFF) {
      messages.add('颜色值超出有效范围。');
    }
    if (!_isSupportedDate(event.targetAt) ||
        !_isSupportedDate(event.createdAt)) {
      messages.add('日期超出支持范围（0001–9999 年）。');
    }
    if (event.startAt != null && !_isSupportedDate(event.startAt!)) {
      messages.add('startAt 超出支持范围（0001–9999 年）。');
    }
    if (event.milestones.any(
      (milestone) => !_isSupportedDate(milestone.targetAt),
    )) {
      messages.add('里程碑日期超出支持范围（0001–9999 年）。');
    }
    return messages;
  }

  static List<String> _validateRawEventDates(Map<String, dynamic> rawEvent) {
    final messages = <String>[];
    void checkField(String field, {bool optional = false}) {
      final value = rawEvent[field];
      if (optional && value == null) {
        return;
      }
      final error = _validateIsoDateTime(value, field);
      if (error != null) {
        messages.add(error);
      }
    }

    checkField('targetAt');
    checkField('createdAt');
    checkField('startAt', optional: true);

    final rawMilestones = rawEvent['milestones'];
    if (rawMilestones is List) {
      for (var index = 0; index < rawMilestones.length; index++) {
        final rawMilestone = rawMilestones[index];
        if (rawMilestone is! Map) {
          continue;
        }
        final error = _validateIsoDateTime(
          rawMilestone['targetAt'],
          'milestones[$index].targetAt',
        );
        if (error != null) {
          messages.add(error);
        }
      }
    }
    return messages;
  }

  static String? _validateIsoDateTime(Object? value, String field) {
    const message = '不是有效的 ISO-8601 日期时间（0001–9999 年）。';
    if (value is! String) {
      return '$field $message';
    }
    final match = _isoDateTimePattern.firstMatch(value);
    if (match == null) {
      return '$field $message';
    }
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final hour = int.parse(match.group(4)!);
    final minute = int.parse(match.group(5)!);
    final second = int.parse(match.group(6) ?? '0');
    if (year < 1 || year > 9999 || month < 1 || month > 12) {
      return '$field $message';
    }
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    if (day < 1 || day > daysInMonth) {
      return '$field $message';
    }
    if (hour > 23 || minute > 59 || second > 59) {
      return '$field $message';
    }
    final offset = match.group(8);
    if (offset != null && offset != 'Z') {
      final offsetHour = int.parse(offset.substring(1, 3));
      final offsetMinute = int.parse(offset.substring(4, 6));
      if (offsetHour > 14 ||
          offsetMinute > 59 ||
          offsetHour * 60 + offsetMinute > 14 * 60) {
        return '$field 的时区偏移超出有效范围。';
      }
    }
    if (DateTime.tryParse(value) == null) {
      return '$field $message';
    }
    return null;
  }

  static bool _isSupportedDate(DateTime value) {
    return value.year >= 1 && value.year <= 9999;
  }

  static String _contentSignature(CountdownEvent event) {
    return <Object>[
      event.title.trim().toLowerCase(),
      event.targetAt.microsecondsSinceEpoch,
      event.allDay,
      event.repeatRule.name,
    ].join('|');
  }

  static String _friendlyEventParseError(FormatException error) {
    final message = error.message.toString();
    if (message.startsWith('Countdown event contains unknown field')) {
      return '事件包含当前版本不支持的未知字段：'
          '${message.split(':').last.trim()}。';
    }
    if (message.startsWith('Countdown milestone contains unknown field')) {
      return '里程碑包含当前版本不支持的未知字段：'
          '${message.split(':').last.trim()}。';
    }
    return message;
  }

  static String _friendlyEnvelopeError(FormatException error) {
    final message = error.message;
    if (message == CountdownStoreCodec.legacyIntegrityNotAllowedMessage) {
      return 'schemaVersion 1 文件不应包含 integrity 字段，文件格式或版本标记不一致。';
    }
    if (message == CountdownStoreCodec.integrityFailedMessage) {
      return 'SHA-256 完整性摘要不匹配，文件内容可能损坏或被修改。';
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
    if (message.startsWith('Countdown store contains unknown field')) {
      return '文件包含当前版本不支持的未知字段：'
          '${message.split(':').last.trim()}。';
    }
    if (message.startsWith(
      'Countdown store integrity contains unknown field',
    )) {
      return 'integrity 包含当前版本不支持的未知字段：'
          '${message.split(':').last.trim()}。';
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
