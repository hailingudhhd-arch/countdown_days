import 'dart:convert';

import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('JSON export', () {
    test('encodes schema v2 with a verifiable SHA-256 digest', () {
      final events = <CountdownEvent>[
        _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1)),
        _event(
          id: 'b',
          title: '周会',
          targetAt: DateTime(2027, 1, 4, 9),
          allDay: false,
          repeatRule: RepeatRule.weekly,
          isPinned: true,
        ),
      ];

      final source = CountdownExchange.encodeForExport(events);

      final decoded = jsonDecode(source) as Map<String, dynamic>;
      expect(decoded['schemaVersion'], 2);
      final integrity = decoded['integrity'] as Map<String, dynamic>;
      expect(integrity['algorithm'], 'sha256');
      expect(integrity['digest'], matches(RegExp(r'^[0-9a-f]{64}$')));
      final store = CountdownStoreCodec.decode(source);
      expect(store.integrityVerified, isTrue);
      expect(store.events, events);
    });

    test('uses clear backup and filtered export file names', () {
      final time = DateTime(2026, 12, 26, 21, 5, 9);

      expect(
        CountdownExchange.exportFileName(time, filtered: false),
        'countdown-days-backup-20261226-210509.json',
      );
      expect(
        CountdownExchange.exportFileName(time, filtered: true),
        'countdown-days-export-20261226-210509.json',
      );
    });

    test('filters by category and inclusive target date range', () {
      final events = <CountdownEvent>[
        _event(id: 'one', title: '单次', targetAt: DateTime(2026, 12, 31)),
        _event(
          id: 'pinned',
          title: '置顶',
          targetAt: DateTime(2027, 1, 1),
          isPinned: true,
          repeatRule: RepeatRule.yearly,
        ),
        _event(
          id: 'weekly',
          title: '每周',
          targetAt: DateTime(2027, 1, 3),
          repeatRule: RepeatRule.weekly,
        ),
      ];

      expect(
        const CountdownExportFilter(category: CountdownExportCategory.all)
            .apply(events),
        hasLength(3),
      );
      expect(
        const CountdownExportFilter(category: CountdownExportCategory.pinned)
            .apply(events)
            .map((event) => event.id),
        <String>['pinned'],
      );
      expect(
        const CountdownExportFilter(category: CountdownExportCategory.repeating)
            .apply(events)
            .map((event) => event.id),
        <String>['pinned', 'weekly'],
      );
      expect(
        const CountdownExportFilter(category: CountdownExportCategory.oneOff)
            .apply(events)
            .map((event) => event.id),
        <String>['one'],
      );
      expect(
        CountdownExportFilter(
          startDate: DateTime(2026, 12, 31),
          endDate: DateTime(2027, 1, 1),
        ).apply(events).map((event) => event.id),
        <String>['one', 'pinned'],
      );
      expect(
        CountdownExportFilter(
          startDate: DateTime(2027, 1, 2),
          endDate: DateTime(2027, 1, 1),
        ).validate(),
        isNotNull,
      );
    });
  });

  group('JSON import validation', () {
    test('accepts exported v2 data with verified integrity', () {
      final events = <CountdownEvent>[
        _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1)),
      ];

      final preview = CountdownExchange.inspect(
        CountdownExchange.encodeForExport(events),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isTrue);
      expect(preview.schemaVersion, 2);
      expect(preview.integrityVerified, isTrue);
      expect(preview.isLegacy, isFalse);
      expect(preview.events, events);
      expect(preview.errors, isEmpty);
      expect(preview.mergeAddedCount, 1);
      expect(preview.replaceCount, 1);
    });

    test('previews merge conflicts and duplicates without modifying data', () {
      final existing = <CountdownEvent>[
        _event(id: 'same-id', title: '旧事件', targetAt: DateTime(2027, 1, 1)),
        _event(
          id: 'same-content-old',
          title: '旅行',
          targetAt: DateTime(2027, 5, 1),
        ),
      ];
      final incoming = <CountdownEvent>[
        _event(id: 'same-id', title: 'ID 冲突', targetAt: DateTime(2027, 1, 2)),
        _event(
          id: 'same-content-new',
          title: ' 旅行 ',
          targetAt: DateTime(2027, 5, 1),
        ),
        _event(id: 'new-1', title: '新事件一', targetAt: DateTime(2027, 6, 1)),
        _event(id: 'new-2', title: '新事件二', targetAt: DateTime(2027, 7, 1)),
      ];

      final preview = CountdownExchange.inspect(
        CountdownExchange.encodeForExport(incoming),
        existing: existing,
      );

      expect(preview.canImport, isTrue);
      expect(preview.events, hasLength(4));
      expect(preview.duplicateWithExistingCount, 2);
      expect(preview.mergeAddedCount, 2);
      expect(preview.mergeSkippedCount, 2);
      expect(preview.mergeResultCount, 4);
      expect(preview.replaceCount, 4);
      expect(
        preview.warnings.any((issue) => issue.message.contains('重复')),
        isTrue,
      );
      expect(existing, hasLength(2));

      final mergePlan = CountdownExchange.buildPlan(
        existing: existing,
        incoming: incoming,
        mode: CountdownImportMode.merge,
      );
      expect(mergePlan.result.map((event) => event.id), <String>[
        'same-id',
        'same-content-old',
        'new-1',
        'new-2',
      ]);
      expect(mergePlan.addedCount, 2);
      expect(mergePlan.skippedDuplicateCount, 2);

      final replacePlan = CountdownExchange.buildPlan(
        existing: existing,
        incoming: incoming,
        mode: CountdownImportMode.replace,
      );
      expect(replacePlan.result, incoming);
      expect(replacePlan.addedCount, 4);
      expect(replacePlan.skippedDuplicateCount, 0);
    });

    test('rejects malformed JSON', () {
      final preview = CountdownExchange.inspect(
        '{not valid json',
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.events, isEmpty);
      expect(preview.errors.single.message, contains('不是有效的 JSON'));
    });

    test('rejects impossible calendar dates and non-ISO timestamps', () {
      Map<String, Object> rawEvent(String id, String targetAt) {
        return <String, Object>{
          'id': id,
          'title': '日期边界',
          'targetAt': targetAt,
          'createdAt': '2026-01-01T00:00:00.000',
          'allDay': true,
          'repeatRule': 'none',
          'emoji': '📅',
          'colorValue': 0xFF6750A4,
          'isPinned': false,
        };
      }

      final preview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[
            rawEvent('feb-30', '2027-02-30T00:00:00.000'),
            rawEvent('space', '2027-01-01 08:00:00'),
            rawEvent('offset', '2027-01-01T08:00:00+15:00'),
            rawEvent('leap-day', '2028-02-29T00:00:00.000'),
          ],
        }),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.events.map((event) => event.id), <String>['leap-day']);
      expect(preview.errors, hasLength(3));
      expect(
        preview.errors.every(
          (issue) =>
              issue.message.contains('日期格式无效') ||
              issue.message.contains('时区偏移'),
        ),
        isTrue,
      );
    });

    test('rejects schemaVersion 1 files that carry integrity metadata', () {
      final source = CountdownExchange.encodeForExport(<CountdownEvent>[
        _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1)),
      ]);
      final payload = jsonDecode(source) as Map<String, dynamic>;
      payload['schemaVersion'] = 1;

      final preview = CountdownExchange.inspect(
        jsonEncode(payload),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.isLegacy, isFalse);
      expect(preview.errors.single.message, contains('不应包含 integrity'));
    });

    test('identifies duplicate events by ID, content, and file position', () {
      final existing = <CountdownEvent>[
        _event(id: 'same-id', title: '旧事件', targetAt: DateTime(2027, 1, 1)),
        _event(id: 'same-content', title: '生日', targetAt: DateTime(2027, 5, 1)),
      ];
      final incoming = <CountdownEvent>[
        _event(id: 'same-id', title: '新事件', targetAt: DateTime(2027, 2, 1)),
        _event(
          id: 'same-content',
          title: ' 生日 ',
          targetAt: DateTime(2027, 5, 1),
        ),
        _event(id: 'unique', title: '周年', targetAt: DateTime(2027, 6, 1)),
        _event(
          id: 'duplicate-in-file',
          title: '周年',
          targetAt: DateTime(2027, 6, 1),
        ),
      ];

      final preview = CountdownExchange.inspect(
        CountdownExchange.encodeForExport(incoming),
        existing: existing,
      );

      expect(preview.canImport, isTrue);
      expect(preview.duplicateWithExistingIds, <String>{
        'same-id',
        'same-content',
      });
      expect(preview.duplicateInFileIds, <String>{'duplicate-in-file'});
      expect(preview.duplicateWithExistingCount, 2);
      expect(preview.duplicateInFileCount, 1);
      expect(preview.mergeAddedCount, 1);
      expect(preview.mergeSkippedCount, 3);
      expect(preview.mergeResultCount, 3);
      expect(preview.replaceCount, 4);
      expect(
        preview.warnings.any(
          (issue) => issue.message.contains('合并导入时跳过重复项，完整替换时按文件保留'),
        ),
        isTrue,
      );
    });

    test('rejects event IDs with leading or trailing whitespace', () {
      final preview = CountdownExchange.inspect(
        CountdownExchange.encodeForExport(<CountdownEvent>[
          _event(id: ' spaced ', title: '事件', targetAt: DateTime(2027, 1, 1)),
        ]),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.events, isEmpty);
      expect(
        preview.errors.any((issue) => issue.message.contains('首尾空白')),
        isTrue,
      );
    });

    test('rejects schema v2 when the SHA-256 digest does not match', () {
      final source = CountdownExchange.encodeForExport(<CountdownEvent>[
        _event(id: 'tampered', title: '原始标题', targetAt: DateTime(2027, 1, 1)),
      ]);
      final payload = jsonDecode(source) as Map<String, dynamic>;
      final rawEvents = payload['events'] as List<dynamic>;
      (rawEvents.first as Map<String, dynamic>)['title'] = '被修改的标题';

      final preview = CountdownExchange.inspect(
        jsonEncode(payload),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.integrityVerified, isFalse);
      expect(preview.errors.single.message, contains('SHA-256 完整性摘要不匹配'));
    });

    test('rejects schema v2 without integrity metadata', () {
      final preview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{'schemaVersion': 2, 'events': <Object>[]}),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.errors.single.message, contains('缺少 integrity'));
    });

    test('rejects unsupported schema versions', () {
      final preview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{'schemaVersion': 99, 'events': <Object>[]}),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.errors.single.message, contains('不支持的文件版本'));
    });

    test('reports invalid event fields and date formats', () {
      final preview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[
            <String, Object>{
              'id': 'bad-date',
              'title': '日期错误',
              'targetAt': 'not-a-date',
              'createdAt': '2026-01-01T00:00:00.000',
              'allDay': true,
              'repeatRule': 'none',
              'emoji': '📅',
              'colorValue': 0xFF6750A4,
              'isPinned': false,
            },
            <String, Object>{
              'id': '',
              'title': '   ',
              'targetAt': '2027-01-01T00:00:00.000',
              'createdAt': '2026-01-01T00:00:00.000',
              'allDay': true,
              'repeatRule': 'none',
              'emoji': '📅',
              'colorValue': 0xFF6750A4,
              'isPinned': false,
            },
          ],
        }),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.errors, hasLength(3));
      expect(
        preview.errors.any((issue) => issue.message.contains('日期格式无效')),
        isTrue,
      );
      expect(
        preview.errors.any((issue) => issue.message.contains('id 不能为空')),
        isTrue,
      );
      expect(
        preview.errors.any((issue) => issue.message.contains('标题不能为空')),
        isTrue,
      );
    });

    test('enforces shared schema string limits and normalizes legacy empty media fields', () {
      Map<String, Object> rawEvent({
        required String id,
        required String title,
        String emoji = '📅',
        String? coverImagePath,
        String? soundPath,
        String? soundName,
      }) {
        return <String, Object>{
          'id': id,
          'title': title,
          'targetAt': '2027-01-01T00:00:00.000',
          'createdAt': '2026-01-01T00:00:00.000',
          'allDay': true,
          'repeatRule': 'none',
          'emoji': emoji,
          'colorValue': 0xFF6750A4,
          'isPinned': false,
          'coverImagePath': ?coverImagePath,
          'soundPath': ?soundPath,
          'soundName': ?soundName,
        };
      }

      final preview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[
            rawEvent(id: 'i' * 129, title: '正常标题'),
            rawEvent(id: 'long-title', title: '长' * 241),
            rawEvent(id: 'long-emoji', title: '正常标题', emoji: '😀' * 33),
          ],
        }),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(preview.events, isEmpty);
      expect(
        preview.errors.any(
          (issue) => issue.message.contains('id 不能超过 128 个字符'),
        ),
        isTrue,
      );
      expect(
        preview.errors.any((issue) => issue.message.contains('标题不能超过 240 个字符')),
        isTrue,
      );
      expect(
        preview.errors.any((issue) => issue.message.contains('图标不能超过 32 个字符')),
        isTrue,
      );

      final emptyOptionalPreview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[
            rawEvent(
              id: 'empty-optional',
              title: '旧数据空字符串',
              coverImagePath: '',
              soundPath: '',
              soundName: '',
            ),
          ],
        }),
        existing: const <CountdownEvent>[],
      );
      expect(emptyOptionalPreview.canImport, isTrue);
      final normalized = emptyOptionalPreview.events.single;
      expect(normalized.coverImagePath, isNull);
      expect(normalized.soundPath, isNull);
      expect(normalized.soundName, isNull);
      final normalizedJson = normalized.toJson();
      expect(normalizedJson.containsKey('coverImagePath'), isFalse);
      expect(normalizedJson.containsKey('soundPath'), isFalse);
      expect(normalizedJson.containsKey('soundName'), isFalse);
    });

    test('validateEventFields reports empty fields on constructed events', () {
      final event = CountdownEvent(
        id: 'i' * 129,
        title: '标' * 241,
        targetAt: DateTime(2027, 1, 1),
        createdAt: DateTime(2026, 1, 1),
        emoji: '',
        coverImagePath: '',
        soundPath: '',
        soundName: '',
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '', targetAt: DateTime(2026, 12, 1)),
        ],
      );
      final messages = CountdownExchange.validateEventFields(event).join('\n');
      expect(messages, contains('id 不能超过 128 个字符'));
      expect(messages, contains('标题不能超过 240 个字符'));
      expect(messages, contains('图标不能为空'));
      expect(messages, contains('封面路径不能为空字符串'));
      expect(messages, contains('音频路径不能为空字符串'));
      expect(messages, contains('音频名称不能为空字符串'));
      expect(messages, contains('里程碑名称不能为空'));
    });

    test('rejects duplicate event IDs inside the import file', () {
      final events = <CountdownEvent>[
        _event(id: 'dup', title: '第一条', targetAt: DateTime(2027, 1, 1)),
        _event(id: 'dup', title: '第二条', targetAt: DateTime(2027, 2, 1)),
      ];

      final preview = CountdownExchange.inspect(
        CountdownExchange.encodeForExport(events),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isFalse);
      expect(
        preview.errors.any((issue) => issue.message.contains('文件内重复')),
        isTrue,
      );
    });

    test('accepts legacy schemaVersion 1 data with a warning', () {
      final event = _event(
        id: 'legacy',
        title: '旧版事件',
        targetAt: DateTime(2027, 3, 8),
      );

      final preview = CountdownExchange.inspect(
        jsonEncode(<String, Object>{
          'schemaVersion': 1,
          'events': <Object>[event.toJson()],
        }),
        existing: const <CountdownEvent>[],
      );

      expect(preview.canImport, isTrue);
      expect(preview.schemaVersion, 1);
      expect(preview.isLegacy, isTrue);
      expect(preview.integrityVerified, isFalse);
      expect(preview.events, <CountdownEvent>[event]);
      expect(
        preview.warnings.any(
          (issue) => issue.message.contains('旧版 schemaVersion 1'),
        ),
        isTrue,
      );
    });

    test('handles a large event set without losing events', () {
      final events = List<CountdownEvent>.generate(
        1500,
        (index) => _event(
          id: 'bulk-$index',
          title: '批量事件 $index',
          targetAt: DateTime(2027, 1, 1).add(Duration(days: index % 365)),
          repeatRule: index.isEven ? RepeatRule.none : RepeatRule.yearly,
          isPinned: index % 50 == 0,
        ),
        growable: false,
      );
      final source = CountdownExchange.encodeForExport(events);
      final existing = <CountdownEvent>[events.first];

      final preview = CountdownExchange.inspect(source, existing: existing);
      final plan = CountdownExchange.buildPlan(
        existing: existing,
        incoming: preview.events,
        mode: CountdownImportMode.merge,
      );

      expect(preview.canImport, isTrue);
      expect(preview.events, hasLength(1500));
      expect(preview.mergeAddedCount, 1499);
      expect(preview.mergeSkippedCount, 1);
      expect(preview.mergeResultCount, 1500);
      expect(plan.result, hasLength(1500));
      expect(plan.result.toSet(), hasLength(1500));
    });

    test('normalizes timezone offsets when previewing imported events', () {
      const targetAt = '2026-12-31T23:30:00+08:00';
      final rawEvents = <Object>[
        <String, Object>{
          'id': 'offset-1',
          'title': '跨时区导入',
          'targetAt': targetAt,
          'createdAt': '2026-12-01T08:00:00+08:00',
          'allDay': false,
          'repeatRule': 'none',
          'emoji': '⏰',
          'colorValue': 0xFF6750A4,
          'isPinned': false,
        },
      ];
      final source = jsonEncode(<String, Object>{
        'schemaVersion': 2,
        'integrity': <String, Object>{
          'algorithm': 'sha256',
          'digest': CountdownStoreCodec.digestFor(rawEvents),
        },
        'events': rawEvents,
      });

      final preview = CountdownExchange.inspect(source, existing: const []);

      expect(preview.canImport, isTrue);
      final imported = preview.events.single;
      expect(imported.targetAt.isUtc, isFalse);
      expect(imported.targetAt, DateTime.parse(targetAt).toLocal());
    });

    test('warns that plain JSON imports retain local media paths', () {
      final event = CountdownEvent(
        id: 'local-media',
        title: '带本地媒体',
        targetAt: DateTime(2027, 1, 1),
        createdAt: DateTime(2026, 12, 1),
        coverImagePath: '/local/covers/cover.png',
        soundPath: '/local/sounds/alert.mp3',
      );
      final source = CountdownExchange.encodeForExport(<CountdownEvent>[event]);

      final preview = CountdownExchange.inspect(source, existing: const []);

      expect(preview.canImport, isTrue);
      expect(preview.events.single.coverImagePath, event.coverImagePath);
      expect(
        preview.warnings.map((issue) => issue.message).join('\n'),
        contains('纯 JSON 导入会原样保留这些路径'),
      );
    });
  });
}

CountdownEvent _event({
  required String id,
  required String title,
  required DateTime targetAt,
  bool allDay = true,
  RepeatRule repeatRule = RepeatRule.none,
  bool isPinned = false,
}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: targetAt,
    allDay: allDay,
    repeatRule: repeatRule,
    isPinned: isPinned,
    createdAt: DateTime(2026, 1, 1),
  );
}
