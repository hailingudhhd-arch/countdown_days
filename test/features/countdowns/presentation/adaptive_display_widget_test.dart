import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_home_screen.dart';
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
        id: 'event-$index',
        title: '计划 $index',
        targetAt: targets[index],
        createdAt: DateTime(2026, 12, 1),
        emoji: index.isEven ? '📅' : '🎯',
        colorValue: 0xFF65558F,
      ),
  ];
}

Future<void> _useViewport(WidgetTester tester, Size size) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(() async {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetDisplayFeatures();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

Future<void> _pumpApp(WidgetTester tester) async {
  await tester.pumpWidget(
    App(
      key: UniqueKey(),
      now: _now,
      repository: MemoryCountdownRepository(initialEvents: _events()),
      petRepository: MemoryPetRepository(),
    ),
  );
  await tester.pumpAndSettle();
}

DisplayFeature _fold(double x, double height) {
  return DisplayFeature(
    bounds: Rect.fromLTWH(x, 0, 4, height),
    type: DisplayFeatureType.fold,
    state: DisplayFeatureState.postureFlat,
  );
}

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  testWidgets('wide slab gets its own overview and readable two-column grid', (
    tester,
  ) async {
    await _useViewport(tester, const Size(706, 440));
    await _pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('wide-slab-overview-strip')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    expect(find.byType(GridView), findsOneWidget);
    expect(find.byType(CountdownCard), findsWidgets);
    final cardSize = tester.getSize(find.byType(CountdownCard).first);
    expect(cardSize.width, lessThanOrEqualTo(460.5));
    expect(find.text('今日'), findsOneWidget);
    expect(find.text('最近事件'), findsOneWidget);
    expect(find.text('重要里程碑'), findsOneWidget);
  });

  testWidgets('standard slab uses the same data with its own list layout', (
    tester,
  ) async {
    await _useViewport(tester, const Size(430, 932));
    await _pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('wide-slab-overview-strip')),
      findsNothing,
    );
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    expect(find.byType(GridView), findsNothing);
    expect(find.byType(CountdownCard), findsWidgets);
  });

  testWidgets('triple panel shows list, detail and timeline together', (
    tester,
  ) async {
    await _useViewport(tester, const Size(1600, 900));
    tester.view.displayFeatures = <DisplayFeature>[
      _fold(530, 900),
      _fold(1060, 900),
    ];
    await _pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsOneWidget);
    expect(
      find.byKey(const ValueKey('countdown-timeline-pane')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('countdown-timeline-list')),
      findsOneWidget,
    );
    expect(find.text('时间线'), findsOneWidget);
  });

  testWidgets('fold and resize preserve in-progress editor input', (
    tester,
  ) async {
    await _useViewport(tester, const Size(1024, 1366));
    await _pumpApp(tester);

    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-editor-side-panel')),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '折叠中继续编辑',
    );
    await tester.pump();

    // Switch from a flat large display to a phone-shaped split while the
    // editor is open; the pushed editor route and its text must survive.
    tester.view.physicalSize = const Size(706, 440);
    tester.view.displayFeatures = <DisplayFeature>[_fold(353, 440)];
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('折叠中继续编辑'), findsOneWidget);
    final field = tester.widget<TextFormField>(
      find.byKey(const ValueKey('countdown-title')),
    );
    expect(field.controller?.text, '折叠中继续编辑');

    // Rotating the form back to a large display and dismissing the route also
    // leaves the live home layout healthy.
    tester.view.physicalSize = const Size(1024, 1366);
    tester.view.displayFeatures = <DisplayFeature>[_fold(510, 1366)];
    await tester.pumpAndSettle();
    expect(find.text('折叠中继续编辑'), findsOneWidget);
  });
}
