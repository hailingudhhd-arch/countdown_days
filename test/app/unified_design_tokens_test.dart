import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/app/device_design_tokens.dart';
import 'package:countdown_days/app/unified_design_tokens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Map<String, dynamic> tokens;

  setUpAll(() {
    tokens = jsonDecode(
      File('shared_contracts/contracts/design-tokens.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('spacing, typography, elevation and accessibility mirror contract', () {
    final spacing = tokens['spacingScale'] as Map<String, dynamic>;
    expect(spacing['xs'], UnifiedDesignTokens.spacingXs);
    expect(spacing['sm'], UnifiedDesignTokens.spacingSm);
    expect(spacing['md'], UnifiedDesignTokens.spacingMd);
    expect(spacing['lg'], UnifiedDesignTokens.spacingLg);
    expect(spacing['xl'], UnifiedDesignTokens.spacingXl);
    expect(spacing['xxl'], UnifiedDesignTokens.spacingXxl);

    final type = tokens['typographyScale'] as Map<String, dynamic>;
    final title = type['title'] as Map<String, dynamic>;
    expect(title['size'], UnifiedDesignTokens.typeTitle.size);
    expect(title['lineHeight'], UnifiedDesignTokens.typeTitle.lineHeight);
    expect(title['weight'], UnifiedDesignTokens.typeTitle.weight);
    expect(title['letterSpacing'], UnifiedDesignTokens.typeTitle.letterSpacing);
    final body = type['body'] as Map<String, dynamic>;
    expect(body['size'], UnifiedDesignTokens.typeBody.size);
    expect(body['lineHeight'], UnifiedDesignTokens.typeBody.lineHeight);

    final elevation = tokens['elevation'] as Map<String, dynamic>;
    final card = elevation['card'] as Map<String, dynamic>;
    expect(card['blur'], UnifiedDesignTokens.elevationCard.blur);
    expect(card['offsetY'], UnifiedDesignTokens.elevationCard.offsetY);
    expect(card['alpha'], UnifiedDesignTokens.elevationCard.alpha);
    expect(elevation['scrimAlpha'], UnifiedDesignTokens.scrimAlpha);

    final a11y = tokens['accessibility'] as Map<String, dynamic>;
    expect(a11y['minimumTouchTarget'], UnifiedDesignTokens.a11yMinTouchTarget);
    expect(
      a11y['wearMinimumTouchTarget'],
      UnifiedDesignTokens.a11yWearMinTouchTarget,
    );
    expect(
      (tokens['motionCurves'] as Map<String, dynamic>)['standard'],
      UnifiedDesignTokens.curveStandard,
    );
  });

  test('accessibility policy clamps text scale and honors reduced motion', () {
    final normal = AccessibilityPolicy.resolve(
      highContrast: false,
      reduceMotion: false,
      systemTextScale: 1.15,
      profile: DeviceVisualProfile.standard,
    );
    expect(normal.textScale, 1.15);
    expect(normal.scaleFont(20), closeTo(23, 0.001));
    expect(normal.glassEnabled, isTrue);
    expect(
      normal.scaleDuration(const Duration(milliseconds: 240)),
      const Duration(milliseconds: 240),
    );
    expect(normal.minimumTouchTarget, 48);

    final high = AccessibilityPolicy.resolve(
      highContrast: true,
      reduceMotion: true,
      systemTextScale: 5,
      profile: DeviceVisualProfile.wear,
    );
    expect(high.textScale, AccessibilityPolicy.maxTextScale);
    expect(high.glassEnabled, isFalse);
    expect(high.minimumTouchTarget, 40);
    expect(
      high.scaleDuration(const Duration(milliseconds: 240)),
      const Duration(milliseconds: 2),
    );
    expect(high.scaleDuration(Duration.zero), Duration.zero);
  });

  test('device elevation and touch targets follow visual profile', () {
    expect(
      UnifiedDesignTokens.elevationFor(DeviceVisualProfile.wear),
      UnifiedDesignTokens.elevationWear,
    );
    expect(
      UnifiedDesignTokens.elevationFor(DeviceVisualProfile.wideSlabPortrait),
      UnifiedDesignTokens.elevationLow,
    );
    expect(
      UnifiedDesignTokens.elevationFor(DeviceVisualProfile.largeDisplay),
      UnifiedDesignTokens.elevationCard,
    );
    expect(UnifiedDesignTokens.elevationWear.isFlat, isTrue);
  });
}
