import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:countdown_days/app/glass_environment.dart';
import 'package:countdown_days/app/hover_lens.dart';
import 'package:countdown_days/app/liquid_glass.dart' show LiquidGlassScope;
import 'package:countdown_days/app/liquid_glass_material.dart';
import 'package:countdown_days/app/package_glass_style.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

// Canvas adaptation of liquid_glass_widgets 1.8.1 (MIT), pinned in third_party.
// Its complete SDF/height, Snell/paraxial refraction, dispersion, Fresnel and
// specular shaders are preserved with explicit background inputs appended.
// App changes: shared cache, invalidation/generation guards, bounded textures,
// transform-correct sampling and the existing independent pointer lens.
// See third_party/liquid_glass_widgets/COUNTDOWN_ADAPTATION.md and LICENSE.

Future<(ui.FragmentProgram, ui.FragmentProgram)>? _packagePrograms;

/// Load real package assets; loading is not claimed as a successful GPU draw.
Future<(ui.FragmentProgram, ui.FragmentProgram)> preparePackageGlass() =>
    _packagePrograms ??= Future.wait([
      ui.FragmentProgram.fromAsset(
        'packages/liquid_glass_widgets/shaders/countdown_glass_render.frag',
      ),
      ui.FragmentProgram.fromAsset(
        'packages/liquid_glass_widgets/shaders/countdown_glass_geometry.frag',
      ),
    ]).then((programs) => (programs[0], programs[1]));

abstract final class SampledGlassRuntime {
  static const String renderer = 'liquid_glass_widgets 1.8.1 / cached Canvas';
  static int geometryRenders = 0;
  static int captures = 0;
  static int liveShaders = 0;
  static int liveTextures = 0;
  static bool hasPainted = false;
  static String? failure;
}

/// Optical test/debug controls. Production defaults enable every optical term.
/// These controls never update application settings or countdown data.
@immutable
class SampledGlassControls {
  const SampledGlassControls({
    this.refraction = 1,
    this.dispersion = 1,
    this.fresnel = 1,
    this.specular = 1,
    this.blur = 1,
    this.trackContent = 1,
    this.debugMode = 0,
  });
  final double refraction;
  final double dispersion;
  final double fresnel;
  final double specular;
  final double blur;
  final double trackContent;
  final int debugMode;
}

/// Optical ablation/debug controls shared by the real controls and surfaces.
/// This scope changes uniforms only; it never changes business preferences.
class SampledGlassOpticalScope extends InheritedWidget {
  const SampledGlassOpticalScope({
    required this.controls,
    required super.child,
    super.key,
  });
  final SampledGlassControls controls;
  static SampledGlassControls? of(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<SampledGlassOpticalScope>()
      ?.controls;
  @override
  bool updateShouldNotify(SampledGlassOpticalScope oldWidget) =>
      controls != oldWidget.controls;
}

/// Shared source texture, independent of pointer/clock/foreground repaints.
/// Windows/Skia cannot use ImageFilter.shader, but can run a sampled Canvas
/// shader. Capture only the application's photo/gradient backdrop, once per
/// image, size or backdrop-material change; never screenshot the whole UI per
/// frame. The legacy filter is retained only as a compatibility path; this
/// static-background adapter does not claim arbitrary live-content capture.
class SampledGlassBackdrop extends StatefulWidget {
  const SampledGlassBackdrop({
    required this.background,
    required this.child,
    required this.enabled,
    required this.revision,
    this.imageProvider,
    super.key,
  });
  final Widget background;
  final Widget child;
  final bool enabled;
  final Object revision;
  final ImageProvider<Object>? imageProvider;

  static bool availableOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_TextureScope>()?.enabled ??
      false;

  @override
  State<SampledGlassBackdrop> createState() => _SampledGlassBackdropState();
}

class _SampledGlassBackdropState extends State<SampledGlassBackdrop> {
  final _BackdropTexture _texture = _BackdropTexture();
  ImageStream? _stream;
  late final ImageStreamListener _imageListener;

