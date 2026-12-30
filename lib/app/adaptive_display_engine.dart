import 'dart:math' as math;
import 'dart:ui' show DisplayFeature;

import 'package:countdown_days/app/device_capability.dart';
import 'package:countdown_days/app/device_capability_snapshot.dart';
import 'package:countdown_days/app/display_topology.dart';
import 'package:countdown_days/app/foldable_capability.dart';
import 'package:countdown_days/app/responsive_layout.dart';
import 'package:countdown_days/app/wide_slab_layout.dart';
import 'package:flutter/widgets.dart';

enum AdaptivePaneMode { single, dual, triple }

/// Complete layout decision derived from device capabilities and topology.
class AdaptiveDisplayPlan {
  const AdaptiveDisplayPlan({
    required this.snapshot,
    required this.capability,
    required this.topology,
    required this.wideSlab,
    required this.foldPlan,
    required this.layout,
    required this.paneMode,
    required this.showDetailPane,
    required this.showTimelinePane,
    required this.detailPaneWidth,
    required this.timelinePaneWidth,
    required this.paneGap,
    required this.goldenSlug,
  });

  /// The single revisioned capability input consumed by this plan.
  final DeviceCapabilitySnapshot snapshot;
  final DeviceCapability capability;
  final DisplayTopology topology;
  final WideSlabLayout wideSlab;
  final FoldableLayoutPlan foldPlan;
  final ResponsiveLayout layout;
  final AdaptivePaneMode paneMode;
  final bool showDetailPane;
  final bool showTimelinePane;
  final double detailPaneWidth;
  final double timelinePaneWidth;
  final double paneGap;
  final String goldenSlug;

  bool get isWideSlab => capability.screen.isWideSlab;
  bool get isDualPane => paneMode == AdaptivePaneMode.dual;
  bool get isTriplePane => paneMode == AdaptivePaneMode.triple;
  bool get hasCreaseAvoidance => topology.hasCreases && paneGap > 0;

  List<DisplayPaneAssignment> get paneAssignments => topology.paneAssignments;

  Map<String, dynamic> toDiagnosticJson() => <String, dynamic>{
    'paneMode': paneMode.name,
    'showDetailPane': showDetailPane,
    'showTimelinePane': showTimelinePane,
    'detailPaneWidth': detailPaneWidth,
    'timelinePaneWidth': timelinePaneWidth,
    'paneGap': paneGap,
    'goldenSlug': goldenSlug,
    'wideSlab': wideSlab.isWideSlab,
    'wideSlabAspectClass': wideSlab.aspectClass.name,
    'availableWidth': wideSlab.availableWidth,
    'availableHeight': wideSlab.availableHeight,
    'usesNavigationRail': layout.usesNavigationRail,
    'availableContentHeight': layout.availableContentHeight,
    'reason': _layoutReason(),
  };

  String _layoutReason() {
    if (snapshot.softwareKeyboardVisible) {
      return 'software-keyboard-visible-single-pane';
    }
    if (paneMode == AdaptivePaneMode.single) {
      if (capability.watch.isWatch) {
        return 'watch-single-pane';
      }
      if (topology.isTabletop) {
        return 'tabletop-single-pane';
      }
      if (!layout.hasKnownHeight) {
        return 'unknown-height-single-pane';
      }
      if (layout.availableContentHeight < 260) {
        return 'short-window-single-pane';
      }
      if ((layout.wideSlab?.availableWidth ?? snapshot.windowSize.width) <
          520) {
        return 'narrow-window-single-pane';
      }
      return 'single-pane';
    }
    return 'fold-topology-${paneMode.name}';
  }
}

/// Pure, testable layout engine. Platform adapters only supply capability
/// inputs (window metrics, fold geometry, window mode); the engine decides
/// how many panes to show and where. No brand or model name is ever read.
class AdaptiveDisplayEngine {
  const AdaptiveDisplayEngine._();

  static AdaptiveDisplayPlan resolve({
    required Size windowSize,
    double devicePixelRatio = 1,
    double textScale = 1,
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
    DeviceCapabilitySnapshot? capabilitySnapshot,
    DeviceCapabilitySignals signals = const DeviceCapabilitySignals(),
  }) {
    // In the running app every layout decision comes from the single
    // revisioned snapshot. Raw arguments are only a fallback for pure callers
    // and tests that do not mount DeviceCapabilityHost.
    if (capabilitySnapshot != null) {
      return resolveFromSnapshot(capabilitySnapshot);
    }
    final usableSnapshot = DeviceCapabilitySnapshotArbiter.resolve(
      input: DeviceCapabilityInput(
        windowSize: windowSize,
        displaySize: displaySize,
        devicePixelRatio: devicePixelRatio,
        padding: padding,
        viewInsets: viewInsets,
        displayFeatures: displayFeatures,
        foldSnapshot: foldSnapshot,
        foldRole: foldRole,
        isWatch: isWatch,
        watchShape: watchShape,
        isMultiWindow: isMultiWindow,
        isSplitScreen: isSplitScreen,
        isResizable: isResizable,
        textScale: textScale,
        signals: signals,
      ),
    );
    return resolveFromSnapshot(usableSnapshot);
  }

