import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

/// Clear glass using the upstream SDF bevel and exact Snell refraction.
/// The background is displaced only inside this finite curved edge; the face
/// remains flat. Tint and the user's transparency endpoint stay in the body.
abstract final class PackageGlassStyle {
  // All dimensions in this Canvas adapter are logical pixels, not Retina px.
  // A wider bevel exposes the ray bending across the card's straight sides and
  // rounded corners, instead of concentrating it behind a thin bright rim.
  static const double bevelRadius = 24.0;
  static const double refractionScale = 0.55;
  static const double lightingGain = 3.5;
  static const double index = 1.24;
  static const double dispersion = 0.028;
  static const double fresnel = 0.80;

  /// Small controls retain a flat central face. Geometry and the final optical
  /// pass MUST use the same value; separate /3 conversions change ray height
  /// without changing the surface normal and produce inconsistent edges.
  static double bevelFor(Size size) =>
      math.min(bevelRadius, math.min(size.width, size.height) * 0.25);

  static glass.LiquidGlassSettings material({
    required Size size,
    required double lightAngle,
    required double lightIntensity,
    required double saturation,
  }) => glass.LiquidGlassSettings(
    glassColor: Colors.transparent,
    blur: 0,
    thickness: bevelFor(size),
    refractiveIndex: index,
    chromaticAberration: dispersion,
    fresnelStrength: fresnel,
    lightAngle: lightAngle,
    lightIntensity: (lightIntensity * lightingGain).clamp(0.0, 4.0),
    saturation: saturation,
    ambientStrength: 0,
    // Reuse the package's existing refract() model. The independent scale above
    // limits its grazing-angle reach without flattening its curved edge profile.
    lensModel: glass.GlassLensModel.spherical,
    bodyMode: glass.GlassBodyMode.clear,
    shadow: const [],
  );
}
