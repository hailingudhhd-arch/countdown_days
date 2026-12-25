// SPDX-License-Identifier: MIT
// Countdown adaptation of liquid_glass_widgets (Sebastian Degenaar) and
// liquid_glass_renderer / motor (Tim Lehmann). See THIRD_PARTY_NOTICES.
import 'package:flutter/widgets.dart';
import '../../src/renderer/liquid_glass_renderer.dart';

/// Public press-motion facade retaining the upstream LiquidStretch physics.
class GlassPressMotion extends StatelessWidget {
  /// Creates a press/drag spring without replacing child input handlers.
  const GlassPressMotion({required this.child, super.key});

  /// Interactive content; gestures and semantics continue to belong to it.
  final Widget child;

  @override
  Widget build(BuildContext context) => LiquidStretch(
      interactionScale: .98,
      stretch: .12,
      suppressInteractionOnChildren: false,
      anchorStretchSettings: AnchorStretchSettings.nativeTremor,
      child: child);
}

/// Allows a host with an explicit background texture to keep the upstream
/// controls' gestures/physics while using one shared optical compositor.
/// No renderer is replaced unless the host explicitly installs this scope.
class GlassRenderingOverride extends InheritedWidget {
  /// Installs an explicit-texture surface builder for this subtree.
  const GlassRenderingOverride(
      {required this.surfaceBuilder, required super.child, super.key});

  /// Replaces drawing only, after upstream interaction state has been resolved.
  final Widget Function(
          BuildContext, LiquidShape, LiquidGlassSettings, Widget, double)
      surfaceBuilder;

  /// Reads the host compositor and subscribes to replacements.
  static GlassRenderingOverride? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassRenderingOverride>();

  /// Reads a host during lifecycle initialization without subscribing.
  static GlassRenderingOverride? peek(BuildContext context) =>
      context.getInheritedWidgetOfExactType<GlassRenderingOverride>();

  @override
  bool updateShouldNotify(GlassRenderingOverride oldWidget) =>
      surfaceBuilder != oldWidget.surfaceBuilder;
}

/// Exact geometry/colors of the already-painted track. A host can composite
/// this simple track into its sampled background on the GPU, before refraction.
/// This avoids a toImage capture and new textures on every drag frame.
class GlassControlTrackScope extends InheritedWidget {
  /// Describes the track drawn by the upstream control in this frame.
  const GlassControlTrackScope(
      {required this.geometryKey,
      required this.firstColor,
      required this.secondColor,
      required this.trackHeight,
      required this.fraction,
      required this.isSwitch,
      this.rtl = false,
      required super.child,
      super.key});

  /// Stable layout anchor; no image capture is attached to this key.
  final GlobalKey geometryKey;

  /// Active slider color, or top of the switch gradient.
  final Color firstColor;

  /// Inactive slider color, or bottom of the switch gradient.
  final Color secondColor;

  /// Painted track height in logical pixels.
  final double trackHeight;

  /// Active fraction of a slider in [0, 1].
  final double fraction;

  /// Selects the switch's vertical gradient instead of a slider's two regions.
  final bool isSwitch;

  /// Whether the slider fill begins at the right edge.
  final bool rtl;

  /// Reads geometry/colors for refraction under the thumb.
  static GlassControlTrackScope? of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<GlassControlTrackScope>();

  @override
  bool updateShouldNotify(GlassControlTrackScope oldWidget) =>
      geometryKey != oldWidget.geometryKey ||
      firstColor != oldWidget.firstColor ||
      secondColor != oldWidget.secondColor ||
      trackHeight != oldWidget.trackHeight ||
      fraction != oldWidget.fraction ||
      isSwitch != oldWidget.isSwitch ||
      rtl != oldWidget.rtl;
}
