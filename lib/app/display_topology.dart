import 'dart:math' as math;

import 'package:countdown_days/app/device_capability.dart';
import 'package:countdown_days/app/foldable_capability.dart';
import 'package:flutter/widgets.dart';

enum DisplayPanelRole { primary, inner, outer }

enum AdaptivePaneRole { list, detail, timeline }

/// One independent physical display region (inner panel, outer screen or one
/// foldable panel) after crease bands have been removed.
class DisplayPanel {
  const DisplayPanel({
    required this.index,
    required this.role,
    required this.bounds,
    required this.isPrimary,
  });

  final int index;
  final DisplayPanelRole role;
  final Rect bounds;
  final bool isPrimary;

  @override
  bool operator ==(Object other) =>
      other is DisplayPanel &&
      other.index == index &&
      other.role == role &&
      other.bounds == bounds &&
      other.isPrimary == isPrimary;

  @override
  int get hashCode => Object.hash(index, role, bounds, isPrimary);
}

class DisplayPaneAssignment {
  const DisplayPaneAssignment({
    required this.role,
    required this.panelIndex,
    required this.bounds,
  });

  final AdaptivePaneRole role;
  final int panelIndex;
  final Rect bounds;
}

/// Unified topology description for regular slabs, dual-panel foldables and
/// tri-fold devices.
///
/// Inner panels, outer display and crease bands are first-class inputs. Widgets
/// consume the resulting pane assignments and never inspect device brands.
class DisplayTopology {
  const DisplayTopology({
    required this.windowSize,
    required this.panels,
    required this.creaseBands,
    required this.posture,
    required this.panelMode,
    required this.activeRole,
    required this.hasVerticalCrease,
    required this.hasHorizontalCrease,
    required this.outerDisplayBounds,
  });

  factory DisplayTopology.fromCapability(
    DeviceCapability capability,
    FoldableSnapshot snapshot,
  ) {
    final fullRect = Offset.zero & snapshot.windowSize;
    final role = capability.fold.displayRole;
    final isOuter = role == FoldDisplayRole.outerDisplay;
    final List<DisplayPanel> panels;
    if (isOuter || !capability.fold.hasFoldGeometry) {
      panels = <DisplayPanel>[
        DisplayPanel(
          index: 0,
          role: isOuter ? DisplayPanelRole.outer : DisplayPanelRole.primary,
          bounds: fullRect,
          isPrimary: true,
        ),
      ];
    } else if (snapshot.panels.isEmpty) {
      panels = <DisplayPanel>[
        DisplayPanel(
          index: 0,
          role: DisplayPanelRole.inner,
          bounds: fullRect,
          isPrimary: true,
        ),
      ];
    } else {
      panels = <DisplayPanel>[
        for (final panel in snapshot.panels)
          DisplayPanel(
            index: panel.index,
            role: DisplayPanelRole.inner,
            bounds: panel.bounds,
            isPrimary: panel.index == 0,
          ),
      ];
    }
    return DisplayTopology(
      windowSize: snapshot.windowSize,
      panels: List<DisplayPanel>.unmodifiable(panels),
      creaseBands: List<Rect>.unmodifiable(
        isOuter ? const <Rect>[] : snapshot.hingeBands,
      ),
      posture: snapshot.posture,
      panelMode: capability.fold.panelMode,
      activeRole: isOuter ? DisplayPanelRole.outer : panels.first.role,
      hasVerticalCrease: !isOuter && capability.fold.hasVerticalCrease,
      hasHorizontalCrease: !isOuter && capability.fold.hasHorizontalCrease,
      outerDisplayBounds: isOuter ? fullRect : null,
    );
  }

  final Size windowSize;
  final List<DisplayPanel> panels;
  final List<Rect> creaseBands;
  final FoldPosture posture;
  final FoldPanelMode panelMode;
  final DisplayPanelRole activeRole;
  final bool hasVerticalCrease;
  final bool hasHorizontalCrease;

