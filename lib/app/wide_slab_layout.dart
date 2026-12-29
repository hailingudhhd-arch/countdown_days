import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Aspect class of a non-foldable slab window.
///
/// This is intentionally based on the **usable window geometry**, never on a
/// brand or model name. A wide slab is a portrait/landscape phone-sized window
/// whose short side is 400–599dp and whose long/short ratio stays between
/// 1.25 and 1.85. Ordinary tall phones (roughly 2.0–2.3) and tablets/desktops
/// (short side >= 600dp) do not qualify.
enum SlabAspectClass { standard, widePortrait, wideLandscape, largeDisplay }

/// Geometry-derived strategy for wide slab phones such as 16:10 devices.
///
/// The regular responsive layout remains the source of navigational truth;
/// this strategy supplies dedicated content metrics so a wide slab does not
/// look like a horizontally stretched ordinary phone.
class WideSlabLayout {
  const WideSlabLayout({
    required this.windowSize,
    required this.devicePixelRatio,
    required this.padding,
    required this.viewInsets,
    required this.isMultiWindow,
    required this.isSplitScreen,
    required this.isWideSlab,
    required this.aspectClass,
    required this.shortestSide,
    required this.longestSide,
    required this.aspectRatio,
    required this.availableWidth,
    required this.availableHeight,
  });

  factory WideSlabLayout.detect({
    required Size windowSize,
    double devicePixelRatio = 1,
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
    bool isMultiWindow = false,
    bool isSplitScreen = false,
  }) {
    final width = windowSize.width.isFinite && windowSize.width > 0
        ? windowSize.width
        : 0.0;
    final height = windowSize.height.isFinite && windowSize.height > 0
        ? windowSize.height
        : 0.0;
    final safeSize = Size(width, height);
    final shortest = math.min(width, height);
    final longest = math.max(width, height);
    final ratio = shortest > 0 ? longest / shortest : 0.0;
    final availableWidth = math.max(0.0, width - padding.horizontal);
    final availableHeight = math.max(
      0.0,
      height - padding.vertical - math.max(0.0, viewInsets.bottom),
    );
    final isLargeDisplay =
        shortest >= minLargeDisplayShortSide ||
        (isMultiWindow && shortest >= minLargeDisplayShortSide) ||
        isSplitScreen && availableWidth >= minLargeDisplayShortSide;
    final isWide =
        !isLargeDisplay &&
        shortest >= minWideSlabShortSide &&
        shortest < maxWideSlabShortSide &&
        ratio >= minWideSlabAspectRatio &&
        ratio <= maxWideSlabAspectRatio &&
        availableWidth >= minWideSlabAvailableWidth &&
        availableHeight >= minWideSlabAvailableHeight;
    final SlabAspectClass aspectClass;
    if (isLargeDisplay) {
      aspectClass = SlabAspectClass.largeDisplay;
    } else if (isWide) {
      aspectClass = height >= width
          ? SlabAspectClass.widePortrait
          : SlabAspectClass.wideLandscape;
    } else {
      aspectClass = SlabAspectClass.standard;
    }
    return WideSlabLayout(
      windowSize: safeSize,
      devicePixelRatio: devicePixelRatio.isFinite && devicePixelRatio > 0
          ? devicePixelRatio
          : 1,
      padding: padding,
      viewInsets: viewInsets,
      isMultiWindow: isMultiWindow,
      isSplitScreen: isSplitScreen,
      isWideSlab: isWide,
      aspectClass: aspectClass,
      shortestSide: shortest,
      longestSide: longest,
      aspectRatio: ratio,
      availableWidth: availableWidth,
      availableHeight: availableHeight,
    );
  }

  static const double minWideSlabShortSide = 400;
  static const double maxWideSlabShortSide = 600;
  static const double minLargeDisplayShortSide = 600;
  static const double minWideSlabAspectRatio = 1.25;
  static const double maxWideSlabAspectRatio = 1.85;
  static const double minWideSlabAvailableWidth = 360;
  static const double minWideSlabAvailableHeight = 320;

  static const double minCardWidth = 280;
  static const double gridGap = 12;
  static const double minGridHeight = 320;

  final Size windowSize;
  final double devicePixelRatio;
  final EdgeInsets padding;
  final EdgeInsets viewInsets;
  final bool isMultiWindow;
  final bool isSplitScreen;
  final bool isWideSlab;
  final SlabAspectClass aspectClass;
  final double shortestSide;
  final double longestSide;
  final double aspectRatio;
  final double availableWidth;
  final double availableHeight;

  bool get portrait => windowSize.height >= windowSize.width;
  bool get landscape => !portrait;
  bool get isLargeDisplay => aspectClass == SlabAspectClass.largeDisplay;

  /// Logical-density bucket for diagnostics/diagnostics/testing. Layout still
  /// consumes logical dp; physical density is never used as a model proxy.
  String get densityClass {
    if (devicePixelRatio < 2) {
      return 'compact';
    }
    if (devicePixelRatio <= 3) {
      return 'standard';
    }
    return 'dense';
  }

  double get pageHorizontalPadding {
    if (!isWideSlab) {
      return 20;
    }
    return portrait ? 16 : 14;
  }

  /// Maximum width of a single readable column on a wide slab. This prevents
  /// cards from being stretched edge-to-edge while retaining room for actions.
  double get contentMaxWidth {
    if (!isWideSlab) {
      return 1720;
    }
    return portrait ? 460 : 760;
  }

  double get cardMaxWidth {
    if (!isWideSlab) {
      return double.infinity;
    }
    return portrait ? 440 : 460;
  }

  double get gridExtent => isWideSlab ? 288 : 336;

  double get gridSpacing => isWideSlab ? gridGap : 14;

  /// Number of readable card columns for the available content width.
  ///
  /// A wide slab never squeezes cards below [minCardWidth]. That means a
  /// 440dp portrait device keeps one column, while a 700dp landscape window
  /// (after the navigation rail) receives two comfortable columns.
  int gridColumnsFor({
    required double availableWidth,
    required double availableHeight,
  }) {
    if (!isWideSlab ||
        isSplitScreen ||
        availableHeight < minGridHeight ||
        availableWidth <= 0) {
      return 1;
    }
    final fitting = ((availableWidth + gridGap) / (minCardWidth + gridGap))
        .floor();
    if (fitting < 2) {
      return 1;
    }
    return math.min(3, fitting);
  }

  /// Stable key used to keep separate golden screenshot baselines per aspect.
  String get goldenSlug => switch (aspectClass) {
    SlabAspectClass.standard =>
      portrait ? 'standard_slab_portrait' : 'standard_slab_landscape',
    SlabAspectClass.widePortrait => 'wide_slab_portrait',
    SlabAspectClass.wideLandscape => 'wide_slab_landscape',
    SlabAspectClass.largeDisplay =>
      portrait ? 'large_display_portrait' : 'large_display_landscape',
  };
}
