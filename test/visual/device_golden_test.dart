import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/app_theme.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/presentation/pet_companion_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 29, 10);

List<CountdownEvent> _events() {
  final targets = <DateTime>[
    DateTime(2026, 12, 29, 18),
    DateTime(2026, 12, 30, 9),
    DateTime(2027, 1, 2, 14),
    DateTime(2027, 1, 31, 20),
    DateTime(2027, 2, 6, 8),
  ];
  return <CountdownEvent>[
    for (var index = 0; index < targets.length; index++)
      CountdownEvent(
        id: 'golden-event-$index',
        title: '计划 $index',
        targetAt: targets[index],
        createdAt: DateTime(2026, 12, 1),
        emoji: index.isEven ? '📅' : '🎯',
        colorValue: 0xFF65558F,
        isPinned: index == 0,
      ),
  ];
}

List<CountdownEvent> _denseEvents() {
  return <CountdownEvent>[
    for (var index = 0; index < 36; index++)
      CountdownEvent(
        id: 'dense-event-$index',
        title: '阶段目标 ${index + 1} · ${index.isEven ? '学习计划' : '项目节点'}',
        targetAt: DateTime(2027, 1 + (index % 6), 5 + (index % 20), 9),
        createdAt: DateTime(2026, 12, 1),
        emoji: const <String>['📚', '🚀', '🎯', '🗓️'][index % 4],
        colorValue: const <int>[
          0xFF65558F,
          0xFF0077D9,
          0xFFD97706,
          0xFF0F766E,
        ][index % 4],
        note: index % 3 == 0 ? '携带资料并提前十分钟出发' : '',
        isPinned: index < 2,
      ),
  ];
}

DisplayFeature _fold(double x, double height) => DisplayFeature(
  bounds: Rect.fromLTWH(x, 0, 4, height),
  type: DisplayFeatureType.fold,
  state: DisplayFeatureState.postureFlat,
);

