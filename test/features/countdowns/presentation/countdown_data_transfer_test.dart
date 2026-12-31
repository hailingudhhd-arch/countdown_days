import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_data_transfer_dialogs.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('import preview confirms merge and replace modes', (
    tester,
  ) async {
    final incoming = <CountdownEvent>[
      _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1)),
      _event(id: 'b', title: '旅行', targetAt: DateTime(2027, 5, 1)),
    ];
    final preview = CountdownExchange.inspect(
      CountdownExchange.encodeForExport(incoming),
      existing: <CountdownEvent>[
        _event(id: 'a', title: '原有事件', targetAt: DateTime(2027, 1, 1)),
      ],
    );
    CountdownImportMode? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('open-preview'),
                onPressed: () async {
                  result = await showDialog<CountdownImportMode>(
                    context: context,
                    builder: (_) => CountdownImportPreviewDialog(
                      fileName: 'backup.json',
                      preview: preview,
                    ),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-preview')));
    await tester.pumpAndSettle();

    expect(find.text('导入预览'), findsOneWidget);
    expect(find.text('backup.json'), findsOneWidget);
    expect(find.text('SHA-256 摘要已验证'), findsOneWidget);
    expect(find.textContaining('确认合并 1 条'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('import-mode-replace')));
    await tester.pump();
    expect(find.textContaining('确认替换为 2 条'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('confirm-import-button')));
    await tester.pumpAndSettle();

    expect(result, CountdownImportMode.replace);
  });

  testWidgets('invalid import preview disables confirmation', (tester) async {
    final preview = CountdownExchange.inspect(
      '{broken',
      existing: const <CountdownEvent>[],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownImportPreviewDialog(
            fileName: 'broken.json',
            preview: preview,
          ),
        ),
      ),
    );

    expect(find.text('校验未通过'), findsOneWidget);
    expect(find.textContaining('不是有效的 JSON'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('confirm-import-button')),
    );
    expect(button.onPressed, isNull);
  });

  testWidgets('export dialog filters events and passes signed JSON to saver', (
    tester,
  ) async {
    final events = <CountdownEvent>[
      _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1)),
      _event(
        id: 'b',
        title: '置顶周会',
        targetAt: DateTime(2027, 1, 4),
        repeatRule: RepeatRule.weekly,
        isPinned: true,
      ),
      _event(id: 'c', title: '旅行', targetAt: DateTime(2027, 5, 1)),
    ];
    final controller = CountdownController(
      repository: MemoryCountdownRepository(initialEvents: events),
    );
    await controller.initialize();
    String? savedName;
    String? savedContent;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('open-export'),
                onPressed: () {
                  showDialog<CountdownExportSuccess>(
                    context: context,
                    builder: (_) => CountdownExportDialog(
                      controller: controller,
                      clock: () => DateTime(2026, 12, 26, 21, 5, 9),
                      saver:
                          ({required suggestedName, required content}) async {
                            savedName = suggestedName;
                            savedContent = content;
                            return '/tmp/$suggestedName';
                          },
                    ),
                  );
                },
                child: const Text('导出'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-export')));
    await tester.pumpAndSettle();
    expect(find.text('将导出 3 / 共 3 条事件'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('export-category-pinned')));
    await tester.pump();
    expect(find.text('将导出 1 / 共 3 条事件'), findsOneWidget);
    expect(
      find.text('建议文件名：countdown-days-export-20261226-210509.json'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('export-json-button')));
    await tester.pumpAndSettle();

    expect(savedName, 'countdown-days-export-20261226-210509.json');
    final decoded = CountdownStoreCodec.decode(savedContent!);
    expect(decoded.integrityVerified, isTrue);
    expect(decoded.events.map((event) => event.id), <String>['b']);
  });

  testWidgets('mobile content URI export shows a friendly destination', (
    tester,
  ) async {
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[
          _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1)),
        ],
      ),
    );
    await controller.initialize();
    const deviceUri =
        'content://com.android.providers.downloads.documents/document/42';

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('open-export'),
                onPressed: () {
                  showCountdownExportFlow(
                    context,
                    controller,
                    clock: () => DateTime(2026, 12, 26, 21, 5, 9),
                    saver: ({required suggestedName, required content}) async {
                      return deviceUri;
                    },
                  );
                },
                child: const Text('导出'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-export')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('export-json-button')));
    await tester.pumpAndSettle();

    expect(find.text('导出成功'), findsOneWidget);
    expect(find.textContaining('系统文件选择器所选位置'), findsOneWidget);
    expect(find.textContaining(deviceUri), findsNothing);
  });

  testWidgets('import preview marks duplicate events in the file', (
    tester,
  ) async {
    final existing = <CountdownEvent>[
      _event(id: 'old', title: '原有事件', targetAt: DateTime(2027, 1, 1)),
    ];
    final incoming = <CountdownEvent>[
      existing.single,
      _event(id: 'unique', title: '新事件', targetAt: DateTime(2027, 6, 1)),
      _event(
        id: 'duplicate-in-file',
        title: '新事件',
        targetAt: DateTime(2027, 6, 1),
      ),
    ];
    final preview = CountdownExchange.inspect(
      CountdownExchange.encodeForExport(incoming),
      existing: existing,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownImportPreviewDialog(
            fileName: 'duplicates.json',
            preview: preview,
          ),
        ),
      ),
    );

    expect(find.text('与现有重复 1'), findsOneWidget);
    expect(find.text('文件内重复 1'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('duplicate-existing-old')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('duplicate-in-file-duplicate-in-file')),
      findsOneWidget,
    );
    expect(find.text('现有重复'), findsOneWidget);
    expect(find.text('文件内重复'), findsOneWidget);
  });

  testWidgets('empty import cannot replace existing events', (tester) async {
    final existing = <CountdownEvent>[
      _event(id: 'old', title: '原有事件', targetAt: DateTime(2027, 1, 1)),
    ];
    final preview = CountdownExchange.inspect(
      CountdownExchange.encodeForExport(const <CountdownEvent>[]),
      existing: existing,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownImportPreviewDialog(
            fileName: 'empty.json',
            preview: preview,
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('import-mode-replace')));
    await tester.pump();
    expect(find.text('确认替换为 0 条'), findsOneWidget);
    expect(find.text('文件为空，已阻止覆盖现有的 1 条事件。'), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey('confirm-import-button')),
    );
    expect(button.onPressed, isNull);
  });

  group('import file decoding', () {
    test('rejects empty, oversized, and invalid UTF-8 input', () {
      expect(
        () => decodeCountdownImportBytes(name: 'empty.json', bytes: const []),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            countdownImportEmptyErrorMessage,
          ),
        ),
      );
      expect(
        () => decodeCountdownImportBytes(
          name: 'large.json',
          bytes: utf8.encode('12345'),
          maximumBytes: 4,
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            countdownImportSizeErrorMessage,
          ),
        ),
      );
      expect(
        () => decodeCountdownImportBytes(
          name: 'binary.json',
          bytes: const <int>[0xC3, 0x28],
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            countdownImportEncodingErrorMessage,
          ),
        ),
      );
    });

    test('decodes UTF-8 with BOM into an importable file', () {
      final encoded = utf8.encode(
        '\uFEFF${CountdownExchange.encodeForExport(<CountdownEvent>[_event(id: 'bom', title: '带 BOM', targetAt: DateTime(2027, 1, 1))])}',
      );

      final file = decodeCountdownImportBytes(name: 'bom.json', bytes: encoded);
      final preview = CountdownExchange.inspect(
        file.content,
        existing: const <CountdownEvent>[],
      );

      expect(file.name, 'bom.json');
      expect(preview.canImport, isTrue);
      expect(preview.integrityVerified, isTrue);
      expect(preview.events.single.id, 'bom');
    });
  });

  group('atomic export writing', () {
    late Directory temporaryRoot;

    setUp(() async {
      temporaryRoot = await Directory.systemTemp.createTemp(
        'countdown_export_write_test_',
      );
    });

    tearDown(() async {
      if (await temporaryRoot.exists()) {
        await temporaryRoot.delete(recursive: true);
      }
    });

    test(
      'writes a new file and atomically overwrites an existing one',
      () async {
        final target = File(
          '${temporaryRoot.path}${Platform.pathSeparator}export.json',
        );
        final first = CountdownExchange.encodeForExport(<CountdownEvent>[
          _event(id: 'first', title: '第一版', targetAt: DateTime(2027, 1, 1)),
        ]);
        final second = CountdownExchange.encodeForExport(<CountdownEvent>[
          _event(id: 'second', title: '第二版', targetAt: DateTime(2027, 2, 1)),
        ]);

        await writeCountdownExportFile(target, first);
        expect(await target.readAsString(), first);

        await File('${target.path}.bak').writeAsString('stale backup');
        await writeCountdownExportFile(target, second);

        expect(await target.readAsString(), second);
        expect(
          CountdownStoreCodec.decode(await target.readAsString())
              .events
              .single
              .id,
          'second',
        );
        expect(await File('${target.path}.tmp').exists(), isFalse);
        expect(await File('${target.path}.bak').exists(), isFalse);
      },
    );

    test(
      'export write verifies read-back and restores the previous file',
      () async {
        final target = File(
          '${temporaryRoot.path}${Platform.pathSeparator}export-verify.json',
        );
        await target.writeAsString('old content');

        await expectLater(
          writeCountdownExportBytes(
            target,
            utf8.encode('new content'),
            afterTargetReplaced: (file) async {
              await file.writeAsString('corrupted');
            },
          ),
          throwsA(
            isA<FileSystemException>().having(
              (error) => error.message,
              'message',
              contains('写入回读校验失败'),
            ),
          ),
        );

        expect(await target.readAsString(), 'old content');
        expect(await File('${target.path}.bak').exists(), isFalse);
        expect(await File('${target.path}.tmp').exists(), isFalse);

        final fresh = File(
          '${temporaryRoot.path}${Platform.pathSeparator}export-fresh.json',
        );
        await expectLater(
          writeCountdownExportBytes(
            fresh,
            utf8.encode('fresh content'),
            afterTargetReplaced: (file) async {
              await file.writeAsString('corrupted');
            },
          ),
          throwsA(isA<FileSystemException>()),
        );
        expect(await fresh.exists(), isFalse);
      },
    );

    test(
      'failed overwrite cleans its temporary file and keeps old data',
      () async {
        final target = File(
          '${temporaryRoot.path}${Platform.pathSeparator}export.json',
        );
        await target.writeAsString('old content');
        final blocker = Directory('${target.path}.bak');
        await blocker.create(recursive: true);
        await File('${blocker.path}${Platform.pathSeparator}keep.txt')
            .writeAsString('keep');

        await expectLater(
          writeCountdownExportFile(target, 'new content'),
          throwsA(isA<FileSystemException>()),
        );

        expect(await target.readAsString(), 'old content');
        expect(await File('${target.path}.tmp').exists(), isFalse);
        expect(await blocker.exists(), isTrue);
      },
    );
  });

  testWidgets('import flow waits for explicit confirmation before writing', (
    tester,
  ) async {
    final existing = _event(
      id: 'old',
      title: '原有事件',
      targetAt: DateTime(2027, 1, 1),
    );
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[existing],
    );
    final controller = CountdownController(repository: repository);
    await controller.initialize();
    final incoming = <CountdownEvent>[
      existing,
      _event(id: 'new', title: '新事件', targetAt: DateTime(2027, 6, 1)),
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-import'),
                onPressed: () {
                  showCountdownImportFlow(
                    context,
                    controller,
                    picker: () async => CountdownImportFile(
                      name: 'remote.json',
                      content: CountdownExchange.encodeForExport(incoming),
                    ),
                  );
                },
                child: const Text('导入'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-import')));
    await tester.pumpAndSettle();
    expect(find.text('导入预览'), findsOneWidget);
    expect(controller.events, <CountdownEvent>[existing]);
    expect(repository.backupSnapshots, isEmpty);

    await tester.tap(find.byKey(const ValueKey('cancel-import-button')));
    await tester.pumpAndSettle();
    expect(controller.events, <CountdownEvent>[existing]);
    expect(repository.backupSnapshots, isEmpty);

    await tester.tap(find.byKey(const ValueKey('start-import')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('confirm-import-button')));
    await tester.pumpAndSettle();

    expect(find.text('导入完成'), findsOneWidget);
    expect(controller.events, hasLength(2));
    expect(repository.backupSnapshots, hasLength(1));
    expect(repository.backupSnapshots.single, <CountdownEvent>[existing]);

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('full backup preview shows resources, integrity and counts', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final existing = _event(
      id: 'old',
      title: '原有事件',
      targetAt: DateTime(2027, 1, 1),
    );
    final incoming = <CountdownEvent>[
      existing,
      _event(
        id: 'new',
        title: '带资源的新事件',
        targetAt: DateTime(2027, 6, 1),
        coverImagePath: 'assets/covers/photo.png',
        soundPath: 'assets/audio/sound.mp3',
      ),
    ];
    final service = FullBackupService(
      directoryProvider: () async => Directory.systemTemp,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
    );
    final bytes = _buildFullBackupBytes(
      events: incoming,
      coverFiles: <String, List<int>>{
        'assets/covers/photo.png': <int>[1, 2, 3, 4],
      },
      audioFiles: <String, List<int>>{
        'assets/audio/sound.mp3': <int>[5, 6, 7],
      },
    );
    final inspection = service.inspectBackup(
      bytes,
      existing: <CountdownEvent>[existing],
    );
    CountdownImportMode? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('open-full-preview'),
                onPressed: () async {
                  result = await showDialog<CountdownImportMode>(
                    context: context,
                    builder: (_) => CountdownFullBackupImportPreviewDialog(
                      fileName: 'backup.cdbak',
                      inspection: inspection,
                    ),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-full-preview')));
    await tester.pumpAndSettle();

    expect(find.text('完整备份导入预览'), findsOneWidget);
    expect(find.text('backup.cdbak'), findsOneWidget);
    expect(find.text('完整备份 formatVersion 1'), findsOneWidget);
    expect(find.text('事件、封面、音频 SHA-256 已验证'), findsOneWidget);
    expect(find.text('封面资源 1'), findsOneWidget);
    expect(find.text('音频资源 1'), findsOneWidget);
    expect(find.text('确认合并 1 条'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('full-backup-import-mode-replace')),
      findsOneWidget,
    );

    final replaceTile = find.byKey(
      const ValueKey('full-backup-import-mode-replace'),
    );
    await tester.ensureVisible(replaceTile);
    await tester.tap(replaceTile);
    await tester.pump();
    expect(find.text('确认替换为 2 条'), findsOneWidget);

    final confirm = find.byKey(
      const ValueKey('confirm-full-backup-import-button'),
    );
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(result, CountdownImportMode.replace);
  });

  testWidgets('full backup preview disables merge when every event exists', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final existing = _event(
      id: 'old',
      title: '原有事件',
      targetAt: DateTime(2027, 1, 1),
    );
    final service = FullBackupService(
      directoryProvider: () async => Directory.systemTemp,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
    );
    final inspection = service.inspectBackup(
      _buildFullBackupBytes(events: <CountdownEvent>[existing]),
      existing: <CountdownEvent>[existing],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: CountdownFullBackupImportPreviewDialog(
            fileName: 'duplicates.cdbak',
            inspection: inspection,
          ),
        ),
      ),
    );

    expect(find.text('备份包中没有可新增的事件，无需合并。'), findsOneWidget);
    final mergeButton = tester.widget<FilledButton>(
      find.byKey(const ValueKey('confirm-full-backup-import-button')),
    );
    expect(mergeButton.onPressed, isNull);
  });

  testWidgets('full backup export flow saves bytes and reports summary', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final service = _MemoryRecoveryFullBackupService(
      directoryProvider: () async => Directory.systemTemp,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 27, 10, 30),
    );
    final event = _event(id: 'a', title: '生日', targetAt: DateTime(2027, 1, 1));
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[event],
      ),
      fullBackupService: service,
    );
    await controller.initialize();
    String? savedName;
    Uint8List? savedBytes;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-full-export'),
                onPressed: () {
                  showCountdownFullBackupExportFlow(
                    context,
                    controller,
                    saver: ({required suggestedName, required bytes}) async {
                      savedName = suggestedName;
                      savedBytes = bytes;
                      return '/exports/$suggestedName';
                    },
                  );
                },
                child: const Text('导出'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-full-export')));
    await _pumpUntilFound(tester, find.text('完整备份导出成功'));

    expect(savedName, 'countdown-days-full-backup-20261227-103000.cdbak');
    expect(savedBytes, isNotNull);
    expect(savedBytes!.take(2), <int>[0x50, 0x4B]);
    expect(find.text('完整备份导出成功'), findsOneWidget);
    expect(
      find.textContaining(
        '已导出 1 条事件、宠物存档、应用设置与 Liquid Glass 配置、0 个封面、0 个自定义音频',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        '/exports/countdown-days-full-backup-20261227-103000.cdbak',
      ),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('full backup import flow waits for confirmation and restores', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final root = Directory.systemTemp.createTempSync(
      'countdown_full_backup_ui_',
    );
    addTearDown(() {
      if (root.existsSync()) {
        root.deleteSync(recursive: true);
      }
    });
    final service = _MemoryRecoveryFullBackupService(
      directoryProvider: () async => root,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
      clock: () => DateTime(2026, 12, 27, 10, 30),
    );
    final existing = _event(
      id: 'old',
      title: '原有事件',
      targetAt: DateTime(2027, 1, 1),
    );
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[existing],
    );
    final controller = CountdownController(
      repository: repository,
      fullBackupService: service,
    );
    await controller.initialize();
    final bytes = _buildFullBackupBytes(
      events: <CountdownEvent>[
        existing,
        _event(id: 'new', title: '新事件', targetAt: DateTime(2027, 6, 1)),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-full-import'),
                onPressed: () {
                  showCountdownFullBackupImportFlow(
                    context,
                    controller,
                    picker: () async => CountdownFullBackupFile(
                      name: 'remote.cdbak',
                      bytes: bytes,
                    ),
                  );
                },
                child: const Text('导入'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-full-import')));
    await tester.pumpAndSettle();
    expect(find.text('完整备份导入预览'), findsOneWidget);
    expect(controller.events, <CountdownEvent>[existing]);
    expect(repository.backupSnapshots, isEmpty);

    await tester.tap(
      find.byKey(const ValueKey('cancel-full-backup-import-button')),
    );
    await tester.pumpAndSettle();
    expect(controller.events, <CountdownEvent>[existing]);
    expect(repository.backupSnapshots, isEmpty);

    await tester.tap(find.byKey(const ValueKey('start-full-import')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(
      const ValueKey('confirm-full-backup-import-button'),
    );
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await _pumpUntilFound(tester, find.text('完整备份导入完成'));

    expect(controller.events, hasLength(2));
    expect(
      controller.events.map((event) => event.id),
      containsAll(<String>['old', 'new']),
    );
    expect(repository.backupSnapshots, hasLength(1));
    expect(find.textContaining('已合并导入 1 条事件，跳过 1 条重复事件。'), findsOneWidget);
    expect(find.textContaining('已恢复封面 0 个、音频 0 个。'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('tampered full backup is rejected before any write', (
    tester,
  ) async {
    final service = _MemoryRecoveryFullBackupService(
      directoryProvider: () async => Directory.systemTemp,
      coverImageStore: MemoryCoverImageStore(),
      audioFileStore: MemoryAudioFileStore(),
    );
    final existing = _event(
      id: 'old',
      title: '原有事件',
      targetAt: DateTime(2027, 1, 1),
    );
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[existing],
    );
    final controller = CountdownController(
      repository: repository,
      fullBackupService: service,
    );
    await controller.initialize();
    final bytes = _buildFullBackupBytes(
      events: <CountdownEvent>[
        _event(id: 'new', title: '新事件', targetAt: DateTime(2027, 6, 1)),
      ],
      tamperEventDigest: true,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-tampered-import'),
                onPressed: () {
                  showCountdownFullBackupImportFlow(
                    context,
                    controller,
                    picker: () async => CountdownFullBackupFile(
                      name: 'tampered.cdbak',
                      bytes: bytes,
                    ),
                  );
                },
                child: const Text('导入'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-tampered-import')));
    await tester.pumpAndSettle();

    expect(find.text('完整备份校验未通过'), findsOneWidget);
    expect(find.textContaining('SHA-256'), findsOneWidget);
    expect(controller.events, <CountdownEvent>[existing]);
    expect(repository.backupSnapshots, isEmpty);

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets(
    'full backup v2 preview reports manifest modules and replace semantics',
    (tester) async {
      await _setTallTestSurface(tester);
      final root = Directory.systemTemp.createTempSync('countdown_v2_ui_');
      addTearDown(() {
        if (root.existsSync()) {
          root.deleteSync(recursive: true);
        }
      });
      final workspace = Directory(
        '${root.path}${Platform.pathSeparator}countdown_days',
      )..createSync(recursive: true);
      final backgrounds = Directory(
        '${workspace.path}${Platform.pathSeparator}backgrounds',
      )..createSync(recursive: true);
      final background = File(
        '${backgrounds.path}${Platform.pathSeparator}custom-background.jpg',
      )..writeAsBytesSync(const <int>[0xFF, 0xD8, 0xFF, 0xE0]);
      File(
        '${workspace.path}${Platform.pathSeparator}$fullBackupSettingsFileName',
      ).writeAsStringSync(
        jsonEncode(<String, Object>{
          'schemaVersion': 2,
          'themeMode': 'dark',
          'backgroundPath': background.path,
        }),
      );
      final service = FullBackupService(
        directoryProvider: () async => root,
        coverImageStore: MemoryCoverImageStore(),
        audioFileStore: MemoryAudioFileStore(),
        clock: () => DateTime(2026, 12, 29, 10),
      );
      final inspection = (await tester.runAsync(() async {
        final bytes = (await service.exportBackup(<CountdownEvent>[
          _event(id: 'new', title: '新事件', targetAt: DateTime(2027, 6, 1)),
        ])).bytes;
        return service.inspectBackup(bytes, existing: const <CountdownEvent>[]);
      }))!;
      CountdownImportMode? result;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  key: const ValueKey('open-v2-preview'),
                  onPressed: () async {
                    result = await showDialog<CountdownImportMode>(
                      context: context,
                      builder: (_) => CountdownFullBackupImportPreviewDialog(
                        fileName: 'v2.cdbak',
                        inspection: inspection,
                      ),
                    );
                  },
                  child: const Text('打开'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('open-v2-preview')));
      await tester.pumpAndSettle();

      expect(find.text('完整备份 formatVersion 2'), findsOneWidget);
      expect(find.text('Manifest 已校验全部数据与资源'), findsOneWidget);
      expect(find.textContaining('宠物存档 '), findsOneWidget);
      expect(find.text('设置/玻璃配置 已包含'), findsOneWidget);
      expect(find.text('背景图片 已包含'), findsOneWidget);

      final replaceTile = find.byKey(
        const ValueKey('full-backup-import-mode-replace'),
      );
      await tester.ensureVisible(replaceTile);
      await tester.tap(replaceTile);
      await tester.pump();
      expect(
        find.textContaining('同时恢复宠物存档、应用设置、Liquid Glass 配置、背景图片'),
        findsOneWidget,
      );
      final confirm = find.byKey(
        const ValueKey('confirm-full-backup-import-button'),
      );
      await tester.ensureVisible(confirm);
      await tester.tap(confirm);
      await tester.pumpAndSettle();
      expect(result, CountdownImportMode.replace);
    },
  );

  group('full backup file decoding', () {
    test('rejects empty and oversized input and copies bytes', () {
      expect(
        () => decodeCountdownFullBackupBytes(
          name: 'empty.cdbak',
          bytes: const <int>[],
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            countdownFullBackupEmptyErrorMessage,
          ),
        ),
      );
      expect(
        () => decodeCountdownFullBackupBytes(
          name: 'large.cdbak',
          bytes: const <int>[1, 2, 3, 4, 5],
          maximumBytes: 4,
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            countdownFullBackupSizeErrorMessage,
          ),
        ),
      );
      final source = <int>[1, 2, 3];
      final decoded = decodeCountdownFullBackupBytes(
        name: 'ok.cdbak',
        bytes: source,
      );
      source[0] = 9;
      expect(decoded.name, 'ok.cdbak');
      expect(decoded.bytes, <int>[1, 2, 3]);
    });
  });
}

class _MemoryRecoveryFullBackupService extends FullBackupService {
  _MemoryRecoveryFullBackupService({
    required super.directoryProvider,
    required super.coverImageStore,
    required super.audioFileStore,
    super.clock,
  });

  @override
  Future<FullBackupRecoveryResult> recoverInterruptedImport({
    required CountdownRepository repository,
  }) async {
    return const FullBackupRecoveryResult();
  }
}

Future<void> _setTallTestSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 60; attempt++) {
    await tester.pump(const Duration(milliseconds: 20));
    if (finder.evaluate().isNotEmpty) {
      await tester.pumpAndSettle();
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
  }
  fail('Timed out waiting for $finder');
}

Uint8List _buildFullBackupBytes({
  required List<CountdownEvent> events,
  Map<String, List<int>> coverFiles = const <String, List<int>>{},
  Map<String, List<int>> audioFiles = const <String, List<int>>{},
  bool tamperEventDigest = false,
}) {
  String digest(List<int> bytes) => sha256.convert(bytes).toString();
  final countdownBytes = utf8.encode(CountdownStoreCodec.encode(events));
  final sortedCovers = coverFiles.keys.toList()..sort();
  final sortedAudio = audioFiles.keys.toList()..sort();
  final manifest = <String, Object>{
    'format': fullBackupFormat,
    'formatVersion': legacyFullBackupFormatVersion,
    'appName': fullBackupAppName,
    'createdAt': DateTime.utc(2026, 12, 27, 2, 30).toIso8601String(),
    'eventCount': events.length,
    'coverCount': sortedCovers.length,
    'audioCount': sortedAudio.length,
  };
  final checksums = <String, Object>{
    'algorithm': 'sha256',
    'eventData': <String, Object>{
      'path': 'countdowns.json',
      'digest': tamperEventDigest ? '0' * 64 : digest(countdownBytes),
    },
    'covers': sortedCovers
        .map(
          (path) => <String, Object>{
            'path': path,
            'digest': digest(coverFiles[path]!),
          },
        )
        .toList(growable: false),
    'audio': sortedAudio
        .map(
          (path) => <String, Object>{
            'path': path,
            'digest': digest(audioFiles[path]!),
          },
        )
        .toList(growable: false),
  };
  final archive = Archive();
  archive.add(
    ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode(manifest))),
  );
  archive.add(ArchiveFile.bytes('countdowns.json', countdownBytes));
  archive.add(
    ArchiveFile.bytes('checksums.json', utf8.encode(jsonEncode(checksums))),
  );
  for (final path in sortedCovers) {
    archive.add(ArchiveFile.bytes(path, coverFiles[path]!));
  }
  for (final path in sortedAudio) {
    archive.add(ArchiveFile.bytes(path, audioFiles[path]!));
  }
  return Uint8List.fromList(ZipEncoder().encodeBytes(archive));
}

CountdownEvent _event({
  required String id,
  required String title,
  required DateTime targetAt,
  RepeatRule repeatRule = RepeatRule.none,
  bool isPinned = false,
  String? coverImagePath,
  String? soundPath,
}) {
  final base = CountdownEvent(
    id: id,
    title: title,
    targetAt: targetAt,
    repeatRule: repeatRule,
    isPinned: isPinned,
    createdAt: DateTime(2026, 1, 1),
  );
  if (coverImagePath == null && soundPath == null) {
    return base;
  }
  return base.copyWith(coverImagePath: coverImagePath, soundPath: soundPath);
}
