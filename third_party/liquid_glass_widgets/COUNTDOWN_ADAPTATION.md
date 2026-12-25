# Pinned package adapter

Upstream: https://github.com/sdegenaar/liquid_glass_widgets
Commit: c35d7e115a52e05389dd8d98c6b32d4582931c33 (1.8.1), MIT.

The application uses the package's geometry and final optical render passes,
through an explicit cached-background Canvas adapter. The original package
shaders and Dart components are retained unchanged. The two countdown variants
add affine background sampling, the existing pointer lens, ablation/debug
uniforms, and compile out the unused iOS 27 cloud/shape-union paths. The app
keeps one shared backdrop capture, one cached geometry texture per surface and
reuses its shader handles. No user data or business models are moved.

Full shader-filter support is not proof of runtime compatibility: the upstream
live-filter probe stalled in the previous runtime environment. The direct
Canvas path requires separate compilation and observable runtime validation.

Canvas samplers explicitly use hardware linear filtering; flat clear pixels
skip only the inactive optical terms. The original live-filter shaders retain
manual interpolation. Per-surface repaint boundaries isolate unrelated cards.


## 2026-10-03 edge-refraction refinement

The previous adapter selected the paraxial lens even when another public material
model was requested, and used a narrow 16-logical-pixel bevel. Large cards showed
most of the displacement behind a thin rim. The adapter now selects the existing
upstream exact Snell (`GlassLensModel.spherical`) implementation, not a newly
invented optics shader. The quarter-circle bevel is 24 logical pixels, limited
to one quarter of the surface's shorter dimension to keep a flat central face.
Geometry and render passes use the same logical thickness without separate
Retina conversions. `PackageGlassStyle.refractionScale = 0.55` restrains grazing
ray reach. Refraction remains controlled by the saved independent lens switch
and continuous lens intensity; pointer magnification is unchanged.

The RGB split follows the upstream displaced ray and the shape normal. Fresnel,
specular and sampling logic remain upstream code. Clear transparency still
sets `uBlurMix` to zero and does not introduce an opaque material fill. The only
derivative shader change in this refinement is the UV diagnostic: its signed
range is +/-64 backdrop pixels, evaluated after the existing reach guard.

Windows Skia and forced Impeller GPU runs both passed independent Snell-law
pixel probes, four-edge and corner direction checks, the original optical
ablations, exact clear-blur endpoint, pointer lens, parent transform sampling,
cache reuse and disposal. The measured top-ray shift 12.5px inside the edge
increased from 1.41px to 12.30px on the same fixture; the center refraction
ablation remains exactly zero. The old +/-24px diagnostic clipped its outermost
probe, so it is not used as an exact maximum-displacement measurement.

Tuning: `lib/app/package_glass_style.dart` exposes `bevelRadius`,
`refractionScale`, `index`, `dispersion`, `fresnel` and `lightingGain`.
Evidence and actual Desktop delivery checks: `audit/edge-refraction-refinement.md`.
Other platform runtime visuals remain UNVERIFIED. This refinement does not
replace the small compatibility capsules or Settings Slider.


## Shared interactive compositor — 2026-10-17

The original upstream control implementations now have opt-in compositor hooks
and the input corrections listed in CHANGELOG. Their gestures, morphing and
spring descriptions are reused. The host uses the single existing optical
shader, extending the float ABI at slots 63..88 for analytic small shapes and
procedural sampling of the real track. Geometry/data primitives are copied from
the pinned sdf.glsl with copyright/SPDX headers. The original optical algorithms
are retained. The high-level host continues importing only the public package.

Two stable source textures are shared per background. Moving thumb shapes
evaluate the same SDF normal/height directly and reuse a FragmentShader handle.
Track geometry/color data is mapped through an inverse affine transform into
source coordinates. Each displaced red/green/blue lookup sees the track at its
own source coordinate; this is not a gradient painted to imitate refraction.
The source does not capture the thumb or recursively re-sample itself.

The host also uses its existing frame-coalesced GlassEnvironmentController for
local pointer light on moving controls. It does not allocate a capture ticker.
SDF output is premultiplied and composited source-over: transparent pixels
outside a thumb preserve the actual track/backdrop instead of clearing its
rectangular bounds to black in a transparent Windows window.

The host removed full-image zooms masquerading as optics, an unused sampled
shader, decorative convex-rim overlays, animated colored shadows and painted
red/blue dispersion. Its reduced-capability material explicitly remains a
basic blur/tint/highlight fallback. The existing real ImageFilter shader is
retained for its distinct native fallback path, not used beneath shared Canvas.

Do not assert pixel-perfect Apple identity or platform support based on package
names. Read audit/open-source-interactions-20261017.md and the current runtime
evidence. This remains a static photo/gradient plus control-track compositor,
not an arbitrary platform-view/video/foreground-text live capture engine.