Future<void> _pumpGolden(
  WidgetTester tester,
  Size size, {
  List<DisplayFeature> features = const <DisplayFeature>[],
  GlassVisualTheme visualTheme = GlassVisualTheme.aurora,
  bool reduceMotion = false,
  List<CountdownEvent>? events,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.displayFeatures = features;
  tester.platformDispatcher.textScaleFactorTestValue = 1;
  if (reduceMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  }
  addTearDown(() async {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetDisplayFeatures();
    tester.view.resetViewInsets();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
  });
  await tester.pumpWidget(
    RepaintBoundary(
      key: const ValueKey('golden-root'),
      child: App(
        key: UniqueKey(),
        now: _now,
        repository: MemoryCountdownRepository(
          initialEvents: events ?? _events(),
        ),
        petRepository: MemoryPetRepository(),
        glassSettingsStore: MemoryGlassSettingsStore(
          initialTransparency: 0,
          initialLensShaderEnabled: false,
          initialBackgroundPresetId: 'aurora',
          initialVisualTheme: visualTheme,
        ),
        backgroundStore: MemoryAppBackgroundStore(),
        launchAtStartupService: MemoryLaunchAtStartupService(
          isSupported: false,
        ),
        lensShaderSupportedOverride: false,
      ),
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _expectGolden(WidgetTester tester, String slug) {
  return expectLater(
    find.byKey(const ValueKey('golden-root')),
    matchesGoldenFile('goldens/$slug.png'),
  );
}

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  testWidgets('golden: standard phone portrait', (tester) async {
    await _pumpGolden(tester, const Size(390, 844));
    expect(
      find.byKey(const ValueKey('wide-slab-overview-strip')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
    await _expectGolden(tester, 'standard_phone_portrait_390x844');
  });

  testWidgets('golden: standard phone landscape low height', (tester) async {
    await _pumpGolden(tester, const Size(844, 390));
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
    await _expectGolden(tester, 'standard_phone_landscape_844x390');
  });

  testWidgets('golden: wide slab portrait uses dedicated overview', (
    tester,
  ) async {
    await _pumpGolden(tester, const Size(440, 706));
    expect(
      find.byKey(const ValueKey('wide-slab-overview-strip')),
      findsOneWidget,
    );
    await _expectGolden(tester, 'wide_slab_portrait_440x706');
  });

  testWidgets('golden: wide slab landscape two-column grid', (tester) async {
    await _pumpGolden(tester, const Size(706, 440));
    expect(
      find.byKey(const ValueKey('wide-slab-overview-strip')),
      findsOneWidget,
    );
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
    await _expectGolden(tester, 'wide_slab_landscape_706x440');
  });

  testWidgets('golden: large fold dual panel', (tester) async {
    await _pumpGolden(
      tester,
      const Size(1200, 900),
      features: <DisplayFeature>[_fold(598, 900)],
    );
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsOneWidget);
    await _expectGolden(tester, 'large_fold_dual_panel_1200x900');
  });

  testWidgets('golden: triple fold list, detail and timeline', (tester) async {
    await _pumpGolden(
      tester,
      const Size(1600, 900),
      features: <DisplayFeature>[_fold(530, 900), _fold(1060, 900)],
    );
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('countdown-timeline-pane')),
      findsOneWidget,
    );
    await _expectGolden(tester, 'triple_fold_three_panel_1600x900');
  });

  testWidgets('golden: phone calendar month view', (tester) async {
    await _pumpGolden(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'phone_calendar_month_390x844');
  });

  testWidgets('golden: phone standalone countdown editor', (tester) async {
    await _pumpGolden(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    expect(find.text('新建倒数日'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'phone_editor_390x844');
  });

  testWidgets('golden: phone data overview sheet', (tester) async {
    await _pumpGolden(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('countdown-overview')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-overview-sheet')),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'phone_overview_sheet_390x844');
  });

  testWidgets('golden: phone pet companion sheet component', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(() async {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final controller = PetController(
      repository: MemoryPetRepository(),
      clock: () => _now,
    );
    await controller.initialize();
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('golden-root'),
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: glassAppThemeFor(GlassVisualTheme.aurora),
          locale: const Locale('zh', 'CN'),
          home: Scaffold(
            body: Align(
              alignment: Alignment.bottomCenter,
              child: PetCompanionSheet(controller: controller),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pet-companion-sheet')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'phone_pet_companion_390x844');
  });

  testWidgets('golden: ocean visual theme home', (tester) async {
    await _pumpGolden(
      tester,
      const Size(390, 844),
      visualTheme: GlassVisualTheme.ocean,
    );
    await _expectGolden(tester, 'theme_ocean_home_390x844');
  });

  testWidgets('golden: sunset visual theme home', (tester) async {
    await _pumpGolden(
      tester,
      const Size(390, 844),
      visualTheme: GlassVisualTheme.sunset,
    );
    await _expectGolden(tester, 'theme_sunset_home_390x844');
  });

  testWidgets('golden: reduced motion home stays stable', (tester) async {
    await _pumpGolden(tester, const Size(390, 844), reduceMotion: true);
    expect(
      tester.platformDispatcher.accessibilityFeatures.disableAnimations,
      isTrue,
    );
    await _expectGolden(tester, 'reduced_motion_home_390x844');
  });

  testWidgets('golden: phone dense event list scrolled mid-way', (
    tester,
  ) async {
    await _pumpGolden(tester, const Size(390, 844), events: _denseEvents());
    await tester.drag(
      find.byKey(const ValueKey('countdown-list')),
      const Offset(0, -520),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'phone_dense_list_scrolled_390x844');
  });

  testWidgets('golden: phone editor with simulated keyboard inset', (
    tester,
  ) async {
    await _pumpGolden(tester, const Size(390, 844));
    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-title')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'phone_editor_keyboard_390x844');
  });

  testWidgets('golden: large fold screenshots compare with font scale 1.3', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(430, 932);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(() async {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
    });
    await tester.pumpWidget(
      RepaintBoundary(
        key: const ValueKey('golden-root'),
        child: App(
          key: UniqueKey(),
          now: _now,
          repository: MemoryCountdownRepository(initialEvents: _events()),
          petRepository: MemoryPetRepository(),
          glassSettingsStore: MemoryGlassSettingsStore(
            initialTransparency: 0,
            initialLensShaderEnabled: false,
          ),
          backgroundStore: MemoryAppBackgroundStore(),
          launchAtStartupService: MemoryLaunchAtStartupService(
            isSupported: false,
          ),
          lensShaderSupportedOverride: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await _expectGolden(tester, 'accessibility_text_scale_1_3_430x932');
  });
}
