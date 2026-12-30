import 'dart:math' as math;

import 'package:countdown_days/app/device_design_tokens.dart';
import 'package:flutter/foundation.dart';

/// One typography step shared by every platform. Values mirror
/// `typographyScale` in shared_contracts/contracts/design-tokens.json.
@immutable
class TypeToken {
  const TypeToken({
    required this.size,
    required this.lineHeight,
    required this.weight,
    required this.letterSpacing,
  });

  final double size;
  final double lineHeight;
  final String weight;
  final double letterSpacing;
}

@immutable
class ElevationToken {
  const ElevationToken({
    required this.blur,
    required this.offsetY,
    required this.alpha,
  });

  final double blur;
  final double offsetY;
  final double alpha;

  bool get isFlat => blur == 0 && offsetY == 0 && alpha == 0;
}

/// Cross-platform design token surface. Platform widgets may render tokens
/// natively (Material on Flutter, ArkUI on HarmonyOS, flat OLED on Wear), but
/// the same semantic step must resolve to the same value everywhere.
class UnifiedDesignTokens {
  const UnifiedDesignTokens._();

  static const int tokenSetRevision = 2;

  static const double spacingXs = 4;
  static const double spacingSm = 8;
  static const double spacingMd = 12;
  static const double spacingLg = 16;
  static const double spacingXl = 24;
  static const double spacingXxl = 32;

  static const TypeToken typeDisplay = TypeToken(
    size: 34,
    lineHeight: 40,
    weight: 'w800',
    letterSpacing: -0.8,
  );
  static const TypeToken typeHeadline = TypeToken(
    size: 26,
    lineHeight: 32,
    weight: 'w800',
    letterSpacing: -0.6,
  );
  static const TypeToken typeTitle = TypeToken(
    size: 22,
    lineHeight: 28,
    weight: 'w800',
    letterSpacing: -0.4,
  );
  static const TypeToken typeSubtitle = TypeToken(
    size: 17,
    lineHeight: 24,
    weight: 'w600',
    letterSpacing: -0.1,
  );
  static const TypeToken typeBody = TypeToken(
    size: 15,
    lineHeight: 22,
    weight: 'w400',
    letterSpacing: 0,
  );
  static const TypeToken typeCaption = TypeToken(
    size: 12,
    lineHeight: 16,
    weight: 'w500',
    letterSpacing: 0.1,
  );
  static const TypeToken typeOverline = TypeToken(
    size: 11,
    lineHeight: 14,
    weight: 'w700',
    letterSpacing: 0.6,
  );

  static const ElevationToken elevationNone = ElevationToken(
    blur: 0,
    offsetY: 0,
    alpha: 0,
  );
  static const ElevationToken elevationLow = ElevationToken(
    blur: 12,
    offsetY: 2,
    alpha: 0.08,
  );
  static const ElevationToken elevationCard = ElevationToken(
    blur: 24,
    offsetY: 8,
    alpha: 0.14,
  );
  static const ElevationToken elevationDialog = ElevationToken(
    blur: 40,
    offsetY: 18,
    alpha: 0.22,
  );
  static const ElevationToken elevationWear = ElevationToken(
    blur: 0,
    offsetY: 0,
    alpha: 0,
  );
  static const double scrimAlpha = 0.32;

  static const List<double> curveStandard = <double>[0.2, 0, 0, 1];
  static const List<double> curveEmphasized = <double>[0.2, 0, 0, 1];
  static const List<double> curveExit = <double>[0.4, 0, 1, 1];
  static const List<double> curveLinear = <double>[0, 0, 1, 1];
  static const double springStiffness = 380;
  static const double springDamping = 28;
  static const double springMass = 1;

  static const double a11yMinTouchTarget = 48;
  static const double a11yWearMinTouchTarget = 40;

  static ElevationToken elevationFor(DeviceVisualProfile profile) {
    switch (profile) {
      case DeviceVisualProfile.wideSlabPortrait:
      case DeviceVisualProfile.wideSlabLandscape:
        return elevationLow;
      case DeviceVisualProfile.wear:
        return elevationWear;
      case DeviceVisualProfile.standard:
      case DeviceVisualProfile.largeDisplay:
        return elevationCard;
    }
  }

  static double minimumTouchTargetFor(DeviceVisualProfile profile) =>
      profile == DeviceVisualProfile.wear
      ? a11yWearMinTouchTarget
      : a11yMinTouchTarget;
}

/// Resolved accessibility policy. It keeps high-contrast, reduced-motion and
/// system text scaling consistent across phone, foldable, desktop and watch
/// while letting each platform apply the outcome natively.
@immutable
class AccessibilityPolicy {
  const AccessibilityPolicy({
    required this.highContrast,
    required this.reduceMotion,
    required this.textScale,
    required this.glassEnabled,
    required this.minimumTouchTarget,
  });

  final bool highContrast;
  final bool reduceMotion;
  final double textScale;
  final bool glassEnabled;
  final double minimumTouchTarget;

  static const double minTextScale = 0.85;
  static const double maxTextScale = 2.0;
  static const double reduceMotionDurationScale = 0.01;

  static AccessibilityPolicy resolve({
    required bool highContrast,
    required bool reduceMotion,
    required double systemTextScale,
    required DeviceVisualProfile profile,
  }) {
    final scale = systemTextScale.isFinite
        ? systemTextScale.clamp(minTextScale, maxTextScale).toDouble()
        : 1.0;
    final glass = !highContrast && profile != DeviceVisualProfile.wear;
    return AccessibilityPolicy(
      highContrast: highContrast,
      reduceMotion: reduceMotion,
      textScale: scale,
      glassEnabled: glass,
      minimumTouchTarget: UnifiedDesignTokens.minimumTouchTargetFor(profile),
    );
  }

  Duration scaleDuration(Duration base) {
    if (!reduceMotion || base <= Duration.zero) {
      return base;
    }
    final scaled = (base.inMilliseconds * reduceMotionDurationScale).round();
    return Duration(milliseconds: math.max(1, scaled));
  }

  double scaleFont(double size) => size * textScale;
}
