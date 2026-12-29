import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:countdown_days/app/device_design_tokens.dart';
import 'package:countdown_days/app/glass_environment.dart';
import 'package:countdown_days/app/hover_lens.dart';
import 'package:countdown_days/app/liquid_glass_material.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:countdown_days/app/memory_safe_image.dart';
import 'package:countdown_days/app/platform_file_image.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

Future<FragmentProgram>? _liquidGlassProgramFuture;
LensShaderFallbackReason? _liquidGlassRuntimeFailure;
final ValueNotifier<int> _liquidGlassCapabilityRevision = ValueNotifier<int>(0);

enum LensShaderFallbackReason {
  backendUnsupported,
  programLoadFailed,
  filterCreationFailed,
}

final ImageProvider<Object> _defaultLiquidGlassBackground =
    memorySafeImageProvider(
      const AssetImage('assets/images/default_background.png'),
      maxWidth: memorySafeBackgroundWidth,
      maxHeight: memorySafeBackgroundHeight,
    );

Future<FragmentProgram> _loadLiquidGlassProgram() {
  return _liquidGlassProgramFuture ??= FragmentProgram.fromAsset(
    'shaders/liquid_glass.frag',
  );
}

class LiquidGlassScope extends InheritedWidget {
  const LiquidGlassScope({
    required this.transparency,
    required this.lensShaderEnabled,
    required this.lensIntensity,
    required this.lensShaderSupported,
    required this.backgroundImage,
    this.nativeDwmBackdropEnabled = false,
    this.runtimeCapabilityRevision = 0,
    this.reducedEffects = false,
    required super.child,
    super.key,
  });

  static const double lensActivationStart = 0.72;
  static const double lensFullStrength = 0.92;

  final double transparency;
  final bool lensShaderEnabled;
  final double lensIntensity;
  final bool lensShaderSupported;
  final ImageProvider<Object> backgroundImage;
  final bool nativeDwmBackdropEnabled;
  final int runtimeCapabilityRevision;

  /// Low-performance/reduced-motion fallback: disables blur, lens shaders and
  /// animated glass while preserving the readable tinted surface.
  final bool reducedEffects;

