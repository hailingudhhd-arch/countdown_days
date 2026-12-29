import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:countdown_days/app/responsive_layout.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Logical posture reported by a foldable display.
///
/// Flutter's engine currently reports flat and half-opened postures on
/// platforms that expose display features. `folded`, `tent` and `unknown` are
/// retained so native adapters (for example HarmonyOS or an Android
/// WindowManager channel) can supply richer classifications without changing
/// any consumer.
enum FoldPosture { flat, halfOpened, folded, tent, unknown }

/// Geometric class derived from the number of hinge/fold regions and usable
/// panels. No physical resolution or device model is ever hard-coded.
enum FoldPanelFormFactor { single, dualScreen, triFold, multiPanel }

enum FoldWindowEventType {
  windowMetricsChanged,
  geometryChanged,
  postureChanged,
  formFactorChanged,
}

/// One fold or hinge reported by the platform display-feature API.
class FoldFeatureGeometry {
  const FoldFeatureGeometry({
    required this.bounds,
    required this.type,
    required this.state,
  });

  final Rect bounds;
  final ui.DisplayFeatureType type;
  final ui.DisplayFeatureState state;

  bool get isHinge => type == ui.DisplayFeatureType.hinge;
  bool get isFold => type == ui.DisplayFeatureType.fold;

  /// A fold or hinge that runs vertically separates left/right panels.
  /// A horizontal one separates top/bottom panels.
  bool get isVerticalAxis => bounds.height >= bounds.width;

  FoldPosture get posture => switch (state) {
    ui.DisplayFeatureState.postureFlat => FoldPosture.flat,
    ui.DisplayFeatureState.postureHalfOpened => FoldPosture.halfOpened,
    ui.DisplayFeatureState.unknown => FoldPosture.unknown,
  };

  @override
  bool operator ==(Object other) {
    return other is FoldFeatureGeometry &&
        other.bounds == bounds &&
        other.type == type &&
        other.state == state;
  }

  @override
  int get hashCode => Object.hash(bounds, type, state);

  @override
  String toString() => 'FoldFeatureGeometry($type, $state, $bounds)';
}

/// A contiguous usable screen region after hinge/fold bands are removed.
class FoldPanelRegion {
  const FoldPanelRegion({required this.index, required this.bounds});

  final int index;
  final Rect bounds;

  @override
  bool operator ==(Object other) {
    return other is FoldPanelRegion &&
        other.index == index &&
        other.bounds == bounds;
  }

  @override
  int get hashCode => Object.hash(index, bounds);

  @override
  String toString() => 'FoldPanelRegion($index, $bounds)';
}

/// Immutable geometry snapshot for the current window.
///
/// Normal single-screen devices produce [FoldableSnapshot.single] with no
/// hinge bands; every downstream layout then degrades to the regular
/// width/height responsive presentation.
class FoldableSnapshot {
  const FoldableSnapshot({
    required this.windowSize,
    required this.features,
    required this.panels,
    required this.hingeBands,
    required this.occludedRects,
    required this.padding,
    required this.viewInsets,
    required this.posture,
    required this.formFactor,
  });

  factory FoldableSnapshot.single({
    Size windowSize = Size.zero,
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
  }) {
    final panels = windowSize.width > 0 && windowSize.height > 0
        ? <FoldPanelRegion>[
            FoldPanelRegion(index: 0, bounds: Offset.zero & windowSize),
          ]
        : const <FoldPanelRegion>[];
    return FoldableSnapshot(
      windowSize: windowSize,
      features: const <FoldFeatureGeometry>[],
      panels: panels,
      hingeBands: const <Rect>[],
      occludedRects: const <Rect>[],
      padding: padding,
      viewInsets: viewInsets,
      posture: FoldPosture.flat,
      formFactor: FoldPanelFormFactor.single,
    );
  }

  final Size windowSize;
  final List<FoldFeatureGeometry> features;

  /// Usable screen regions after hinge/fold bands are excluded.
  final List<FoldPanelRegion> panels;

  /// Display-feature bands where interactive controls should not be placed.
  /// Zero-thickness crease lines are expanded by a small safety margin.
  final List<Rect> hingeBands;

