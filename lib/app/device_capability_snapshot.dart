import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show DisplayFeature;

import 'package:countdown_days/app/device_capability.dart';
import 'package:countdown_days/app/display_topology.dart';
import 'package:countdown_days/app/foldable_capability.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Authority order for capability arbitration. Higher priority always wins
/// when two sources disagree; every override is retained as a diagnostic.
///
/// 1. Physical display geometry (display features, hinge bands, panels).
/// 2. System window information (native window bounds, window mode).
/// 3. Flutter window metrics (MediaQuery/LayoutBuilder measurements).
/// 4. Application layout policy (fallback hints and defaults).
enum CapabilitySource {
  physicalDisplay,
  systemWindow,
  windowMetrics,
  appLayoutPolicy,
}

extension CapabilitySourcePriority on CapabilitySource {
  int get priority => switch (this) {
    CapabilitySource.physicalDisplay => 0,
    CapabilitySource.systemWindow => 1,
    CapabilitySource.windowMetrics => 2,
    CapabilitySource.appLayoutPolicy => 3,
  };

  String get label => switch (this) {
    CapabilitySource.physicalDisplay => 'physicalDisplay',
    CapabilitySource.systemWindow => 'systemWindow',
    CapabilitySource.windowMetrics => 'windowMetrics',
    CapabilitySource.appLayoutPolicy => 'appLayoutPolicy',
  };
}

/// One source's claim about a capability value.
class CapabilityClaim<T> {
  const CapabilityClaim({
    required this.source,
    required this.value,
    required this.reason,
  });

  final CapabilitySource source;
  final T value;
  final String reason;
}

class CapabilityDecision<T> {
  const CapabilityDecision({
    required this.value,
    required this.source,
    required this.conflicts,
  });

  final T value;
  final CapabilitySource source;

  /// Lower-priority claims whose value differed from the winner. Same-priority
  /// conflicts are included and resolved deterministically by input order.
  final List<CapabilityConflict<T>> conflicts;

  bool get hadConflict => conflicts.isNotEmpty;
}

class CapabilityConflict<T> {
  const CapabilityConflict({
    required this.domain,
    required this.winner,
    required this.loser,
    required this.samePriority,
  });

  final String domain;
  final CapabilityClaim<T> winner;
  final CapabilityClaim<T> loser;
  final bool samePriority;
}

class CapabilityDecisionRecord {
  const CapabilityDecisionRecord({
    required this.domain,
    required this.source,
    required this.valueDescription,
    required this.conflictSources,
    required this.hadSamePriorityConflict,
  });

  final String domain;
  final CapabilitySource source;
  final String valueDescription;
  final List<String> conflictSources;
  final bool hadSamePriorityConflict;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'domain': domain,
    'source': source.label,
    'value': valueDescription,
    'conflictSources': conflictSources,
    'samePriorityConflict': hadSamePriorityConflict,
  };
}

class CapabilityArbiter {
  const CapabilityArbiter._();

  /// Chooses the highest-priority claim. Equal-priority claims keep the first
  /// supplied claim (platform adapters must be deterministic) and still report
  /// the conflict so it is observable in diagnostics.
  static CapabilityDecision<T> choose<T>({
    required String domain,
    required T fallback,
    required List<CapabilityClaim<T>> claims,
  }) {
    if (claims.isEmpty) {
      return CapabilityDecision<T>(
        value: fallback,
        source: CapabilitySource.appLayoutPolicy,
        conflicts: <CapabilityConflict<T>>[],
      );
    }
    final ordered = List<CapabilityClaim<T>>.of(claims);
    // Stable sort preserves adapter input order for equal priorities.
    ordered.sort((a, b) => a.source.priority.compareTo(b.source.priority));
    final winner = ordered.first;
    final conflicts = <CapabilityConflict<T>>[];
    for (final claim in ordered.skip(1)) {
      if (claim.value != winner.value) {
        conflicts.add(
          CapabilityConflict<T>(
            domain: domain,
            winner: winner,
            loser: claim,
            samePriority: claim.source.priority == winner.source.priority,
          ),
        );
      }
    }
    return CapabilityDecision<T>(
      value: winner.value,
      source: winner.source,
      conflicts: List<CapabilityConflict<T>>.unmodifiable(conflicts),
    );
  }
}

/// Input devices currently available to the app. These are capability facts,
/// not navigation instructions: widgets decide how to expose shortcuts.
class InputCapabilitySnapshot {
  const InputCapabilitySnapshot({
    this.hasTouch = true,
    this.hasMouse = false,
    this.hasStylus = false,
    this.hasKeyboard = false,
    this.hasRotary = false,
    this.supportsHover = false,
  });

  final bool hasTouch;
  final bool hasMouse;
  final bool hasStylus;
  final bool hasKeyboard;
  final bool hasRotary;
  final bool supportsHover;

  bool get isWatchStyleInput => hasRotary || (!hasMouse && !hasKeyboard);

  String get fingerprint =>
      '$hasTouch|$hasMouse|$hasStylus|$hasKeyboard|$hasRotary|$supportsHover';

  @override
  bool operator ==(Object other) =>
      other is InputCapabilitySnapshot &&
      other.hasTouch == hasTouch &&
      other.hasMouse == hasMouse &&
      other.hasStylus == hasStylus &&
      other.hasKeyboard == hasKeyboard &&
      other.hasRotary == hasRotary &&
      other.supportsHover == supportsHover;

