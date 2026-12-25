import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// 可调的近似材质参数；这些不是 Apple 对外公布的原生材质常量。
/// blurSigma 是 Flutter 的逻辑像素标准差，不能等同于 iOS 内部模糊半径。
abstract final class LiquidGlassMaterial {
  // Frosted compatibility material keeps the original diffusion amount.
  // Actual refractive glass uses the upstream-style small blur below, so
  // background structures survive and its bent edge can be perceived.
  static const double blurSigma = 24;
  static const double refractiveBlurSigma = 6;
  static const double refractiveBlurMix = 0.65;
  static const double saturation = 0.92;
  // The existing continuous control is opaque at 0 and extremely clear at 100.
  static const double minOpacity = 0.022;
  static const double maxOpacity = 1.0;
  // Logical pixels of finite edge travel, not a whole-card zoom. Haze's
  // smooth cutoff keeps the central background stationary at this strength.
  static const double refractionPixels = 10.0;
  static const double rimWidth = 0.8;
  static const double rimHighlight = 0.48;
  static const double bottomShade = 0.09;
  static const double innerGlow = 0.09;
  static const double innerGlowSigma = 2.5;

  /// Original Beta 1 curve: 0% is solid, 100% has only a 2.2% body.
  /// The former 10–18% clamp obscured the user's saved extreme-clear mode.
  static double opacityFor(double transparency) {
    final value = transparency.clamp(0.0, 1.0).toDouble();
    return (minOpacity + (maxOpacity - minOpacity) * math.pow(1 - value, 0.76))
        .clamp(minOpacity, maxOpacity)
        .toDouble();
  }

  /// Scattering and desaturation fall continuously to zero at 100%.
  /// Finite edge refraction remains active there, independent of blur.
  static double blurMixFor(double transparency) =>
      refractiveBlurMix * (1 - transparency.clamp(0.0, 1.0));
  static double saturationFor(double transparency) =>
      saturation + (1 - saturation) * transparency.clamp(0.0, 1.0);

  // Compatibility callers see the same shared filter instance that surfaces
  // use at the current slider value. The fallback also works before any
  // surface requests a filter, while movement stays continuously mapped.
  static final ui.ImageFilter _legacyBaseFilter = _backgroundFilter(
    blurSigma,
    saturation,
  );
  static ui.ImageFilter get baseFilter =>
      _lastPortableFilter ?? _legacyBaseFilter;
  static ui.ImageFilter? _lastPortableFilter;
  static double? _lastPortableTransparency;
  static double? _lastPortableSigma;

  /// The compatibility path follows the same slider, including its clear end.
  /// Cache the last filter so pointer repaints do not create a new GPU filter.
  static ui.ImageFilter portableFilterFor(double transparency, double sigma) {
    if (_lastPortableFilter != null &&
        _lastPortableTransparency == transparency &&
        _lastPortableSigma == sigma) {
      return _lastPortableFilter!;
    }
    _lastPortableTransparency = transparency;
    _lastPortableSigma = sigma;
    return _lastPortableFilter = _backgroundFilter(
      sigma,
      saturationFor(transparency),
    );
  }

  /// Filter the sampled background, never foreground labels or controls.
  /// Keep alpha unchanged so the native desktop backdrop remains transparent.
  static ui.ImageFilter _backgroundFilter(
    double sigma,
    double colorSaturation,
  ) => ui.ImageFilter.compose(
    outer: ui.ColorFilter.matrix(<double>[
      0.2126 * (1 - colorSaturation) + colorSaturation,
      0.7152 * (1 - colorSaturation),
      0.0722 * (1 - colorSaturation),
      0,
      0,
      0.2126 * (1 - colorSaturation),
      0.7152 * (1 - colorSaturation) + colorSaturation,
      0.0722 * (1 - colorSaturation),
      0,
      0,
      0.2126 * (1 - colorSaturation),
      0.7152 * (1 - colorSaturation),
      0.0722 * (1 - colorSaturation) + colorSaturation,
      0,
      0,
      0,
      0,
      0,
      1,
      0,
    ]),
    inner: ui.ImageFilter.blur(
      sigmaX: sigma,
      sigmaY: sigma,
      tileMode: TileMode.clamp,
    ),
  );

  /// 复用现有 shader 的玻璃折射与鼠标透镜，再做扩散和去饱和。
  /// 将 shader 放在 inner，避免预先模糊扩展输入纹理后改变鼠标坐标。
  /// 这是同一条滤镜链，不代表 GPU 只有一次 pass；高斯模糊仍有成本。
  static ui.ImageFilter withRefraction(
    ui.ImageFilter shader,
    double transparency,
  ) {
    final clear = transparency.clamp(0.0, 1.0).toDouble();
    // At the clear endpoint, only the UV-warping shader remains.
    if (clear >= 1.0) return shader;
    return ui.ImageFilter.compose(
      outer: _backgroundFilter(
        refractiveBlurSigma * (1 - clear),
        saturationFor(clear),
      ),
      inner: shader,
    );
  }
}

/// 中层：纯白半透明本体与很轻的柔光，不使用整卡 Opacity 包裹前景内容。
class LiquidGlassBody extends StatelessWidget {
  const LiquidGlassBody({required this.opacity, required this.tint, super.key});

  final double opacity;
  final Color tint;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: ColoredBox(
      color: Color.lerp(
        tint,
        Colors.white,
        1 - opacity,
      )!.withValues(alpha: opacity),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Colors.white.withValues(alpha: 0.025 * opacity),
              // 仅保留极轻的既有配色，主体仍为纯白透光层。
              tint.withValues(alpha: 0.012 * opacity),
              Colors.transparent,
            ],
          ),
        ),
      ),
    ),
  );
}

/// 顶层：内发光、上侧亮边、下侧暗边。裁剪后没有落在玻璃外的投影。
class LiquidGlassInnerEdge extends StatelessWidget {
  const LiquidGlassInnerEdge({required this.borderRadius, super.key});
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(painter: _InnerEdgePainter(borderRadius)),
    ),
  );
}

class _InnerEdgePainter extends CustomPainter {
  const _InnerEdgePainter(this.borderRadius);
  final BorderRadius borderRadius;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final rect = Offset.zero & size;
    final outer = borderRadius.toRRect(rect);
    final edge = outer.deflate(LiquidGlassMaterial.rimWidth / 2);
    canvas.save();
    canvas.clipRRect(outer);
    // 模糊描边被限制在轮廓内部，形成厚度的柔光，不产生外投影。
    canvas.drawRRect(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = Colors.white.withValues(alpha: LiquidGlassMaterial.innerGlow)
        ..maskFilter = const MaskFilter.blur(
          BlurStyle.normal,
          LiquidGlassMaterial.innerGlowSigma,
        ),
    );
    canvas.drawRRect(
      edge,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = LiquidGlassMaterial.rimWidth
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: LiquidGlassMaterial.rimHighlight),
            Colors.white.withValues(alpha: 0.08),
            Colors.black.withValues(alpha: LiquidGlassMaterial.bottomShade),
          ],
          stops: const [0, 0.48, 1],
        ).createShader(rect),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_InnerEdgePainter oldDelegate) =>
      oldDelegate.borderRadius != borderRadius;
}
