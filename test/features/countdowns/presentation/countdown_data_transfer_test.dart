import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_data_transfer_dialogs.dart';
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
}

CountdownEvent _event({
  required String id,
  required String title,
  required DateTime targetAt,
  RepeatRule repeatRule = RepeatRule.none,
  bool isPinned = false,
}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: targetAt,
    repeatRule: repeatRule,
    isPinned: isPinned,
    createdAt: DateTime(2026, 1, 1),
  );
}