  @override
  int get hashCode => Object.hash(
    hasTouch,
    hasMouse,
    hasStylus,
    hasKeyboard,
    hasRotary,
    supportsHover,
  );
}

/// System-level capabilities that affect presentation and diagnostics.
class SystemFeatureSnapshot {
  const SystemFeatureSnapshot({
    this.supportsMultiWindow = false,
    this.supportsSplitScreen = false,
    this.supportsDisplayFeatures = true,
    this.supportsExternalDisplay = false,
    this.highContrast = false,
    this.reduceMotion = false,
    this.externalDisplayActive = false,
  });

  final bool supportsMultiWindow;
  final bool supportsSplitScreen;
  final bool supportsDisplayFeatures;
  final bool supportsExternalDisplay;
  final bool highContrast;
  final bool reduceMotion;
  final bool externalDisplayActive;

  String get fingerprint =>
      '$supportsMultiWindow|$supportsSplitScreen|$supportsDisplayFeatures|'
      '$supportsExternalDisplay|$highContrast|$reduceMotion|'
      '$externalDisplayActive';

  @override
  bool operator ==(Object other) =>
      other is SystemFeatureSnapshot &&
      other.supportsMultiWindow == supportsMultiWindow &&
      other.supportsSplitScreen == supportsSplitScreen &&
      other.supportsDisplayFeatures == supportsDisplayFeatures &&
      other.supportsExternalDisplay == supportsExternalDisplay &&
      other.highContrast == highContrast &&
      other.reduceMotion == reduceMotion &&
      other.externalDisplayActive == externalDisplayActive;

  @override
  int get hashCode => Object.hash(
    supportsMultiWindow,
    supportsSplitScreen,
    supportsDisplayFeatures,
    supportsExternalDisplay,
    highContrast,
    reduceMotion,
    externalDisplayActive,
  );
}

/// Optional higher-priority signals supplied by a native platform adapter.
/// Layout widgets never construct these directly; they only consume the
/// resulting [DeviceCapabilitySnapshot].
class DeviceCapabilitySignals {
  const DeviceCapabilitySignals({
    this.physicalDisplaySize,
    this.systemWindowSize,
    this.physicalDisplayFeatures,
    this.systemFoldSnapshot,
    this.systemFoldRole,
    this.systemPosture,
    this.systemMultiWindow,
    this.systemSplitScreen,
    this.systemResizable,
    this.platformIsWatch,
    this.systemWatchShape,
    this.inputCapabilities,
    this.systemFeatures,
    this.textScale,
  });

  final Size? physicalDisplaySize;
  final Size? systemWindowSize;
  final List<DisplayFeature>? physicalDisplayFeatures;
  final FoldableSnapshot? systemFoldSnapshot;
  final FoldDisplayRole? systemFoldRole;
  final FoldPosture? systemPosture;
  final bool? systemMultiWindow;
  final bool? systemSplitScreen;
  final bool? systemResizable;
  final bool? platformIsWatch;
  final WatchDisplayShape? systemWatchShape;
  final InputCapabilitySnapshot? inputCapabilities;
  final SystemFeatureSnapshot? systemFeatures;
  final double? textScale;
}

/// All raw inputs needed to create one immutable capability snapshot.
/// Constructed once per window change; consumers use the snapshot only.
class DeviceCapabilityInput {
  const DeviceCapabilityInput({
    required this.windowSize,
    this.displaySize,
    this.devicePixelRatio = 1,
    this.padding = EdgeInsets.zero,
    this.viewInsets = EdgeInsets.zero,
    this.displayFeatures = const <DisplayFeature>[],
    this.foldSnapshot,
    this.foldRole,
    this.isWatch = false,
    this.watchShape = WatchDisplayShape.round,
    this.isMultiWindow,
    this.isSplitScreen,
    this.isResizable = true,
    this.textScale = 1,
    this.signals = const DeviceCapabilitySignals(),
  });