  static bool reducedEffectsOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.reducedEffects ??
        false;
  }

  static double transparencyOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.transparency ??
        0.35;
  }

  static double opacityOf(BuildContext context) {
    return 1 - transparencyOf(context);
  }

  static bool lensShaderEnabledOf(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<LiquidGlassScope>();
    if (scope?.reducedEffects ?? false) {
      return false;
    }
    return scope?.lensShaderEnabled ?? true;
  }

  static double lensIntensityOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.lensIntensity
            .clamp(0.0, 1.0)
            .toDouble() ??
        1;
  }

  static bool lensShaderSupportedOf(BuildContext context) {
    return forcedFallbackReasonOf(context) == null;
  }

  static LensShaderFallbackReason? forcedFallbackReasonOf(
    BuildContext context,
  ) {
    // Canvas optics and live ShaderFilter support are independent. Only a
    // real completed package paint can clear the compatibility warning.
    // Forced fallback tests disable the sampled scope, so their gate remains.
    if (SampledGlassBackdrop.availableOf(context) &&
        SampledGlassRuntime.hasPainted) {
      return null;
    }
    final reported =
        context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.lensShaderSupported ??
        ImageFilter.isShaderFilterSupported;
    if (!reported) {
      return LensShaderFallbackReason.backendUnsupported;
    }
    return _liquidGlassRuntimeFailure;
  }

  /// Whether Flutter's current graphics backend reports shader-filter
  /// support. This is a compatibility signal, not a user-facing lock: the
  /// preference remains editable and the UI can warn before falling back.
  static bool get runtimeShaderReportedSupported =>
      ImageFilter.isShaderFilterSupported || SampledGlassRuntime.hasPainted;

  static LensShaderFallbackReason? get runtimeShaderFailureReason =>
      SampledGlassRuntime.hasPainted ? null : _liquidGlassRuntimeFailure;

  static bool _sampledCapabilityAnnounced = false;

  /// Notify settings after the first actual optical paint, never on loading.
  static void reportSampledShaderRendered() {
    if (_sampledCapabilityAnnounced || !SampledGlassRuntime.hasPainted) {
      return;
    }
    _sampledCapabilityAnnounced = true;
    _liquidGlassCapabilityRevision.value += 1;
  }

  static Listenable get runtimeCapabilityChanges =>
      _liquidGlassCapabilityRevision;

  static int get currentRuntimeCapabilityRevision =>
      _liquidGlassCapabilityRevision.value;

  static String fallbackReasonDescription(LensShaderFallbackReason reason) {
    return switch (reason) {
      LensShaderFallbackReason.backendUnsupported =>
        '当前 Flutter 图形后端明确不支持自定义 ShaderFilter',
      LensShaderFallbackReason.programLoadFailed => 'GPU 驱动未能加载液态透镜着色器程序',
      LensShaderFallbackReason.filterCreationFailed => 'GPU 驱动未能创建液态透镜滤镜',
    };
  }

  static bool nativeDwmBackdropEnabledOf(BuildContext context) {
    return context
            .dependOnInheritedWidgetOfExactType<LiquidGlassScope>()
            ?.nativeDwmBackdropEnabled ??
        false;
  }

  static double lensMixOf(BuildContext context) {
    return lensMixFor(transparencyOf(context)) * lensIntensityOf(context);
  }

  static double lensMixFor(double transparency) {
    final value = transparency.clamp(0.0, 1.0).toDouble();
    return ((value - lensActivationStart) /
            (lensFullStrength - lensActivationStart))
        .clamp(0.0, 1.0)
        .toDouble();
  }

  /// The inexpensive shared-photo lens is deliberately available through the
  /// *whole* user-facing slider.  [lensMixFor] above remains the stricter gate
  /// for the costly runtime-shader branch, while this mix keeps the visible
  /// magnification and edge refraction under the user's control on every
  /// renderer, including a renderer that cannot run the custom shader.
  static double visualLensMixFor(double transparency) {
    final value = transparency.clamp(0.0, 1.0).toDouble();
    return math.pow(value, 0.74).toDouble();
  }

  /// This is the single gate for the expensive UV branch. When false, no
  /// [ImageFilter.shader] is created and the runtime shader does not execute.
  static bool shouldRunLensShaderOf(BuildContext context) {
    final intensity = lensIntensityOf(context);
    final transparency = transparencyOf(context);
    return lensMixFor(transparency) * intensity >= 0.05 &&
        shouldRunLensShader(
          enabled: lensShaderEnabledOf(context),
          supported: lensShaderSupportedOf(context),
          transparency: transparency,
        );
  }

  static bool shouldRunLensShader({
    required bool enabled,
    required bool supported,
    required double transparency,
  }) {
    return enabled && supported && lensMixFor(transparency) > 0;
  }

  static double sharedLensMixOf(BuildContext context) {
    if (!lensShaderEnabledOf(context)) {
      return 0;
    }
    // A memory-safety pause only suspends ImageFilter.shader.  It must not
    // silently take away the lightweight, slider-controlled lens material.
    return visualLensMixFor(transparencyOf(context)) * lensIntensityOf(context);
  }

  /// Records only a concrete runtime creation failure. Memory pressure,
  /// platform names, frame rate, and accessibility preferences must never call
  /// this method.
  static void reportRuntimeShaderFailure(LensShaderFallbackReason reason) {
    if (_liquidGlassRuntimeFailure == reason) {
      return;
    }
    _liquidGlassRuntimeFailure = reason;
    _liquidGlassCapabilityRevision.value += 1;
  }

  /// An explicit user retry clears a previous runtime failure. A failed
  /// program future must also be discarded or Dart would keep returning the
  /// same error without making another attempt.
  static void allowRuntimeShaderRetryForSession() {
    if (_liquidGlassRuntimeFailure == null) {
      return;
    }
    _liquidGlassRuntimeFailure = null;
    _liquidGlassProgramFuture = null;
    _liquidGlassCapabilityRevision.value += 1;
  }

  /// The portable fallback intentionally peaks around the middle of the
  /// slider. The Beta 1 clear end stays almost sharp instead of becoming a
  /// macOS-style frosted sheet.
  static double blurOf(BuildContext context) {
    if (reducedEffectsOf(context)) {
      return 0;
    }
    return blurFor(transparencyOf(context));
  }

  static double blurFor(double transparency) {
    final value = transparency.clamp(0.0, 1.0).toDouble();
    final middle = (1 - ((value - 0.5).abs() / 0.5)).clamp(0.0, 1.0);
    return 0.24 + (1.42 * middle);
  }

  /// Sigma for the portable local backdrop filter used when the runtime
  /// shader is unavailable, disabled, or below its high-tier activation gate.
  /// The middle of the slider receives a restrained frosted diffusion while
  /// both end stops remain clear enough to preserve the original material
  /// modes. This is always clipped to the individual surface.
  static double portableBackdropSigmaFor(double transparency) {
    return blurFor(transparency) * 3.2;
  }

  static double materialFillAlphaFor(double transparency) =>
      LiquidGlassMaterial.opacityFor(transparency);

  @override
  bool updateShouldNotify(LiquidGlassScope oldWidget) {
    return transparency != oldWidget.transparency ||
        lensShaderEnabled != oldWidget.lensShaderEnabled ||
        reducedEffects != oldWidget.reducedEffects ||
        lensIntensity != oldWidget.lensIntensity ||
        lensShaderSupported != oldWidget.lensShaderSupported ||
        runtimeCapabilityRevision != oldWidget.runtimeCapabilityRevision ||
        backgroundImage != oldWidget.backgroundImage ||
        nativeDwmBackdropEnabled != oldWidget.nativeDwmBackdropEnabled;
  }
}

class LiquidGlassBackdrop extends StatelessWidget {
  const LiquidGlassBackdrop({
    required this.transparency,
    required this.lensShaderEnabled,
    required this.lensIntensity,
    required this.child,
    this.backgroundPath,
    this.backgroundAssetPath,
    this.lensShaderSupportedOverride,
    this.nativeDwmBackdropEnabled = false,
    this.forceReducedEffects = false,
    super.key,
  });

  final double transparency;
  final bool lensShaderEnabled;
  final double lensIntensity;
  final Widget child;

  /// A user-selected photo stored on disk. Takes priority over presets.
  final String? backgroundPath;

  /// A bundled wallpaper from [countdownBackgroundPresets].
  final String? backgroundAssetPath;

  final bool? lensShaderSupportedOverride;
  final bool nativeDwmBackdropEnabled;

  /// Forces the opaque low-tier glass surface (also enabled automatically by
  /// the system's reduce-motion accessibility setting).
  final bool forceReducedEffects;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = transparency.clamp(0.0, 1.0).toDouble();
    final backgroundImage = _liquidGlassBackgroundProvider(
      backgroundPath,
      backgroundAssetPath,
    );
    // Sample the actual photograph at full opacity. DWM is window chrome;
    // fading the photo here washed out the shared optical input texture.
    // The user's transparency still controls the local glass body and blur.
    const backgroundOpacity = 1.0;
    final glassPolicy = GlassEffectPolicy.resolve(
      reduceMotion: MediaQuery.maybeOf(context)?.disableAnimations ?? false,
    );
    final reducedEffects = forceReducedEffects || glassPolicy.opaqueFallback;