  @override
  void initState() {
    super.initState();
    _imageListener = ImageStreamListener(
      (info, _) {
        info.dispose();
        _texture.invalidate();
      },
      onError: (Object error, StackTrace? stack) {
        _texture.invalidate(); // The existing image widget paints its fallback.
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _resolveImage();
  }

  void _resolveImage() {
    _stream?.removeListener(_imageListener);
    _stream = widget.imageProvider?.resolve(
      createLocalImageConfiguration(context),
    );
    _stream?.addListener(_imageListener);
  }

  @override
  void didUpdateWidget(SampledGlassBackdrop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.imageProvider != widget.imageProvider) _resolveImage();
    if (oldWidget.revision != widget.revision) _texture.invalidate();
  }

  @override
  void dispose() {
    _stream?.removeListener(_imageListener);
    _texture.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _texture.setEnabled(widget.enabled);
    return LayoutBuilder(
      builder: (context, constraints) {
        _texture.setSize(constraints.biggest);
        return _TextureScope(
          texture: _texture,
          enabled: widget.enabled,
          child: glass.GlassRenderingOverride(
            surfaceBuilder: _packageControlSurface,
            child: Stack(
              fit: StackFit.expand,
              children: [
                RepaintBoundary(
                  key: _texture.boundaryKey,
                  child: widget.background,
                ),
                widget.child,
              ],
            ),
          ),
        );
      },
    );
  }
}

// The upstream controls keep their native gesture/state/spring code; only
// their synthetic/frosted drawing is replaced by the shared optical pipeline.
Widget _packageControlSurface(
  BuildContext context,
  glass.LiquidShape shape,
  glass.LiquidGlassSettings settings,
  Widget child,
  double interaction,
) {
  final radius =
      shape.toBorderRadius() ??
      BorderRadius.circular(
        shape.effectiveRadius.isFinite ? shape.effectiveRadius : 999,
      );
  final fallback = ClipRRect(
    borderRadius: radius,
    child: ColoredBox(color: const Color(0xDDFFFFFF), child: child),
  );
  return SampledGlassLayer(
    borderRadius: radius,
    strength: LiquidGlassScope.sharedLensMixOf(context),
    transparency: LiquidGlassScope.transparencyOf(context),
    analytic: true,
    superellipse: shape.isSuperellipse,
    controls:
        SampledGlassOpticalScope.of(context) ?? const SampledGlassControls(),
    interactionIntensity: MediaQuery.disableAnimationsOf(context)
        ? 0
        : interaction,
    fallback: fallback,
    child: child,
  );
}

class _TextureScope extends InheritedWidget {
  const _TextureScope({
    required this.texture,
    required this.enabled,
    required super.child,
  });
  final _BackdropTexture texture;
  final bool enabled;
  @override
  bool updateShouldNotify(_TextureScope oldWidget) =>
      oldWidget.texture != texture || oldWidget.enabled != enabled;
}

class _BackdropTexture extends ChangeNotifier {
  final GlobalKey boundaryKey = GlobalKey();
  ui.Image? raw;
  ui.Image? blurred;
  Size size = Size.zero;
  double pixelRatio = 1;
  bool enabled = false;
  bool _disposed = false;
  bool _scheduled = false;
  bool _busy = false;
  int _generation = 0;
  int _failures = 0;

  void setEnabled(bool value) {
    if (enabled == value) return;
    enabled = value;
    invalidate();
  }

  void setSize(Size value) {
    if (size == value) return;
    size = value;
    invalidate();
  }

  void invalidate() {
    if (_disposed) return;
    _generation++;
    _failures = 0;
    _schedule();
  }

  void _schedule({bool requestFrame = true}) {
    if (_scheduled || _disposed) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (_disposed || _busy) return;
      if (!enabled) {
        _replace(null, null);
      } else if (_failures < 2 && !size.isEmpty && size.isFinite) {
        unawaited(_capture());
      }
    });
    if (requestFrame) {
      WidgetsBinding.instance.scheduleFrame();
    }
  }