  factory DeviceCapabilityInput.fromMediaQuery(
    MediaQueryData data, {
    Size? windowSize,
    FoldableSnapshot? foldSnapshot,
    DeviceCapabilitySignals signals = const DeviceCapabilitySignals(),
  }) {
    final inferredInputs =
        signals.inputCapabilities ??
        InputCapabilitySnapshot(
          hasTouch:
              defaultTargetPlatform != TargetPlatform.macOS ||
              data.size.shortestSide < 900,
          hasMouse:
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux,
          hasKeyboard:
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux,
          supportsHover:
              defaultTargetPlatform == TargetPlatform.macOS ||
              defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux,
        );
    final inferredFeatures =
        signals.systemFeatures ??
        SystemFeatureSnapshot(
          supportsMultiWindow: true,
          supportsSplitScreen:
              defaultTargetPlatform != TargetPlatform.iOS ||
              data.size.shortestSide >= 600,
          supportsDisplayFeatures: data.displayFeatures.isNotEmpty,
          supportsExternalDisplay:
              defaultTargetPlatform == TargetPlatform.windows ||
              defaultTargetPlatform == TargetPlatform.linux ||
              defaultTargetPlatform == TargetPlatform.macOS,
          highContrast: data.highContrast,
          reduceMotion: data.disableAnimations,
          externalDisplayActive: false,
        );
    return DeviceCapabilityInput(
      windowSize: windowSize ?? data.size,
      displaySize: signals.physicalDisplaySize,
      devicePixelRatio: data.devicePixelRatio,
      padding: data.padding,
      viewInsets: data.viewInsets,
      displayFeatures: signals.physicalDisplayFeatures ?? data.displayFeatures,
      foldSnapshot: signals.systemFoldSnapshot ?? foldSnapshot,
      foldRole: signals.systemFoldRole,
      isWatch: signals.platformIsWatch ?? false,
      watchShape: signals.systemWatchShape ?? WatchDisplayShape.round,
      isMultiWindow: signals.systemMultiWindow,
      isSplitScreen: signals.systemSplitScreen,
      isResizable: signals.systemResizable ?? true,
      textScale: signals.textScale ?? data.textScaler.scale(14) / 14,
      signals: DeviceCapabilitySignals(
        physicalDisplaySize: signals.physicalDisplaySize,
        systemWindowSize: signals.systemWindowSize,
        physicalDisplayFeatures:
            signals.physicalDisplayFeatures ?? data.displayFeatures,
        systemFoldSnapshot: signals.systemFoldSnapshot,
        systemFoldRole: signals.systemFoldRole,
        systemPosture: signals.systemPosture,
        systemMultiWindow: signals.systemMultiWindow,
        systemSplitScreen: signals.systemSplitScreen,
        systemResizable: signals.systemResizable,
        platformIsWatch: signals.platformIsWatch,
        systemWatchShape: signals.systemWatchShape,
        inputCapabilities: inferredInputs,
        systemFeatures: inferredFeatures,
        textScale: signals.textScale,
      ),
    );
  }

  final Size windowSize;
  final Size? displaySize;
  final double devicePixelRatio;
  final EdgeInsets padding;
  final EdgeInsets viewInsets;
  final List<DisplayFeature> displayFeatures;
  final FoldableSnapshot? foldSnapshot;
  final FoldDisplayRole? foldRole;
  final bool isWatch;
  final WatchDisplayShape watchShape;
  final bool? isMultiWindow;
  final bool? isSplitScreen;
  final bool isResizable;
  final double textScale;
  final DeviceCapabilitySignals signals;
}

/// Immutable, revisioned capability snapshot. Layout layers consume this
/// object (or the derived [AdaptiveDisplayPlan]) and never inspect brands,
/// models, or raw platform channels.
class DeviceCapabilitySnapshot {
  const DeviceCapabilitySnapshot({
    required this.revision,
    required this.capability,
    required this.foldSnapshot,
    required this.topology,
    required this.windowSize,
    required this.displaySize,
    required this.physicalPixelSize,
    required this.padding,
    required this.viewInsets,
    required this.orientation,
    required this.textScale,
    required this.inputs,
    required this.features,
    required this.decisions,
    required this.fingerprint,
  });

  final int revision;
  final DeviceCapability capability;
  final FoldableSnapshot foldSnapshot;
  final DisplayTopology topology;
  final Size windowSize;
  final Size displaySize;
  final Size physicalPixelSize;
  final EdgeInsets padding;
  final EdgeInsets viewInsets;
  final Orientation orientation;
  final double textScale;
  final InputCapabilitySnapshot inputs;
  final SystemFeatureSnapshot features;
  final List<CapabilityDecisionRecord> decisions;
  final String fingerprint;

  bool get isWideSlab => capability.screen.isWideSlab;
  bool get isFoldable => capability.fold.isFoldable;
  bool get isWatch => capability.watch.isWatch;
  bool get isRoundWatch => capability.watch.isRound;
  bool get hasConflicts =>
      decisions.any((decision) => decision.conflictSources.isNotEmpty);
  bool get externalDisplayActive => features.externalDisplayActive;

  /// Height of the software keyboard currently covering the window.
  double get keyboardInset => math.max(0, viewInsets.bottom);

  /// True when a software keyboard occupies enough height to change layout.
  /// Keyboard visibility is a window state, never a device-shape heuristic.
  bool get softwareKeyboardVisible => keyboardInset >= 80;

  /// Window area left after safe-area padding and the software keyboard.
  Size get availableSize => capability.window.availableSize;

  Map<String, dynamic> toDiagnosticJson() => <String, dynamic>{
    'revision': revision,
    'windowSize': <String, double>{
      'width': windowSize.width,
      'height': windowSize.height,
    },
    'displaySize': <String, double>{
      'width': displaySize.width,
      'height': displaySize.height,
    },
    'padding': <String, double>{
      'left': padding.left,
      'top': padding.top,
      'right': padding.right,
      'bottom': padding.bottom,
    },
    'viewInsets': <String, double>{
      'left': viewInsets.left,
      'top': viewInsets.top,
      'right': viewInsets.right,
      'bottom': viewInsets.bottom,
    },
    'availableSize': <String, double>{
      'width': availableSize.width,
      'height': availableSize.height,
    },
    'keyboardVisible': softwareKeyboardVisible,
    'externalDisplayActive': externalDisplayActive,
    'orientation': orientation.name,
    'screenForm': capability.screen.form.name,
    'panelMode': capability.fold.panelMode.name,
    'displayRole': capability.fold.displayRole.name,
    'posture': capability.fold.posture.name,
    'panelCount': capability.fold.panelCount,
    'watch': <String, dynamic>{
      'isWatch': capability.watch.isWatch,
      'shape': capability.watch.shape.name,
    },
    'window': <String, dynamic>{
      'multiWindow': capability.window.isMultiWindow,
      'splitScreen': capability.window.isSplitScreen,
      'resizable': capability.window.isResizable,
    },
    'inputs': <String, dynamic>{
      'touch': inputs.hasTouch,
      'mouse': inputs.hasMouse,
      'stylus': inputs.hasStylus,
      'keyboard': inputs.hasKeyboard,
      'rotary': inputs.hasRotary,
      'hover': inputs.supportsHover,
    },
    'decisions': decisions
        .map((decision) => decision.toJson())
        .toList(growable: false),
    'fingerprint': fingerprint,
  };
}