    return LiquidGlassScope(
      transparency: value,
      lensShaderEnabled: lensShaderEnabled && !reducedEffects,
      reducedEffects: reducedEffects,
      lensIntensity: lensIntensity.clamp(0.0, 1.0).toDouble(),
      lensShaderSupported:
          lensShaderSupportedOverride ?? ImageFilter.isShaderFilterSupported,
      backgroundImage: backgroundImage,
      nativeDwmBackdropEnabled: nativeDwmBackdropEnabled,
      runtimeCapabilityRevision:
          LiquidGlassScope.currentRuntimeCapabilityRevision,
      child: ColoredBox(
        color: nativeDwmBackdropEnabled
            ? Colors.transparent
            : theme.colorScheme.surface,
        child: SampledGlassBackdrop(
          // ImageFilter.shader and Canvas shader are distinct capabilities.
          // Preserve the native gate, and use sampled optics on Skia instead
          // of substituting a scaled photograph for actual refraction.
          // Canvas and ImageFilter are separate capabilities. Use the package
          // optics across the continuous control; forced test fallback is kept.
          enabled:
              !reducedEffects &&
              lensShaderSupportedOverride != false &&
              lensShaderEnabled &&
              LiquidGlassScope.visualLensMixFor(value) * lensIntensity > 0.001,
          imageProvider: backgroundImage,
          revision: (
            backgroundImage,
            backgroundOpacity,
            nativeDwmBackdropEnabled,
            theme.colorScheme.surface,
          ),
          background: RepaintBoundary(
            key: const ValueKey('liquid-glass-background'),
            child: _LiquidGlassPhotoBackground(
              imageProvider: backgroundImage,
              imageOpacity: backgroundOpacity,
            ),
          ),
          child: LiquidGlassBackdropGroup(
            key: const ValueKey('liquid-glass-backdrop-group'),
            child: child,
          ),
        ),
      ),
    );
  }
}

/// Creates an independent fallback backdrop-capture scope for overlapping glass.
///
/// These groups only matter while the non-native local [BackdropFilter] path is
/// active; native DWM surfaces skip that filter. The root scope keeps one stable
/// key for ordinary, non-overlapping fallback surfaces, while dialogs, menus,
/// and other overlapping fallback layers use a nested scope so Flutter does not
/// combine them into one capture result.
class LiquidGlassBackdropGroup extends StatefulWidget {
  const LiquidGlassBackdropGroup({required this.child, super.key});

  final Widget child;

  @override
  State<LiquidGlassBackdropGroup> createState() =>
      _LiquidGlassBackdropGroupState();
}

class _LiquidGlassBackdropGroupState extends State<LiquidGlassBackdropGroup> {
  // Keep the capture identity stable while sliders and other inherited values
  // rebuild the scene. Replacing this key on every rebuild would invalidate the
  // very layer sharing that the group exists to provide.
  final BackdropKey _backdropKey = BackdropKey();

  @override
  Widget build(BuildContext context) {
    return BackdropGroup(backdropKey: _backdropKey, child: widget.child);
  }
}

/// A clipped material using the upstream SDF optical core when a source
/// texture is available. The flat center is stable; the finite rim refracts.
/// Small nested capsules retain the inexpensive compatibility material to
/// avoid stacking optical layers. A fallback is not full Liquid Glass.
class LiquidGlassSurface extends StatefulWidget {
  const LiquidGlassSurface({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.tintColor,
    this.enableBlur = true,
    this.enableLensShader = false,
    this.enableSharedLens = false,
    this.enableHoverLens = false,
    this.hoverLensSettings = const HoverLensSettings(),
    this.opticalControls = const SampledGlassControls(),
    this.analytic = false,
    this.isolateBackdropGroup = false,
    this.interactive = true,
    this.elevation = 1,
    super.key,
  });

  final Widget child;
  final BorderRadius borderRadius;
  final Color? tintColor;
  final bool enableBlur;
  final bool enableLensShader;
  final bool enableSharedLens;
  // 封面路径由子组件处理图像折射，父表面仍负责统一采集鼠标。
  final bool enableHoverLens;
  final HoverLensSettings hoverLensSettings;
  final SampledGlassControls opticalControls;
  final bool analytic;

  /// Gives this surface its own backdrop key.
  ///
  /// Enable this for a surface that overlaps another glass surface, such as a
  /// dialog or floating menu. Non-overlapping surfaces should keep the default
  /// so they share the root capture operation.
  final bool isolateBackdropGroup;
  final bool interactive;
  final double elevation;

  @override
  State<LiquidGlassSurface> createState() => _LiquidGlassSurfaceState();
}

