// Copyright (c) 2026 anuero
// SPDX-License-Identifier: MIT
//
// Adapted from anuero/LiquidGlass, Sources/LiquidGlass/Shaders.metal,
// commit 892f75fbee0bc48de015d3736f22be7217691bee, Light section.
// https://github.com/anuero/LiquidGlass/blob/892f75fbee0bc48de015d3736f22be7217691bee/Sources/LiquidGlass/Shaders.metal
// Full license: assets/licenses/ANUERO-MIT.txt; see third_party/liquid_glass/THIRD_PARTY_NOTICES.md.
// Changes: GLSL types; fixed multiply-chain exponent; existing Flutter normal;
// light elevation reconstructed from its 2D direction; finite band cutoff.

#ifndef LOCAL_ANUERO_SPECULAR_GLSL
#define LOCAL_ANUERO_SPECULAR_GLSL

// Fixed N.H^32 avoids the upstream variable pow exponent. This is a specular
// lobe tied to normal, view and light, rather than a white outline or gradient.
float anueroSpecularLobe(vec3 normal, vec3 halfVector) {
  float h = max(dot(normal, halfVector), 0.0);
  float h2 = h * h;
  float h4 = h2 * h2;
  float h8 = h4 * h4;
  float h16 = h8 * h8;
  return h16 * h16;
}

float anueroSurfaceSpecular(vec3 normal, vec2 lightDirection, float bevelDepth) {
  // Keep the flat interior exactly stationary when the light moves. The
  // source Gaussian confines the lobe to a thin curved band near the edge.
  if (bevelDepth >= 1.0) return 0.0;
  float bandPosition = (bevelDepth - 0.16) / 0.19;
  float rimBand = exp(-bandPosition * bandPosition);
  vec3 viewDirection = vec3(0.0, 0.0, 1.0);
  vec3 light = normalize(vec3(lightDirection, 0.25));
  vec3 halfVector = normalize(light + viewDirection);
  vec3 oppositeLight = vec3(-light.xy, light.z);
  vec3 oppositeHalf = normalize(oppositeLight + viewDirection);
  return (anueroSpecularLobe(normal, halfVector)
          + anueroSpecularLobe(normal, oppositeHalf) * 0.5) * rimBand;
}

#endif