class DeviceCapabilitySnapshotArbiter {
  const DeviceCapabilitySnapshotArbiter._();

  /// Resolves all conflicts once and returns a coherent snapshot. The
  /// implementation records every overridden claim; downstream code never
  /// re-derives device shape from a second heuristic.
  static DeviceCapabilitySnapshot resolve({
    required DeviceCapabilityInput input,
    int revision = 0,
  }) {
    final signals = input.signals;
    final safeWindow = _validSize(input.windowSize) ?? const Size(390, 844);
    final rawMeasuredFeatures = input.displayFeatures;
    final physicalFeatures =
        signals.physicalDisplayFeatures ?? rawMeasuredFeatures;

    // 1. Display geometry: physical features win over the fallback fold
    // snapshot supplied by the Flutter or system layer.
    final physicalFold = resolveFoldableSnapshot(
      windowSize: safeWindow,
      displayFeatures: physicalFeatures,
      padding: input.padding,
      viewInsets: input.viewInsets,
    );
    final systemFold = signals.systemFoldSnapshot ?? input.foldSnapshot;
    final physicalHasGeometry =
        physicalFold.hasFoldGeometry || physicalFold.panelCount > 1;
    final chosenFoldBase = physicalHasGeometry
        ? physicalFold
        : (systemFold ?? physicalFold);
    final hasFoldGeometry =
        physicalHasGeometry ||
        (chosenFoldBase.hasFoldGeometry || chosenFoldBase.panelCount > 1);

    // 2. Posture claims: physical feature posture first, native window
    // information second, then application fallback.
    final postureClaims = <CapabilityClaim<FoldPosture>>[
      if (physicalHasGeometry)
        CapabilityClaim<FoldPosture>(
          source: CapabilitySource.physicalDisplay,
          value: physicalFold.posture,
          reason: 'displayFeatures posture',
        ),
      if (signals.systemPosture != null)
        CapabilityClaim<FoldPosture>(
          source: CapabilitySource.systemWindow,
          value: signals.systemPosture!,
          reason: 'native window posture',
        ),
      CapabilityClaim<FoldPosture>(
        source: CapabilitySource.windowMetrics,
        value: chosenFoldBase.posture,
        reason: 'fold snapshot fallback',
      ),
    ];
    final postureDecision = CapabilityArbiter.choose<FoldPosture>(
      domain: 'foldPosture',
      fallback: FoldPosture.flat,
      claims: postureClaims,
    );
    final chosenPosture = postureDecision.value;
    final foldSnapshot = _copySnapshotWithPosture(
      chosenFoldBase,
      chosenPosture,
    );

    // 3. Display role claims. Physical geometry determines the inferred role
    // first; only when there is no physical fold signal can a native role win.
    final baseline = DeviceCapability.resolve(
      windowSize: safeWindow,
      devicePixelRatio: input.devicePixelRatio,
      padding: input.padding,
      viewInsets: input.viewInsets,
      displayFeatures: physicalFeatures,
      foldSnapshot: foldSnapshot,
      isWatch: input.isWatch,
      watchShape: input.watchShape,
      isMultiWindow: input.isMultiWindow,
      isSplitScreen: input.isSplitScreen,
      isResizable: input.isResizable,
      displaySize: input.displaySize,
    );
    final inferredRole = baseline.fold.displayRole;
    final roleDecision = CapabilityArbiter.choose<FoldDisplayRole>(
      domain: 'displayRole',
      fallback: FoldDisplayRole.unknown,
      claims: <CapabilityClaim<FoldDisplayRole>>[
        if (hasFoldGeometry && inferredRole != FoldDisplayRole.unknown)
          CapabilityClaim<FoldDisplayRole>(
            source: CapabilitySource.physicalDisplay,
            value: inferredRole,
            reason: 'derived from physical panel geometry',
          ),
        if (signals.systemFoldRole != null)
          CapabilityClaim<FoldDisplayRole>(
            source: CapabilitySource.systemWindow,
            value: signals.systemFoldRole!,
            reason: 'native window display role',
          ),
        if (input.foldRole != null)
          CapabilityClaim<FoldDisplayRole>(
            source: CapabilitySource.appLayoutPolicy,
            value: input.foldRole!,
            reason: 'legacy foldRole hint',
          ),
      ],
    );

    // 4. Window mode claims.
    final displayForWindow =
        _positiveSize(signals.physicalDisplaySize) ??
        _positiveSize(input.displaySize);
    final inferredMulti =
        displayForWindow != null &&
        (safeWindow.width < displayForWindow.width - 1 ||
            safeWindow.height < displayForWindow.height - 1);
    final multiDecision = CapabilityArbiter.choose<bool>(
      domain: 'multiWindow',
      fallback: input.isMultiWindow ?? inferredMulti,
      claims: <CapabilityClaim<bool>>[
        if (signals.systemMultiWindow != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.systemWindow,
            value: signals.systemMultiWindow!,
            reason: 'native multi-window state',
          ),
        if (displayForWindow != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.windowMetrics,
            value: inferredMulti,
            reason: 'window smaller than physical display',
          ),
        if (input.isMultiWindow != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.appLayoutPolicy,
            value: input.isMultiWindow!,
            reason: 'legacy multi-window hint',
          ),
      ],
    );
    final inferredSplit =
        displayForWindow != null &&
        (safeWindow.height <= displayForWindow.height * 0.86 ||
            safeWindow.width <= displayForWindow.width * 0.74);
    final splitDecision = CapabilityArbiter.choose<bool>(
      domain: 'splitScreen',
      fallback: input.isSplitScreen ?? inferredSplit,
      claims: <CapabilityClaim<bool>>[
        if (signals.systemSplitScreen != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.systemWindow,
            value: signals.systemSplitScreen!,
            reason: 'native split-screen state',
          ),
        if (displayForWindow != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.windowMetrics,
            value: inferredSplit,
            reason: 'window aspect matches split pane',
          ),
        if (input.isSplitScreen != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.appLayoutPolicy,
            value: input.isSplitScreen!,
            reason: 'legacy split-screen hint',
          ),
      ],
    );

    // 5. Watch claims.
    final watchDecision = CapabilityArbiter.choose<bool>(
      domain: 'watchMode',
      fallback: input.isWatch,
      claims: <CapabilityClaim<bool>>[
        if (signals.platformIsWatch != null)
          CapabilityClaim<bool>(
            source: CapabilitySource.systemWindow,
            value: signals.platformIsWatch!,
            reason: 'platform watch classification',
          ),
        CapabilityClaim<bool>(
          source: CapabilitySource.appLayoutPolicy,
          value: input.isWatch,
          reason: 'application watch hint',
        ),
      ],
    );
    final watchShapeDecision = CapabilityArbiter.choose<WatchDisplayShape>(
      domain: 'watchShape',
      fallback: input.watchShape,
      claims: <CapabilityClaim<WatchDisplayShape>>[
        if (signals.systemWatchShape != null)
          CapabilityClaim<WatchDisplayShape>(
            source: CapabilitySource.systemWindow,
            value: signals.systemWatchShape!,
            reason: 'platform watch display shape',
          ),
        CapabilityClaim<WatchDisplayShape>(
          source: CapabilitySource.appLayoutPolicy,
          value: input.watchShape,
          reason: 'application watch shape hint',
        ),
      ],
    );

    final windowSizeDecision = CapabilityArbiter.choose<Size>(
      domain: 'windowSize',
      fallback: safeWindow,
      claims: <CapabilityClaim<Size>>[
        if (_validSize(signals.systemWindowSize) != null)
          CapabilityClaim<Size>(
            source: CapabilitySource.systemWindow,
            value: _validSize(signals.systemWindowSize)!,
            reason: 'native window bounds',
          ),
        CapabilityClaim<Size>(
          source: CapabilitySource.windowMetrics,
          value: safeWindow,
          reason: 'measured window viewport',
        ),
      ],
    );
    final resolvedWindow = windowSizeDecision.value;
    final resolvedDisplay = displayForWindow ?? resolvedWindow;
    final resolvedPadding = _nonNegativeInsets(input.padding);
    final resolvedViewInsets = _nonNegativeInsets(input.viewInsets);

    final capability = DeviceCapability.resolve(
      windowSize: resolvedWindow,
      devicePixelRatio: input.devicePixelRatio,
      padding: resolvedPadding,
      viewInsets: resolvedViewInsets,
      displayFeatures: physicalFeatures,
      foldSnapshot: foldSnapshot,
      foldRole: roleDecision.value,
      isWatch: watchDecision.value,
      watchShape: watchShapeDecision.value,
      isMultiWindow: multiDecision.value,
      isSplitScreen: splitDecision.value,
      isResizable: signals.systemResizable ?? input.isResizable,
      displaySize: displayForWindow,
    );
    final topology = DisplayTopology.fromCapability(capability, foldSnapshot);

    final inputs = signals.inputCapabilities ?? const InputCapabilitySnapshot();
    final baseFeatures =
        signals.systemFeatures ??
        SystemFeatureSnapshot(
          supportsDisplayFeatures: physicalFeatures.isNotEmpty,
        );
    final features = SystemFeatureSnapshot(
      supportsMultiWindow:
          baseFeatures.supportsMultiWindow || capability.window.isMultiWindow,
      supportsSplitScreen:
          baseFeatures.supportsSplitScreen || capability.window.isSplitScreen,
      supportsDisplayFeatures:
          baseFeatures.supportsDisplayFeatures || physicalFeatures.isNotEmpty,
      supportsExternalDisplay: baseFeatures.supportsExternalDisplay,
      highContrast: baseFeatures.highContrast,
      reduceMotion: baseFeatures.reduceMotion,
      externalDisplayActive:
          baseFeatures.externalDisplayActive ||
          (displayForWindow != null && safeWindow != displayForWindow),
    );

    final decisions = <CapabilityDecisionRecord>[
      _record<FoldPosture>(
        'foldPosture',
        postureDecision,
        (value) => value.name,
      ),
      _record<FoldDisplayRole>(
        'displayRole',
        roleDecision,
        (value) => value.name,
      ),
      _record<bool>('multiWindow', multiDecision, (value) => '$value'),
      _record<bool>('splitScreen', splitDecision, (value) => '$value'),
      _record<bool>('watchMode', watchDecision, (value) => '$value'),
      _record<WatchDisplayShape>(
        'watchShape',
        watchShapeDecision,
        (value) => value.name,
      ),
      _record<Size>('windowSize', windowSizeDecision, _sizeLabel),
    ];

    final fingerprint = _fingerprint(
      capability: capability,
      foldSnapshot: foldSnapshot,
      windowSize: resolvedWindow,
      displaySize: resolvedDisplay,
      padding: resolvedPadding,
      viewInsets: resolvedViewInsets,
      inputs: inputs,
      features: features,
      decisions: decisions,
    );
    final orientation = resolvedWindow.width > resolvedWindow.height
        ? Orientation.landscape
        : Orientation.portrait;

    return DeviceCapabilitySnapshot(
      revision: revision,
      capability: capability,
      foldSnapshot: foldSnapshot,
      topology: topology,
      windowSize: resolvedWindow,
      displaySize: resolvedDisplay,
      physicalPixelSize: Size(
        resolvedWindow.width * input.devicePixelRatio,
        resolvedWindow.height * input.devicePixelRatio,
      ),
      padding: resolvedPadding,
      viewInsets: resolvedViewInsets,
      orientation: orientation,
      textScale: input.textScale,
      inputs: inputs,
      features: features,
      decisions: List<CapabilityDecisionRecord>.unmodifiable(decisions),
      fingerprint: fingerprint,
    );
  }