  Future<void> _capture() async {
    final boundary = boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary || !boundary.hasSize) return;
    if (boundary.debugNeedsPaint) {
      // A covered/offstage background is intentionally not painted, so asking
      // for another frame here would schedule frames forever. Wait for the next
      // naturally scheduled frame (for example a transition or route pop)
      // instead of driving an idle animation loop.
      _schedule(requestFrame: false);
      return;
    }
    _busy = true;
    final generation = _generation;
    final sourceSize = size;
    // Cap the longest texture dimension at 2048. All surfaces share both
    // images, so pointer movement creates no new image or shader resources.
    final ratio = math.min(1.0, 2048 / sourceSize.longestSide);
    ui.Image? nextRaw;
    ui.Image? nextBlurred;
    try {
      nextRaw = await boundary.toImage(pixelRatio: ratio);
      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      canvas.drawImage(
        nextRaw,
        Offset.zero,
        Paint()
          ..imageFilter = ui.ImageFilter.blur(
            sigmaX: LiquidGlassMaterial.refractiveBlurSigma * ratio,
            sigmaY: LiquidGlassMaterial.refractiveBlurSigma * ratio,
            tileMode: TileMode.clamp,
          ),
      );
      final picture = recorder.endRecording();
      try {
        nextBlurred = await picture.toImage(nextRaw.width, nextRaw.height);
      } finally {
        picture.dispose();
      }
      if (_disposed || !enabled || generation != _generation) return;
      pixelRatio = ratio;
      _replace(nextRaw, nextBlurred);
      nextRaw = null;
      nextBlurred = null;
      SampledGlassRuntime.captures++;
    } on Object catch (error) {
      _failures++;
      SampledGlassRuntime.failure = 'Backdrop capture: $error';
    } finally {
      nextRaw?.dispose();
      nextBlurred?.dispose();
      _busy = false;
      if (!_disposed &&
          enabled &&
          (generation != _generation || (_failures > 0 && _failures < 2))) {
        _schedule();
      }
    }
  }

  void _replace(ui.Image? nextRaw, ui.Image? nextBlurred) {
    if (raw == nextRaw && blurred == nextBlurred) return;
    final oldRaw = raw;
    final oldBlurred = blurred;
    raw = nextRaw;
    blurred = nextBlurred;
    SampledGlassRuntime.liveTextures +=
        (nextRaw == null ? 0 : 1) + (nextBlurred == null ? 0 : 1);
    if (!_disposed) notifyListeners();
    // Painter listeners first bind the new images. Retire the old images
    // after that frame, preventing a stale sampler / disposed-image race.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      oldRaw?.dispose();
      oldBlurred?.dispose();
      SampledGlassRuntime.liveTextures -=
          (oldRaw == null ? 0 : 1) + (oldBlurred == null ? 0 : 1);
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _replace(null, null);
    super.dispose();
  }
}

/// One reusable FragmentShader per material, TWO shared source textures per
/// backdrop. Child text/icons are painted separately and are never refracted.
class SampledGlassLayer extends StatefulWidget {
  const SampledGlassLayer({
    required this.borderRadius,
    required this.strength,
    required this.transparency,
    required this.fallback,
    required this.child,
    this.environment,
    this.hover,
    this.hoverSettings = const HoverLensSettings(),
    this.controls = const SampledGlassControls(),
    this.onRendered,
    this.analytic = false,
    this.superellipse = false,
    this.interactionIntensity = 0,
    this.pressSpring,
    super.key,
  });
  final BorderRadius borderRadius;
  final double strength;
  final double transparency;
  final Widget fallback;
  final Widget child;
  final GlassEnvironmentController? environment;
  final HoverLensController? hover;
  final HoverLensSettings hoverSettings;
  final SampledGlassControls controls;
  final VoidCallback? onRendered;
  final bool analytic;
  final bool superellipse;
  final double interactionIntensity;
  final glass.SingleSpringController? pressSpring;

