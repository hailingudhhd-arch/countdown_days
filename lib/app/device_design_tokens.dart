import 'package:flutter/foundation.dart';

/// Cross-form visual profiles. Values mirror `deviceProfiles` in the shared
/// design-token contract and contain no brand or device-model identifiers.
enum DeviceVisualProfile {
  standard,
  wideSlabPortrait,
  wideSlabLandscape,
  largeDisplay,
  wear,
}

enum GlassPerformanceTier { high, balanced, low }

@immutable
class DeviceDesignTokens {
  const DeviceDesignTokens({
    required this.profile,
    required this.pageHorizontal,
    required this.contentMaxWidth,
    required this.cardRadius,
    required this.glassTier,
    this.titleSizeSp,
    this.bodySizeSp,
    this.usesFlatOled = false,
    this.usesBlur = true,
  });

  final DeviceVisualProfile profile;
  final double pageHorizontal;
  final double contentMaxWidth;
  final double cardRadius;
  final GlassPerformanceTier glassTier;
  final double? titleSizeSp;
  final double? bodySizeSp;
  final bool usesFlatOled;
  final bool usesBlur;

  static const DeviceDesignTokens standard = DeviceDesignTokens(
    profile: DeviceVisualProfile.standard,
    pageHorizontal: 20,
    contentMaxWidth: 1720,
    cardRadius: 30,
    glassTier: GlassPerformanceTier.high,
  );
  static const DeviceDesignTokens wideSlabPortrait = DeviceDesignTokens(
    profile: DeviceVisualProfile.wideSlabPortrait,
    pageHorizontal: 16,
    contentMaxWidth: 460,
    cardRadius: 26,
    glassTier: GlassPerformanceTier.balanced,
  );
  static const DeviceDesignTokens wideSlabLandscape = DeviceDesignTokens(
    profile: DeviceVisualProfile.wideSlabLandscape,
    pageHorizontal: 14,
    contentMaxWidth: 760,
    cardRadius: 24,
    glassTier: GlassPerformanceTier.balanced,
  );
  static const DeviceDesignTokens largeDisplay = DeviceDesignTokens(
    profile: DeviceVisualProfile.largeDisplay,
    pageHorizontal: 20,
    contentMaxWidth: 1720,
    cardRadius: 30,
    glassTier: GlassPerformanceTier.high,
  );

  /// Wrist language: flat OLED, no glass/blur, larger touch rhythm, narrower
  /// content than any phone profile.
  static const DeviceDesignTokens wear = DeviceDesignTokens(
    profile: DeviceVisualProfile.wear,
    pageHorizontal: 15,
    contentMaxWidth: 320,
    cardRadius: 22,
    glassTier: GlassPerformanceTier.low,
    titleSizeSp: 18,
    bodySizeSp: 14,
    usesFlatOled: true,
    usesBlur: false,
  );

  static DeviceDesignTokens resolve({
    required double width,
    required double height,
    bool isWear = false,
  }) {
    final shortest = width < height ? width : height;
    final longest = width > height ? width : height;
    if (isWear || shortest < 220) return wear;
    if (shortest >= 600) return largeDisplay;
    final ratio = shortest <= 0 ? 1.0 : longest / shortest;
    if (shortest >= 400 && shortest <= 600 && ratio >= 1.25 && ratio <= 1.85) {
      return width >= height ? wideSlabLandscape : wideSlabPortrait;
    }
    return standard;
  }
}

@immutable
class GlassEffectPolicy {
  const GlassEffectPolicy({
    required this.tier,
    required this.useShader,
    required this.blurScale,
    required this.shadowLayers,
    required this.motionScale,
    required this.fillAlpha,
    required this.opaqueFallback,
  });

  final GlassPerformanceTier tier;
  final bool useShader;
  final double blurScale;
  final int shadowLayers;
  final double motionScale;
  final double fillAlpha;
  final bool opaqueFallback;

  static const GlassEffectPolicy high = GlassEffectPolicy(
    tier: GlassPerformanceTier.high,
    useShader: true,
    blurScale: 1,
    shadowLayers: 2,
    motionScale: 1,
    fillAlpha: 0.0,
    opaqueFallback: false,
  );
  static const GlassEffectPolicy balanced = GlassEffectPolicy(
    tier: GlassPerformanceTier.balanced,
    useShader: true,
    blurScale: 0.65,
    shadowLayers: 1,
    motionScale: 0.85,
    fillAlpha: 0.0,
    opaqueFallback: false,
  );
  static const GlassEffectPolicy low = GlassEffectPolicy(
    tier: GlassPerformanceTier.low,
    useShader: false,
    blurScale: 0,
    shadowLayers: 0,
    motionScale: 0,
    fillAlpha: 0.94,
    opaqueFallback: true,
  );

  /// Decides the Liquid Glass policy from coarse capability signals. Unknown
  /// memory/cores default to the high tier so existing desktop glass is not
  /// downgraded accidentally; explicit low-power or reduced-motion always
  /// selects the opaque fallback.
  static GlassEffectPolicy resolve({
    int? memoryMb,
    int? cpuCores,
    bool lowPowerMode = false,
    bool reduceMotion = false,
  }) {
    if (lowPowerMode || reduceMotion) return low;
    if (memoryMb == null || cpuCores == null) return high;
    if (memoryMb < 6144 || cpuCores < 6) {
      return memoryMb < 3072 || cpuCores < 4 ? low : balanced;
    }
    return high;
  }
}