  static CapabilityDecisionRecord _record<T>(
    String domain,
    CapabilityDecision<T> decision,
    String Function(T value) describe,
  ) {
    return CapabilityDecisionRecord(
      domain: domain,
      source: decision.source,
      valueDescription: describe(decision.value),
      conflictSources: List<String>.unmodifiable(<String>{
        for (final conflict in decision.conflicts) conflict.loser.source.label,
      }),
      hadSamePriorityConflict: decision.conflicts.any(
        (conflict) => conflict.samePriority,
      ),
    );
  }

  static EdgeInsets _nonNegativeInsets(EdgeInsets insets) {
    if (!insets.left.isFinite ||
        !insets.top.isFinite ||
        !insets.right.isFinite ||
        !insets.bottom.isFinite) {
      return EdgeInsets.zero;
    }
    return EdgeInsets.fromLTRB(
      math.max(0, insets.left),
      math.max(0, insets.top),
      math.max(0, insets.right),
      math.max(0, insets.bottom),
    );
  }

  static String _sizeLabel(Size size) =>
      '${size.width.toStringAsFixed(2)}x${size.height.toStringAsFixed(2)}';

  static Size? _validSize(Size? size) {
    if (size == null ||
        !size.width.isFinite ||
        !size.height.isFinite ||
        size.width <= 0 ||
        size.height <= 0) {
      return null;
    }
    return size;
  }

