// Copyright 2025, Tim Lehmann for whynotmake.it
// Copyright 2026, Sebastian Degenaar for pixel-innovations.com
// SPDX-License-Identifier: MIT
// Upstream primitives extracted from sdf.glsl for the single-shape control
// path. This avoids declaring the scene uniform array in the optical pass.
float sdfRRect(in vec2 p, in vec2 b, in float r) {
    float shortest = min(b.x, b.y);
    r = min(r, shortest);
    vec2 q = abs(p) - b + r;
    return min(max(q.x, q.y), 0.0) + length(max(q, 0.0)) - r;
}
// Same helper as upstream sdf.glsl, retained with its clamped logarithm.
float fastPow(float x, float n) { return exp2(n * log2(max(x, 1e-4))); }

float squircleShape(vec2 p, vec2 b, float zone, float n) {
    vec2 q = abs(p) - b + zone;
    vec2 m = max(q, 0.0);
    float M = max(m.x, m.y);
    float corner = 0.0;
    if (M > 1e-4) {
        vec2 mNorm = m / M;
        corner = M * fastPow(fastPow(mNorm.x, n) + fastPow(mNorm.y, n), 1.0 / n);
    }
    return min(max(q.x, q.y), 0.0) + corner - zone;
}

float sdfSquircle(in vec2 p, in vec2 b, in float r) {
    float boxShort = min(b.x, b.y);
    r    = min(r, boxShort);
    float zone = min(r * 1.528, boxShort);
    float base = 1.0 - 0.29289322 * (r / max(zone, 1e-4));
    float n    = -1.0 / log2(clamp(base, 0.5, 0.9999));
    return squircleShape(p, b, zone, n);
}
