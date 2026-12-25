// Shared optical core. Retains the application's original hover/noise math,
// and adapts Haze (Apache-2.0), liquid_glass_easy (MIT), and anuero (MIT).
// Full licenses and attribution: assets/licenses/ and third_party/liquid_glass/.
#include "haze_edge_refraction.glsl"
#include "easy_edge_refraction.glsl"
#include "anuero_specular.glsl"

vec2 input_uv(vec2 fragment, vec2 size) {
  vec2 uv = fragment / size;
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  // 旧版 GLES 需要翻转；Flutter 3.47 的输入已统一为自上而下。
  // 用引擎宏兼容两种纹理方向，避免新版再次翻转。
  uv.y = 1.0 - uv.y;
#endif
  return uv;
}

vec2 sample_axis(vec2 logical_axis) {
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  logical_axis.y = -logical_axis.y;
#endif
  return logical_axis;
}

float hash21(vec2 point) {
  vec2 value = fract(point * vec2(0.1031, 0.1030));
  value += dot(value, value.yx + vec2(33.33));
  return fract((value.x + value.y) * value.x);
}

float value_noise(vec2 point) {
  vec2 cell = floor(point);
  vec2 local = fract(point);
  local = local * local * (3.0 - 2.0 * local);

  float a = hash21(cell);
  float b = hash21(cell + vec2(1.0, 0.0));
  float c = hash21(cell + vec2(0.0, 1.0));
  float d = hash21(cell + vec2(1.0, 1.0));

  return mix(mix(a, b, local.x), mix(c, d, local.x), local.y);
}

// Exactly two fixed octaves. There are no dynamic loops or time-dependent
// frequencies, so the high-tier liquid perturbation stays deterministic and
// inexpensive on mobile and integrated GPUs.
float liquid_noise_2(vec2 point) {
  return value_noise(point) * 0.67
      + value_noise(point * 2.03 + vec2(17.17, 9.31)) * 0.33;
}

float rounded_box_sdf(vec2 point, vec2 half_size, float radius) {
  vec2 q = abs(point) - (half_size - vec2(radius));
  return length(max(q, vec2(0.0)))
      + min(max(q.x, q.y), 0.0)
      - radius;
}

// Analytic SDF normal. This avoids four additional SDF evaluations per pixel.
vec2 rounded_box_normal(
  vec2 point,
  vec2 half_size,
  float radius
) {
  vec2 point_sign = vec2(
    point.x < 0.0 ? -1.0 : 1.0,
    point.y < 0.0 ? -1.0 : 1.0
  );
  vec2 q = abs(point) - (half_size - vec2(radius));
  vec2 outside = max(q, vec2(0.0));
  float outside_length = length(outside);

  if (outside_length > 0.001) {
    return outside / outside_length * point_sign;
  }

  return q.x > q.y
      ? vec2(point_sign.x, 0.0)
      : vec2(0.0, point_sign.y);
}

float schlick_fresnel(float normal_dot_view) {
  float grazing = 1.0 - clamp(normal_dot_view, 0.0, 1.0);
  float grazing_2 = grazing * grazing;
  float grazing_5 = grazing_2 * grazing_2 * grazing;
  // F0 ~= 0.04 is a suitable dielectric approximation for clear glass.
  return 0.04 + 0.96 * grazing_5;
}

// 逆向采样：输出像素不动，改为读取更靠近透镜中心的原图像素。
// 这样图案会被放大，不需要截图，也不需要另加一次纹理采样。
vec2 hover_lens_source(vec2 fragment, vec2 size) {
  // 同时尊重现有透镜总强度；未激活时直接返回原坐标。
  float activation = clamp(u_hover_amount, 0.0, 1.0)
      * clamp(u_lens_mix, 0.0, 1.0);
  if (activation <= 0.0) return fragment;

  vec2 center = clamp(u_hover_center, vec2(0.0), vec2(1.0)) * size;
  vec2 delta = fragment - center;
  float radius = max(u_hover_radius, 1.0);
  float t = dot(delta, delta) / (radius * radius);
  if (t >= 1.0) return fragment;

  // t 是归一化半径的平方。窗口函数在边界处的值及一、二阶导数
  // 均为零，避免透镜边界突然跳回原图形成接缝。
  float edge = 1.0 - t;
  float window = edge * edge * edge;
  float magnification = clamp(u_hover_magnification, 1.0, 2.0);
  float strength = clamp(u_hover_strength, 0.0, 1.0);

  // 完全激活时中心附近的采样缩放为 1 / magnification。
  // strength * t 在中心为零，主要改变外围弯曲，不改变中心倍率。
  float pull = activation * window
      * (1.0 - 1.0 / magnification + strength * t);
  return center + delta * (1.0 - pull);
}

