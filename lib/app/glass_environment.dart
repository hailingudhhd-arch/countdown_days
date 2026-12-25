import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

@immutable
class _PendingGlassPointer {
  const _PendingGlassPointer({
    required this.globalPosition,
    required this.surfaceBounds,
    required this.viewportSize,
  });

  final Offset globalPosition;
  final Rect surfaceBounds;
  final Size viewportSize;
}

/// Computes viewport lighting independently from widget construction.
///
/// Pointer packets are coalesced to one publication per Flutter frame—the
/// direct equivalent of requestAnimationFrame throttling. Consumers normally
/// pass this object to a [CustomPainter]'s `repaint` argument, so changing the
/// light invalidates paint only and never triggers layout or widget rebuilds.
class GlassEnvironmentController extends ChangeNotifier {
  GlassEnvironmentController();

  static const Offset defaultLightPosition = Offset(0.18, 0.08);
  static const double defaultLightAngle = -2.35;

  Offset _lightPosition = defaultLightPosition;
  double _lightAngle = defaultLightAngle;
  double _lightIntensity = 0.38;
  bool _hovering = false;
  bool _pressed = false;
  bool _frameScheduled = false;
  bool _disposed = false;
  _PendingGlassPointer? _pendingPointer;
  int _committedPointerFrames = 0;

  Offset get lightPosition => _lightPosition;
  double get lightAngle => _lightAngle;
  double get lightIntensity => _lightIntensity;
  @visibleForTesting
  int get committedPointerFrames => _committedPointerFrames;

  void setHovering(bool value) {
    if (_disposed || value == _hovering) {
      return;
    }
    _hovering = value;
    if (!value) {
      _pendingPointer = null;
      _lightPosition = defaultLightPosition;
      _lightAngle = defaultLightAngle;
      _lightIntensity = 0.38;
    } else {
      _lightIntensity = math.max(_lightIntensity, 0.52);
    }
    notifyListeners();
  }

  void setPressed(bool value) {
    if (_disposed || value == _pressed) {
      return;
    }
    _pressed = value;
    _lightIntensity = (_lightIntensity + (value ? 0.10 : -0.10))
        .clamp(_hovering ? 0.52 : 0.38, 1.0)
        .toDouble();
    notifyListeners();
  }

  /// Keeps only the newest pointer packet until the next rendered frame.
  void queuePointer({
    required Offset globalPosition,
    required Rect surfaceBounds,
    required Size viewportSize,
  }) {
    if (_disposed ||
        surfaceBounds.isEmpty ||
        viewportSize.isEmpty ||
        !globalPosition.dx.isFinite ||
        !globalPosition.dy.isFinite) {
      return;
    }
    _pendingPointer = _PendingGlassPointer(
      globalPosition: globalPosition,
      surfaceBounds: surfaceBounds,
      viewportSize: viewportSize,
    );
    if (_frameScheduled) {
      return;
    }
    _frameScheduled = true;
    SchedulerBinding.instance.scheduleFrameCallback(_commitPointerFrame);
  }

  void _commitPointerFrame(Duration _) {
    _frameScheduled = false;
    if (_disposed) {
      return;
    }
    final pending = _pendingPointer;
    _pendingPointer = null;
    if (pending == null) {
      return;
    }

    final bounds = pending.surfaceBounds;
    final local = pending.globalPosition - bounds.topLeft;
    final nextPosition = Offset(
      (local.dx / bounds.width).clamp(0.0, 1.0),
      (local.dy / bounds.height).clamp(0.0, 1.0),
    );
    final viewport = pending.viewportSize;
    final viewportVector = Offset(
      (pending.globalPosition.dx / viewport.width) * 2 - 1,
      (pending.globalPosition.dy / viewport.height) * 2 - 1,
    );
    final nextAngle = viewportVector.distanceSquared < 0.0001
        ? defaultLightAngle
        : math.atan2(viewportVector.dy, viewportVector.dx);
    final surfaceDistance =
        (pending.globalPosition - bounds.center).distance /
        math.max(bounds.shortestSide * 0.82, 1.0);
    final proximity = (1 - surfaceDistance).clamp(0.0, 1.0);
    final nextIntensity = (0.56 + (0.30 * proximity) + (_pressed ? 0.12 : 0.0))
        .clamp(0.38, 1.0)
        .toDouble();

    final changed =
        (nextPosition - _lightPosition).distanceSquared > 0.00012 ||
        (nextAngle - _lightAngle).abs() > 0.004 ||
        (nextIntensity - _lightIntensity).abs() > 0.004;
    if (!changed) {
      return;
    }
    _lightPosition = nextPosition;
    _lightAngle = nextAngle;
    _lightIntensity = nextIntensity;
    _committedPointerFrames += 1;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pendingPointer = null;
    super.dispose();
  }
}

/// Reduced-capability highlight feedback only. Refraction/dispersion belongs
/// exclusively to the sampled shader, never to painted red/blue gradients.
class GlassOpticsOverlay extends StatelessWidget {
  const GlassOpticsOverlay({
    required this.controller,
    required this.borderRadius,
    this.reflectionStrength = .18,
    this.chromaticStrength = 0,
    super.key,
  });
  final GlassEnvironmentController controller;
  final BorderRadius borderRadius;
  final double reflectionStrength;
  // Retained constructor compatibility; no fake dispersion is rendered.
  final double chromaticStrength;
  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: RepaintBoundary(
      child: CustomPaint(
        key: const ValueKey('glass-optics-paint'),
        painter: _FallbackHighlightPainter(
          controller,
          borderRadius,
          reflectionStrength,
        ),
      ),
    ),
  );
}

class _FallbackHighlightPainter extends CustomPainter {
  _FallbackHighlightPainter(this.controller, this.radius, this.strength)
    : super(repaint: controller);
  final GlassEnvironmentController controller;
  final BorderRadius radius;
  final double strength;
  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final light = Alignment(
      math.cos(controller.lightAngle),
      math.sin(controller.lightAngle),
    );
    final shader = LinearGradient(
      begin: light,
      end: Alignment(-light.x, -light.y),
      colors: [
        Colors.white.withValues(
          alpha: (strength * (.3 + controller.lightIntensity * .5)).clamp(0, 1),
        ),
        Colors.transparent,
        Colors.black.withValues(alpha: (strength * .1).clamp(0, 1)),
      ],
    ).createShader(Offset.zero & size);
    canvas.drawRRect(
      radius.toRRect(Offset.zero & size).deflate(.6),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = shader,
    );
  }

  @override
  bool shouldRepaint(_FallbackHighlightPainter old) =>
      old.controller != controller ||
      old.radius != radius ||
      old.strength != strength;
}
