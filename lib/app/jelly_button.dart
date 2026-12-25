import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

/// Upstream LiquidStretch owns interruption-safe press/drag/release physics.
/// It transforms the rendered glass; UV refraction itself remains in the GPU
/// sampling core and receives an independent physical pressure spring.
class JellyButton extends StatelessWidget {
  const JellyButton({
    required this.child,
    this.glowColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    super.key,
  });
  final Widget child;
  final Color? glowColor;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.maybeOf(context)?.disableAnimations ?? false) return child;
    return glass.GlassPressMotion(child: child);
  }
}
