import 'package:countdown_days/app/glass_environment.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('coalesces many pointer packets into one rendered frame', (
    tester,
  ) async {
    final controller = GlassEnvironmentController();
    addTearDown(controller.dispose);
    controller.setHovering(true);

    for (var index = 0; index < 100; index++) {
      controller.queuePointer(
        globalPosition: Offset(120 + index.toDouble(), 80),
        surfaceBounds: const Rect.fromLTWH(100, 50, 300, 160),
        viewportSize: const Size(1280, 720),
      );
    }

    expect(controller.committedPointerFrames, 0);
    await tester.pump();
    expect(controller.committedPointerFrames, 1);
    expect(controller.lightPosition.dx, closeTo(119 / 300, 0.001));
    expect(controller.lightAngle.isFinite, isTrue);
    expect(controller.lightIntensity, inInclusiveRange(0.38, 1.0));

    controller.queuePointer(
      globalPosition: const Offset(219, 80),
      surfaceBounds: const Rect.fromLTWH(100, 50, 300, 160),
      viewportSize: const Size(1280, 720),
    );
    await tester.pump();
    expect(controller.committedPointerFrames, 1);
  });

  testWidgets('disposing with a scheduled frame is safe', (tester) async {
    final controller = GlassEnvironmentController();
    controller.queuePointer(
      globalPosition: const Offset(40, 40),
      surfaceBounds: const Rect.fromLTWH(0, 0, 100, 100),
      viewportSize: const Size(400, 300),
    );
    controller.dispose();

    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
