#include <flutter/runtime_effect.glsl>
precision highp float;
// Original slots 0..16 retained; 0/1 and sampler 0 are engine supplied.
// Input pixels/texture size are supplied by Impeller; original 17-float ABI.
uniform vec2 u_size;
uniform float u_radius;
uniform float u_refraction;
uniform float u_zoom;
uniform float u_light_x;
uniform float u_light_y;
uniform float u_energy;
uniform float u_pixel_ratio;
uniform float u_lens_mix;
uniform float u_noise_strength;
// 鼠标透镜新增参数；接在原有 float uniforms 后，保留 0–10 的索引。
// 11–12：中心的归一化局部坐标；13：物理像素半径；14：外围扭曲强度；
// 15：中心放大倍率；16：激活量，由鼠标进入/离开的平滑动画驱动。
uniform vec2 u_hover_center;
uniform float u_hover_radius;
uniform float u_hover_strength;
uniform float u_hover_magnification;
uniform float u_hover_amount;
uniform sampler2D u_texture_input;
out vec4 frag_color;
vec4 sample_glass_pixels(vec2 point) {
  vec2 safe_size = max(u_size, vec2(1.0));
  vec2 uv = point / safe_size;
#if defined(IMPELLER_TARGET_OPENGLES) && !defined(IMPELLER_OPENGLES_UNFLIPPED_DEPRECATED)
  uv.y = 1.0 - uv.y;
#endif
  vec2 texel = 1.0 / safe_size;
  return texture(u_texture_input, clamp(uv, texel * 0.5, vec2(1.0) - texel * 0.5));
}
vec4 sample_glass_edge_pixels(vec2 point, float edge_clarity) {
  return sample_glass_pixels(point); // The live ImageFilter owns its blur pass.
}
#include "liquid_glass_core.glsl"
void main() {
  frag_color = render_glass(FlutterFragCoord().xy,
      u_size, vec4(u_radius), vec4(1.0), 0.0);
}