  /// Bounds of the outer display when the active topology is the outer screen.
  /// Inner/outer switching is a normal topology change, not a new app session.
  final Rect? outerDisplayBounds;

  int get panelCount => panels.length;
  bool get isFolded => posture == FoldPosture.folded;
  bool get isHalfOpened => posture == FoldPosture.halfOpened;
  bool get isDualPanel => panelMode == FoldPanelMode.dualPanel;
  bool get isTriplePanel => panelMode == FoldPanelMode.triplePanel;
  bool get hasCreases => creaseBands.isNotEmpty;
  bool get isTabletop => isHalfOpened && hasHorizontalCrease;
  bool get isInnerDisplay => activeRole == DisplayPanelRole.inner;

  Rect get activeDisplayRect =>
      panels.isEmpty ? Offset.zero & windowSize : panels.first.bounds;

  /// Rects that contain no hinge/crease band and are safe for text/controls.
  List<Rect> get safeContentRects =>
      panels.map((panel) => panel.bounds).toList(growable: false);

  /// Pane assignment for the current topology.
  ///
  /// Tabletop posture (horizontal hinge half-opened) keeps one readable pane;
  /// a flat dual-panel device assigns list + detail; a tri-fold assigns
  /// list + detail + timeline.
  List<DisplayPaneAssignment> get paneAssignments {
    if (panels.isEmpty || isTabletop) {
      return const <DisplayPaneAssignment>[];
    }
    if (isTriplePanel && panels.length >= 3) {
      return <DisplayPaneAssignment>[
        DisplayPaneAssignment(
          role: AdaptivePaneRole.list,
          panelIndex: panels[0].index,
          bounds: panels[0].bounds,
        ),
        DisplayPaneAssignment(
          role: AdaptivePaneRole.detail,
          panelIndex: panels[1].index,
          bounds: panels[1].bounds,
        ),
        DisplayPaneAssignment(
          role: AdaptivePaneRole.timeline,
          panelIndex: panels[2].index,
          bounds: panels[2].bounds,
        ),
      ];
    }
    if (isDualPanel && panels.length >= 2) {
      return <DisplayPaneAssignment>[
        DisplayPaneAssignment(
          role: AdaptivePaneRole.list,
          panelIndex: panels[0].index,
          bounds: panels[0].bounds,
        ),
        DisplayPaneAssignment(
          role: AdaptivePaneRole.detail,
          panelIndex: panels[1].index,
          bounds: panels[1].bounds,
        ),
      ];
    }
    return const <DisplayPaneAssignment>[];
  }

  DisplayPanel? panelAt(Offset point) {
    for (final panel in panels) {
      if (panel.bounds.contains(point)) {
        return panel;
      }
    }
    return null;
  }

  /// True when a rectangle would intersect a crease band. Callers should move
  /// important text, buttons and interactive controls into a panel instead.
  bool intersectsCrease(Rect rect) {
    for (final band in creaseBands) {
      if (band.overlaps(rect)) {
        return true;
      }
    }
    return false;
  }

  double get verticalCreaseGap {
    var gap = 0.0;
    for (final band in creaseBands) {
      if (band.height >= band.width) {
        gap = math.max(gap, band.width);
      }
    }
    return gap;
  }

  double get horizontalCreaseGap {
    var gap = 0.0;
    for (final band in creaseBands) {
      if (band.width > band.height) {
        gap = math.max(gap, band.height);
      }
    }
    return gap;
  }

  /// Clips [rect] into the active safe panel when it is entirely inside one
  /// panel; otherwise returns all non-overlapping panel intersections.
  List<Rect> safeRectsFor(Rect rect) {
    final result = <Rect>[];
    for (final panel in panels) {
      final intersection = panel.bounds.intersect(rect);
      if (intersection.width > 0 && intersection.height > 0) {
        result.add(intersection);
      }
    }
    return result;
  }
}
