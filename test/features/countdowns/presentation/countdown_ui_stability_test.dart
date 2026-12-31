import 'dart:async';
import 'dart:typed_data';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_controls.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _GatedSettingsStore extends MemoryGlassSettingsStore {
  final Completer<void> firstPresetSaveGate = Completer<void>();
  int _presetSaveCalls = 0;

  @override
  Future<void> saveBackgroundPresetId(String? presetId) async {
    _presetSaveCalls += 1;
    if (_presetSaveCalls == 1) {
      await firstPresetSaveGate.future;
    }
    await super.saveBackgroundPresetId(presetId);
  }
}

class _CountingStartupService extends MemoryLaunchAtStartupService {
  int setCalls = 0;

  @override
  Future<void> setEnabled(bool enabled) async {
    setCalls += 1;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    await super.setEnabled(enabled);
  }
}

class _ControllableSettingsStore extends MemoryGlassSettingsStore {
  bool failPathSaves = false;
  bool failPresetSaves = false;
  int pathSaveCalls = 0;
  int presetSaveCalls = 0;

  @override
  Future<void> saveBackgroundPath(String? path) async {
    pathSaveCalls += 1;
    if (failPathSaves) {
      throw StateError('simulated background path persistence failure');
    }
    await super.saveBackgroundPath(path);
  }

  @override
  Future<void> saveBackgroundPresetId(String? presetId) async {
    presetSaveCalls += 1;
    if (failPresetSaves) {
      throw StateError('simulated background preset persistence failure');
    }
    await super.saveBackgroundPresetId(presetId);
  }
}

class _GatedCountdownRepository extends MemoryCountdownRepository {
  _GatedCountdownRepository({required super.initialEvents});

  final Completer<void> firstSaveStarted = Completer<void>();
  final Completer<void> firstSaveGate = Completer<void>();
  bool gateFirstSave = false;
  int saveCalls = 0;