  @override
  State<SampledGlassLayer> createState() => _SampledGlassLayerState();
}

/// One post-frame callback per frame for every mounted sampled layer.
///
/// Each layer used to schedule its own post-frame callback forever, so a screen
/// with thirty glass surfaces queued thirty closures and thirty binding entries
/// on every frame. The shared observer keeps a single entry and reschedules it
/// only while at least one layer is mounted.
abstract final class _SamplingTransformObserver {
  static final Set<_SampledGlassLayerState> _layers =
      <_SampledGlassLayerState>{};
  static bool _scheduled = false;

  static void add(_SampledGlassLayerState layer) {
    _layers.add(layer);
    _schedule();
  }

  static void remove(_SampledGlassLayerState layer) {
    _layers.remove(layer);
  }

  static void _schedule() {
    if (_scheduled || _layers.isEmpty) {
      return;
    }
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback(_onFrame);
  }

  static void _onFrame(Duration _) {
    _scheduled = false;
    if (_layers.isEmpty) {
      return;
    }
    for (final layer in _layers.toList(growable: false)) {
      if (!layer.mounted) {
        _layers.remove(layer);
        continue;
      }
      layer._checkSamplingTransform();
    }
    _schedule();
  }
}

class _SampledGlassLayerState extends State<SampledGlassLayer> {
  final GlobalKey _paintKey = GlobalKey();
  // Upstream moving thumbs provide pressure/morph state. This lightweight
  // existing controller supplies their local pointer light without another
  // capture ticker, spring solver, or GPU resource.
  final GlassEnvironmentController _localLight = GlassEnvironmentController();
  bool _reduceMotion = false;
  bool get _tracksLocalLight => widget.analytic && widget.environment == null;
  ui.FragmentShader? _shader;
  ui.FragmentShader? _geometryShader;
  ui.Image? _geometry;
  Size? _geometrySize;
  BorderRadius? _geometryRadius;
  int _geometryGeneration = 0;
  bool _failed = false;
  bool _reported = false;
  _BackdropTexture? _texture;

  @override
  void initState() {
    super.initState();
    _SamplingTransformObserver.add(this);
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final (program, geometryProgram) = await preparePackageGlass();
      if (!mounted) return;
      final shader = program.fragmentShader();
      _geometryShader = widget.analytic
          ? null
          : geometryProgram.fragmentShader();
      SampledGlassRuntime.liveShaders += _geometryShader == null ? 1 : 2;
      setState(() => _shader = shader);
    } on Object catch (error) {
      SampledGlassRuntime.failure = 'Canvas shader: $error';
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final media = MediaQuery.maybeOf(context);
    _reduceMotion =
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    _texture = context
        .dependOnInheritedWidgetOfExactType<_TextureScope>()
        ?.texture;
  }

  @override
  void dispose() {
    _SamplingTransformObserver.remove(this);
    if (_shader != null) {
      _shader!.dispose();
      _geometryShader?.dispose();
      SampledGlassRuntime.liveShaders -= _geometryShader == null ? 1 : 2;
    }
    _samplingRevision.dispose();
    _localLight.dispose();
    _geometryGeneration++;
    if (_geometry != null) {
      _geometry!.dispose();
      SampledGlassRuntime.liveTextures--;
    }
    super.dispose();
  }

