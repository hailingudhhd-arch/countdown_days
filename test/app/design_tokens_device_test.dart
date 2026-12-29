import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/app/device_design_tokens.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> tokens;

  setUpAll(() {
    tokens = jsonDecode(
      File('shared_contracts/contracts/design-tokens.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('device visual profiles mirror the shared design-token contract', () {
    final profiles = tokens['deviceProfiles'] as Map<String, dynamic>;
    final standard = profiles['standard'] as Map<String, dynamic>;
    expect(
      standard['pageHorizontal'],
      DeviceDesignTokens.standard.pageHorizontal,
    );
    expect(
      standard['contentMaxWidth'],
      DeviceDesignTokens.standard.contentMaxWidth,
    );
    expect(standard['cardRadius'], DeviceDesignTokens.standard.cardRadius);

    final widePortrait = profiles['wideSlabPortrait'] as Map<String, dynamic>;
    expect(
      widePortrait['pageHorizontal'],
      DeviceDesignTokens.wideSlabPortrait.pageHorizontal,
    );
    expect(
      widePortrait['contentMaxWidth'],
      DeviceDesignTokens.wideSlabPortrait.contentMaxWidth,
    );
    expect(
      widePortrait['cardRadius'],
      DeviceDesignTokens.wideSlabPortrait.cardRadius,
    );

    final wideLandscape = profiles['wideSlabLandscape'] as Map<String, dynamic>;
    expect(
      wideLandscape['pageHorizontal'],
      DeviceDesignTokens.wideSlabLandscape.pageHorizontal,
    );
    expect(
      wideLandscape['contentMaxWidth'],
      DeviceDesignTokens.wideSlabLandscape.contentMaxWidth,
    );
    expect(
      wideLandscape['cardRadius'],
      DeviceDesignTokens.wideSlabLandscape.cardRadius,
    );

    final wear = profiles['wear'] as Map<String, dynamic>;
    expect(
      wear['horizontalPaddingSquare'],
      DeviceDesignTokens.wear.pageHorizontal,
    );
    expect(wear['cardRadius'], DeviceDesignTokens.wear.cardRadius);
    expect(wear['titleSizeSp'], DeviceDesignTokens.wear.titleSizeSp);
    expect(wear['bodySizeSp'], DeviceDesignTokens.wear.bodySizeSp);
    expect(wear['usesFlatOled'], DeviceDesignTokens.wear.usesFlatOled);
    expect(wear['usesBlur'], DeviceDesignTokens.wear.usesBlur);
  });

  test('device token resolver never hardcodes a brand or fixed resolution', () {
    expect(
      DeviceDesignTokens.resolve(width: 430, height: 932).profile,
      DeviceVisualProfile.standard,
    );
    expect(
      DeviceDesignTokens.resolve(width: 440, height: 706).profile,
      DeviceVisualProfile.wideSlabPortrait,
    );
    expect(
      DeviceDesignTokens.resolve(width: 706, height: 440).profile,
      DeviceVisualProfile.wideSlabLandscape,
    );
    expect(
      DeviceDesignTokens.resolve(width: 1024, height: 1366).profile,
      DeviceVisualProfile.largeDisplay,
    );
    expect(
      DeviceDesignTokens.resolve(width: 192, height: 192).profile,
      DeviceVisualProfile.wear,
    );
  });

  test('liquid glass fallback tiers match shared contract thresholds', () {
    final fallback = tokens['liquidGlassFallback'] as Map<String, dynamic>;
    expect(fallback['minMemoryMbForShader'], 6144);
    expect(fallback['minCpuCoresForShader'], 6);
    expect(fallback['balancedBlurScale'], GlassEffectPolicy.balanced.blurScale);
    expect(fallback['lowTierBlurSigma'], GlassEffectPolicy.low.blurScale);
    expect(fallback['lowTierShadowLayers'], GlassEffectPolicy.low.shadowLayers);
    expect(fallback['lowTierMotionScale'], GlassEffectPolicy.low.motionScale);
    expect(fallback['lowTierFillAlpha'], GlassEffectPolicy.low.fillAlpha);

    expect(
      GlassEffectPolicy.resolve(memoryMb: 8192, cpuCores: 8).tier,
      GlassPerformanceTier.high,
    );
    expect(
      GlassEffectPolicy.resolve(memoryMb: 4096, cpuCores: 6).tier,
      GlassPerformanceTier.balanced,
    );
    expect(
      GlassEffectPolicy.resolve(memoryMb: 2048, cpuCores: 8).tier,
      GlassPerformanceTier.low,
    );
    expect(
      GlassEffectPolicy.resolve(
        memoryMb: 8192,
        cpuCores: 8,
        lowPowerMode: true,
      ).opaqueFallback,
      isTrue,
    );
    expect(
      GlassEffectPolicy.resolve(
        memoryMb: 8192,
        cpuCores: 8,
        reduceMotion: true,
      ),
      GlassEffectPolicy.low,
    );
  });

  testWidgets('forced low-tier glass disables blur while keeping content', (
    tester,
  ) async {
    double? blur;
    bool? reduced;
    Color? sampledColor;
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassBackdrop(
          transparency: 0.85,
          lensShaderEnabled: true,
          lensIntensity: 1,
          lensShaderSupportedOverride: true,
          forceReducedEffects: true,
          child: Builder(
            builder: (context) {
              blur = LiquidGlassScope.blurOf(context);
              reduced = LiquidGlassScope.reducedEffectsOf(context);
              sampledColor = Theme.of(context).colorScheme.primary;
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    expect(reduced, isTrue);
    expect(blur, 0);
    expect(sampledColor, isNotNull);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