  static Size? _positiveSize(Size? size) => _validSize(size);

  static FoldableSnapshot _copySnapshotWithPosture(
    FoldableSnapshot snapshot,
    FoldPosture posture,
  ) {
    if (snapshot.posture == posture) {
      return snapshot;
    }
    return FoldableSnapshot(
      windowSize: snapshot.windowSize,
      features: snapshot.features,
      panels: snapshot.panels,
      hingeBands: snapshot.hingeBands,
      occludedRects: snapshot.occludedRects,
      padding: snapshot.padding,
      viewInsets: snapshot.viewInsets,
      posture: posture,
      formFactor: snapshot.formFactor,
    );
  }

  static String _fingerprint({
    required DeviceCapability capability,
    required FoldableSnapshot foldSnapshot,
    required Size windowSize,
    required Size displaySize,
    required EdgeInsets padding,
    required EdgeInsets viewInsets,
    required InputCapabilitySnapshot inputs,
    required SystemFeatureSnapshot features,
    required List<CapabilityDecisionRecord> decisions,
  }) {
    final buffer = StringBuffer();
    void add(Object? value) {
      buffer
        ..write(value)
        ..write('|');
    }

    add(_sizeLabel(windowSize));
    add(_sizeLabel(displaySize));
    add(
      '${padding.left.toStringAsFixed(2)},${padding.top.toStringAsFixed(2)},'
      '${padding.right.toStringAsFixed(2)},${padding.bottom.toStringAsFixed(2)}',
    );
    add(
      '${viewInsets.left.toStringAsFixed(2)},${viewInsets.top.toStringAsFixed(2)},'
      '${viewInsets.right.toStringAsFixed(2)},${viewInsets.bottom.toStringAsFixed(2)}',
    );
    add(_sizeLabel(capability.screen.logicalSize));
    add(capability.screen.density.toStringAsFixed(3));
    add(capability.screen.form.name);
    add(capability.fold.displayRole.name);
    add(capability.fold.panelMode.name);
    add(capability.fold.posture.name);
    add(capability.fold.panelCount);
    add(capability.fold.formFactor.name);
    add(capability.fold.hasVerticalCrease);
    add(capability.fold.hasHorizontalCrease);
    add(capability.window.isMultiWindow);
    add(capability.window.isSplitScreen);
    add(capability.window.isResizable);
    add(capability.watch.isWatch);
    add(capability.watch.shape.name);
    add(inputs.fingerprint);
    add(features.fingerprint);
    for (final feature in foldSnapshot.features) {
      add(feature.type.name);
      add(feature.state.name);
      add(feature.bounds.left.toStringAsFixed(2));
      add(feature.bounds.top.toStringAsFixed(2));
      add(feature.bounds.width.toStringAsFixed(2));
      add(feature.bounds.height.toStringAsFixed(2));
    }
    for (final band in foldSnapshot.hingeBands) {
      add(band.left.toStringAsFixed(2));
      add(band.top.toStringAsFixed(2));
      add(band.width.toStringAsFixed(2));
      add(band.height.toStringAsFixed(2));
    }
    for (final decision in decisions) {
      add(decision.domain);
      add(decision.source.label);
      add(decision.valueDescription);
    }
    return buffer.toString();
  }
}