  /// Resolves layout strictly from [snapshot]. No MediaQuery, window metric or
  /// device heuristic is read again here, so keyboard insets, rotation, fold
  /// posture and external-display changes can only enter through the arbiter.
  static AdaptiveDisplayPlan resolveFromSnapshot(
    DeviceCapabilitySnapshot snapshot,
  ) {
    final localSnapshot = snapshot.foldSnapshot;
    final usableSnapshot = snapshot;
    final capability = usableSnapshot.capability;
    final topology = usableSnapshot.topology;
    final wideSlab = capability.screen.wideSlab;
    final base = ResponsiveLayout.fromWidth(
      usableSnapshot.windowSize.width,
      height: usableSnapshot.windowSize.height,
      textScale: usableSnapshot.textScale,
      padding: usableSnapshot.padding,
      viewInsets: usableSnapshot.viewInsets,
      wideSlab: wideSlab,
    );
    final foldPlan = FoldableLayoutPlan(base: base, snapshot: localSnapshot);
    final foldLimit = _paneLimitForTopology(topology);
    final layout = base.withFoldPanelLimit(foldLimit);
    final availableContentHeight = layout.availableContentHeight;
    final contentWidth = _contentWidth(
      layout,
      width: usableSnapshot.windowSize.width,
    );
    final availableWidth =
        layout.wideSlab?.availableWidth ?? usableSnapshot.windowSize.width;

    AdaptivePaneMode paneMode;
    if (usableSnapshot.softwareKeyboardVisible ||
        capability.watch.isWatch ||
        topology.isTabletop ||
        topology.paneAssignments.isEmpty ||
        !layout.hasKnownHeight ||
        availableContentHeight < 260 ||
        availableWidth < 520) {
      paneMode = AdaptivePaneMode.single;
    } else if (topology.isTriplePanel && contentWidth >= 720) {
      paneMode = AdaptivePaneMode.triple;
    } else if (topology.isDualPanel && contentWidth >= 480) {
      paneMode = AdaptivePaneMode.dual;
    } else if (topology.isTriplePanel && contentWidth >= 480) {
      // A tri-fold half-opened / partially folded window still has a useful
      // list + detail pairing even when the third pane cannot fit.
      paneMode = AdaptivePaneMode.dual;
    } else {
      paneMode = AdaptivePaneMode.single;
    }

    final double detailPaneWidth;
    final double timelinePaneWidth;
    if (paneMode == AdaptivePaneMode.triple) {
      detailPaneWidth = (contentWidth * 0.28).clamp(220.0, 340.0).toDouble();
      timelinePaneWidth = (contentWidth * 0.25).clamp(200.0, 300.0).toDouble();
    } else if (paneMode == AdaptivePaneMode.dual) {
      detailPaneWidth = (contentWidth * 0.40).clamp(240.0, 380.0).toDouble();
      timelinePaneWidth = 0;
    } else {
      detailPaneWidth = 0;
      timelinePaneWidth = 0;
    }
    // Panels already exclude the crease band; leave an explicit gutter so no
    // text, button or interactive control can overlap the hinge safety band.
    final creaseGap = topology.verticalCreaseGap;
    final paneGap = paneMode != AdaptivePaneMode.single
        ? math.max(creaseGap > 0 ? creaseGap : 12.0, 12.0)
        : 0.0;

    final goldenSlug = capability.watch.isWatch
        ? (capability.watch.isRound ? 'watch_round' : 'watch_square')
        : paneMode == AdaptivePaneMode.triple
        ? 'triple_panel_${topology.posture.name}'
        : paneMode == AdaptivePaneMode.dual
        ? 'dual_panel_${topology.posture.name}'
        : wideSlab.goldenSlug;

    return AdaptiveDisplayPlan(
      snapshot: usableSnapshot,
      capability: capability,
      topology: topology,
      wideSlab: wideSlab,
      foldPlan: foldPlan,
      layout: layout,
      paneMode: paneMode,
      showDetailPane: paneMode != AdaptivePaneMode.single,
      showTimelinePane: paneMode == AdaptivePaneMode.triple,
      detailPaneWidth: detailPaneWidth,
      timelinePaneWidth: timelinePaneWidth,
      paneGap: paneGap,
      goldenSlug: goldenSlug,
    );
  }

  static int? _paneLimitForTopology(DisplayTopology topology) {
    if (!topology.hasCreases) {
      return null;
    }
    if (topology.isTabletop) {
      return 1;
    }
    return math.max(1, topology.panelCount);
  }

  static double _contentWidth(
    ResponsiveLayout layout, {
    required double width,
  }) {
    final navigation = layout.usesNavigationRail ? layout.railMinWidth : 0.0;
    final available = layout.wideSlab?.availableWidth ?? width;
    return math.max(0, available - navigation);
  }
}