// Both backends pass local shape pixels. ImageFilter uses physical pixels;
// Canvas uses logical pixels. Radius/displacement use the same unit as size.
// sample_glass_pixels() is supplied by the backend: local input texture, or
// an offset into ONE shared, cached background texture for Windows/Skia.
vec4 render_glass(vec2 fragment, vec2 size, vec4 corner_radii,
                  vec4 effects, float debug_mode) {
  vec2 safe_size = max(size, vec2(1.0));
  vec2 source_pixel = hover_lens_source(fragment, safe_size);
  float lens = clamp(u_lens_mix, 0.0, 1.0);
  if (lens <= 0.001) return sample_glass_pixels(source_pixel);

  float pixel_ratio = max(u_pixel_ratio, 0.5);
  float antialias = max(1.0, 0.75 * pixel_ratio);
  vec2 half_size = max(safe_size * 0.5 - vec2(antialias), vec2(1.0));
  vec2 point = fragment - safe_size * 0.5;
  vec4 radii = clamp(corner_radii, vec4(0.0), vec4(min(half_size.x, half_size.y)));
  float radius = point.y < 0.0
      ? (point.x < 0.0 ? radii.x : radii.y)
      : (point.x > 0.0 ? radii.z : radii.w);
  float signed_distance = rounded_box_sdf(point, half_size, radius);
  float inside = 1.0 - smoothstep(0.0, antialias, signed_distance);
  float inset = max(-signed_distance, 0.0);
  // liquid_glass_easy's wider optical shoulder is visibly refractive over a
  // photographic background. A fixed pixel cap prevents huge cards from
  // becoming full-surface magnifiers; the flat center stays untouched.
  float shoulder_width = clamp(radius * 1.18, 20.0 * pixel_ratio, 34.0 * pixel_ratio);
  float rim_width = clamp(radius * 0.09, 1.25 * pixel_ratio, 3.5 * pixel_ratio);
  float shoulder = inside * (1.0 - smoothstep(rim_width, shoulder_width, inset));
  float rim = inside * (1.0 - smoothstep(0.0, rim_width, inset));
  float optical = lens * clamp(0.84 * shoulder + 0.16 * rim, 0.0, 1.0);
  if (debug_mode > 0.5 && debug_mode < 1.5) {
    return vec4(vec3(clamp(0.5 + signed_distance / 32.0, 0.0, 1.0)), 1.0);
  }
  if (optical <= 0.001) {
    if (debug_mode > 1.5) return vec4(0.5, 0.5, 0.0, 1.0);
    return sample_glass_pixels(source_pixel);
  }

  vec2 gradient = hazeShapeGradient(fragment, safe_size, radii, pixel_ratio);
  vec2 liquid_perturbation = vec2(0.0);
  float grain = 0.0;
  float noise_amount = clamp(u_noise_strength, 0.0, 0.04);
  if (lens >= 0.70 && noise_amount > 0.0001) {
    vec2 noise_position = fragment / max(22.0 * pixel_ratio, 1.0);
    float nx = liquid_noise_2(noise_position);
    float ny = liquid_noise_2(noise_position * 1.07 + vec2(31.73, -14.19));
    liquid_perturbation = (vec2(nx, ny) - 0.5) * 2.0;
    grain = nx - 0.5;
  }
  vec2 normal_2d = normalize(gradient + liquid_perturbation * noise_amount * 5.0 * shoulder);
  vec3 surface_normal = normalize(vec3(normal_2d * (0.30 + 1.48 * rim + 0.34 * shoulder), 1.0));
  // MIT-licensed liquid_glass_easy's bevel uses the SDF gradient as a 3D
  // normal and Snell's refract() to offset the BACKGROUND read. Its smooth
  // 34 px shoulder makes the bend visible without zooming the card center.
  // Preserve the app's existing intensity and optical ablation controls.
  float edge_strength = 0.09 * clamp(u_refraction / (10.0 * pixel_ratio), 0.0, 1.7)
      * (1.0 + clamp(u_zoom, 0.0, 0.1) * 0.35);
  vec2 displacement = easyEdgeRefraction(normal_2d, signed_distance,
      shoulder_width, 1.47, edge_strength) * lens * effects.x;
  displacement += liquid_perturbation * noise_amount * 0.55 * shoulder
      * max(u_refraction, 0.0) * effects.x;
  vec2 sampled_pixel = source_pixel + displacement;
  // Glass's curved shoulder must sample recognizable source structures:
  // broad diffusion made the former refraction almost imperceptible. Keep
  // 88% clear sampling at the rim, fading smoothly into the scattered centre.
  // Both images are cached already; no new texture/capture is made per frame.
  float edge_clarity = 0.88 * optical;
  vec4 sampled = sample_glass_edge_pixels(sampled_pixel, edge_clarity);
  // RGB separation follows the same refracted ray and fades across the
  // shoulder. The shift is below one logical pixel to avoid colored ghosts.
  float chroma_mask = rim * smoothstep(0.72, 0.92, lens) * effects.y;
  vec2 chroma = normalize(displacement + vec2(0.00001))
      * (0.12 + 0.33 * lens) * chroma_mask * pixel_ratio;
  if (chroma_mask > 0.01) {
    vec4 warm = sample_glass_edge_pixels(sampled_pixel + chroma, edge_clarity);
    vec4 cool = sample_glass_edge_pixels(sampled_pixel - chroma, edge_clarity);
    sampled.rgb = vec3(warm.r, sampled.g, cool.b);
  }

  vec2 light_2d = vec2(u_light_x, u_light_y);
  light_2d *= inversesqrt(max(dot(light_2d, light_2d), 0.0001));
  float fresnel = schlick_fresnel(dot(surface_normal, vec3(0.0, 0.0, 1.0))) * effects.z;
  float depth = clamp(inset / max(shoulder_width, 0.001), 0.0, 1.0);
  // anuero's N.H^32 lobes and Gaussian curved-band window. Light direction
  // changes with the existing pointer controller; it is not a painted border.
  float specular = anueroSurfaceSpecular(surface_normal, light_2d, depth) * effects.w;
  float energy = clamp(u_energy, 0.0, 1.5);
  float dark_side = max(-dot(normal_2d, light_2d), 0.0);
  // Refraction spans the bevel, but reflection belongs to its much thinner
  // optical rim. A broad white shoulder made large cards look like frost.
  float cavity = lens * rim * (0.28 + 0.72 * dark_side);
  sampled.rgb *= 1.0 - clamp(cavity * energy * 0.24, 0.0, 0.18);
  sampled.rgb *= vec3(1.0) - vec3(0.006, 0.003, 0.001)
      * optical * depth * (1.0 - 0.35 * rim) * energy;
  // A contour from the SDF, surface normal and moving light replaces a fixed
  // white stroke. The background sample still supplies the glass color;
  // this narrow dielectric reflection merely reveals its curved boundary.
  float lit_side = max(dot(normal_2d, light_2d), 0.0);
  float reflection = lens * energy * clamp(
      rim * (0.10 + 0.48 * lit_side + 0.38 * fresnel + 0.72 * specular)
      + shoulder * 0.025 * fresnel, 0.0, 0.72);
  vec3 environment = mix(sampled.rgb, vec3(sampled.a), 0.92);
  sampled.rgb = mix(sampled.rgb, environment, reflection);
  sampled.rgb += vec3(grain * 2.0 * noise_amount * shoulder * sampled.a);
  if (debug_mode > 1.5 && debug_mode < 2.5) return vec4(surface_normal * 0.5 + 0.5, 1.0);
  if (debug_mode > 2.5 && debug_mode < 3.5) return vec4(0.5 + displacement / 16.0, 0.0, 1.0);
  if (debug_mode > 3.5 && debug_mode < 4.5) return vec4(0.5 + chroma / 4.0, chroma_mask, 1.0);
  if (debug_mode > 4.5 && debug_mode < 5.5) return vec4(vec3(fresnel * optical), 1.0);
  if (debug_mode > 5.5) return vec4(vec3(specular * optical), 1.0);
  return vec4(clamp(sampled.rgb, vec3(0.0), vec3(max(sampled.a, 0.0))), sampled.a);
}