class _LiquidGlassSurfaceState extends State<LiquidGlassSurface>
    with TickerProviderStateMixin {
  late final HoverLensController _hoverLens;
  late final GlassEnvironmentController _environment;
  late final glass.SingleSpringController _pressSpring;
  bool _reduceMotion = false;
  bool _loadingProgram = false;
  FragmentProgram? _program;
  FragmentShader? _shader;
  ImageFilter? _shaderFilter;
  _LiquidGlassFilterSignature? _shaderFilterSignature;

  @override
  void initState() {
    super.initState();
    _environment = GlassEnvironmentController();
    _pressSpring = glass.SingleSpringController(
      vsync: this,
      spring: glass.GlassSpring.snappy(
        duration: const Duration(milliseconds: 300),
      ),
    );
    _hoverLens = HoverLensController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.maybeOf(context);
    _reduceMotion =
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    _syncLensState();
  }

  void _syncLensState() {
    final canRefract =
        LiquidGlassScope.shouldRunLensShaderOf(context) ||
        SampledGlassBackdrop.availableOf(context);
    _hoverLens.setEnabled(
      widget.interactive &&
          !_reduceMotion &&
          TickerMode.valuesOf(context).enabled &&
          (widget.enableLensShader || widget.enableHoverLens) &&
          canRefract,
    );
    if (widget.enableBlur &&
        widget.enableLensShader &&
        !SampledGlassBackdrop.availableOf(context) &&
        LiquidGlassScope.shouldRunLensShaderOf(context) &&
        _program == null &&
        !_loadingProgram) {
      unawaited(_loadProgram());
    } else if (!widget.enableBlur ||
        !widget.enableLensShader ||
        SampledGlassBackdrop.availableOf(context) ||
        !LiquidGlassScope.shouldRunLensShaderOf(context)) {
      _releaseShaderFilter();
    }
  }

  @override
  void didUpdateWidget(LiquidGlassSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    // 鼠标切换活动卡片也会从 false 变为 true，必须加载已有程序。
    _syncLensState();
  }

  Future<void> _loadProgram() async {
    _loadingProgram = true;
    try {
      final program = await _loadLiquidGlassProgram();
      if (mounted && LiquidGlassScope.shouldRunLensShaderOf(context)) {
        setState(() => _program = program);
      }
    } on Object {
      LiquidGlassScope.reportRuntimeShaderFailure(
        LensShaderFallbackReason.programLoadFailed,
      );
    } finally {
      _loadingProgram = false;
    }
  }

  ImageFilter? _resolveShaderFilter({
    required BuildContext context,
    required double radius,
  }) {
    final program = _program;
    if (SampledGlassBackdrop.availableOf(context) ||
        program == null ||
        !widget.enableBlur ||
        !widget.enableLensShader ||
        !LiquidGlassScope.shouldRunLensShaderOf(context)) {
      _releaseShaderFilter();
      return null;
    }
    final signature = _liquidGlassFilterSignature(
      context: context,
      radius: radius,
      hover: _hoverLens,
      hoverSettings: widget.hoverLensSettings,
      backdrop: true,
      environment: _environment,
    );
    if (_shaderFilter != null && _shaderFilterSignature == signature) {
      return _shaderFilter;
    }
    final result = _createLiquidGlassShaderFilter(
      context: context,
      program: program,
      reusableShader: _shader,
      radius: radius,
      hover: _hoverLens,
      hoverSettings: widget.hoverLensSettings,
      backdrop: true,
      environment: _environment,
    );
    if (result == null) {
      _shader = null;
      _shaderFilter = null;
      _shaderFilterSignature = null;
      return null;
    }
    _shader = result.shader;
    _shaderFilter = result.filter;
    _shaderFilterSignature = signature;
    return result.filter;
  }

  void _releaseShaderFilter() {
    _shader?.dispose();
    _shader = null;
    _shaderFilter = null;
    _shaderFilterSignature = null;
  }

  @override
  void dispose() {
    _releaseShaderFilter();
    _pressSpring.dispose();
    _environment.dispose();
    _hoverLens.dispose();
    super.dispose();
  }

  void _queueEnvironment(PointerEvent event) {
    if (!widget.interactive || _reduceMotion) {
      return;
    }
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) {
      return;
    }
    if (event.kind == PointerDeviceKind.mouse) {
      // globalToLocal 会逆变换页面转场和按钮缩放，不能只减左上角。
      _hoverLens.moveTo(
        box.globalToLocal(event.position),
        box.size,
        globalPosition: event.position,
        viewportSize: MediaQuery.sizeOf(context),
      );
    }
    _environment.queuePointer(
      globalPosition: event.position,
      surfaceBounds: box.localToGlobal(Offset.zero) & box.size,
      viewportSize: MediaQuery.sizeOf(context),
    );
  }

  void _setHovering(bool value) {
    if (widget.interactive && !_reduceMotion) {
      _environment.setHovering(value);
      if (!value) _hoverLens.exit();
    }
  }

  void _setPressed(bool value) {
    if (widget.interactive && !_reduceMotion) {
      _environment.setPressed(value);
      _pressSpring.animateTo(value ? 1 : 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final transparency = LiquidGlassScope.transparencyOf(context);
    final nativeDwmBackdrop = LiquidGlassScope.nativeDwmBackdropEnabledOf(
      context,
    );
    final radius = widget.borderRadius
        .resolve(Directionality.of(context))
        .topLeft
        .x;
    // Do not allocate the legacy shader-filter path underneath package Canvas.
    final shaderFilter = SampledGlassBackdrop.availableOf(context)
        ? null
        : _resolveShaderFilter(context: context, radius: radius);
    final shaderActive = shaderFilter != null;
    final sampledActive =
        widget.enableBlur &&
        SampledGlassBackdrop.availableOf(context) &&
        LiquidGlassScope.lensShaderEnabledOf(context);
    final base = Color.lerp(
      theme.colorScheme.surface,
      widget.tintColor ?? theme.colorScheme.surface,
      widget.tintColor == null ? 0 : 0.12,
    )!;
    // A shared background duplicates a viewport-sized image for each surface.
    // Keep it only on explicitly budgeted hero/panel surfaces; DWM is already
    // the full-window background material on Windows.
    final sharedLensRequested = widget.enableSharedLens;
    final sharedLensMix = sharedLensRequested
        ? LiquidGlassScope.sharedLensMixOf(context)
        : 0.0;
    final globalLensActive = sharedLensMix > 0;
    final lensMix = shaderActive
        ? LiquidGlassScope.lensMixOf(context)
        : sharedLensMix;
    final paintOnlyOptics = nativeDwmBackdrop || sampledActive || shaderActive
        ? 0.0
        : math.max(lensMix, widget.enableBlur ? 0.22 : 0.0).toDouble();
    final fillAlpha = LiquidGlassMaterial.opacityFor(transparency);

    Widget material = DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: widget.borderRadius,
        // 厚度由内侧明暗边表现；保留 elevation API，不再生成外投影。
        boxShadow: const [],
      ),
      child: ClipRRect(
        borderRadius: widget.borderRadius,
        child: Stack(
          fit: StackFit.passthrough,
          children: [
            if (globalLensActive && !shaderActive && !sampledActive)
              Positioned.fill(
                child: _SharedBackgroundLens(
                  key: const ValueKey('global-liquid-glass-photo-lens'),
                  borderRadius: widget.borderRadius,
                  strength: lensMix,
                ),
              ),
            Positioned.fill(
              // 只有光学层随鼠标刷新，倒计时文本、按钮和列表不参与逐帧 build。
              child: sampledActive
                  ? SampledGlassLayer(
                      key: const ValueKey('liquid-glass-sampled-optics'),
                      borderRadius: widget.borderRadius,
                      strength: LiquidGlassScope.sharedLensMixOf(context),
                      transparency: transparency,
                      environment: _environment,
                      hover: _hoverLens,
                      hoverSettings: widget.hoverLensSettings,
                      controls:
                          SampledGlassOpticalScope.of(context) ??
                          widget.opticalControls,
                      analytic: widget.analytic,
                      pressSpring: _pressSpring,
                      onRendered: LiquidGlassScope.reportSampledShaderRendered,
                      fallback: KeyedSubtree(
                        // Preserve the selected hero's fallback identity while
                        // its shared texture prepares or drawing is rejected.
                        // This is the same base material, with no nested lens
                        // or duplicate image/shader allocation.
                        key: globalLensActive
                            ? const ValueKey('global-liquid-glass-photo-lens')
                            : null,
                        child: _LiquidGlassOptics(
                          shaderFilter: null,
                          enabled: widget.enableBlur,
                          child: _GlassTint(base: base, fillAlpha: fillAlpha),
                        ),
                      ),
                      child: _GlassTint(base: base, fillAlpha: fillAlpha),
                    )
                  : ListenableBuilder(
                      listenable: Listenable.merge([_hoverLens, _environment]),
                      child: _GlassTint(base: base, fillAlpha: fillAlpha),
                      builder: (context, tint) {
                        final fallback = _LiquidGlassOptics(
                          shaderFilter: _resolveShaderFilter(
                            context: context,
                            radius: radius,
                          ),
                          enabled: widget.enableBlur,
                          child: tint!,
                        );
                        return fallback;
                      },
                    ),
            ),
            if (paintOnlyOptics > 0)
              Positioned.fill(
                child: GlassOpticsOverlay(
                  controller: _environment,
                  borderRadius: widget.borderRadius,
                  reflectionStrength: 0.07 + (0.12 * paintOnlyOptics),
                ),
              ),
            // Optical layers above can appear or disappear as transparency
            // crosses a quality threshold. A stable Stack-level key keeps
            // stateful controls in the content subtree mounted as their
            // sibling indices change (notably the settings sheet Sliders).
            KeyedSubtree(
              key: const ValueKey('liquid-glass-content'),
              child: widget.child,
            ),
            // A real optical surface defines its silhouette through its
            // geometry-dependent Fresnel/specular response. The static white
            // stroke belongs only to the inexpensive compatibility material.
            if (!sampledActive && !shaderActive)
              Positioned.fill(
                child: LiquidGlassInnerEdge(borderRadius: widget.borderRadius),
              ),
          ],
        ),
      ),
    );

    if (widget.isolateBackdropGroup) {
      material = LiquidGlassBackdropGroup(child: material);
    }

    material = HoverLensScope(
      controller: _hoverLens,
      settings: widget.hoverLensSettings,
      enabled: _hoverLens.enabled,
      environment: _environment,
      child: material,
    );
    // DWM 可以省去装饰高光，但有实际透镜时仍需要接收鼠标。
    if (!widget.interactive ||
        _reduceMotion ||
        (paintOnlyOptics <= 0 &&
            !widget.enableLensShader &&
            !widget.enableHoverLens &&
            !sampledActive)) {
      return material;
    }
    material = MouseRegion(
      onEnter: (event) {
        _setHovering(true);
        _queueEnvironment(event);
      },
      onHover: _queueEnvironment,
      onExit: (_) => _setHovering(false),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _queueEnvironment(event);
          _setPressed(true);
        },
        onPointerMove: _queueEnvironment,
        onPointerUp: (_) => _setPressed(false),
        onPointerCancel: (_) => _setPressed(false),
        child: material,
      ),
    );
    return material;
  }
}

