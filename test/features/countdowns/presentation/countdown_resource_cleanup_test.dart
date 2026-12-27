import 'dart:io';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_data_transfer_dialogs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('orphan cleanup preview shows counts, bytes and files', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final scan = OrphanResourceScanResult(
      scannedFileCount: 7,
      ignoredFileCount: 2,
      orphans: <OrphanResource>[
        _orphan('orphan_a.png', OrphanResourceKind.cover, 5),
        _orphan('orphan_b.jpg', OrphanResourceKind.cover, 7),
        _orphan('clip.mp3', OrphanResourceKind.audio, 6),
      ],
    );
    bool? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('open-orphan-preview'),
                onPressed: () async {
                  result = await showDialog<bool>(
                    context: context,
                    builder: (_) =>
                        CountdownOrphanCleanupPreviewDialog(scan: scan),
                  );
                },
                child: const Text('打开'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('open-orphan-preview')));
    await tester.pumpAndSettle();

    expect(find.text('无用资源清理预览'), findsOneWidget);
    expect(find.text('共 3 个无引用文件'), findsOneWidget);
    expect(find.text('可释放 18 B'), findsWidgets);
    expect(find.text('已扫描 7 个受管文件'), findsOneWidget);
    expect(find.text('无引用封面 2'), findsOneWidget);
    expect(find.text('无引用音频 1'), findsOneWidget);
    expect(find.text('covers/orphan_a.png'), findsOneWidget);
    expect(find.text('sounds/clip.mp3'), findsWidgets);
    expect(find.textContaining('已忽略 2 个非受管文件'), findsOneWidget);
    expect(find.text('确认删除 3 个文件'), findsOneWidget);

    final cancel = find.byKey(const ValueKey('cancel-orphan-cleanup-button'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(result, isFalse);

    await tester.tap(find.byKey(const ValueKey('open-orphan-preview')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('confirm-orphan-cleanup-button'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('orphan cleanup flow reports when nothing is unreferenced', (
    tester,
  ) async {
    var cleanupCalls = 0;
    final service = _FakeOrphanService(
      scanHandler: (events) async => OrphanResourceScanResult(
        orphans: const <OrphanResource>[],
        scannedFileCount: 4,
        ignoredFileCount: 1,
      ),
      cleanupHandler: ({required events, required orphans}) async {
        cleanupCalls += 1;
        return OrphanResourceCleanupResult(
          deleted: const <OrphanResource>[],
          skipped: const <OrphanResource>[],
          failures: const <OrphanResourceCleanupFailure>[],
        );
      },
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(),
      fullBackupService: service,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-orphan-scan'),
                onPressed: () {
                  showCountdownOrphanResourceCleanupFlow(context, controller);
                },
                child: const Text('扫描'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-orphan-scan')));
    await tester.pumpAndSettle();

    expect(find.text('没有发现无用资源'), findsOneWidget);
    expect(find.textContaining('已扫描 4 个受管封面和音频文件，全部正在被事件引用。'), findsOneWidget);
    expect(find.textContaining('已忽略 1 个非受管文件'), findsOneWidget);
    expect(cleanupCalls, 0);

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('orphan cleanup requires confirmation before deleting', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final orphans = <OrphanResource>[
      _orphan('orphan_a.png', OrphanResourceKind.cover, 5),
      _orphan('clip.mp3', OrphanResourceKind.audio, 20),
    ];
    final cleanupRequests = <List<OrphanResource>>[];
    final service = _FakeOrphanService(
      scanHandler: (events) async => OrphanResourceScanResult(
        orphans: orphans,
        scannedFileCount: 5,
        ignoredFileCount: 0,
      ),
      cleanupHandler: ({required events, required orphans}) async {
        cleanupRequests.add(List<OrphanResource>.of(orphans));
        return OrphanResourceCleanupResult(
          deleted: orphans,
          skipped: const <OrphanResource>[],
          failures: const <OrphanResourceCleanupFailure>[],
        );
      },
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(),
      fullBackupService: service,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-orphan-cleanup'),
                onPressed: () {
                  showCountdownOrphanResourceCleanupFlow(context, controller);
                },
                child: const Text('扫描'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-orphan-cleanup')));
    await tester.pumpAndSettle();
    expect(find.text('无用资源清理预览'), findsOneWidget);
    expect(cleanupRequests, isEmpty);

    final cancel = find.byKey(const ValueKey('cancel-orphan-cleanup-button'));
    await tester.ensureVisible(cancel);
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(cleanupRequests, isEmpty);
    expect(find.text('无用资源清理完成'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('start-orphan-cleanup')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('confirm-orphan-cleanup-button'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(cleanupRequests, hasLength(1));
    expect(cleanupRequests.single, orphans);
    expect(find.text('无用资源清理完成'), findsOneWidget);
    expect(find.textContaining('已删除 2 个无用文件，释放 25 B。'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('orphan cleanup reports skipped files and per-file failures', (
    tester,
  ) async {
    await _setTallTestSurface(tester);
    final cover = _orphan('orphan_a.png', OrphanResourceKind.cover, 5);
    final audio = _orphan('broken.mp3', OrphanResourceKind.audio, 9);
    final service = _FakeOrphanService(
      scanHandler: (events) async => OrphanResourceScanResult(
        orphans: <OrphanResource>[cover, audio],
        scannedFileCount: 2,
        ignoredFileCount: 0,
      ),
      cleanupHandler: ({required events, required orphans}) async {
        return OrphanResourceCleanupResult(
          deleted: <OrphanResource>[cover],
          skipped: const <OrphanResource>[],
          failures: <OrphanResourceCleanupFailure>[
            OrphanResourceCleanupFailure(
              resource: audio,
              message: 'simulated delete failure',
            ),
          ],
        );
      },
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(),
      fullBackupService: service,
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-orphan-partial'),
                onPressed: () {
                  showCountdownOrphanResourceCleanupFlow(context, controller);
                },
                child: const Text('扫描'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-orphan-partial')));
    await tester.pumpAndSettle();
    final confirm = find.byKey(const ValueKey('confirm-orphan-cleanup-button'));
    await tester.ensureVisible(confirm);
    await tester.tap(confirm);
    await tester.pumpAndSettle();

    expect(find.text('部分无用资源清理失败'), findsOneWidget);
    expect(find.textContaining('已删除 1 个无用文件，释放 5 B。'), findsOneWidget);
    expect(find.textContaining('删除失败 1 个：'), findsOneWidget);
    expect(find.textContaining('sounds/broken.mp3'), findsOneWidget);
    expect(find.textContaining('simulated delete failure'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });

  testWidgets('orphan cleanup is unavailable without full backup service', (
    tester,
  ) async {
    final controller = CountdownController(
      repository: MemoryCountdownRepository(),
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                key: const ValueKey('start-unavailable-cleanup'),
                onPressed: () {
                  showCountdownOrphanResourceCleanupFlow(context, controller);
                },
                child: const Text('扫描'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.byKey(const ValueKey('start-unavailable-cleanup')));
    await tester.pumpAndSettle();

    expect(find.text('资源清理不可用'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('data-transfer-result-ok')));
    await tester.pumpAndSettle();
  });
}

class _FakeOrphanService extends FullBackupService {
  _FakeOrphanService({required this.scanHandler, required this.cleanupHandler})
    : super(
        directoryProvider: () async => Directory.systemTemp,
        coverImageStore: MemoryCoverImageStore(),
        audioFileStore: MemoryAudioFileStore(),
      );

  final Future<OrphanResourceScanResult> Function(List<CountdownEvent> events)
  scanHandler;
  final Future<OrphanResourceCleanupResult> Function({
    required List<CountdownEvent> events,
    required List<OrphanResource> orphans,
  })
  cleanupHandler;

  @override
  Future<FullBackupRecoveryResult> recoverInterruptedImport({
    required CountdownRepository repository,
  }) async {
    return const FullBackupRecoveryResult();
  }

  @override
  Future<OrphanResourceScanResult> scanOrphanResources(
    List<CountdownEvent> events,
  ) {
    return scanHandler(events);
  }

  @override
  Future<OrphanResourceCleanupResult> cleanupOrphanResources({
    required List<CountdownEvent> events,
    required List<OrphanResource> orphans,
  }) {
    return cleanupHandler(events: events, orphans: orphans);
  }
}

OrphanResource _orphan(String fileName, OrphanResourceKind kind, int bytes) {
  final isCover = kind == OrphanResourceKind.cover;
  return OrphanResource(
    kind: kind,
    path: isCover ? '/managed/covers/$fileName' : '/managed/sounds/$fileName',
    fileName: fileName,
    byteSize: bytes,
    modifiedAt: DateTime.utc(2026, 12, 27, 1, 2, 3),
  );
}

Future<void> _setTallTestSurface(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1200, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}