  /// Non-display cutout regions such as camera holes.
  final List<Rect> occludedRects;

  final EdgeInsets padding;
  final EdgeInsets viewInsets;
  final FoldPosture posture;
  final FoldPanelFormFactor formFactor;

  bool get hasFoldGeometry => features.isNotEmpty;

  bool get hasHinges => features.any((feature) => feature.isHinge);

  bool get hasVerticalFeature =>
      features.any((feature) => feature.isVerticalAxis);

  bool get hasHorizontalFeature =>
      features.any((feature) => !feature.isVerticalAxis);

  bool get usesMultiplePanels => panels.length > 1;

  int get panelCount => panels.length;

  List<FoldPanelRegion> get usablePanels => panels;

  /// Largest usable panel, useful for primary controls in folded postures.
  FoldPanelRegion? get primaryPanel {
    if (panels.isEmpty) {
      return null;
    }
    var largest = panels.first;
    for (final panel in panels.skip(1)) {
      if (panel.bounds.width * panel.bounds.height >
          largest.bounds.width * largest.bounds.height) {
        largest = panel;
      }
    }
    return largest;
  }

  Offset get hingeCenter =>
      hingeBands.isEmpty ? Offset.zero : hingeBands.first.center;

  @override
  bool operator ==(Object other) {
    return other is FoldableSnapshot &&
        other.windowSize == windowSize &&
        listEquals(other.features, features) &&
        listEquals(other.panels, panels) &&
        listEquals(other.hingeBands, hingeBands) &&
        listEquals(other.occludedRects, occludedRects) &&
        other.padding == padding &&
        other.viewInsets == viewInsets &&
        other.posture == posture &&
        other.formFactor == formFactor;
  }

  @override
  int get hashCode => Object.hash(
    windowSize,
    Object.hashAll(features),
    Object.hashAll(panels),
    Object.hashAll(hingeBands),
    Object.hashAll(occludedRects),
    padding,
    viewInsets,
    posture,
    formFactor,
  );
}

