// Copyright 2025, Christopher Banes and the Haze project contributors
// SPDX-License-Identifier: Apache-2.0
//
// Adapted from chrisbanes/haze, GlassShaders.kt, commit:
// 84ec8030de37f0b7d7f611ab63ad7099ccabb51b
// https://github.com/chrisbanes/haze/blob/84ec8030de37f0b7d7f611ab63ad7099ccabb51b/haze-glass/src/commonMain/kotlin/dev/chrisbanes/haze/glass/GlassShaders.kt
// License: assets/licenses/HAZE-APACHE-2.0.txt; see third_party/liquid_glass/THIRD_PARTY_NOTICES.md.
//
// Changes for Flutter: prefix symbols, pass uniforms as function arguments,
// express all distances in logical pixels, and omit optional refraction folds.
// The caller retains Snell's law for IOR-dependent displacement magnitude.
// This is Haze's empirical edge profile, not an Apple native implementation.

#ifndef LOCAL_HAZE_EDGE_REFRACTION_GLSL
#define LOCAL_HAZE_EDGE_REFRACTION_GLSL

float hazeSmootherstep(float x) {
  float t = clamp(x, 0.0, 1.0);
  return t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

vec4 hazeReversedSmootherstep(vec4 t) {
  t = clamp(t, 0.0, 1.0);
  return vec4(1.0) - t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
}

// Blend the nearest rectangle faces over one sample rather than selecting an
// axis abruptly. Unlike max(q, 0), this gradient also exists inside square edges.
// Opposing faces cancel at the centre; callers fade the undefined direction.
vec2 hazeRectangleGradient(vec2 localCoord, vec2 size, float blendWidth) {
  vec4 edgeDistance = vec4(-localCoord.x, localCoord.x - size.x,
                           -localCoord.y, localCoord.y - size.y);
  float maxDistance = max(max(edgeDistance.x, edgeDistance.y),
                          max(edgeDistance.z, edgeDistance.w));
  vec4 weights = hazeReversedSmootherstep(
      (vec4(maxDistance) - edgeDistance) / max(blendWidth, 0.01));
  float totalWeight = dot(weights, vec4(1.0));
  return vec2(weights.y - weights.x, weights.w - weights.z)
      / max(totalWeight, 0.0001);
}

// Haze edgeRefractionGradient(), with radii supplied by the caller. Lighting
// uses the silhouette radii; refraction uses the upstream expanded optical radii.
// The analytic arc joins the straight face through a quintic window. No finite
// differences, derivative builtins, background reads, or GPU resources needed.
vec2 hazeShapeGradient(vec2 localCoord, vec2 size, vec4 radii, float blendWidth) {
  vec2 delta = vec2(0.0);
  bool corner = false;
  if (localCoord.x < radii.x && localCoord.y < radii.x) {
    delta = localCoord - vec2(radii.x);
    corner = true;
  } else if (localCoord.x > size.x - radii.y && localCoord.y < radii.y) {
    delta = localCoord - vec2(size.x - radii.y, radii.y);
    corner = true;
  } else if (localCoord.x > size.x - radii.z && localCoord.y > size.y - radii.z) {
    delta = localCoord - vec2(size.x - radii.z, size.y - radii.z);
    corner = true;
  } else if (localCoord.x < radii.w && localCoord.y > size.y - radii.w) {
    delta = localCoord - vec2(radii.w, size.y - radii.w);
    corner = true;
  }
  blendWidth = max(blendWidth, 0.01);
  if (!corner) return hazeRectangleGradient(localCoord, size, blendWidth);
  float cornerDistance = length(delta);
  float axisDistance = min(abs(delta.x), abs(delta.y));
  if (axisDistance >= blendWidth) return delta / max(cornerDistance, 0.0001);
  float cornerWeight = hazeSmootherstep(axisDistance / blendWidth);
  return mix(hazeRectangleGradient(localCoord, size, blendWidth),
             delta / max(cornerDistance, 0.0001), cornerWeight);
}

// Haze RefractionProfile.Edge: rapid boundary decay with a finite smooth cutoff.
// Read a displaced background UV, never stretch the foreground widget. The
// interior remains exactly stationary once distance reaches edgeWidth; the
// cutoff value and its first derivative are zero, avoiding an interior seam.
vec2 hazeEdgeDisplacement(vec2 localCoord, vec2 size, vec4 cornerRadii,
                         float opticalDistance, float edgeWidth,
                         float strengthPixels, float blendWidth) {
  if (edgeWidth <= 0.0 || opticalDistance >= edgeWidth || strengthPixels <= 0.0) {
    return vec2(0.0);
  }
  float t = clamp(opticalDistance / edgeWidth, 0.0, 1.0);
  float cutoff = max(1.0 - t * t, 0.0);
  float profile = exp(-t / 0.225) * cutoff * cutoff;
  float minSize = min(size.x, size.y);
  vec4 opticalRadii = min(cornerRadii * 1.5, vec4(minSize * 0.5));
  vec2 gradient = hazeShapeGradient(localCoord, size, opticalRadii, blendWidth);
  float gradientLength = length(gradient);
  float centerFade = hazeSmootherstep(gradientLength / 0.5);
  float magnitude = profile * min(strengthPixels, minSize * 0.5);
  return -gradient / max(gradientLength, 0.0001) * centerFade * magnitude;
}

#endif
