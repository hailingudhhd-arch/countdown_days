import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_material.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saved transparency endpoints also control scattering and colour', () {
    expect(LiquidGlassMaterial.opacityFor(0), 1);
    expect(LiquidGlassMaterial.opacityFor(1), closeTo(0.022, 0.00001));
    expect(
      LiquidGlassMaterial.opacityFor(0.92),
      greaterThan(LiquidGlassMaterial.opacityFor(1)),
    );
    expect(LiquidGlassMaterial.opacityFor(-1), 1);
    expect(LiquidGlassMaterial.opacityFor(2), closeTo(0.022, 0.00001));
    expect(LiquidGlassMaterial.blurMixFor(0.5), greaterThan(0));
    expect(LiquidGlassMaterial.blurMixFor(1), 0);
    expect(LiquidGlassMaterial.saturationFor(1), 1);
    expect(
      LiquidGlassScope.materialFillAlphaFor(1),
      LiquidGlassMaterial.opacityFor(1),
    );
  });

  testWidgets('ordinary glass surface consumes the 100% setting', (
    tester,
  ) async {
    Widget scene(double transparency) => MaterialApp(
      home: LiquidGlassBackdrop(
        transparency: transparency,
        lensShaderEnabled: true,
        lensIntensity: 1,
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: LiquidGlassSurface(
            enableLensShader: true,
            enableSharedLens: true,
            child: const SizedBox(width: 180, height: 96),
          ),
        ),
      ),
    );

    await tester.pumpWidget(scene(1));
    expect(
      tester.widget<LiquidGlassBody>(find.byType(LiquidGlassBody)).opacity,
      closeTo(0.022, 0.00001),
    );
    final sampledAtClear = find.byType(SampledGlassLayer);
    if (sampledAtClear.evaluate().isNotEmpty) {
      expect(tester.widget<SampledGlassLayer>(sampledAtClear).transparency, 1);
    }

    await tester.pumpWidget(scene(0.92));
    expect(
      tester.widget<LiquidGlassBody>(find.byType(LiquidGlassBody)).opacity,
      greaterThan(0.022),
    );
    await tester.pumpWidget(scene(1));
    expect(
      tester.widget<LiquidGlassBody>(find.byType(LiquidGlassBody)).opacity,
      closeTo(0.022, 0.00001),
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