/// Builds a [FoldableSnapshot] from engine display features. This is a pure
/// function so geometry rules can be verified without a foldable device.
FoldableSnapshot resolveFoldableSnapshot({
  required Size windowSize,
  List<ui.DisplayFeature> displayFeatures = const <ui.DisplayFeature>[],
  EdgeInsets padding = EdgeInsets.zero,
  EdgeInsets viewInsets = EdgeInsets.zero,
  double minPanelExtent = 48,
}) {
  final safeWidth = windowSize.width.isFinite && windowSize.width > 0
      ? windowSize.width
      : 0.0;
  final safeHeight = windowSize.height.isFinite && windowSize.height > 0
      ? windowSize.height
      : 0.0;
  final safeSize = Size(safeWidth, safeHeight);
  final windowRect = Offset.zero & safeSize;

  final features = <FoldFeatureGeometry>[];
  final occluded = <Rect>[];
  final bands = <Rect>[];
  final featureBands = <({FoldFeatureGeometry feature, Rect band})>[];
  for (final feature in displayFeatures) {
    final clipped = feature.bounds.intersect(windowRect);
    if (clipped.width <= 0 || clipped.height <= 0) {
      continue;
    }
    if (feature.type == ui.DisplayFeatureType.cutout) {
      occluded.add(clipped);
      continue;
    }
    if (feature.type != ui.DisplayFeatureType.fold &&
        feature.type != ui.DisplayFeatureType.hinge) {
      continue;
    }
    final geometry = FoldFeatureGeometry(
      bounds: clipped,
      type: feature.type,
      state: feature.state,
    );
    final band = _avoidanceBand(geometry, safeSize, windowRect);
    features.add(geometry);
    bands.add(band);
    featureBands.add((feature: geometry, band: band));
  }

  final vertical =
      featureBands
          .where((entry) => entry.feature.isVerticalAxis)
          .toList(growable: false)
        ..sort((a, b) {
          final centerOrder = a.feature.bounds.center.dx.compareTo(
            b.feature.bounds.center.dx,
          );
          return centerOrder != 0
              ? centerOrder
              : a.feature.bounds.left.compareTo(b.feature.bounds.left);
        });
  final horizontal =
      featureBands
          .where((entry) => !entry.feature.isVerticalAxis)
          .toList(growable: false)
        ..sort((a, b) {
          final centerOrder = a.feature.bounds.center.dy.compareTo(
            b.feature.bounds.center.dy,
          );
          return centerOrder != 0
              ? centerOrder
              : a.feature.bounds.top.compareTo(b.feature.bounds.top);
        });

  final panels = <FoldPanelRegion>[];
  if (safeWidth > 0 && safeHeight > 0) {
    final primaryAxis = vertical.isNotEmpty ? vertical : horizontal;
    if (primaryAxis.isEmpty) {
      panels.add(FoldPanelRegion(index: 0, bounds: windowRect));
    } else {
      final splitX = vertical.isNotEmpty;
      final total = splitX ? safeWidth : safeHeight;
      var cursor = 0.0;
      void addPanel(double start, double end) {
        if (end - start < minPanelExtent) {
          return;
        }
        final bounds = splitX
            ? Rect.fromLTRB(start, 0, end, safeHeight)
            : Rect.fromLTRB(0, start, safeWidth, end);
        panels.add(FoldPanelRegion(index: panels.length, bounds: bounds));
      }

      for (final entry in primaryAxis) {
        // Panels exclude the protected hinge/crease band, so controls laid out
        // inside a panel can never overlap the no-touch zone.
        final start = (splitX ? entry.band.left : entry.band.top).clamp(
          0.0,
          total,
        );
        final end = (splitX ? entry.band.right : entry.band.bottom).clamp(
          0.0,
          total,
        );
        addPanel(cursor, start);
        cursor = math.max(cursor, end);
      }
      addPanel(cursor, total);
      if (panels.isEmpty) {
        // Degenerate geometry (features covering everything) must never make
        // the app lose its content area; keep the full window as one panel.
        panels.add(FoldPanelRegion(index: 0, bounds: windowRect));
      }
    }
  }

  FoldPosture posture;
  if (features.isEmpty) {
    posture = FoldPosture.flat;
  } else if (features.any(
    (feature) => feature.posture == FoldPosture.halfOpened,
  )) {
    posture = FoldPosture.halfOpened;
  } else if (features.every((feature) => feature.posture == FoldPosture.flat)) {
    posture = FoldPosture.flat;
  } else {
    posture = FoldPosture.unknown;
  }

  final formFactor = switch ((features.length, panels.length)) {
    (0, _) => FoldPanelFormFactor.single,
    (_, >= 3) => FoldPanelFormFactor.triFold,
    (>= 2, _) => FoldPanelFormFactor.triFold,
    (1, _) => FoldPanelFormFactor.dualScreen,
    _ => FoldPanelFormFactor.multiPanel,
  };

  return FoldableSnapshot(
    windowSize: safeSize,
    features: List<FoldFeatureGeometry>.unmodifiable(features),
    panels: List<FoldPanelRegion>.unmodifiable(panels),
    hingeBands: List<Rect>.unmodifiable(bands),
    occludedRects: List<Rect>.unmodifiable(occluded),
    padding: padding,
    viewInsets: viewInsets,
    posture: posture,
    formFactor: formFactor,
  );
}

Rect _avoidanceBand(
  FoldFeatureGeometry feature,
  Size windowSize,
  Rect windowRect,
) {
  const creaseSafetyMargin = 8.0;
  final raw = feature.bounds;
  Rect expanded;
  if (feature.isVerticalAxis) {
    final halfWidth = math.max(raw.width / 2, creaseSafetyMargin);
    expanded = Rect.fromLTRB(
      raw.center.dx - halfWidth,
      0,
      raw.center.dx + halfWidth,
      windowSize.height,
    );
  } else {
    final halfHeight = math.max(raw.height / 2, creaseSafetyMargin);
    expanded = Rect.fromLTRB(
      0,
      raw.center.dy - halfHeight,
      windowSize.width,
      raw.center.dy + halfHeight,
    );
  }
  return expanded.intersect(windowRect);
}