/// A single floating control shell. Keep one interactive target per capsule;
/// groups of independent actions must use separate instances.
class LiquidGlassCapsule extends StatelessWidget {
  const LiquidGlassCapsule({
    required this.child,
    this.tintColor,
    this.radius = 999,
    this.elevation = 0.55,
    super.key,
  });

  final Widget child;
  final Color? tintColor;
  final double radius;
  final double elevation;

  @override
  Widget build(BuildContext context) {
    if (child is SwitchListTile) return child;
    return LiquidGlassSurface(
      borderRadius: BorderRadius.circular(radius),
      tintColor: tintColor,
      elevation: elevation,
      enableBlur: true,
      interactive: true,
      analytic: true,
      child: FilledButtonTheme(
        data: FilledButtonThemeData(
          style:
              FilledButtonTheme.of(context).style?.copyWith(
                backgroundColor: const WidgetStatePropertyAll(
                  Colors.transparent,
                ),
                shadowColor: const WidgetStatePropertyAll(Colors.transparent),
                elevation: const WidgetStatePropertyAll(0),
                foregroundColor: WidgetStatePropertyAll(
                  Theme.of(context).colorScheme.onSurface,
                ),
              ) ??
              FilledButton.styleFrom(
                backgroundColor: Colors.transparent,
                foregroundColor: Theme.of(context).colorScheme.onSurface,
                elevation: 0,
              ),
        ),
        child: Material(color: Colors.transparent, child: child),
      ),
    );
  }
}