  // Run the package's SDF/normal/height pass only after a geometry change.
  // Pointer movement and countdown ticks update final-pass uniforms only.
  void _prepareGeometry(Size size) {
    if (size.isEmpty ||
        !size.isFinite ||
        (size == _geometrySize && widget.borderRadius == _geometryRadius)) {
      return;
    }
    _geometrySize = size;
    _geometryRadius = widget.borderRadius;
    final generation = ++_geometryGeneration;
    final radii = widget.borderRadius;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted || generation != _geometryGeneration) return;
      final geometryShader = _geometryShader!;
      final bevel = PackageGlassStyle.bevelFor(size);
      geometryShader
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, PackageGlassStyle.index)
        ..setFloat(3, PackageGlassStyle.dispersion)
        ..setFloat(4, bevel)
        ..setFloat(5, 0)
        ..setFloat(6, 1)
        ..setFloat(7, 1)
        ..setFloat(8, 3)
        ..setFloat(9, size.width / 2)
        ..setFloat(10, size.height / 2)
        ..setFloat(11, size.width)
        ..setFloat(12, size.height)
        ..setFloat(13, radii.topLeft.x)
        ..setFloat(14, radii.bottomLeft.x)
        ..setFloat(120, 0);
      final recorder = ui.PictureRecorder();
      Canvas(recorder)
          .drawRect(Offset.zero & size, Paint()..shader = geometryShader);
      final picture = recorder.endRecording();
      ui.Image? next;
      try {
        next = await picture.toImage(size.width.ceil(), size.height.ceil());
        if (!mounted || generation != _geometryGeneration) {
          next.dispose();
          return;
        }
        final old = _geometry;
        setState(() => _geometry = next);
        SampledGlassRuntime.geometryRenders++;
        SampledGlassRuntime.liveTextures++;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (old != null) {
            old.dispose();
            SampledGlassRuntime.liveTextures--;
          }
        });
        WidgetsBinding.instance.scheduleFrame();
      } on Object catch (error) {
        next?.dispose();
        SampledGlassRuntime.failure = 'Package geometry: $error';
        if (mounted) setState(() => _failed = true);
      } finally {
        picture.dispose();
      }
    });
  }

  final ValueNotifier<int> _samplingRevision = ValueNotifier<int>(0);
  (Offset, Offset, Offset)? _samplingTransform;

  // RepaintBoundary isolates cards, but a parent may animate only its layer
  // transform. Observe naturally scheduled frames so cached sampling uniforms
  // follow those transforms too. The shared observer runs this check once per
  // frame; it never runs an idle animation loop and never captures a new
  // source/geometry texture.
  void _checkSamplingTransform() {
    final sourceBox = _texture?.boundaryKey.currentContext?.findRenderObject();
    final box = _paintKey.currentContext?.findRenderObject();
    if (sourceBox is RenderBox &&
        box is RenderBox &&
        sourceBox.hasSize &&
        box.hasSize) {
      final origin = sourceBox.globalToLocal(box.localToGlobal(Offset.zero));
      final x =
          sourceBox.globalToLocal(box.localToGlobal(const Offset(1, 0))) -
          origin;
      final y =
          sourceBox.globalToLocal(box.localToGlobal(const Offset(0, 1))) -
          origin;
      final next = (origin, x, y);
      if (origin.dx.isFinite &&
          origin.dy.isFinite &&
          next != _samplingTransform) {
        _samplingTransform = next;
        _samplingRevision.value += 1;
      }
    }
  }

  void _onPaint(bool success) {
    if (!success) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_failed) setState(() => _failed = true);
      });
    } else if (!_reported) {
      _reported = true;
      SampledGlassRuntime.hasPainted = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onRendered?.call();
      });
    }
  }

  void _queueLocalLight(PointerEvent event) {
    if (!mounted || _reduceMotion) return;
    final box = _paintKey.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    _localLight.queuePointer(
      globalPosition: event.position,
      surfaceBounds: box.localToGlobal(Offset.zero) & box.size,
      viewportSize: MediaQuery.sizeOf(context),
    );
  }

  @override
  Widget build(BuildContext context) {
    final texture = _texture;
    final shader = _shader;
    if (_failed || texture == null || shader == null) return widget.fallback;
    final layer = ListenableBuilder(
      listenable: texture,
      builder: (context, _) {
        if (!texture.enabled ||
            texture.raw == null ||
            texture.blurred == null) {
          return widget.fallback;
        }
        return LayoutBuilder(
          builder: (context, constraints) {
            if (!widget.analytic) _prepareGeometry(constraints.biggest);
            final geometry = _geometry;
            if (!widget.analytic && geometry == null) return widget.fallback;
            return RepaintBoundary(
              child: CustomPaint(
                key: _paintKey,
                isComplex: true,
                willChange: false,
                painter: _SampledPainter(
                  shader: shader,
                  geometry: geometry,
                  texture: texture,
                  paintKey: _paintKey,
                  radius: widget.borderRadius,
                  strength: widget.strength,
                  transparency: widget.transparency,
                  environment:
                      widget.environment ??
                      (_tracksLocalLight ? _localLight : null),
                  hover: widget.hover,
                  hoverSettings: widget.hoverSettings,
                  controls: widget.controls,
                  analytic: widget.analytic,
                  superellipse: widget.superellipse,
                  interactionIntensity: widget.interactionIntensity,
                  pressSpring: widget.pressSpring,
                  track: glass.GlassControlTrackScope.of(context),
                  samplingRevision: _samplingRevision,
                  onPaint: _onPaint,
                ),
                child: widget.child,
              ),
            );
          },
        );
      },
    );
    if (!_tracksLocalLight || _reduceMotion) return layer;
    // Listener observes input; the original package recognizers retain tap,
    // drag, focus and accessibility ownership. Only shader repaint is notified.
    return MouseRegion(
      opaque: false,
      onEnter: (event) {
        _localLight.setHovering(true);
        _queueLocalLight(event);
      },
      onHover: _queueLocalLight,
      onExit: (_) => _localLight.setHovering(false),
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (event) {
          _localLight.setPressed(true);
          _queueLocalLight(event);
        },
        onPointerMove: _queueLocalLight,
        onPointerUp: (_) => _localLight.setPressed(false),
        onPointerCancel: (_) => _localLight.setPressed(false),
        child: layer,
      ),
    );
  }
}