/// Event emitted whenever a foldable geometry or window-metric input changes.
class FoldWindowEvent {
  const FoldWindowEvent({
    required this.type,
    required this.previous,
    required this.current,
  });

  final FoldWindowEventType type;
  final FoldableSnapshot previous;
  final FoldableSnapshot current;

  @override
  String toString() =>
      'FoldWindowEvent($type, ${previous.formFactor} -> ${current.formFactor}, '
      '${previous.posture} -> ${current.posture})';
}

/// Abstract capability consumed by presentation code. Platforms without fold
/// APIs still implement this contract with a single-panel snapshot.
abstract interface class FoldableCapability {
  FoldableSnapshot get snapshot;
  Stream<FoldWindowEvent> get windowChanges;
}

/// Observable in-memory capability used by the Flutter shell and by tests or
/// future native adapters (replace `updateGeometry` calls with a channel).
class FoldableWindowObserver extends ChangeNotifier
    implements FoldableCapability {
  FoldableWindowObserver({FoldableSnapshot? initial})
    : _snapshot = initial ?? FoldableSnapshot.single();

  FoldableSnapshot _snapshot;
  final StreamController<FoldWindowEvent> _events =
      StreamController<FoldWindowEvent>.broadcast();

  @override
  FoldableSnapshot get snapshot => _snapshot;

  @override
  Stream<FoldWindowEvent> get windowChanges => _events.stream;

  /// Synchronizes with Flutter's [MediaQueryData]. Display features are
  /// provided by the engine on supported platforms; elsewhere the list is
  /// empty and the snapshot degrades to a normal single-panel window.
  void updateFromMediaQuery(MediaQueryData data, {bool notify = true}) {
    updateGeometry(
      windowSize: data.size,
      displayFeatures: data.displayFeatures,
      padding: data.padding,
      viewInsets: data.viewInsets,
      notify: notify,
    );
  }

  void updateGeometry({
    required Size windowSize,
    List<ui.DisplayFeature> displayFeatures = const <ui.DisplayFeature>[],
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
    bool notify = true,
  }) {
    final next = resolveFoldableSnapshot(
      windowSize: windowSize,
      displayFeatures: displayFeatures,
      padding: padding,
      viewInsets: viewInsets,
    );
    if (next == _snapshot) {
      return;
    }
    final previous = _snapshot;
    _snapshot = next;
    final event = _diff(previous, next);
    if (notify) {
      notifyListeners();
    }
    if (!_events.isClosed) {
      _events.add(event);
    }
  }

  FoldWindowEvent _diff(FoldableSnapshot previous, FoldableSnapshot current) {
    final FoldWindowEventType type;
    if (previous.windowSize != current.windowSize ||
        previous.padding != current.padding ||
        previous.viewInsets != current.viewInsets) {
      type = FoldWindowEventType.windowMetricsChanged;
    } else if (previous.posture != current.posture) {
      type = FoldWindowEventType.postureChanged;
    } else if (previous.formFactor != current.formFactor) {
      type = FoldWindowEventType.formFactorChanged;
    } else {
      type = FoldWindowEventType.geometryChanged;
    }
    return FoldWindowEvent(type: type, previous: previous, current: current);
  }

  @override
  void dispose() {
    _events.close();
    super.dispose();
  }
}

/// Provides the current [FoldableSnapshot] to the widget tree without coupling
/// pages to platform channels.
class FoldableCapabilityScope
    extends InheritedNotifier<FoldableWindowObserver> {
  const FoldableCapabilityScope({
    required FoldableWindowObserver super.notifier,
    required super.child,
    super.key,
  });

  static FoldableWindowObserver? maybeCapabilityOf(
    BuildContext context, {
    bool listen = true,
  }) {
    final scope = listen
        ? context.dependOnInheritedWidgetOfExactType<FoldableCapabilityScope>()
        : context.getInheritedWidgetOfExactType<FoldableCapabilityScope>();
    return scope?.notifier;
  }

  static FoldableSnapshot? maybeOf(BuildContext context) {
    return maybeCapabilityOf(context)?.snapshot;
  }
}