enum CapabilityChangeKind {
  initial,
  rotation,
  windowResize,
  keyboardInset,
  splitScreen,
  multiWindow,
  foldPosture,
  displaySwitch,
  externalDisplay,
  inputDevice,
  systemFeature,
}

class DeviceCapabilityChangeEvent {
  const DeviceCapabilityChangeEvent({
    required this.revision,
    required this.previous,
    required this.current,
    required this.kinds,
  });

  final int revision;
  final DeviceCapabilitySnapshot previous;
  final DeviceCapabilitySnapshot current;
  final Set<CapabilityChangeKind> kinds;

  bool get isStructuralChange => kinds.any(
    (kind) =>
        kind == CapabilityChangeKind.foldPosture ||
        kind == CapabilityChangeKind.displaySwitch ||
        kind == CapabilityChangeKind.externalDisplay,
  );
}

/// Maintains the live capability snapshot and emits revisioned change events.
/// Calling [update] is cheap when nothing changed; a fingerprint comparison
/// prevents redundant notifier churn during normal widget rebuilds.
class DeviceCapabilityTracker extends ChangeNotifier {
  DeviceCapabilityTracker({DeviceCapabilityInput? initial})
    : _snapshot = DeviceCapabilitySnapshotArbiter.resolve(
        input:
            initial ?? const DeviceCapabilityInput(windowSize: Size(390, 844)),
      );

  DeviceCapabilitySnapshot _snapshot;
  final List<DeviceCapabilityChangeEvent> _history =
      <DeviceCapabilityChangeEvent>[];
  final StreamController<DeviceCapabilityChangeEvent> _changes =
      StreamController<DeviceCapabilityChangeEvent>.broadcast();
  DeviceCapabilityInput? _lastInput;

  DeviceCapabilitySnapshot get snapshot => _snapshot;
  Stream<DeviceCapabilityChangeEvent> get changes => _changes.stream;
  List<DeviceCapabilityChangeEvent> get recentChanges =>
      List<DeviceCapabilityChangeEvent>.unmodifiable(_history);

  /// Resolves [input] and updates the live snapshot. Returns the emitted event
  /// or `null` when the capability fingerprint is unchanged.
  DeviceCapabilityChangeEvent? update(
    DeviceCapabilityInput input, {
    bool notify = true,
  }) {
    _lastInput = input;
    final nextWithoutRevision = DeviceCapabilitySnapshotArbiter.resolve(
      input: input,
      revision: _snapshot.revision + 1,
    );
    if (nextWithoutRevision.fingerprint == _snapshot.fingerprint) {
      return null;
    }
    final previous = _snapshot;
    final current = nextWithoutRevision;
    _snapshot = current;
    final event = DeviceCapabilityChangeEvent(
      revision: current.revision,
      previous: previous,
      current: current,
      kinds: _classify(previous, current),
    );
    _history.add(event);
    if (_history.length > 32) {
      _history.removeAt(0);
    }
    if (notify) {
      notifyListeners();
    }
    if (!_changes.isClosed) {
      _changes.add(event);
    }
    return event;
  }

  DeviceCapabilityChangeEvent? updateFromMediaQuery(
    MediaQueryData data, {
    Size? windowSize,
    FoldableSnapshot? foldSnapshot,
    DeviceCapabilitySignals signals = const DeviceCapabilitySignals(),
    bool notify = true,
  }) {
    return update(
      DeviceCapabilityInput.fromMediaQuery(
        data,
        windowSize: windowSize,
        foldSnapshot: foldSnapshot,
        signals: signals,
      ),
      notify: notify,
    );
  }

  DeviceCapabilityInput? get lastInput => _lastInput;

  /// Notifies attached InheritedNotifier scopes after a build-time snapshot
  /// update without emitting a duplicate change event.
  void notifySnapshotChanged() {
    if (!_changes.isClosed) {
      notifyListeners();
    }
  }