/// Compatibility entry for callers requesting the shared optical source.
/// Missing capability yields the surrounding honest blur/tint fallback; never
/// zoom a full photograph and present that zoom as optical refraction.
class _SharedBackgroundLens extends StatelessWidget {
  const _SharedBackgroundLens({
    required this.borderRadius,
    required this.strength,
    super.key,
  });
  final BorderRadius borderRadius;
  final double strength;
  @override
  Widget build(BuildContext context) {
    if (!SampledGlassBackdrop.availableOf(context)) {
      return const SizedBox.expand();
    }
    return SampledGlassLayer(
      borderRadius: borderRadius,
      strength: strength,
      transparency: LiquidGlassScope.transparencyOf(context),
      analytic: true,
      fallback: const SizedBox.expand(),
      child: const SizedBox.expand(),
    );
  }
}

/// Applies the same edge-lensing shader to an opaque image inside a glass
/// surface. This lets custom covers refract instead of merely receiving a
/// translucent colour overlay.
class LiquidGlassImageLens extends StatefulWidget {
  const LiquidGlassImageLens({
    required this.child,
    this.radius = 24,
    this.enableLensShader = false,
    super.key,
  });

  final Widget child;
  final double radius;
  final bool enableLensShader;

  @override
  State<LiquidGlassImageLens> createState() => _LiquidGlassImageLensState();
}

class _LiquidGlassImageLensState extends State<LiquidGlassImageLens> {
  HoverLensScope? _hoverScope;
  bool _loadingProgram = false;
  FragmentProgram? _program;
  FragmentShader? _shader;
  ImageFilter? _shaderFilter;
  _LiquidGlassFilterSignature? _shaderFilterSignature;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _hoverScope = HoverLensScope.maybeOf(context);
    _syncLensState();
  }

  void _syncLensState() {
    if (widget.enableLensShader &&
        !SampledGlassBackdrop.availableOf(context) &&
        LiquidGlassScope.shouldRunLensShaderOf(context) &&
        _program == null &&
        !_loadingProgram) {
      unawaited(_loadProgram());
    } else if (!widget.enableLensShader ||
        SampledGlassBackdrop.availableOf(context) ||
        !LiquidGlassScope.shouldRunLensShaderOf(context)) {
      _releaseShaderFilter();
    }
  }

  @override
  void didUpdateWidget(LiquidGlassImageLens oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncLensState();
  }

  Future<void> _loadProgram() async {
    _loadingProgram = true;
    try {
      final program = await _loadLiquidGlassProgram();
      if (mounted && LiquidGlassScope.shouldRunLensShaderOf(context)) {
        setState(() => _program = program);
      }
    } on Object {
      LiquidGlassScope.reportRuntimeShaderFailure(
        LensShaderFallbackReason.programLoadFailed,
      );
    } finally {
      _loadingProgram = false;
    }
  }

  ImageFilter? _resolveShaderFilter(BuildContext context) {
    final program = _program;
    if (SampledGlassBackdrop.availableOf(context) ||
        program == null ||
        !widget.enableLensShader ||
        !LiquidGlassScope.shouldRunLensShaderOf(context)) {
      _releaseShaderFilter();
      return null;
    }
    final signature = _liquidGlassFilterSignature(
      context: context,
      radius: widget.radius,
      hover: _hoverScope?.controller,
      hoverSettings: _hoverScope?.settings ?? const HoverLensSettings(),
      environment: _hoverScope?.environment,
    );
    if (_shaderFilter != null && _shaderFilterSignature == signature) {
      return _shaderFilter;
    }
    final result = _createLiquidGlassShaderFilter(
      context: context,
      program: program,
      reusableShader: _shader,
      radius: widget.radius,
      hover: _hoverScope?.controller,
      hoverSettings: _hoverScope?.settings ?? const HoverLensSettings(),
      environment: _hoverScope?.environment,
    );
    if (result == null) {
      _shader = null;
      _shaderFilter = null;
      _shaderFilterSignature = null;
      return null;
    }
    _shader = result.shader;
    _shaderFilter = result.filter;
    _shaderFilterSignature = signature;
    return result.filter;
  }

  void _releaseShaderFilter() {
    _shader?.dispose();
    _shader = null;
    _shaderFilter = null;
    _shaderFilterSignature = null;
  }

  @override
  void dispose() {
    _releaseShaderFilter();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final image = widget.child;
    if (SampledGlassBackdrop.availableOf(context) &&
        LiquidGlassScope.sharedLensMixOf(context) > 0 &&
        image is Image) {
      // A cover has its own static source image. Cache it on decode/resize;
      // the parent lens/light controllers repaint only this shared shader.
      // Do not scale the image: edge refraction changes actual texture UVs.
      return SampledGlassBackdrop(
        enabled: true,
        revision: (image.image, widget.radius),
        imageProvider: image.image,
        background: image,
        child: SampledGlassLayer(
          key: const ValueKey('liquid-glass-cover-sampled-optics'),
          borderRadius: BorderRadius.circular(widget.radius),
          strength: LiquidGlassScope.sharedLensMixOf(context),
          transparency: LiquidGlassScope.transparencyOf(context),
          environment: _hoverScope?.environment,
          hover: _hoverScope?.controller,
          hoverSettings: _hoverScope?.settings ?? const HoverLensSettings(),
          fallback: _buildOptics(context),
          child: LiquidGlassBody(
            opacity: LiquidGlassMaterial.opacityFor(
              LiquidGlassScope.transparencyOf(context),
            ),
            tint: Colors.white,
          ),
        ),
      );
    }
    final hover = _hoverScope?.controller;
    if (hover == null) return _buildOptics(context);
    // 封面使用父卡片的同一个控制器，按钮覆盖图片也不会丢失鼠标事件。
    return ListenableBuilder(
      listenable: hover,
      builder: (context, _) => _buildOptics(context),
    );
  }

  Widget _buildOptics(BuildContext context) {
    final filter = _resolveShaderFilter(context);
    final body = LiquidGlassBody(
      opacity: LiquidGlassMaterial.opacityFor(
        LiquidGlassScope.transparencyOf(context),
      ),
      tint: Colors.white,
    );
    final image = widget.child;
    if (filter != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ImageFiltered(
            key: const ValueKey('liquid-glass-image-shader-filter'),
            imageFilter: filter,
            child: widget.child,
          ),
          Positioned.fill(child: body),
        ],
      );
    }
    final blur = LiquidGlassScope.blurOf(context);
    return Stack(
      fit: StackFit.expand,
      children: [
        ImageFiltered(
          imageFilter: LiquidGlassMaterial.portableFilterFor(
            LiquidGlassScope.transparencyOf(context),
            LiquidGlassScope.portableBackdropSigmaFor(
              LiquidGlassScope.transparencyOf(context),
            ),
          ),
          child: image,
        ),
        Positioned.fill(child: body),
        Positioned.fill(
          child: _FallbackEdgeDiffusion(
            key: const ValueKey('liquid-glass-image-fallback-filter'),
            radius: widget.radius,
            strength: blur,
          ),
        ),
      ],
    );
  }
}