/// Wires the platform [MediaQueryData.displayFeatures] into a
/// [FoldableCapability] for its subtree. On unsupported platforms no display
/// features are reported and consumers transparently keep the regular
/// responsive layout.
class FoldableCapabilityHost extends StatefulWidget {
  const FoldableCapabilityHost({
    required this.child,
    this.capability,
    super.key,
  });

  final Widget child;

  /// Optional externally managed capability (for tests or a future native
  /// adapter). When supplied, the host does not overwrite it from MediaQuery.
  final FoldableWindowObserver? capability;

  @override
  State<FoldableCapabilityHost> createState() => _FoldableCapabilityHostState();
}

class _FoldableCapabilityHostState extends State<FoldableCapabilityHost>
    with WidgetsBindingObserver {
  late final FoldableWindowObserver _ownedCapability;
  FoldableWindowObserver get _capability =>
      widget.capability ?? _ownedCapability;

  @override
  void initState() {
    super.initState();
    _ownedCapability = FoldableWindowObserver();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeMetrics() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _ownedCapability.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    if (widget.capability == null && media != null) {
      // The host rebuilds on MediaQuery changes and metrics notifications, so
      // the notifier must not mark its own InheritedNotifier during build.
      _ownedCapability.updateFromMediaQuery(media, notify: false);
    }
    return FoldableCapabilityScope(notifier: _capability, child: widget.child);
  }
}

/// A small planning view over [FoldableSnapshot] and [ResponsiveLayout].
///
/// The layout depth is capped by the number of physical panels so a wide
/// hinge/fold geometry never asks for more simultaneous panes than there are
/// usable screen regions. Without fold geometry this is an identity wrapper.
class FoldableLayoutPlan {
  const FoldableLayoutPlan({required this.base, required this.snapshot});

  final ResponsiveLayout base;
  final FoldableSnapshot? snapshot;

  bool get isFoldAware => snapshot != null && snapshot!.hasFoldGeometry;

  FoldPosture get posture => snapshot?.posture ?? FoldPosture.flat;

  FoldPanelFormFactor get formFactor =>
      snapshot?.formFactor ?? FoldPanelFormFactor.single;

  /// Maximum content panes allowed by the current physical geometry.
  int? get paneLimit {
    final current = snapshot;
    if (current == null || !current.hasFoldGeometry) {
      return null;
    }
    final panelCount = math.max(1, current.panelCount);
    // Tabletop posture with a horizontal hinge has little vertical card room;
    // stack panes while keeping the regular single-column scroll.
    if (current.posture == FoldPosture.halfOpened &&
        current.hasHorizontalFeature &&
        !current.hasVerticalFeature) {
      return 1;
    }
    return panelCount;
  }

  /// [base] with a fold-panel ceiling applied. On ordinary devices this is
  /// exactly [base].
  ResponsiveLayout get layout {
    final limit = paneLimit;
    if (limit == null) {
      return base;
    }
    return base.withFoldPanelLimit(limit);
  }

  List<FoldPanelRegion> get panels =>
      snapshot?.panels ?? const <FoldPanelRegion>[];

  List<Rect> get hingeBands => snapshot?.hingeBands ?? const <Rect>[];

  /// True when an interactive rectangle would intersect a hinge/crease band
  /// and should instead be placed inside one usable panel.
  bool crossesHinge(Rect rect) {
    for (final band in hingeBands) {
      if (band.overlaps(rect)) {
        return true;
      }
    }
    return false;
  }

  /// Splits [contentRect] over usable panels while preserving hinge gaps.
  /// Returns an empty list when no panel overlaps the content.
  List<({FoldPanelRegion panel, Rect rect})> sliceAcrossPanels(
    Rect contentRect,
  ) {
    final result = <({FoldPanelRegion panel, Rect rect})>[];
    for (final panel in panels) {
      final intersection = panel.bounds.intersect(contentRect);
      if (intersection.width > 0 && intersection.height > 0) {
        result.add((panel: panel, rect: intersection));
      }
    }
    return result;
  }
}