  Set<CapabilityChangeKind> _classify(
    DeviceCapabilitySnapshot previous,
    DeviceCapabilitySnapshot current,
  ) {
    final kinds = <CapabilityChangeKind>{};
    if (previous.orientation != current.orientation) {
      kinds.add(CapabilityChangeKind.rotation);
    }
    if (previous.windowSize != current.windowSize) {
      kinds.add(CapabilityChangeKind.windowResize);
    }
    if (previous.softwareKeyboardVisible != current.softwareKeyboardVisible ||
        previous.keyboardInset != current.keyboardInset) {
      kinds.add(CapabilityChangeKind.keyboardInset);
    }
    if (previous.capability.window.isSplitScreen !=
        current.capability.window.isSplitScreen) {
      kinds.add(CapabilityChangeKind.splitScreen);
    }
    if (previous.capability.window.isMultiWindow !=
        current.capability.window.isMultiWindow) {
      kinds.add(CapabilityChangeKind.multiWindow);
    }
    if (previous.capability.fold.posture != current.capability.fold.posture ||
        previous.capability.fold.panelMode !=
            current.capability.fold.panelMode ||
        previous.capability.fold.panelCount !=
            current.capability.fold.panelCount) {
      kinds.add(CapabilityChangeKind.foldPosture);
    }
    if (previous.capability.fold.displayRole !=
        current.capability.fold.displayRole) {
      kinds.add(CapabilityChangeKind.displaySwitch);
    }
    if (previous.features.externalDisplayActive !=
            current.features.externalDisplayActive ||
        previous.displaySize != current.displaySize) {
      kinds.add(CapabilityChangeKind.externalDisplay);
    }
    if (previous.inputs != current.inputs) {
      kinds.add(CapabilityChangeKind.inputDevice);
    }
    if (previous.features != current.features) {
      kinds.add(CapabilityChangeKind.systemFeature);
    }
    if (kinds.isEmpty) {
      kinds.add(CapabilityChangeKind.windowResize);
    }
    return Set<CapabilityChangeKind>.unmodifiable(kinds);
  }

  @override
  void dispose() {
    _changes.close();
    super.dispose();
  }
}

/// Provides the live [DeviceCapabilitySnapshot] to the app shell.
class DeviceCapabilitySnapshotScope
    extends InheritedNotifier<DeviceCapabilityTracker> {
  const DeviceCapabilitySnapshotScope({
    required DeviceCapabilityTracker super.notifier,
    required super.child,
    super.key,
  });

  static DeviceCapabilityTracker? maybeTrackerOf(
    BuildContext context, {
    bool listen = true,
  }) {
    final scope = listen
        ? context
              .dependOnInheritedWidgetOfExactType<
                DeviceCapabilitySnapshotScope
              >()
        : context
              .getInheritedWidgetOfExactType<DeviceCapabilitySnapshotScope>();
    return scope?.notifier;
  }

  static DeviceCapabilitySnapshot? maybeOf(
    BuildContext context, {
    bool listen = true,
  }) {
    return maybeTrackerOf(context, listen: listen)?.snapshot;
  }
}

/// Observes MediaQuery/window metrics for the entire app lifecycle. Unlike a
/// startup-only probe, this emits a new revision on rotation, resize, split
/// screen, fold posture change, external display switch or input change.
class DeviceCapabilityHost extends StatefulWidget {
  const DeviceCapabilityHost({
    required this.child,
    this.tracker,
    this.signalsBuilder,
    super.key,
  });

  final Widget child;
  final DeviceCapabilityTracker? tracker;

  /// Optional native adapter hook. It may be updated at runtime; defaults to
  /// the signals derivable from Flutter MediaQuery only.
  final DeviceCapabilitySignals Function(BuildContext context)? signalsBuilder;

  @override
  State<DeviceCapabilityHost> createState() => _DeviceCapabilityHostState();
}

class _DeviceCapabilityHostState extends State<DeviceCapabilityHost>
    with WidgetsBindingObserver {
  late final DeviceCapabilityTracker _ownedTracker;
  DeviceCapabilityTracker get _tracker => widget.tracker ?? _ownedTracker;
  bool _snapshotNotificationScheduled = false;

  @override
  void initState() {
    super.initState();
    _ownedTracker = DeviceCapabilityTracker();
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
    _ownedTracker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    // Measure the actual host box rather than trusting MediaQuery alone.
    // Multi-window, embedded views and tests can constrain the app to a box
    // smaller than the Flutter view; the snapshot must describe the window
    // the layout is really rendered into.
    return LayoutBuilder(
      builder: (context, constraints) {
        final hostSize =
            constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? constraints.biggest
            : null;
        if (media != null) {
          final signals =
              widget.signalsBuilder?.call(context) ??
              const DeviceCapabilitySignals();
          // The host rebuilds from MediaQuery/metrics; avoid marking its own
          // InheritedNotifier dirty during build. Both owned and injected
          // trackers stay authoritative for runtime rotation/resize/fold
          // changes.
          final change = _tracker.updateFromMediaQuery(
            media,
            windowSize: hostSize,
            signals: signals,
            notify: false,
          );
          if (change != null && !_snapshotNotificationScheduled) {
            _snapshotNotificationScheduled = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _snapshotNotificationScheduled = false;
              if (mounted) {
                _tracker.notifySnapshotChanged();
              }
            });
          }
        }
        return DeviceCapabilitySnapshotScope(
          notifier: _tracker,
          child: widget.child,
        );
      },
    );
  }
}
