import 'dart:ui' show DisplayFeature;

import 'package:countdown_days/app/foldable_capability.dart';
import 'package:countdown_days/app/wide_slab_layout.dart';
import 'package:flutter/widgets.dart';

/// Logical screen family derived from geometry, never from a brand/model.
enum ScreenForm { standardSlab, wideSlab, largeDisplay }

/// Foldable display role. The engine receives this from a platform adapter or
/// infers it from geometry; layout code never reads a device model name.
enum FoldDisplayRole { unknown, innerDisplay, outerDisplay }

enum FoldPanelMode { none, dualPanel, triplePanel }

enum WatchDisplayShape { round, square }

class ScreenCapability {
  const ScreenCapability({
    required this.form,
    required this.logicalSize,
    required this.density,
    required this.wideSlab,
  });

  final ScreenForm form;
  final Size logicalSize;
  final double density;
  final WideSlabLayout wideSlab;

  Size get physicalSize =>
      Size(logicalSize.width * density, logicalSize.height * density);
  double get aspectRatio => wideSlab.aspectRatio;
  double get shortestSide => wideSlab.shortestSide;
  bool get isWideSlab => form == ScreenForm.wideSlab;
  bool get isLargeDisplay => form == ScreenForm.largeDisplay;
}

class FoldCapability {
  const FoldCapability({
    required this.hasFoldGeometry,
    required this.displayRole,
    required this.panelMode,
    required this.panelCount,
    required this.hasVerticalCrease,
    required this.hasHorizontalCrease,
    required this.posture,
    required this.formFactor,
    required this.creaseBands,
  });

  final bool hasFoldGeometry;
  final FoldDisplayRole displayRole;
  final FoldPanelMode panelMode;
  final int panelCount;
  final bool hasVerticalCrease;
  final bool hasHorizontalCrease;
  final FoldPosture posture;
  final FoldPanelFormFactor formFactor;
  final List<Rect> creaseBands;

  bool get isFoldable => hasFoldGeometry || panelMode != FoldPanelMode.none;
  bool get isInnerDisplay => displayRole == FoldDisplayRole.innerDisplay;
  bool get isOuterDisplay => displayRole == FoldDisplayRole.outerDisplay;
  bool get isDualPanel => panelMode == FoldPanelMode.dualPanel;
  bool get isTriplePanel => panelMode == FoldPanelMode.triplePanel;
  bool get isHalfOpened => posture == FoldPosture.halfOpened;
}

class WatchCapability {
  const WatchCapability({
    required this.isWatch,
    required this.shape,
    required this.logicalSize,
  });

  final bool isWatch;
  final WatchDisplayShape shape;
  final Size logicalSize;

  bool get isRound => shape == WatchDisplayShape.round;
  bool get isSquare => shape == WatchDisplayShape.square;
  bool get isSmallScreen => isWatch && logicalSize.shortestSide < 220;
}

class WindowCapability {
  const WindowCapability({
    required this.windowSize,
    required this.availableSize,
    required this.density,
    required this.isMultiWindow,
    required this.isSplitScreen,
    required this.isResizable,
  });

  final Size windowSize;
  final Size availableSize;
  final double density;
  final bool isMultiWindow;
  final bool isSplitScreen;
  final bool isResizable;
}

/// Unified capability snapshot consumed by the adaptive display engine.
class DeviceCapability {
  const DeviceCapability({
    required this.screen,
    required this.fold,
    required this.watch,
    required this.window,
  });

