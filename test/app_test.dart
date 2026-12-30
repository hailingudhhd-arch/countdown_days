import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_material.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_home_screen.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  testWidgets('shows the seeded New Year countdown', (tester) async {
    await tester.pumpWidget(
      App(now: DateTime(2026, 12, 20), repository: MemoryCountdownRepository()),
    );
    await tester.pumpAndSettle();

    expect(find.text('倒数日'), findsOneWidget);
    expect(find.text('新年'), findsOneWidget);
    expect(find.text('12'), findsOneWidget);
    expect(find.text('2027-01-01'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey('countdown-default-cover-welcome-new-year-2027'),
      ),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey('countdown-default-glass-welcome-new-year-2027'),
      ),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('continuously adjusts and saves liquid glass transparency', (
    tester,
  ) async {
    final settingsStore = MemoryGlassSettingsStore(initialTransparency: 0.25);
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    expect(find.text('25% · 透镜液态玻璃'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('glass-transparency-jelly')),
      findsOneWidget,
    );
    final sliderFinder = find.byKey(
      const ValueKey('glass-transparency-slider'),
    );
    final sliderRect = tester.getRect(sliderFinder);
    final sliderStart = Offset(sliderRect.left + 24, sliderRect.center.dy);
    final sliderEnd = Offset(sliderRect.right - 24, sliderRect.center.dy);

    final toTransparent = await tester.startGesture(sliderStart);
    await toTransparent.moveTo(sliderEnd);
    await toTransparent.up();
    await tester.pumpAndSettle();

    expect(find.text('100% · iOS26 Beta1 极致透明'), findsOneWidget);
    expect(await settingsStore.loadTransparency(), closeTo(1, 0.01));

    final toSolid = await tester.startGesture(sliderEnd);
    await toSolid.moveTo(sliderStart);
    await toSolid.up();
    await tester.pumpAndSettle();

    expect(find.text('0% · 纯色玻璃'), findsOneWidget);
    expect(await settingsStore.loadTransparency(), closeTo(0, 0.01));

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lens shader defaults on, can be disabled, and persists', (
    tester,
  ) async {
    final settingsStore = MemoryGlassSettingsStore(initialTransparency: 0.35);
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        lensShaderSupportedOverride: true,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(await settingsStore.loadLensShaderEnabled(), isTrue);
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    final lensSwitch = find.byKey(const ValueKey('lens-shader-switch'));
    expect(tester.widget<SwitchListTile>(lensSwitch).value, isTrue);
    await tester.ensureVisible(lensSwitch);
    await tester.pumpAndSettle();
    await tester.tap(lensSwitch);
    await tester.pumpAndSettle();

    expect(await settingsStore.loadLensShaderEnabled(), isFalse);
    expect(tester.widget<SwitchListTile>(lensSwitch).value, isFalse);
    expect(
      find.byKey(const ValueKey('liquid-glass-shader-filter')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'Windows low-memory mode defaults on and Impeller remains a restart choice',
    (tester) async {
      final settingsStore = MemoryGlassSettingsStore(initialTransparency: 1);
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 8, 21),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: settingsStore,
          lensShaderSupportedOverride: false,
          launchAtStartupService: MemoryLaunchAtStartupService(
            isSupported: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();
      final rendererSwitch = find.byKey(
        const ValueKey('high-performance-gpu-switch'),
      );
      await tester.ensureVisible(rendererSwitch);
      await tester.pumpAndSettle();
      expect(tester.widget<SwitchListTile>(rendererSwitch).value, isFalse);

      await tester.tap(rendererSwitch);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadHighPerformanceGpuEnabled(), isTrue);
      expect(tester.widget<SwitchListTile>(rendererSwitch).value, isTrue);
      expect(find.textContaining('完全退出并重新启动后'), findsWidgets);
      await tester.pumpWidget(const SizedBox.shrink());
    },
    skip: !Platform.isWindows,
  );

  testWidgets(
    'unsupported shader hardware warns without locking the user switch',
    (tester) async {
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 8, 21),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: MemoryGlassSettingsStore(
            initialTransparency: 1,
            initialHighPerformanceGpuEnabled: true,
          ),
          lensShaderSupportedOverride: false,
          launchAtStartupService: MemoryLaunchAtStartupService(
            isSupported: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('liquid-glass-shader-filter')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('liquid-glass-portable-backdrop-filter')),
        findsWidgets,
      );
      expect(
        find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
        findsNothing,
      );

      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();
      final tile = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('lens-shader-switch')),
      );
      expect(tile.value, isTrue);
      expect(tile.onChanged, isNotNull);
      expect(
        find.byKey(const ValueKey('lens-compatibility-warning')),
        findsOneWidget,
      );
      expect(find.textContaining('当前 Flutter 图形后端明确不支持'), findsWidgets);

      await tester.ensureVisible(
        find.byKey(const ValueKey('lens-shader-switch')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('lens-shader-switch')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('lens-shader-switch')),
            )
            .value,
        isFalse,
      );
      expect(
        find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'memory pressure warns without changing rendering until user disables it',
    (tester) async {
      final settingsStore = MemoryGlassSettingsStore(initialTransparency: 1);
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 8, 21),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: settingsStore,
          lensShaderSupportedOverride: true,
          launchAtStartupService: MemoryLaunchAtStartupService(
            isSupported: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final home = tester.widget<CountdownHomeScreen>(
        find.byType(CountdownHomeScreen),
      );
      expect(home.lensShaderEnabled, isTrue);
      home.onLensShaderMemoryPressure();
      await tester.pump();
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('lens-memory-warning')), findsOneWidget);
      expect(await settingsStore.loadLensShaderEnabled(), isTrue);
      await tester.tap(
        find.byKey(const ValueKey('disable-lens-after-memory-warning')),
      );
      await tester.pumpAndSettle();
      expect(await settingsStore.loadLensShaderEnabled(), isFalse);

      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();
      final tile = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('lens-shader-switch')),
      );
      expect(tile.value, isFalse);
      expect(tile.onChanged, isNotNull);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('supported high tier runs the bounded heavy GPU hero lens', (
    tester,
  ) async {
    final events = List<CountdownEvent>.generate(
      3,
      (index) => CountdownEvent(
        id: 'lens-budget-$index',
        title: '透镜卡片 $index',
        targetAt: DateTime(2027, 1, index + 1),
        createdAt: DateTime(2026, 8, 21, 0, index),
      ),
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: events),
        glassSettingsStore: MemoryGlassSettingsStore(
          initialTransparency: 1,
          initialHighPerformanceGpuEnabled: true,
        ),
        lensShaderSupportedOverride: true,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final lensSurfaces = tester
        .widgetList<LiquidGlassSurface>(find.byType(LiquidGlassSurface))
        .where((surface) => surface.enableLensShader);
    expect(lensSurfaces.length, 1);
    expect(
      find.byKey(const ValueKey('liquid-glass-portable-backdrop-filter')),
      findsWidgets,
    );
    final activeHeavyOrCapabilityFallback =
        find
            .byKey(const ValueKey('liquid-glass-shader-filter'))
            .evaluate()
            .length +
        find
            .byKey(const ValueKey('global-liquid-glass-photo-lens'))
            .evaluate()
            .length;
    expect(
      activeHeavyOrCapabilityFallback,
      1,
      reason: 'The test renderer may reject ShaderFilter, but it must not take a platform-only path or allocate more than the one selected hero lens.',
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('saves a custom global background and can restore the photo', (
    tester,
  ) async {
    final settingsStore = MemoryGlassSettingsStore();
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
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final backgroundPicker = find.byKey(
      const ValueKey('custom-background-picker'),
    );
    await tester.ensureVisible(backgroundPicker);
    await tester.pumpAndSettle();
    await tester.tap(backgroundPicker);
    await tester.pumpAndSettle();

    expect(await settingsStore.loadBackgroundPath(), isNotNull);
    expect(backgroundStore.images, isNotEmpty);
    expect(
      find.byKey(const ValueKey('reset-custom-background')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('reset-custom-background')));
    await tester.pumpAndSettle();
    expect(await settingsStore.loadBackgroundPath(), isNull);
    expect(backgroundStore.images, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('clears a stale background path on startup when recovery fails', (
    tester,
  ) async {
    final settingsStore = MemoryGlassSettingsStore();
    final backgroundStore = MemoryAppBackgroundStore();
    await settingsStore.saveBackgroundPath('memory://custom-background.png');
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        backgroundStore: backgroundStore,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(await settingsStore.loadBackgroundPath(), isNull);
    expect(find.byKey(const ValueKey('liquid-glass-settings')), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('can turn the music waveform on and off', (tester) async {
    final event = CountdownEvent(
      id: 'music-waveform',
      title: '有声音的倒数日',
      targetAt: DateTime(2027, 1, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🎵',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
      soundPath: r'C:\sounds\test.ogg',
    );
    final settingsStore = MemoryGlassSettingsStore();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
        glassSettingsStore: settingsStore,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(ValueKey('countdown-music-waveform-${event.id}')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final musicSwitch = find.byKey(const ValueKey('music-visualizer-switch'));
    await tester.ensureVisible(musicSwitch);
    await tester.pumpAndSettle();
    await tester.tap(musicSwitch);
    await tester.pumpAndSettle();

    expect(await settingsStore.loadMusicVisualizerEnabled(), isFalse);
    expect(
      find.byKey(ValueKey('countdown-music-waveform-${event.id}')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows and persists the independent lens intensity slider', (
    tester,
  ) async {
    final settingsStore = MemoryGlassSettingsStore(initialLensIntensity: 0.65);
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final sliderFinder = find.byKey(const ValueKey('lens-intensity-slider'));
    await tester.ensureVisible(sliderFinder);
    expect(sliderFinder, findsOneWidget);
    expect(find.text('透镜折射强度 · 65%'), findsOneWidget);

    final slider = tester.widget<Slider>(sliderFinder);
    slider.onChangeStart?.call(0.3);
    slider.onChanged?.call(0.3);
    slider.onChangeEnd?.call(0.3);
    await tester.pumpAndSettle();

    expect(find.text('透镜折射强度 · 30%'), findsOneWidget);
    expect(await settingsStore.loadLensIntensity(), closeTo(0.3, 0.0001));
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('keeps a global music waveform visible from the home screen', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'home-global-waveform',
      title: '主页全局律动条',
      targetAt: DateTime(2027, 1, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🎵',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
      soundPath: r'C:\sounds\home-preview.ogg',
    );
    final audioPlayer = _FakeCountdownAudioPlayer();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
        audioPlayerFactory: () => audioPlayer,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('countdown-play-sound-home-global-waveform')),
    );
    await tester.pumpAndSettle();

    expect(audioPlayer.playedPaths, <String>[event.soundPath!]);
    expect(
      find.byKey(const ValueKey('home-global-music-waveform')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('home-global-music-waveform-bars')),
      findsOneWidget,
    );
    final waveformGlass = tester.widget<LiquidGlassSurface>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('home-global-music-waveform-bars')),
            matching: find.byType(LiquidGlassSurface),
          )
          .first,
    );
    expect(waveformGlass.enableLensShader, isTrue);
    expect(waveformGlass.enableSharedLens, isTrue);
    expect(waveformGlass.isolateBackdropGroup, isTrue);

    await tester.tap(find.byKey(const ValueKey('home-global-music-stop')));
    await tester.pumpAndSettle();
    expect(audioPlayer.stopCalls, 1);
    expect(
      find.byKey(const ValueKey('home-global-music-waveform')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('plays the selected sound once when a timed countdown ends', (
    tester,
  ) async {
    var clockNow = DateTime(2026, 8, 21, 12, 0, 58);
    final event = CountdownEvent(
      id: 'completion-sound',
      title: '到期播放声音',
      targetAt: DateTime(2026, 8, 21, 12, 1),
      allDay: false,
      createdAt: DateTime(2026, 8, 21),
      soundPath: r'C:\sounds\completion.ogg',
    );
    final audioPlayer = _FakeCountdownAudioPlayer();
    await tester.pumpWidget(
      App(
        clock: () => clockNow,
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
        audioPlayerFactory: () => audioPlayer,
      ),
    );
    await tester.pumpAndSettle();
    expect(audioPlayer.playedPaths, isEmpty);

    clockNow = DateTime(2026, 8, 21, 12, 1, 1);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();

    expect(audioPlayer.playedPaths, <String>[event.soundPath!]);
    expect(
      find.byKey(const ValueKey('home-global-music-waveform')),
      findsOneWidget,
    );

    await tester.pump(const Duration(seconds: 3));
    await tester.pump();
    expect(audioPlayer.playedPaths, <String>[
      event.soundPath!,
    ], reason: '同一到期时刻不能重复触发声音');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('glass settings uses a dismissible modal sheet like the pet', (
    tester,
  ) async {
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('liquid-glass-background')),
      findsOneWidget,
    );
    final localFilters = find.byType(BackdropFilter);
    // 新材质在 shader 关闭时也保留基础模糊与去饱和。
    // 验证每个启用模糊的表面只有一次背景过滤，避免叠加两次捕获。
    final blurredSurfaces = tester
        .widgetList<LiquidGlassSurface>(find.byType(LiquidGlassSurface))
        .where((surface) => surface.enableBlur);
    expect(localFilters, findsNWidgets(blurredSurfaces.length));
    expect(
      tester
          .widgetList<BackdropFilter>(localFilters)
          .every((filter) => filter.filter == LiquidGlassMaterial.baseFilter),
      isTrue,
    );
    expect(
      find.byKey(const ValueKey('liquid-glass-portable-backdrop-filter')),
      findsWidgets,
    );
    expect(
      find.byKey(const ValueKey('liquid-glass-shader-filter')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('glass-settings-sheet')), findsOneWidget);
    final settingsGlass = tester.widget<LiquidGlassSurface>(
      find
          .ancestor(
            of: find.byKey(const ValueKey('glass-settings-sheet')),
            matching: find.byType(LiquidGlassSurface),
          )
          .first,
    );
    expect(settingsGlass.isolateBackdropGroup, isTrue);
    final sheetBarriers = tester.widgetList<ModalBarrier>(
      find.byType(ModalBarrier),
    );
    expect(
      sheetBarriers.any(
        (barrier) =>
            barrier.dismissible &&
            barrier.color != null &&
            (barrier.color!.a - 0.18).abs() < 0.01,
      ),
      isTrue,
    );
    expect(tester.takeException(), isNull);

    final sheetRect = tester.getRect(
      find.byKey(const ValueKey('glass-settings-sheet')),
    );
    await tester.tapAt(Offset(12, sheetRect.top / 2));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('glass-settings-sheet')), findsNothing);
  });

  testWidgets('opens and interacts with the electronic pet', (tester) async {
    final pets = MemoryPetRepository();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        petRepository: pets,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('pet-companion')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pet-companion-sheet')), findsOneWidget);
    expect(find.text('团子'), findsOneWidget);

    final petPanel = find.byKey(const ValueKey('pet-desktop-overlay'));
    final panelBeforeDrag = tester.getTopLeft(petPanel);
    await tester.drag(
      find.byKey(const ValueKey('pet-drag-handle')),
      const Offset(90, 48),
    );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(petPanel).dx, greaterThan(panelBeforeDrag.dx));

    await tester.tap(find.byKey(const ValueKey('pet-action-feed')));
    await tester.pumpAndSettle();
    expect((await pets.load())!.lastAction, PetAction.feed);
    expect((await pets.load())!.energy, 100);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('reads and changes the Windows startup setting', (tester) async {
    final launchAtStartupService = MemoryLaunchAtStartupService();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        launchAtStartupService: launchAtStartupService,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final startupSwitch = find.byKey(
      const ValueKey('launch-at-startup-switch'),
    );
    expect(startupSwitch, findsOneWidget);
    expect(await launchAtStartupService.isEnabled(), isFalse);

    await tester.ensureVisible(startupSwitch);
    await tester.tap(startupSwitch);
    await tester.pumpAndSettle();
    expect(await launchAtStartupService.isEnabled(), isTrue);

    await tester.tap(startupSwitch);
    await tester.pumpAndSettle();
    expect(await launchAtStartupService.isEnabled(), isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  test('writes and removes the actual Windows startup entry', () async {
    final service = SystemLaunchAtStartupService(appName: '倒数日-自动启动测试');
    if (!service.isSupported) {
      return;
    }
    addTearDown(() async {
      await service.setEnabled(false);
    });

    await service.setEnabled(true);
    expect(await service.isEnabled(), isTrue);

    await service.setEnabled(false);
    expect(await service.isEnabled(), isFalse);
  });

  testWidgets('creates, edits, and deletes a countdown', (tester) async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    await tester.pumpWidget(
      App(now: DateTime(2026, 8, 21), repository: repository),
    );
    await tester.pumpAndSettle();

    expect(find.text('还没有倒数日'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '北海道旅行',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    expect(find.text('北海道旅行'), findsOneWidget);
    final storedAfterCreate = await repository.load();
    expect(storedAfterCreate, hasLength(1));
    expect(storedAfterCreate!.single.allDay, isFalse);
    expect(storedAfterCreate.single.targetAt.hour, 9);
    expect(storedAfterCreate.single.targetAt.minute, 0);
    expect(storedAfterCreate.single.targetAt.second, 0);

    await tester.tap(find.text('北海道旅行'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '东京旅行',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();
    expect(find.text('东京旅行'), findsOneWidget);

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除倒数日？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();

    expect(find.text('还没有倒数日'), findsOneWidget);
    expect(await repository.load(), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('renders today and past states clearly', (tester) async {
    final events = <CountdownEvent>[
      CountdownEvent(
        id: 'today',
        title: '今天的纪念日',
        targetAt: DateTime(2026, 8, 21),
        createdAt: DateTime(2026, 1, 1),
      ),
      CountdownEvent(
        id: 'past',
        title: '已经发生的事情',
        targetAt: DateTime(2026, 8, 1),
        createdAt: DateTime(2026, 1, 1),
      ),
    ];
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21, 12),
        repository: MemoryCountdownRepository(initialEvents: events),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('就是今天'), findsOneWidget);
    expect(find.text('已经'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows a precise countdown and target time to the second', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'precise-time',
      title: '精确出发时间',
      targetAt: DateTime(2026, 8, 22, 12, 3, 4),
      allDay: false,
      createdAt: DateTime(2026, 1, 1),
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21, 10),
        repository: MemoryCountdownRepository(initialEvents: [event]),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('1天 02:03:04'), findsOneWidget);
    expect(find.text('2026-08-22 12:03:04'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'uses phone-style scrolling wheels for countdown time selection',
    (tester) async {
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 8, 21),
          repository: MemoryCountdownRepository(initialEvents: const []),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      final timePicker = find.byKey(const ValueKey('pick-time'));
      await _scrollEditorUntilHitTestable(tester, timePicker);
      await tester.tap(timePicker.hitTestable());
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('wheel-time-picker-glass')),
        findsOneWidget,
      );
      expect(
        tester
            .widget<LiquidGlassSurface>(
              find.byKey(const ValueKey('wheel-time-picker-glass')),
            )
            .isolateBackdropGroup,
        isTrue,
      );
      expect(find.byKey(const ValueKey('wheel-time-picker')), findsOneWidget);
      expect(find.byType(TimePickerDialog), findsNothing);
      expect(find.byType(CupertinoPicker), findsNWidgets(3));
      expect(find.byKey(const ValueKey('numeric-time-picker')), findsNothing);

      final hourWheel = tester.widget<CupertinoPicker>(
        find.byKey(const ValueKey('wheel-time-hour')),
      );
      final minuteWheel = tester.widget<CupertinoPicker>(
        find.byKey(const ValueKey('wheel-time-minute')),
      );
      final secondWheel = tester.widget<CupertinoPicker>(
        find.byKey(const ValueKey('wheel-time-second')),
      );
      hourWheel.scrollController!.jumpToItem(12);
      minuteWheel.scrollController!.jumpToItem(34);
      secondWheel.scrollController!.jumpToItem(56);
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('wheel-time-confirm')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('wheel-time-picker')), findsNothing);
      expect(find.text('12:34:56'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('selects, saves, renders, and removes a custom cover', (
    tester,
  ) async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final coverImageStore = MemoryCoverImageStore();
    final coverBytes = base64Decode(
      'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk'
      '+A8AAQUBAScY42YAAAAASUVORK5CYII=',
    );
    var pickerCalls = 0;

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: repository,
        coverImageStore: coverImageStore,
        glassSettingsStore: MemoryGlassSettingsStore(initialTransparency: 0),
        coverPicker: () async {
          pickerCalls += 1;
          return CoverImageSelection(bytes: coverBytes, extension: 'png');
        },
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '有封面的旅行',
    );
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-cover')),
    );
    await tester.tap(find.byKey(const ValueKey('pick-cover')).hitTestable());
    await tester.pumpAndSettle();

    expect(pickerCalls, 1);
    expect(find.text('更换封面'), findsOneWidget);
    expect(find.byKey(const ValueKey('remove-cover')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    final storedWithCover = await repository.load();
    expect(storedWithCover, hasLength(1));
    expect(storedWithCover!.single.coverImagePath, isNotNull);
    expect(coverImageStore.images, hasLength(1));
    expect(
      coverImageStore.images[storedWithCover.single.coverImagePath],
      orderedEquals(coverBytes),
    );
    expect(find.text('有封面的旅行'), findsOneWidget);
    expect(
      find.byKey(ValueKey('countdown-${storedWithCover.single.id}')),
      findsOneWidget,
    );
    final coverGlass = find.byKey(
      ValueKey('countdown-cover-glass-${storedWithCover.single.id}'),
    );
    expect(
      find.byKey(
        ValueKey(
          'countdown-cover-lens-${storedWithCover.single.coverImagePath}',
        ),
      ),
      findsOneWidget,
    );
    expect(tester.widget<ColoredBox>(coverGlass).color.a, closeTo(1, 0.01));

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();
    final glassSlider = find.byKey(const ValueKey('glass-transparency-slider'));
    final glassSliderRect = tester.getRect(glassSlider);
    final toTransparent = await tester.startGesture(
      Offset(glassSliderRect.left + 24, glassSliderRect.center.dy),
    );
    await toTransparent.moveTo(
      Offset(glassSliderRect.right - 24, glassSliderRect.center.dy),
    );
    await toTransparent.up();
    await tester.pumpAndSettle();
    expect(
      tester.widget<ColoredBox>(coverGlass).color.a,
      closeTo(0.018, 0.005),
    );
    expect(tester.widget<ColoredBox>(coverGlass).color.a, greaterThan(0));
    await tester.tap(find.byKey(const ValueKey('close-glass-settings')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('有封面的旅行'));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('remove-cover')),
    );
    await tester.tap(find.byKey(const ValueKey('remove-cover')).hitTestable());
    await tester.pumpAndSettle();
    expect(find.text('选择封面'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    final storedWithoutCover = await repository.load();
    expect(storedWithoutCover, hasLength(1));
    expect(storedWithoutCover!.single.coverImagePath, isNull);
    expect(coverImageStore.images, isEmpty);
    expect(find.text('有封面的旅行'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('selects, saves, renders, and removes a custom sound', (
    tester,
  ) async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final audioFileStore = MemoryAudioFileStore();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: repository,
        audioFileStore: audioFileStore,
        soundPicker: () async => SoundFileSelection(
          bytes: Uint8List.fromList(<int>[1, 2, 3]),
          extension: 'ogg',
          name: '暮春',
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '暮春声音测试',
    );
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-sound')),
    );
    await tester.tap(find.byKey(const ValueKey('pick-sound')).hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('sound-picker-glass-surface')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('sound-picker-import')));
    await tester.pumpAndSettle();

    expect(find.text('暮春'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    final withSound = await repository.load();
    expect(withSound, hasLength(1));
    expect(withSound!.single.soundName, '暮春');
    expect(withSound.single.soundPath, isNotNull);
    expect(audioFileStore.sounds, hasLength(1));
    expect(find.byTooltip('播放声音效果'), findsOneWidget);

    await tester.tap(find.text('暮春声音测试'));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('remove-sound')),
    );
    await tester.tap(find.byKey(const ValueKey('remove-sound')).hitTestable());
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    final withoutSound = await repository.load();
    expect(withoutSound!.single.soundPath, isNull);
    expect(withoutSound.single.soundName, isNull);
    expect(audioFileStore.sounds, isEmpty);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('previews a saved sound through the injected audio player', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'sound-preview',
      title: '声音试听测试',
      targetAt: DateTime(2026, 8, 22, 9),
      allDay: false,
      repeatRule: RepeatRule.none,
      emoji: '🎵',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
      soundPath: r'C:\app-data\sounds\spring.ogg',
      soundName: '暮春',
    );
    final audioPlayer = _FakeCountdownAudioPlayer();
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
        audioPlayerFactory: () => audioPlayer,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('声音试听测试'));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-sound')),
    );
    await tester.tap(find.byKey(const ValueKey('pick-sound')).hitTestable());
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('sound-picker-current-glass')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('sound-picker-waveform')), findsOneWidget);
    final previewButton = tester.widget<IconButton>(
      find.byKey(const ValueKey('sound-picker-preview')),
    );
    expect(previewButton.onPressed, isNotNull);
    await tester.runAsync(() async {
      previewButton.onPressed!();
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump(const Duration(milliseconds: 120));

    expect(audioPlayer.playedPaths, <String>[event.soundPath!]);
    expect(
      find.byKey(const ValueKey('global-music-waveform')),
      findsOneWidget,
      reason: '试听必须显示全局音乐律动条，而不是只更新卡片状态',
    );
    final stopButton = tester.widget<IconButton>(
      find.byKey(const ValueKey('sound-picker-preview')),
    );
    expect(stopButton.tooltip, '停止试听');
    await tester.runAsync(() async {
      stopButton.onPressed!();
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(audioPlayer.stopCalls, 1);
    expect(
      find.byKey(const ValueKey('global-music-waveform')),
      findsNothing,
      reason: '停止试听后全局音乐律动条应立即收起',
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('shows explicit placeholders for missing and corrupt media', (
    tester,
  ) async {
    final tempDirectory = Directory.systemTemp.createTempSync(
      'countdown_missing_media_',
    );
    addTearDown(() {
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });
    final corruptCover = File(
      '${tempDirectory.path}${Platform.pathSeparator}broken_cover.png',
    );
    corruptCover.writeAsStringSync('not an image');
    final missingCover =
        '${tempDirectory.path}${Platform.pathSeparator}missing_cover.png';
    final missingSound =
        '${tempDirectory.path}${Platform.pathSeparator}missing_sound.ogg';
    final damaged = CountdownEvent(
      id: 'damaged-media',
      title: '资源缺失事件',
      targetAt: DateTime(2026, 9, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🖼️',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
      coverImagePath: missingCover,
      soundPath: missingSound,
      soundName: '丢失音频',
    );
    final corrupt = damaged.copyWith(
      id: 'corrupt-cover',
      title: '封面损坏事件',
      coverImagePath: corruptCover.path,
      soundPath: null,
      soundName: null,
    );
    final healthy = damaged.copyWith(
      id: 'healthy-event',
      title: '正常事件',
      coverImagePath: null,
      soundPath: null,
      soundName: null,
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[damaged, corrupt, healthy],
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('资源缺失事件'), findsOneWidget);
    expect(find.text('封面损坏事件'), findsOneWidget);
    expect(find.text('正常事件'), findsOneWidget);
    expect(find.text('封面文件已丢失'), findsOneWidget);
    expect(find.text('封面文件损坏'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('资源缺失事件'));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-cover')),
    );
    expect(find.text('封面文件已丢失，请重新选择'), findsOneWidget);
    expect(find.text('重新选择封面'), findsOneWidget);
    expect(find.text('封面文件已丢失，请重新选择封面或移除。'), findsOneWidget);
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-sound')),
    );
    expect(find.text('声音文件已丢失，请重新导入音频'), findsOneWidget);
    expect(find.text('重新导入声音'), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('封面损坏事件'));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-cover')),
    );
    expect(find.text('封面文件已损坏或无法读取，请重新选择'), findsOneWidget);
    expect(find.text('重新选择封面'), findsOneWidget);
    expect(find.text('封面文件已损坏或无法读取，请重新选择封面或移除。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('editor distinguishes no cover from a missing cover file', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'no-cover',
      title: '没有封面',
      targetAt: DateTime(2026, 9, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '📅',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('没有封面'));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-cover')),
    );
    expect(find.text('默认照片背景 · 可自定义封面'), findsOneWidget);
    expect(find.text('选择封面'), findsOneWidget);
    expect(find.text('封面文件已丢失，请重新选择'), findsNothing);
    expect(find.text('JPG / PNG，最大 10 MB'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('missing audio failure explains the cause and offers re-import', (
    tester,
  ) async {
    final audioPlayer = _FakeCountdownAudioPlayer()
      ..failureToThrow = const AudioPlaybackException(
        '声音文件不存在或为空',
        kind: AudioPlaybackFailureKind.missingOrEmptyFile,
        code: 'audio_not_found',
      );
    final event = CountdownEvent(
      id: 'missing-sound-play',
      title: '缺少声音的事件',
      targetAt: DateTime(2026, 9, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🔔',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
      soundPath: r'C:\missing\gone.ogg',
      soundName: '丢失音频',
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
        audioPlayerFactory: () => audioPlayer,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('countdown-play-sound-missing-sound-play')),
    );
    await tester.pumpAndSettle();
    expect(find.text('声音文件不存在或为空，请重新导入音频。'), findsOneWidget);
    expect(find.text('重新导入'), findsOneWidget);

    await tester.tap(find.text('重新导入'));
    await tester.pumpAndSettle();
    expect(find.text('编辑倒数日'), findsOneWidget);
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('pick-sound')),
    );
    expect(find.text('重新导入声音'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('asynchronous decoder errors show a user-facing message', (
    tester,
  ) async {
    final audioPlayer = _FakeCountdownAudioPlayer();
    final event = CountdownEvent(
      id: 'decoder-error',
      title: '解码失败事件',
      targetAt: DateTime(2026, 9, 1),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '🎵',
      colorValue: 0xFF65558F,
      createdAt: DateTime(2026, 8, 21),
      soundPath: r'C:\sounds\broken.ogg',
      soundName: '损坏音频',
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[event],
        ),
        audioPlayerFactory: () => audioPlayer,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('countdown-play-sound-decoder-error')),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('home-global-music-waveform')),
      findsOneWidget,
    );

    audioPlayer.emitError(
      const AudioPlaybackException(
        'MediaPlayer error 1/-1007',
        kind: AudioPlaybackFailureKind.unsupportedFormat,
        code: 'audio_decode_failed',
      ),
    );
    await tester.pump();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('音频无法解码，请检查音频格式后重新导入。'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('home-global-music-waveform')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens the bundled library as one global liquid-glass sheet', (
    tester,
  ) async {
    final glassSettings = MemoryGlassSettingsStore(
      initialTransparency: 0.86,
      initialLensShaderEnabled: true,
      initialLensIntensity: 0.74,
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: glassSettings,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(
      tester,
      find.byKey(const ValueKey('builtin-sound')),
    );
    await tester.tap(find.byKey(const ValueKey('builtin-sound')).hitTestable());
    await tester.pumpAndSettle();

    final glassFinder = find.byKey(
      const ValueKey('sound-picker-glass-surface'),
    );
    expect(glassFinder, findsOneWidget);
    final glass = tester.widget<LiquidGlassSurface>(glassFinder);
    expect(glass.enableLensShader, isTrue);
    expect(glass.enableSharedLens, isTrue);
    expect(glass.isolateBackdropGroup, isTrue);
    expect(glass.interactive, isFalse);
    final glassContext = tester.element(glassFinder);
    expect(LiquidGlassScope.transparencyOf(glassContext), 0.86);
    expect(LiquidGlassScope.lensIntensityOf(glassContext), 0.74);
    expect(LiquidGlassScope.lensShaderEnabledOf(glassContext), isTrue);

    final hasOptionalSpring = File('assets/audio/library/暮春.ogg').existsSync();
    final expectedAvailable = hasOptionalSpring ? 2 : 1;
    final optionsList = tester.widget<ListView>(
      find.byKey(const ValueKey('sound-picker-options-list')),
    );
    final delegate = optionsList.childrenDelegate as SliverChildBuilderDelegate;
    expect(delegate.childCount, expectedAvailable);
    expect(
      find.text('$expectedAvailable / $expectedAvailable'),
      findsOneWidget,
    );
    expect(
      find.byKey(
        const ValueKey(
          'sound-picker-option-assets/audio/library/sample_chime.wav',
        ),
      ),
      findsOneWidget,
    );
    if (!hasOptionalSpring) {
      expect(
        find.byKey(
          const ValueKey('sound-picker-option-assets/audio/library/暮春.ogg'),
        ),
        findsNothing,
      );
    }

    await tester.enterText(
      find.byKey(const ValueKey('sound-picker-search')),
      '示例',
    );
    await tester.pumpAndSettle();
    final sampleOption = find.byKey(
      const ValueKey(
        'sound-picker-option-assets/audio/library/sample_chime.wav',
      ),
    );
    expect(sampleOption, findsOneWidget);
    expect(find.text('1 / $expectedAvailable'), findsOneWidget);
    expect(
      find.byKey(
        const ValueKey(
          'sound-picker-option-glass-assets/audio/library/sample_chime.wav',
        ),
      ),
      findsOneWidget,
    );
    await tester.tap(sampleOption);
    await tester.pumpAndSettle();
    expect(glassFinder, findsNothing);
    expect(find.text('示例提示音'), findsOneWidget);
    expect(find.text('内置音频加载失败，请改用本地导入'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'keeps pinned, sound, and more actions separate on a narrow screen',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 640));
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(() async {
        tester.platformDispatcher.clearTextScaleFactorTestValue();
        await tester.binding.setSurfaceSize(null);
      });
      final event = CountdownEvent(
        id: 'long-title',
        title: '一个名称很长但仍然需要完整布局保护的重要纪念日',
        targetAt: DateTime(2027, 12, 31),
        createdAt: DateTime(2026, 1, 1),
        isPinned: true,
        soundPath: 'C:/sound/test.ogg',
      );

      await tester.pumpWidget(
        App(
          now: DateTime(2026, 8, 21),
          repository: MemoryCountdownRepository(initialEvents: [event]),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('countdown-long-title')),
        findsOneWidget,
      );
      final pinned = find.byKey(const ValueKey('countdown-pinned-long-title'));
      final playSound = find.byKey(
        const ValueKey('countdown-play-sound-long-title'),
      );
      final moreActions = find.byKey(
        const ValueKey('countdown-more-actions-long-title'),
      );
      expect(pinned, findsOneWidget);
      expect(playSound, findsOneWidget);
      expect(moreActions, findsOneWidget);
      expect(
        tester.getRect(pinned).overlaps(tester.getRect(playSound)),
        isFalse,
      );
      expect(
        tester.getRect(playSound).overlaps(tester.getRect(moreActions)),
        isFalse,
      );
      expect(
        tester.getRect(pinned).overlaps(tester.getRect(moreActions)),
        isFalse,
      );
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('disables creation while the event store is loading', (
    tester,
  ) async {
    final repository = _PendingRepository();
    await tester.pumpWidget(
      App(now: DateTime(2026, 8, 21), repository: repository),
    );

    var button = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('create-countdown')),
    );
    expect(button.onPressed, isNull);

    repository.completer.complete(const <CountdownEvent>[]);
    await tester.pumpAndSettle();
    button = tester.widget<FloatingActionButton>(
      find.byKey(const ValueKey('create-countdown')),
    );
    expect(button.onPressed, isNotNull);

    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await _scrollEditorUntilHitTestable(tester, find.text('卡片颜色'));
    await tester.drag(find.byType(ListView), const Offset(0, -160));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('选择绿色'), findsOneWidget);
    expect(find.bySemanticsLabel('已选择紫色'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _FakeCountdownAudioPlayer implements CountdownAudioPlayer {
  final List<String> playedPaths = <String>[];
  final StreamController<AudioPlaybackException> _errors =
      StreamController<AudioPlaybackException>.broadcast();
  AudioPlaybackException? failureToThrow;
  int stopCalls = 0;

  @override
  Stream<void> get completed => const Stream<void>.empty();

  @override
  Stream<AudioPlaybackException> get errors => _errors.stream;

  void emitError(AudioPlaybackException error) => _errors.add(error);

  @override
  Stream<Duration> get position => const Stream<Duration>.empty();

  @override
  Stream<Duration> get duration => const Stream<Duration>.empty();

  @override
  Future<void> playFile(String path, {double volume = 0.8}) async {
    final failure = failureToThrow;
    if (failure != null) {
      throw failure;
    }
    playedPaths.add(path);
  }

  @override
  Future<void> stop() async {
    stopCalls += 1;
  }

  @override
  Future<void> dispose() async {}
}

Future<void> _scrollEditorUntilHitTestable(
  WidgetTester tester,
  Finder target,
) async {
  for (var attempt = 0; attempt < 6; attempt += 1) {
    if (target.hitTestable().evaluate().isNotEmpty) {
      return;
    }
    await tester.drag(find.byType(ListView), const Offset(0, -320));
    await tester.pumpAndSettle();
  }
  expect(target.hitTestable(), findsOneWidget);
}

class _PendingRepository implements CountdownRepository {
  final completer = Completer<List<CountdownEvent>?>();

  @override
  Future<List<CountdownEvent>?> load() => completer.future;

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async {
    return null;
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {}
}
