import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/app/responsive_layout.dart';
import 'package:flutter_test/flutter_test.dart';

String _hex(int argb) {
  final alpha = (argb >> 24) & 0xFF;
  final rgb = (argb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase();
  if (alpha == 0xFF) {
    return '#$rgb';
  }
  return '#${alpha.toRadixString(16).padLeft(2, '0').toUpperCase()}$rgb';
}

void main() {
  late Map<String, dynamic> tokens;

  setUpAll(() {
    tokens = jsonDecode(
      File('shared_contracts/contracts/design-tokens.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  test('shared design tokens mirror Flutter radii, spacing and motion', () {
    final radii = tokens['radii'] as Map<String, dynamic>;
    expect(radii['pill'], GlassDesign.pillRadius.x);
    expect(radii['header'], GlassDesign.headerRadius.topLeft.x);
    expect(radii['card'], GlassDesign.cardRadius.topLeft.x);
    expect(radii['badge'], GlassDesign.badgeRadius.topLeft.x);

    final spacing = tokens['spacing'] as Map<String, dynamic>;
    expect(spacing['pageHorizontal'], GlassDesign.pagePadding.left);
    expect(spacing['card'], GlassDesign.cardPadding.left);

    final motion = tokens['motion'] as Map<String, dynamic>;
    expect(motion['pressMs'], GlassDesign.pressDuration.inMilliseconds);
    expect(motion['hoverMs'], GlassDesign.hoverDuration.inMilliseconds);
  });

  test('shared design tokens mirror every Flutter responsive breakpoint', () {
    final b = tokens['breakpoints'] as Map<String, dynamic>;
    expect(b['compactTabletMinWidth'], AppBreakpoints.compactTabletMinWidth);
    expect(b['tabletMinWidth'], AppBreakpoints.tabletMinWidth);
    expect(b['desktopMinWidth'], AppBreakpoints.desktopMinWidth);
    expect(b['eventGridMinWidth'], AppBreakpoints.eventGridMinWidth);
    expect(
      b['minimumWindowHeightForMultiPaneHome'],
      AppBreakpoints.minimumWindowHeightForMultiPaneHome,
    );
    expect(
      b['minimumContentHeightForMultiPaneHome'],
      AppBreakpoints.minimumContentHeightForMultiPaneHome,
    );
    expect(
      b['minimumWindowHeightForSplitCalendar'],
      AppBreakpoints.minimumWindowHeightForSplitCalendar,
    );
    expect(
      b['minimumContentHeightForSplitCalendar'],
      AppBreakpoints.minimumContentHeightForSplitCalendar,
    );
    expect(
      b['minimumWindowHeightForEventGrid'],
      AppBreakpoints.minimumWindowHeightForEventGrid,
    );
    expect(
      b['minimumContentHeightForEventGrid'],
      AppBreakpoints.minimumContentHeightForEventGrid,
    );
    expect(
      b['minimumWindowHeightForEditorSidePanel'],
      AppBreakpoints.minimumWindowHeightForEditorSidePanel,
    );
    expect(
      b['minimumContentHeightForEditorSidePanel'],
      AppBreakpoints.minimumContentHeightForEditorSidePanel,
    );
    expect(
      b['minimumAvailableHeightForExtendedRail'],
      AppBreakpoints.minimumAvailableHeightForExtendedRail,
    );
    expect(b['homeHeaderHeight'], AppBreakpoints.homeHeaderHeight);
    expect(
      b['mobileNavigationBarHeight'],
      AppBreakpoints.mobileNavigationBarHeight,
    );
    expect(
      b['keyboardVisibilityThreshold'],
      AppBreakpoints.keyboardVisibilityThreshold,
    );
  });

  test('shared design tokens mirror Flutter theme gradients', () {
    final themes = tokens['themes'] as Map<String, dynamic>;
    for (final theme in GlassVisualTheme.values) {
      final expected = themes[theme.name] as Map<String, dynamic>;
      expect(expected['label'], theme.label);
      expect(expected['seed'], _hex(theme.seedColor.toARGB32()));
      expect(
        (expected['gradient'] as List<dynamic>).cast<String>(),
        theme.gradient.colors.map((c) => _hex(c.toARGB32())).toList(),
      );
      expect(
        (expected['stops'] as List<dynamic>).cast<num>(),
        theme.gradient.stops,
      );
    }
    expect(
      (tokens['brandHighlight'] as List<dynamic>).cast<String>(),
      GlassDesign.brandHighlight.colors.map((c) => _hex(c.toARGB32())).toList(),
    );
  });
}

// Extended device-profile contract checks live in a separate test below so the
// original assertions above stay byte-for-byte focused on the base tokens.