  factory DeviceCapability.resolve({
    required Size windowSize,
    double devicePixelRatio = 1,
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
    List<DisplayFeature> displayFeatures = const <DisplayFeature>[],
    FoldableSnapshot? foldSnapshot,
    FoldDisplayRole? foldRole,
    bool isWatch = false,
    WatchDisplayShape watchShape = WatchDisplayShape.round,
    bool? isMultiWindow,
    bool? isSplitScreen,
    bool isResizable = true,
    Size? displaySize,
  }) {
    final snapshot =
        foldSnapshot ??
        resolveFoldableSnapshot(
          windowSize: windowSize,
          displayFeatures: displayFeatures,
          padding: padding,
          viewInsets: viewInsets,
        );
    final wideSlab = WideSlabLayout.detect(
      windowSize: windowSize,
      devicePixelRatio: devicePixelRatio,
      padding: padding,
      viewInsets: viewInsets,
      isMultiWindow: isMultiWindow ?? false,
      isSplitScreen: isSplitScreen ?? false,
    );

    final foldableScreen = snapshot.hasFoldGeometry || snapshot.panelCount > 1;
    final ScreenForm form;
    if (isWatch) {
      form = ScreenForm.standardSlab;
    } else if (foldableScreen || wideSlab.isLargeDisplay) {
      form = ScreenForm.largeDisplay;
    } else if (wideSlab.isWideSlab) {
      form = ScreenForm.wideSlab;
    } else {
      form = ScreenForm.standardSlab;
    }

    final FoldDisplayRole role;
    if (foldRole != null) {
      role = foldRole;
    } else if (!foldableScreen) {
      role = FoldDisplayRole.unknown;
    } else if (snapshot.posture == FoldPosture.folded ||
        (snapshot.features.isNotEmpty &&
            snapshot.panels.length <= 1 &&
            snapshot.windowSize.width < 600)) {
      role = FoldDisplayRole.outerDisplay;
    } else {
      role = FoldDisplayRole.innerDisplay;
    }

    final FoldPanelMode panelMode;
    if (!foldableScreen || role == FoldDisplayRole.outerDisplay) {
      panelMode = FoldPanelMode.none;
    } else if (snapshot.panelCount >= 3 ||
        snapshot.formFactor == FoldPanelFormFactor.triFold) {
      panelMode = FoldPanelMode.triplePanel;
    } else if (snapshot.panelCount >= 2 ||
        snapshot.formFactor == FoldPanelFormFactor.dualScreen) {
      panelMode = FoldPanelMode.dualPanel;
    } else {
      panelMode = FoldPanelMode.none;
    }

    final visibleFeatures = snapshot.features;
    final fold = FoldCapability(
      hasFoldGeometry: snapshot.hasFoldGeometry,
      displayRole: role,
      panelMode: panelMode,
      panelCount: snapshot.panelCount,
      hasVerticalCrease: visibleFeatures.any(
        (feature) => feature.isVerticalAxis,
      ),
      hasHorizontalCrease: visibleFeatures.any(
        (feature) => !feature.isVerticalAxis,
      ),
      posture: snapshot.posture,
      formFactor: snapshot.formFactor,
      creaseBands: snapshot.hingeBands,
    );

    final available = Size(
      (windowSize.width - padding.horizontal).clamp(0.0, double.infinity),
      (windowSize.height - padding.vertical - viewInsets.bottom).clamp(
        0.0,
        double.infinity,
      ),
    );
    final windowedFromDisplay =
        displaySize != null &&
        displaySize.width > 0 &&
        displaySize.height > 0 &&
        (windowSize.width < displaySize.width - 1 ||
            windowSize.height < displaySize.height - 1);
    final splitFromDisplay =
        windowedFromDisplay &&
        (windowSize.height <= displaySize.height * 0.86 ||
            windowSize.width <= displaySize.width * 0.74);
    final multiWindow = isMultiWindow ?? windowedFromDisplay;
    final splitScreen = isSplitScreen ?? splitFromDisplay;

    return DeviceCapability(
      screen: ScreenCapability(
        form: form,
        logicalSize: Size(windowSize.width, windowSize.height),
        density: devicePixelRatio,
        wideSlab: wideSlab,
      ),
      fold: fold,
      watch: WatchCapability(
        isWatch: isWatch,
        shape: isWatch ? watchShape : WatchDisplayShape.square,
        logicalSize: Size(windowSize.width, windowSize.height),
      ),
      window: WindowCapability(
        windowSize: Size(windowSize.width, windowSize.height),
        availableSize: available,
        density: devicePixelRatio,
        isMultiWindow: multiWindow,
        isSplitScreen: splitScreen,
        isResizable: isResizable,
      ),
    );
  }

  final ScreenCapability screen;
  final FoldCapability fold;
  final WatchCapability watch;
  final WindowCapability window;
}