// 保留第一段方案的独立验证入口：改为 true 后完整重启可固定中心预览。
// 也可构建时传 --dart-define=COUNTDOWN_LENS_PREVIEW=true，无须修改源码。
// false 时继续使用鼠标平滑跟随；这里不会关闭正式的悬浮透镜。
const bool _previewHoverLens = false;
const double _hoverLensRadius = 112.0; // 逻辑像素，绑定时乘设备像素比。
const double _hoverLensStrength = 0.30; // 0–1，只控制外围非线性弯曲。
const double _hoverLensMagnification = 1.20; // 1–2，完全激活时中心倍率。
const bool _fixedLensPreview =
    _previewHoverLens || bool.fromEnvironment('COUNTDOWN_LENS_PREVIEW');

typedef _LiquidGlassFilterSignature = ({
  double radius,
  double pixelRatio,
  double transparency,
  double lensMix,
  Offset hoverCenter,
  double hoverAmount,
  HoverLensSettings hoverSettings,
  double lightAngle,
  double lightEnergy,
});

_LiquidGlassFilterSignature _liquidGlassFilterSignature({
  required BuildContext context,
  required double radius,
  HoverLensController? hover,
  HoverLensSettings hoverSettings = const HoverLensSettings(),
  bool backdrop = false,
  GlassEnvironmentController? environment,
}) {
  return (
    radius: radius,
    pixelRatio: MediaQuery.devicePixelRatioOf(context),
    transparency: LiquidGlassScope.transparencyOf(context),
    lensMix: LiquidGlassScope.lensMixOf(context),
    // 固定预览与正式悬浮共用同一份参数快照，确保缓存和 GPU 绑定一致。
    // (0.5, 0.5) 指输入纹理中心：封面为局部中心，背景为视口纹理中心。
    hoverCenter: _fixedLensPreview
        ? const Offset(0.5, 0.5)
        : ((backdrop ? hover?.backdropCenter : hover?.center) ??
              const Offset(0.5, 0.5)),
    hoverAmount: _fixedLensPreview ? 1.0 : (hover?.amount ?? 0),
    hoverSettings: _fixedLensPreview
        ? const HoverLensSettings(
            radius: _hoverLensRadius,
            strength: _hoverLensStrength,
            magnification: _hoverLensMagnification,
          )
        : hoverSettings,
    lightAngle:
        environment?.lightAngle ?? GlassEnvironmentController.defaultLightAngle,
    lightEnergy: environment?.lightIntensity ?? 0.52,
  );
}

({FragmentShader shader, ImageFilter filter})? _createLiquidGlassShaderFilter({
  required BuildContext context,
  required FragmentProgram program,
  required FragmentShader? reusableShader,
  required double radius,
  HoverLensController? hover,
  HoverLensSettings hoverSettings = const HoverLensSettings(),
  bool backdrop = false,
  GlassEnvironmentController? environment,
}) {
  if (_liquidGlassRuntimeFailure != null) {
    return null;
  }
  FragmentShader? shader = reusableShader;
  try {
    shader ??= program.fragmentShader();
    final inputs = _liquidGlassFilterSignature(
      context: context,
      radius: radius,
      hover: hover,
      hoverSettings: hoverSettings,
      backdrop: backdrop,
      environment: environment,
    );
    final pixelRatio = inputs.pixelRatio;
    final lensMix = inputs.lensMix;
    final noiseStrength = lensMix >= 0.70
        ? 0.02 + (0.02 * ((lensMix - 0.70) / 0.30).clamp(0.0, 1.0))
        : 0.0;
    final lightDirection = Offset(
      math.cos(inputs.lightAngle),
      math.sin(inputs.lightAngle),
    );
    final hoverCenter = inputs.hoverCenter;
    shader
      ..setFloat(2, radius * pixelRatio)
      // 玻璃本体的轻微折射独立于鼠标透镜的半径、强度和倍率。
      ..setFloat(3, LiquidGlassMaterial.refractionPixels * pixelRatio)
      ..setFloat(4, 0.006 + (0.018 * lensMix))
      ..setFloat(5, lightDirection.dx)
      ..setFloat(6, lightDirection.dy)
      ..setFloat(7, inputs.lightEnergy)
      ..setFloat(8, pixelRatio)
      ..setFloat(9, lensMix)
      ..setFloat(10, noiseStrength)
      // 不写入 0、1 和 sampler 0，它们由 ImageFilter.shader 自动提供。
      // 此工厂也服务封面图片，统一初始化可避免两个调用路径行为不同。
      ..setFloat(11, hoverCenter.dx)
      ..setFloat(12, hoverCenter.dy)
      // 预览开启时与第一段完全一致：固定中心、完整激活，使用上方三个常量。
      // 关闭预览后从鼠标控制器读取位置和激活量，保留正式交互。
      ..setFloat(13, inputs.hoverSettings.radius * pixelRatio)
      ..setFloat(14, inputs.hoverSettings.strength)
      ..setFloat(15, inputs.hoverSettings.magnification)
      ..setFloat(16, inputs.hoverAmount);
    // uniform 改变后创建新的滤镜快照；仅修改缓存 Shader 无法触发重绘。
    // FragmentShader 自身仍复用，避免每帧重新分配着色器。
    return (
      shader: shader,
      filter: LiquidGlassMaterial.withRefraction(
        ImageFilter.shader(shader),
        inputs.transparency,
      ),
    );
  } on Object {
    shader?.dispose();
    LiquidGlassScope.reportRuntimeShaderFailure(
      LensShaderFallbackReason.filterCreationFailed,
    );
    return null;
  }
}