class _SampledPainter extends CustomPainter {
  _SampledPainter({
    required this.shader,
    required this.geometry,
    required this.texture,
    required this.paintKey,
    required this.radius,
    required this.strength,
    required this.transparency,
    required this.environment,
    required this.hover,
    required this.hoverSettings,
    required this.controls,
    required this.analytic,
    required this.superellipse,
    required this.interactionIntensity,
    required this.pressSpring,
    required this.track,
    required Listenable samplingRevision,
    required this.onPaint,
  }) : super(
         repaint: Listenable.merge([
           texture,
           ?environment,
           ?hover,
           samplingRevision,
           ?pressSpring,
         ]),
       );
  final ui.FragmentShader shader;
  final ui.Image? geometry;
  final bool analytic;
  final bool superellipse;
  final double interactionIntensity;
  final glass.SingleSpringController? pressSpring;
  final glass.GlassControlTrackScope? track;
  final _BackdropTexture texture;
  final GlobalKey paintKey;
  final BorderRadius radius;
  final double strength;
  final double transparency;
  final GlassEnvironmentController? environment;
  final HoverLensController? hover;
  final HoverLensSettings hoverSettings;
  final SampledGlassControls controls;
  final ValueChanged<bool> onPaint;
  // The shader emits premultiplied transparent pixels outside its SDF. Source
  // replacement would erase the rectangular thumb bounds and leave black
  // corners in a transparent desktop window. Source-over preserves the real
  // background there; fully opaque sampled pixels inside the shape are equal.
  final Paint _paint = Paint()..blendMode = BlendMode.srcOver;
  // Track uniforms (slots 67..88) stay at their zero default for ordinary
  // cards and capsules. Clearing them on every paint used to cost 22 extra
  // native setFloat calls per glass layer per frame; only clear them again
  // after a real track-binding has written non-zero values into the shader.
  bool _trackBound = false;

