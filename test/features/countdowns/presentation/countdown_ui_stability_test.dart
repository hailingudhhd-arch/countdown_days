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
}