  @override
  Future<void> save(List<CountdownEvent> events) async {
    saveCalls += 1;
    if (gateFirstSave && saveCalls == 1) {
      firstSaveStarted.complete();
      await firstSaveGate.future;
    }
    await super.save(events);
  }
}

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  testWidgets('rapid double taps open one editor and submit once', (
    tester,
  ) async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    await tester.pumpWidget(
      App(now: DateTime(2026, 8, 21), repository: repository),
    );
    await tester.pumpAndSettle();

    final createButton = find.byKey(const ValueKey('create-countdown'));
    final create = tester.widget<FloatingActionButton>(createButton);
    create.onPressed!();
    create.onPressed!();
    await tester.pumpAndSettle();
    expect(
      find.byType(CountdownEditorScreen, skipOffstage: false),
      findsOneWidget,
    );

    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '双击测试',
    );
    final saveButton = find.byKey(const ValueKey('save-countdown'));
    final save = tester.widget<TextButton>(saveButton);
    save.onPressed!();
    save.onPressed!();
    await tester.pumpAndSettle();

    expect(find.text('倒数日'), findsOneWidget);
    expect(
      find.byType(CountdownEditorScreen, skipOffstage: false),
      findsNothing,
    );
    expect(find.text('双击测试'), findsOneWidget);
    expect(await repository.load(), hasLength(1));

    final editTap = tester
        .widget<InkWell>(
          find
              .ancestor(of: find.text('双击测试'), matching: find.byType(InkWell))
              .first,
        )
        .onTap!;
    editTap();
    editTap();
    await tester.pumpAndSettle();
    expect(
      find.byType(CountdownEditorScreen, skipOffstage: false),
      findsOneWidget,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('rapid date-picker taps keep a single dialog open', (
    tester,
  ) async {
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();

    final dateButton = find.byKey(const ValueKey('pick-date'));
    await tester.ensureVisible(dateButton);
    await tester.pumpAndSettle();
    final dateTile = tester.widget<ListTile>(dateButton);
    dateTile.onTap!();
    dateTile.onTap!();
    await tester.pumpAndSettle();

    expect(find.byType(DatePickerDialog, skipOffstage: false), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'editing an imported far-future event opens the target date picker',
    (tester) async {
      final event = CountdownEvent(
        id: 'far-future',
        title: '远未来事件',
        targetAt: DateTime(2300, 1, 15),
        createdAt: DateTime(2026, 12, 1),
        allDay: true,
        emoji: '🚀',
        colorValue: 0xFF0061A4,
      );
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 12, 26, 10),
          repository: MemoryCountdownRepository(
            initialEvents: <CountdownEvent>[event],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('countdown-more-actions-far-future')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      final dateButton = find.byKey(const ValueKey('pick-date'));
      await tester.ensureVisible(dateButton);
      await tester.pumpAndSettle();
      tester.widget<ListTile>(dateButton).onTap!();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byType(DatePickerDialog, skipOffstage: false),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'editing an imported far-past event opens the start date picker',
    (tester) async {
      final event = CountdownEvent(
        id: 'far-past',
        title: '久远事件',
        targetAt: DateTime(1800, 5, 1),
        createdAt: DateTime(2026, 12, 1),
        allDay: true,
        emoji: '📜',
        colorValue: 0xFF0061A4,
      );
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 12, 26, 10),
          repository: MemoryCountdownRepository(
            initialEvents: <CountdownEvent>[event],
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('countdown-more-actions-far-past')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      final startButton = find.byKey(const ValueKey('pick-start-date'));
      await tester.ensureVisible(startButton);
      await tester.pumpAndSettle();
      tester.widget<ListTile>(startButton).onTap!();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        find.byType(DatePickerDialog, skipOffstage: false),
        findsOneWidget,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'double-tapping milestone save adds one milestone and keeps editor',
    (tester) async {
      final event = CountdownEvent(
        id: 'project',
        title: '项目上线',
        targetAt: DateTime(2027, 1, 15),
        createdAt: DateTime(2026, 12, 1),
        allDay: true,
        emoji: '🚀',
        colorValue: 0xFF0061A4,
      );
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[event],
      );
      await tester.pumpWidget(
        App(now: DateTime(2026, 12, 26, 10), repository: repository),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('countdown-more-actions-project')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('编辑'));
      await tester.pumpAndSettle();
      await tester.dragUntilVisible(
        find.byKey(const ValueKey('add-milestone')),
        find.byType(ListView),
        const Offset(0, -300),
      );
      await tester.tap(find.byKey(const ValueKey('add-milestone')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const ValueKey('milestone-label')),
        '发布复盘',
      );

      final saveMilestone = find.byKey(const ValueKey('milestone-save'));
      final saveMilestoneButton = tester.widget<FilledButton>(saveMilestone);
      saveMilestoneButton.onPressed!();
      saveMilestoneButton.onPressed!();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('milestone-label')), findsNothing);
      expect(find.byType(CountdownEditorScreen), findsOneWidget);
      expect(find.text('发布复盘'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'double-tapping delete confirm removes the event once and stays home',
    (tester) async {
      final event = CountdownEvent(
        id: 'delete-me',
        title: '待删除',
        targetAt: DateTime(2026, 9, 1),
        createdAt: DateTime(2026, 8, 1),
        allDay: true,
        emoji: '📅',
        colorValue: 0xFF0061A4,
      );
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[event],
      );
      await tester.pumpWidget(
        App(now: DateTime(2026, 8, 21), repository: repository),
      );
      await tester.pumpAndSettle();

      await tester.tap(
        find.byKey(const ValueKey('countdown-more-actions-delete-me')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('删除'));
      await tester.pumpAndSettle();
      expect(find.text('删除倒数日？'), findsOneWidget);

      final confirmDelete = find.widgetWithText(FilledButton, '删除');
      final deleteButton = tester.widget<FilledButton>(confirmDelete);
      deleteButton.onPressed!();
      deleteButton.onPressed!();
      await tester.pumpAndSettle();

      expect(find.text('倒数日'), findsOneWidget);
      expect(find.text('待删除'), findsNothing);
      expect(await repository.load(), isEmpty);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('double-toggling startup setting writes once', (tester) async {
    final service = _CountingStartupService();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        launchAtStartupService: service,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    final tile = tester.widget<LiquidGlassSwitchTile>(
      find.byKey(const ValueKey('launch-at-startup-switch')),
    );
    tile.onChanged!(true);
    tile.onChanged!(true);
    await tester.pumpAndSettle();

    expect(service.setCalls, 1);
    expect(await service.isEnabled(), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('background preset and photo selection stay ordered', (
    tester,
  ) async {
    final settingsStore = _GatedSettingsStore();
    final backgroundStore = MemoryAppBackgroundStore();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        backgroundStore: backgroundStore,
        coverPicker: () async => CoverImageSelection(
          bytes: Uint8List.fromList(<int>[137, 80, 78, 71]),
          extension: 'png',
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    final preset = find.byKey(const ValueKey('background-preset-aurora_waves'));
    await tester.ensureVisible(preset);
    await tester.pumpAndSettle();
    await tester.tap(preset);
    await tester.pump();

    final picker = find.byKey(const ValueKey('custom-background-picker'));
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pump();

    settingsStore.firstPresetSaveGate.complete();
    await tester.pumpAndSettle();

    expect(
      await settingsStore.loadBackgroundPath(),
      'memory://custom-background.png',
    );
    expect(await settingsStore.loadBackgroundPresetId(), isNull);
    expect(backgroundStore.images, isNotEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'failed background reset keeps both the photo and persisted path',
    (tester) async {
      final settingsStore = _ControllableSettingsStore();
      final backgroundStore = MemoryAppBackgroundStore();
      final existingPath = await backgroundStore.save(
        bytes: <int>[1, 2, 3],
        extension: 'png',
      );
      await settingsStore.saveBackgroundPath(existingPath);
      settingsStore.failPathSaves = true;

      await tester.pumpWidget(
        App(
          now: DateTime(2026, 8, 21),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: settingsStore,
          backgroundStore: backgroundStore,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();

      final reset = find.byKey(const ValueKey('reset-custom-background'));
      await tester.ensureVisible(reset);
      await tester.pumpAndSettle();
      await tester.tap(reset);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPath(), existingPath);
      expect(backgroundStore.images, contains(existingPath));
      expect(
        find.byKey(const ValueKey('reset-custom-background')),
        findsOneWidget,
        reason: 'a failed reset must not hide the active custom background in the sheet',
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('failed preset save keeps the current photo and persisted path', (
    tester,
  ) async {
    final settingsStore = _ControllableSettingsStore();
    final backgroundStore = MemoryAppBackgroundStore();
    final existingPath = await backgroundStore.save(
      bytes: <int>[1, 2, 3],
      extension: 'png',
    );
    await settingsStore.saveBackgroundPath(existingPath);
    settingsStore.failPresetSaves = true;

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        backgroundStore: backgroundStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    final preset = find.byKey(const ValueKey('background-preset-aurora_waves'));
    await tester.ensureVisible(preset);
    await tester.pumpAndSettle();
    await tester.tap(preset);
    await tester.pumpAndSettle();

    expect(await settingsStore.loadBackgroundPath(), existingPath);
    expect(await settingsStore.loadBackgroundPresetId(), isNull);
    expect(backgroundStore.images, contains(existingPath));
    expect(
      find.byKey(const ValueKey('reset-custom-background')),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('background queue recovers after picker error and cancellation', (
    tester,
  ) async {
    final settingsStore = _ControllableSettingsStore();
    final backgroundStore = MemoryAppBackgroundStore();
    final firstPick = Completer<CoverImageSelection?>();
    var pickCalls = 0;

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        backgroundStore: backgroundStore,
        coverPicker: () {
          pickCalls += 1;
          return switch (pickCalls) {
            1 => firstPick.future,
            2 => Future<CoverImageSelection?>.value(
              CoverImageSelection(
                bytes: Uint8List.fromList(<int>[2, 2, 2]),
                extension: 'png',
              ),
            ),
            3 => Future<CoverImageSelection?>.value(),
            _ => Future<CoverImageSelection?>.value(
              CoverImageSelection(
                bytes: Uint8List.fromList(<int>[4, 4, 4]),
                extension: 'png',
              ),
            ),
          };
        },
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('custom-background-picker'));
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pump();
    firstPick.completeError(StateError('simulated picker failure'));
    await tester.pumpAndSettle();

    expect(pickCalls, 1);
    expect(await settingsStore.loadBackgroundPath(), isNull);
    expect(find.byKey(const ValueKey('reset-custom-background')), findsNothing);

    await tester.tap(picker);
    await tester.pumpAndSettle();
    final savedPath = await settingsStore.loadBackgroundPath();
    expect(savedPath, 'memory://custom-background.png');
    expect(backgroundStore.images[savedPath], <int>[2, 2, 2]);
    final reset = find.byKey(const ValueKey('reset-custom-background'));
    expect(reset, findsOneWidget);

    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(pickCalls, 3);
    expect(await settingsStore.loadBackgroundPath(), savedPath);
    expect(backgroundStore.images[savedPath], <int>[2, 2, 2]);

    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(pickCalls, 4);
    expect(await settingsStore.loadBackgroundPath(), savedPath);
    expect(backgroundStore.images[savedPath], <int>[4, 4, 4]);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('finishing a background pick after unmount does not touch UI', (
    tester,
  ) async {
    final settingsStore = _ControllableSettingsStore();
    final backgroundStore = MemoryAppBackgroundStore();
    final pickGate = Completer<CoverImageSelection?>();

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        backgroundStore: backgroundStore,
        coverPicker: () => pickGate.future,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final picker = find.byKey(const ValueKey('custom-background-picker'));
    await tester.ensureVisible(picker);
    await tester.pumpAndSettle();
    await tester.tap(picker);
    await tester.pump();

    await tester.pumpWidget(const SizedBox.shrink());
    pickGate.complete(
      CoverImageSelection(
        bytes: Uint8List.fromList(<int>[7, 7, 7]),
        extension: 'png',
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      await settingsStore.loadBackgroundPath(),
      'memory://custom-background.png',
    );
  });

  testWidgets('deleting one event then editing another preserves both writes', (
    tester,
  ) async {
    final gone = CountdownEvent(
      id: 'gone',
      title: '待删除',
      targetAt: DateTime(2027, 1, 10),
      createdAt: DateTime(2026, 12, 1),
      allDay: true,
      emoji: '📅',
      colorValue: 0xFF0061A4,
    );
    final stay = CountdownEvent(
      id: 'stay',
      title: '保留事件',
      targetAt: DateTime(2027, 1, 20),
      createdAt: DateTime(2026, 12, 1),
      allDay: true,
      emoji: '📅',
      colorValue: 0xFF0061A4,
    );
    final repository = _GatedCountdownRepository(
      initialEvents: <CountdownEvent>[gone, stay],
    )..gateFirstSave = true;
    await tester.pumpWidget(
      App(now: DateTime(2026, 12, 26, 10), repository: repository),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('countdown-more-actions-gone')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    final confirmDelete = find.widgetWithText(FilledButton, '删除');
    tester.widget<FilledButton>(confirmDelete).onPressed!();
    await tester.pumpAndSettle();
    expect(repository.firstSaveStarted.isCompleted, isTrue);
    expect(find.text('待删除'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('countdown-more-actions-stay')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-title')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '保留事件已编辑',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    repository.firstSaveGate.complete();
    await tester.pumpAndSettle();

    final stored = await repository.load();
    expect(stored, hasLength(1));
    expect(stored!.single.id, 'stay');
    expect(stored.single.title, '保留事件已编辑');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a slow save does not swallow opening the next editor', (
    tester,
  ) async {
    final first = CountdownEvent(
      id: 'first',
      title: '第一个',
      targetAt: DateTime(2027, 1, 10),
      createdAt: DateTime(2026, 12, 1),
      allDay: true,
      emoji: '📅',
      colorValue: 0xFF0061A4,
    );
    final second = CountdownEvent(
      id: 'second',
      title: '第二个',
      targetAt: DateTime(2027, 1, 20),
      createdAt: DateTime(2026, 12, 1),
      allDay: true,
      emoji: '📅',
      colorValue: 0xFF0061A4,
    );
    final repository = _GatedCountdownRepository(
      initialEvents: <CountdownEvent>[first, second],
    )..gateFirstSave = true;
    await tester.pumpWidget(
      App(now: DateTime(2026, 12, 26, 10), repository: repository),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('countdown-more-actions-first')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '第一个已编辑',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();
    expect(repository.firstSaveStarted.isCompleted, isTrue);

    await tester.tap(
      find.byKey(const ValueKey('countdown-more-actions-second')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-title')),
      findsOneWidget,
      reason:
          'the first save is still in flight, but the next editor should open',
    );
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '第二个已编辑',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    repository.firstSaveGate.complete();
    await tester.pumpAndSettle();

    final stored = await repository.load();
    expect(stored, isNotNull);
    expect(stored!.map((event) => event.title).toSet(), <String>{
      '第一个已编辑',
      '第二个已编辑',
    });
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
