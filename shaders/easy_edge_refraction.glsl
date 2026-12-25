// Copyright (c) 2025 Ahmed Gamil
// SPDX-License-Identifier: MIT
// Adapted from liquid_glass_easy 4.3.4, liquid_glass_common.glsl,
// computeRefractedPosition(). The source's 3D SDF-normal/Snell model is
// retained; our app supplies the existing rounded-rectangle SDF gradient.
// Full license: assets/licenses/LIQUID-GLASS-EASY-MIT.txt.
#ifndef COUNTDOWN_EASY_EDGE_REFRACTION_GLSL
#define COUNTDOWN_EASY_EDGE_REFRACTION_GLSL

vec2 easyEdgeRefraction(vec2 outwardNormal, float signedDistance,
                        float edgeWidth, float refractiveIndex,
                        float strength) {
  // The signed distance is negative inside the glass. At the flat center,
  // h=1 makes the surface normal face the viewer, so there is no UV shift.
  float h = clamp(-signedDistance / max(edgeWidth, 0.001), 0.0, 1.0);
  float bulge = sqrt(max(1.0 - h * h, 0.0));
  vec3 surfaceNormal = normalize(vec3(outwardNormal * bulge, h));
  vec3 ray = refract(vec3(0.0, 0.0, -1.0), surfaceNormal,
                     1.0 / max(refractiveIndex, 1.0));

  // A smootherstep shoulder widens the visible refraction without an
  // interior seam. Moving only the sampled background keeps text stable.
  float t = 1.0 - h;
  float zone = t * t * t * (t * (t * 6.0 - 15.0) + 10.0);
  return ray.xy * (edgeWidth * strength * 5.0 * zone);
}

#endif