class _LiquidGlassOptics extends StatelessWidget {
  const _LiquidGlassOptics({
    required this.shaderFilter,
    required this.enabled,
    required this.child,
  });
  final ImageFilter? shaderFilter;
  final bool enabled;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    // Low-tier fallback keeps only the tinted body: no BackdropFilter is
    // allocated, which removes the dominant GPU/blur cost on weak devices.
    if (LiquidGlassScope.reducedEffectsOf(context)) return child;
    // 内层胶囊的 enableBlur=false 仍有效，避免嵌套控件重复模糊背景。
    if (!enabled) return child;
    final active =
        shaderFilter != null && LiquidGlassScope.shouldRunLensShaderOf(context);
    return BackdropFilter.grouped(
      key: ValueKey(
        active
            ? 'liquid-glass-shader-filter'
            : 'liquid-glass-portable-backdrop-filter',
      ),
      // 每个表面只有一个 BackdropFilter；shader 已包含基础材质滤镜。
      // 不支持 shader 时仍保留高斯模糊、去饱和与上方的白色柔光。
      filter: active
          ? shaderFilter!
          : LiquidGlassMaterial.portableFilterFor(
              LiquidGlassScope.transparencyOf(context),
              LiquidGlassScope.portableBackdropSigmaFor(
                LiquidGlassScope.transparencyOf(context),
              ),
            ),
      // Windows 透明窗口的背景纹理带 alpha；直接替换过滤区域，
      // 避免 srcOver 再混入未模糊原图，产生清晰网格重影。
      blendMode: BlendMode.src,
      child: child,
    );
  }
}

/// Low-cost fallback for disabled/unsupported shaders. It softly diffuses the
/// local edge with four tiny gradients and never allocates a BackdropFilter or
/// a duplicated image layer.
class _FallbackEdgeDiffusion extends StatelessWidget {
  const _FallbackEdgeDiffusion({
    required this.radius,
    required this.strength,
    super.key,
  });

  final double radius;
  final double strength;

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surface;
    final band = math.min(7.0, math.max(3.0, radius * 0.24));
    final alpha = (0.012 + (strength * 0.012)).clamp(0.014, 0.034);
    final fog = color.withValues(alpha: alpha);
    return IgnorePointer(
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Align(
              alignment: Alignment.topCenter,
              child: SizedBox(
                height: band,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [fog, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                height: band,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.bottomCenter,
                      end: Alignment.topCenter,
                      colors: [fog, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: SizedBox(
                width: band,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: [fog, Colors.transparent]),
                  ),
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: SizedBox(
                width: band,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.centerRight,
                      end: Alignment.centerLeft,
                      colors: [fog, Colors.transparent],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GlassTint extends StatelessWidget {
  const _GlassTint({required this.base, required this.fillAlpha});
  final Color base;
  final double fillAlpha;

  @override
  Widget build(BuildContext context) =>
      LiquidGlassBody(opacity: fillAlpha, tint: base);
}

class _LiquidGlassGradient extends StatelessWidget {
  const _LiquidGlassGradient();

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primaryContainer.withValues(alpha: 0.07),
            colors.surface.withValues(alpha: 0.02),
            colors.tertiaryContainer.withValues(alpha: 0.06),
          ],
          stops: const [0, 0.48, 1],
        ),
      ),
      child: Stack(
        children: [
          Positioned(
            top: -110,
            right: -70,
            child: _GlowOrb(
              color: colors.primary.withValues(alpha: 0.13),
              size: 310,
            ),
          ),
          Positioned(
            bottom: -130,
            left: -90,
            child: _GlowOrb(
              color: colors.tertiary.withValues(alpha: 0.10),
              size: 360,
            ),
          ),
        ],
      ),
    );
  }
}

ImageProvider<Object> _liquidGlassBackgroundProvider(
  String? backgroundPath,
  String? backgroundAssetPath,
) {
  if (backgroundPath != null) {
    return memorySafeImageProvider(
      platformFileImage(backgroundPath),
      maxWidth: memorySafeBackgroundWidth,
      maxHeight: memorySafeBackgroundHeight,
    );
  }
  if (backgroundAssetPath != null) {
    return memorySafeImageProvider(
      AssetImage(backgroundAssetPath),
      maxWidth: memorySafeBackgroundWidth,
      maxHeight: memorySafeBackgroundHeight,
    );
  }
  return _defaultLiquidGlassBackground;
}

class _LiquidGlassPhotoBackground extends StatelessWidget {
  const _LiquidGlassPhotoBackground({
    required this.imageProvider,
    this.imageOpacity = 1,
  });

  final ImageProvider<Object> imageProvider;
  final double imageOpacity;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Image(
          image: imageProvider,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.low,
          gaplessPlayback: true,
          opacity: AlwaysStoppedAnimation<double>(imageOpacity),
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const _DefaultBackgroundImage(),
        ),
        const _LiquidGlassGradient(),
      ],
    );
  }
}

class _DefaultBackgroundImage extends StatelessWidget {
  const _DefaultBackgroundImage();

  @override
  Widget build(BuildContext context) {
    return Image(
      image: _defaultLiquidGlassBackground,
      fit: BoxFit.cover,
      filterQuality: FilterQuality.low,
      excludeFromSemantics: true,
    );
  }
}

class _GlowOrb extends StatelessWidget {
  const _GlowOrb({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
