import 'dart:ui' show PointerDeviceKind;

import 'package:countdown_days/app/hover_lens.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'backdrop coordinates use viewport while covers use local bounds',
    (tester) async {
      final lens = HoverLensController(vsync: tester)..setEnabled(true);
      addTearDown(lens.dispose);
      lens.moveTo(
        const Offset(100, 50),
        const Size(200, 100),
        globalPosition: const Offset(400, 450),
        viewportSize: const Size(800, 600),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(lens.center, const Offset(0.5, 0.5));
      expect(lens.backdropCenter, const Offset(0.5, 0.75));
      // 滚动后相同的局部位置仍需要刷新视口坐标。
      lens.moveTo(
        const Offset(100, 50),
        const Size(200, 100),
        globalPosition: const Offset(400, 350),
        viewportSize: const Size(800, 600),
      );
      await tester.pumpAndSettle(const Duration(milliseconds: 16));
      expect(lens.backdropCenter.dy, closeTo(350 / 600, 1e-8));
    },
  );

  testWidgets('a newly selected card activates with a stationary pointer', (
    tester,
  ) async {
    final lens = HoverLensController(vsync: tester);
    addTearDown(lens.dispose);
    lens.moveTo(const Offset(30, 40), const Size(100, 100));
    expect(lens.isAnimating, isFalse);
    lens.setEnabled(true);
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(lens.center, const Offset(0.3, 0.4));
    expect(lens.amount, 1);
    lens.setEnabled(false);
    lens.exit();
    lens.setEnabled(true);
    expect(lens.isAnimating, isFalse);
    expect(lens.amount, 0);
  });

  testWidgets('pointer bursts publish per frame and settle to zero on exit', (
    tester,
  ) async {
    final lens = HoverLensController(vsync: tester)..setEnabled(true);
    addTearDown(lens.dispose);
    var notifications = 0;
    lens.addListener(() => notifications++);
    for (var i = 0; i < 100; i++) {
      lens.moveTo(Offset(i.toDouble(), 40), const Size(200, 100));
    }
    expect(notifications, 0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(notifications, 1);
    expect(lens.center, const Offset(0.495, 0.4));
    expect(lens.amount, inExclusiveRange(0, 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(lens.amount, 1);
    expect(lens.isAnimating, isFalse);
    lens.exit();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(lens.amount, inExclusiveRange(0, 1));
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(lens.amount, 0);
    expect(lens.isAnimating, isFalse);
  });

  testWidgets('disabling or disposing an active lens leaves no ticker', (
    tester,
  ) async {
    final lens = HoverLensController(vsync: tester)..setEnabled(true);
    lens.moveTo(const Offset(50, 50), const Size(100, 100));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    lens.setEnabled(false);
    expect(lens.amount, 0);
    expect(lens.isAnimating, isFalse);
    lens.moveTo(const Offset(80, 80), const Size(100, 100));
    expect(lens.isAnimating, isFalse);
    lens.setEnabled(true);
    lens.moveTo(const Offset(80, 80), const Size(100, 100));
    lens.dispose();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('surface forwards hover to cover without rebuilding content', (
    tester,
  ) async {
    LiquidGlassScope.allowRuntimeShaderRetryForSession();
    var builds = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassScope(
          transparency: 1,
          lensShaderEnabled: true,
          lensIntensity: 1,
          lensShaderSupported: true,
          backgroundImage: const AssetImage(
            'assets/images/default_background.png',
          ),
          child: Center(
            child: LiquidGlassSurface(
              enableBlur: false,
              enableHoverLens: true,
              child: Builder(
                builder: (_) {
                  builds++;
                  return const SizedBox(
                    key: ValueKey('hover-content'),
                    width: 200,
                    height: 100,
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
    final content = find.byKey(const ValueKey('hover-content'));
    final scope = HoverLensScope.maybeOf(tester.element(content))!;
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.addPointer(location: Offset.zero);
    await pointer.moveTo(tester.getCenter(content));
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(scope.controller.amount, 1);
    expect(scope.controller.center.dx, closeTo(0.5, 0.001));
    expect(scope.controller.center.dy, closeTo(0.5, 0.001));
    final before = builds;
    await pointer.moveTo(tester.getTopLeft(content) + const Offset(30, 30));
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(scope.controller.center, const Offset(0.15, 0.3));
    expect(builds, before);
    await pointer.removePointer();
    await tester.pumpAndSettle(const Duration(milliseconds: 16));
    expect(scope.controller.amount, 0);
  });
}
