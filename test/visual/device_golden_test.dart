import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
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

DisplayFeature _fold(double x, double height) => DisplayFeature(
  bounds: Rect.fromLTWH(x, 0, 4, height),
  type: DisplayFeatureType.fold,
  state: DisplayFeatureState.postureFlat,
);

Future<void> _pumpGolden(
  WidgetTester tester,
  Size size, {
  List<DisplayFeature> features = const <DisplayFeature>[],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.displayFeatures = features;
  tester.platformDispatcher.textScaleFactorTestValue = 1;
  addTearDown(() async {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetDisplayFeatures();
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
          initialBackgroundPresetId: 'aurora',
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