  @override
  void paint(Canvas canvas, Size size) {
    final raw = texture.raw;
    final blurred = texture.blurred;
    final sourceBox = texture.boundaryKey.currentContext?.findRenderObject();
    final paintBox = paintKey.currentContext?.findRenderObject();
    if (raw == null ||
        blurred == null ||
        size.isEmpty ||
        sourceBox is! RenderBox ||
        paintBox is! RenderBox) {
      return;
    }
    final origin = sourceBox.globalToLocal(paintBox.localToGlobal(Offset.zero));
    // The two basis vectors preserve alignment during scale, rotation, scroll,
    // and page transitions. Subtracting a top-left offset alone is insufficient.
    final basisX =
        sourceBox.globalToLocal(paintBox.localToGlobal(const Offset(1, 0))) -
        origin;
    final basisY =
        sourceBox.globalToLocal(paintBox.localToGlobal(const Offset(0, 1))) -
        origin;
    final light =
        environment?.lightAngle ?? GlassEnvironmentController.defaultLightAngle;
    final lens = strength.clamp(0.0, 1.0);
    final centre = hover?.enabled == true
        ? hover!.center
        : environment?.lightPosition ?? const Offset(0.5, 0.5);
    final pressure = (pressSpring?.value ?? interactionIntensity).clamp(
      0.0,
      1.0,
    );
    try {
      final material = PackageGlassStyle.material(
        size: size,
        lightAngle: light,
        lightIntensity: environment?.lightIntensity ?? 0.38,
        saturation: LiquidGlassMaterial.saturationFor(transparency),
      );
      // Use upstream ABI 0..44 unchanged. Our Canvas input is local logical
      // pixels; geometry is a local cached image, backdrop has its own transform.
      shader
        ..setFloat(0, texture.size.width)
        ..setFloat(1, texture.size.height)
        ..setFloat(2, 0)
        ..setFloat(3, 0)
        ..setFloat(4, size.width)
        ..setFloat(5, size.height)
        ..setFloat(6, 0)
        ..setFloat(7, 0)
        ..setFloat(8, 0)
        ..setFloat(9, 0)
        ..setFloat(10, material.refractiveIndex)
        ..setFloat(11, material.chromaticAberration)
        ..setFloat(12, material.thickness)
        ..setFloat(13, PackageGlassStyle.refractionScale * (1 + 0.4 * pressure))
        ..setFloat(14, material.lightIntensity * (1 + 0.18 * pressure))
        ..setFloat(15, 0)
        ..setFloat(16, material.saturation)
        ..setFloat(17, math.cos(light))
        ..setFloat(18, math.sin(light))
        ..setFloat(19, 0)
        ..setFloat(20, 1)
        ..setFloat(21, 0)
        ..setFloat(22, 0)
        ..setFloat(23, 0)
        ..setFloat(24, 0)
        ..setFloat(25, 0)
        ..setFloat(26, 0)
        ..setFloat(27, 0)
        ..setFloat(28, 0)
        ..setFloat(29, material.fresnelStrength)
        ..setFloat(30, 1 / 3)
        ..setFloat(31, 0)
        ..setFloat(32, 0)
        ..setFloat(33, 1)
        ..setFloat(34, centre.dx * size.width)
        ..setFloat(35, centre.dy * size.height)
        ..setFloat(36, math.max(hover?.amount ?? 0, pressure))
        ..setFloat(37, 0)
        ..setFloat(38, 0)
        ..setFloat(39, 0.2)
        // Upstream ABI: spherical = 0, paraxial = 1. Do not override the
        // chosen material with the old hard-coded thin-prism model.
        ..setFloat(40, material.lensModel.index.toDouble())
        ..setFloat(41, 0)
        ..setFloat(42, 0)
        ..setFloat(43, 0)
        ..setFloat(44, 1)
        ..setFloat(45, basisX.dx)
        ..setFloat(46, basisX.dy)
        ..setFloat(47, basisY.dx)
        ..setFloat(48, basisY.dy)
        ..setFloat(49, origin.dx)
        ..setFloat(50, origin.dy)
        ..setFloat(51, centre.dx)
        ..setFloat(52, centre.dy)
        ..setFloat(53, hoverSettings.radius)
        ..setFloat(54, hoverSettings.strength)
        ..setFloat(55, hoverSettings.magnification)
        ..setFloat(56, (hover?.amount ?? 0) * lens)
        ..setFloat(57, controls.refraction * lens)
        ..setFloat(58, controls.dispersion)
        ..setFloat(59, controls.fresnel)
        ..setFloat(60, controls.specular)
        ..setFloat(61, controls.debugMode.toDouble())
        ..setFloat(
          62,
          controls.blur * LiquidGlassMaterial.blurMixFor(transparency),
        )
        ..setFloat(63, analytic ? 1 : 0)
        ..setFloat(64, radius.topLeft.x)
        ..setFloat(65, superellipse ? 1 : 0)
        ..setFloat(66, pressure);
      _bindTrack(sourceBox);
      shader
        // Sampler order follows the GLSL declaration, independently of float slots.
        ..setImageSampler(0, blurred, filterQuality: FilterQuality.low)
        ..setImageSampler(1, raw, filterQuality: FilterQuality.low)
        ..setImageSampler(
          2,
          geometry ?? raw,
          filterQuality: FilterQuality.medium,
        );
      _paint.shader = shader;
      canvas.drawRect(Offset.zero & size, _paint);
      onPaint(true);
    } on Object catch (error) {
      SampledGlassRuntime.failure = 'Canvas paint: $error';
      onPaint(false);
    }
  }

  void _bindTrack(RenderBox sourceBox) {
    final data = track;
    final box = data?.geometryKey.currentContext?.findRenderObject();
    if (data == null || box is! RenderBox || !box.hasSize) {
      if (_trackBound) {
        // Reset all slots once so a retained shader cannot keep a removed track.
        for (var index = 67; index <= 88; index++) {
          shader.setFloat(index, 0);
        }
        _trackBound = false;
      }
      return;
    }
    _trackBound = true;
    final origin = box.globalToLocal(sourceBox.localToGlobal(Offset.zero));
    final x =
        box.globalToLocal(sourceBox.localToGlobal(const Offset(1, 0))) - origin;
    final y =
        box.globalToLocal(sourceBox.localToGlobal(const Offset(0, 1))) - origin;
    final values = <double>[
      x.dx,
      x.dy,
      y.dx,
      y.dy,
      origin.dx,
      origin.dy,
      box.size.width,
      box.size.height,
      data.trackHeight,
      0,
      data.firstColor.r,
      data.firstColor.g,
      data.firstColor.b,
      data.firstColor.a,
      data.secondColor.r,
      data.secondColor.g,
      data.secondColor.b,
      data.secondColor.a,
      controls.trackContent,
      data.fraction,
      data.rtl ? 1 : 0,
      data.isSwitch ? 1 : 0,
    ];
    for (var i = 0; i < values.length; i++) {
      shader.setFloat(67 + i, values[i]);
    }
  }

  @override
  bool shouldRepaint(_SampledPainter oldDelegate) => true;
}

bool _licensesRegistered = false;

/// Flutter's built-in license page exposes the complete retained licenses.
void registerLiquidGlassLicenses() {
  if (_licensesRegistered) return;
  _licensesRegistered = true;
  LicenseRegistry.addLicense(() async* {
    for (final entry in const {
      'liquid_glass_widgets': 'assets/licenses/LIQUID-GLASS-WIDGETS-MIT.txt',
      'liquid_glass_widgets third-party credits':
          'assets/licenses/LIQUID-GLASS-WIDGETS-NOTICES.txt',
      'Haze Glass': 'assets/licenses/HAZE-APACHE-2.0.txt',
      'liquid_glass_easy': 'assets/licenses/LIQUID-GLASS-EASY-MIT.txt',
      'anuero LiquidGlass': 'assets/licenses/ANUERO-MIT.txt',
    }.entries) {
      yield LicenseEntryWithLineBreaks([
        entry.key,
      ], await rootBundle.loadString(entry.value));
    }
  });
}
