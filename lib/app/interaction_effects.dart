import 'dart:math' as math;

import 'package:countdown_days/app/jelly_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

/// Whether rich micro-interactions should animate.
///
/// Reuses the existing "按钮回弹动效" preference so one switch controls every
/// spring, magnetic pull, tilt, burst, stagger and shake. System reduced-motion
/// settings always win.
bool interactionMotionEnabled(BuildContext context) {
  final reduceMotion = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
  if (reduceMotion) {
    return false;
  }
  return GlassMotionScope.maybeOf(context)?.buttonBounceEnabled ?? true;
}

/// Pulls its child gently toward the pointer, then springs back to rest.
///
/// The pointer is read through [Listener] / [MouseRegion] only, so taps and
/// accessibility actions stay owned by the wrapped button. This adapts the
/// magnetic hover idea popularised by high-star motion libraries while keeping
/// the implementation dependency-free and power-conscious: idle widgets do not
/// schedule frames.
class MagneticPointer extends StatefulWidget {
  const MagneticPointer({
    required this.child,
    this.maxTranslation = 5,
    this.maxPressTranslation = 3,
    super.key,
  });

  final Widget child;
  final double maxTranslation;
  final double maxPressTranslation;

  @override
  State<MagneticPointer> createState() => _MagneticPointerState();
}

class _MagneticPointerState extends State<MagneticPointer>
    with TickerProviderStateMixin {
  late final AnimationController _x = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  late final AnimationController _y = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  final GlobalKey _targetKey = GlobalKey();
  int? _activePointer;
  bool _hovering = false;

  @override
  void dispose() {
    _x.dispose();
    _y.dispose();
    super.dispose();
  }

  void _trackPointer(Offset globalPosition, double limit) {
    if (!interactionMotionEnabled(context)) {
      return;
    }
    final box = _targetKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return;
    }
    final size = box.size;
    if (size.width <= 0 || size.height <= 0) {
      return;
    }
    final local = box.globalToLocal(globalPosition);
    final nx = ((local.dx / size.width) * 2 - 1).clamp(-1.0, 1.0);
    final ny = ((local.dy / size.height) * 2 - 1).clamp(-1.0, 1.0);
    final target = Offset(nx * limit, ny * limit);
    _x.animateTo(
      target.dx,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
    );
    _y.animateTo(
      target.dy,
      duration: const Duration(milliseconds: 120),
      curve: Curves.easeOutCubic,
    );
  }

  void _springBack() {
    if (!mounted) {
      return;
    }
    const duration = Duration(milliseconds: 390);
    _x.animateTo(0, duration: duration, curve: Curves.elasticOut);
    _y.animateTo(0, duration: duration, curve: Curves.elasticOut);
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null || !interactionMotionEnabled(context)) {
      return;
    }
    _activePointer = event.pointer;
    _trackPointer(event.position, widget.maxPressTranslation);
  }

  void _handlePointerMove(PointerMoveEvent event) {
    if (_activePointer != event.pointer || !interactionMotionEnabled(context)) {
      return;
    }
    _trackPointer(event.position, widget.maxPressTranslation);
  }

  void _handlePointerEnd(PointerEvent event) {
    if (_activePointer != event.pointer) {
      return;
    }
    _activePointer = null;
    if (_hovering) {
      _trackPointer(event.position, widget.maxTranslation);
    } else {
      _springBack();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!interactionMotionEnabled(context)) {
      return widget.child;
    }
    return MouseRegion(
      onHover: (event) {
        _hovering = true;
        if (_activePointer == null) {
          _trackPointer(event.position, widget.maxTranslation);
        }
      },
      onExit: (_) {
        _hovering = false;
        if (_activePointer == null) {
          _springBack();
        }
      },
      child: Listener(
        key: _targetKey,
        behavior: HitTestBehavior.deferToChild,
        onPointerDown: _handlePointerDown,
        onPointerMove: _handlePointerMove,
        onPointerUp: _handlePointerEnd,
        onPointerCancel: _handlePointerEnd,
        child: AnimatedBuilder(
          animation: Listenable.merge(<Listenable>[_x, _y]),
          child: widget.child,
          builder: (context, child) {
            final max = math.max(
              widget.maxTranslation,
              widget.maxPressTranslation,
            );
            final limit = max * 1.35;
            final offset = Offset(
              _x.value.clamp(-limit, limit).toDouble(),
              _y.value.clamp(-limit, limit).toDouble(),
            );
            return Transform.translate(
              key: const ValueKey('magnetic-pointer-transform'),
              offset: offset,
              child: child,
            );
          },
        ),
      ),
    );
  }
}

/// One-shot radial ripple + spark burst anchored to the press position.
///
/// Inspired by the success-burst and ripple patterns collected by
/// flutter_micro_interactions and flutter_confetti, but implemented with a
/// single short-lived [AnimationController] and a repaint-only [CustomPainter]
/// so no widget rebuilds happen during the burst.
class TapBurst extends StatefulWidget {
  const TapBurst({
    required this.child,
    required this.color,
    this.enabled = true,
    this.maxReach = 26,
    this.particleCount = 9,
    super.key,
  });

  final Widget child;
  final Color color;
  final bool enabled;
  final double maxReach;
  final int particleCount;

  @override
  State<TapBurst> createState() => _TapBurstState();
}

class _TapBurstState extends State<TapBurst>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 520),
  );
  final GlobalKey _stackKey = GlobalKey();
  Offset _origin = Offset.zero;
  bool _active = false;
  int _burstSeed = 0;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_handleStatus);
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleStatus);
    _controller.dispose();
    super.dispose();
  }

  void _handleStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && mounted) {
      setState(() => _active = false);
    }
  }

  void _startBurst(PointerDownEvent event) {
    if (!widget.enabled || !interactionMotionEnabled(context)) {
      return;
    }
    final box = _stackKey.currentContext?.findRenderObject() as RenderBox?;
    if (box != null && box.hasSize) {
      _origin = box.globalToLocal(event.position);
    } else {
      _origin = Offset.zero;
    }
    setState(() {
      _active = true;
      _burstSeed += 1;
    });
    _controller.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final motionEnabled = widget.enabled && interactionMotionEnabled(context);
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: _startBurst,
      child: Stack(
        key: _stackKey,
        clipBehavior: Clip.none,
        children: [
          widget.child,
          if (motionEnabled && _active)
            Positioned.fill(
              child: IgnorePointer(
                child: RepaintBoundary(
                  child: CustomPaint(
                    key: const ValueKey('tap-burst-paint'),
                    painter: _TapBurstPainter(
                      progress: _controller,
                      origin: _origin,
                      color: widget.color,
                      maxReach: widget.maxReach,
                      particleCount: widget.particleCount,
                      seed: _burstSeed,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TapBurstPainter extends CustomPainter {
  _TapBurstPainter({
    required this.progress,
    required this.origin,
    required this.color,
    required this.maxReach,
    required this.particleCount,
    required this.seed,
  }) : super(repaint: progress);

  final Animation<double> progress;
  final Offset origin;
  final Color color;
  final double maxReach;
  final int particleCount;
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    if (t <= 0 || t >= 1) {
      return;
    }
    final eased = Curves.easeOutCubic.transform(t);
    final fade = (1 - t).clamp(0.0, 1.0);
    final rotation = seed * 0.37;

    // Expanding hairline ring.
    final ringRadius = 5 + eased * maxReach * 0.92;
    canvas.drawCircle(
      origin,
      ringRadius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = color.withValues(alpha: 0.36 * fade),
    );

    // Centre flash.
    canvas.drawCircle(
      origin,
      (1 - t) * 6,
      Paint()..color = Colors.white.withValues(alpha: 0.42 * fade),
    );

    // Deterministic sparks, alternating long and short rays.
    for (var index = 0; index < particleCount; index++) {
      final angle = (index / particleCount) * math.pi * 2 + rotation;
      final reach = maxReach * (index.isEven ? 0.82 : 0.64);
      final distance = 5 + eased * reach;
      final position =
          origin + Offset(math.cos(angle), math.sin(angle)) * distance;
      final radius = 1.0 + (1 - t) * 2.1;
      canvas.drawCircle(
        position,
        radius,
        Paint()
          ..color = Color.lerp(
            color,
            Colors.white,
            index.isEven ? 0.2 : 0.5,
          )!.withValues(alpha: 0.86 * fade),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _TapBurstPainter oldDelegate) {
    return oldDelegate.origin != origin ||
        oldDelegate.color != color ||
        oldDelegate.maxReach != maxReach ||
        oldDelegate.particleCount != particleCount ||
        oldDelegate.seed != seed;
  }
}

/// Subtle pointer-driven 3D tilt plus a cursor-following glass sheen.
///
/// The resting state uses an identity transform and no overlay, so cards that
/// are not hovered pay no paint cost beyond a lightweight [MouseRegion].
class PointerTilt extends StatefulWidget {
  const PointerTilt({
    required this.child,
    this.maxTiltRadians = 0.022,
    this.glowColor = Colors.white,
    this.borderRadius = const BorderRadius.all(Radius.circular(30)),
    super.key,
  });

  final Widget child;
  final double maxTiltRadians;
  final Color glowColor;
  final BorderRadius borderRadius;

  @override
  State<PointerTilt> createState() => _PointerTiltState();
}

class _PointerTiltState extends State<PointerTilt> {
  final GlobalKey _regionKey = GlobalKey();
  Offset _pointer = Offset.zero;
  bool _hovering = false;

  void _updateFromGlobal(Offset globalPosition) {
    if (!interactionMotionEnabled(context)) {
      return;
    }
    final box = _regionKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) {
      return;
    }
    final size = box.size;
    if (size.width <= 0 || size.height <= 0) {
      _reset();
      return;
    }
    final local = box.globalToLocal(globalPosition);
    final normalized = Offset(
      ((local.dx / size.width) * 2 - 1).clamp(-1.0, 1.0),
      ((local.dy / size.height) * 2 - 1).clamp(-1.0, 1.0),
    );
    if (normalized == _pointer && _hovering) {
      return;
    }
    setState(() {
      _pointer = normalized;
      _hovering = true;
    });
  }

  void _reset() {
    if (!_hovering && _pointer == Offset.zero) {
      return;
    }
    setState(() {
      _pointer = Offset.zero;
      _hovering = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!interactionMotionEnabled(context)) {
      return widget.child;
    }
    return MouseRegion(
      key: _regionKey,
      onHover: (event) => _updateFromGlobal(event.position),
      onExit: (_) => _reset(),
      child: TweenAnimationBuilder<Offset>(
        tween: Tween<Offset>(begin: Offset.zero, end: _pointer),
        duration: const Duration(milliseconds: 170),
        curve: Curves.easeOutCubic,
        child: widget.child,
        builder: (context, tilt, child) {
          final matrix = Matrix4.identity()
            ..setEntry(3, 2, 0.0012)
            ..rotateX(-tilt.dy * widget.maxTiltRadians)
            ..rotateY(tilt.dx * widget.maxTiltRadians);
          final glow = math.min(1.0, tilt.distance * 1.7);
          return Transform(
            key: const ValueKey('pointer-tilt-transform'),
            alignment: Alignment.center,
            transform: matrix,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                child!,
                if (glow > 0.01)
                  Positioned.fill(
                    child: IgnorePointer(
                      child: ClipRRect(
                        borderRadius: widget.borderRadius,
                        child: DecoratedBox(
                          key: const ValueKey('pointer-tilt-glow'),
                          decoration: BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment(tilt.dx * 0.82, tilt.dy * 0.82),
                              radius: 0.95,
                              colors: <Color>[
                                widget.glowColor.withValues(alpha: 0.16 * glow),
                                widget.glowColor.withValues(alpha: 0),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Fade + slide + tiny scale entrance staggered by list index.
///
/// Inspired by flutter_staggered_animations. The entrance is finite and uses a
/// single controller per row; once settled it stays at a static identity
/// state and no longer schedules frames.
class StaggeredReveal extends StatefulWidget {
  const StaggeredReveal({
    required this.index,
    required this.child,
    this.step = const Duration(milliseconds: 32),
    this.maxDelaySteps = 8,
    this.duration = const Duration(milliseconds: 360),
    super.key,
  });

  final int index;
  final Widget child;
  final Duration step;
  final int maxDelaySteps;
  final Duration duration;

  @override
  State<StaggeredReveal> createState() => _StaggeredRevealState();
}

class _StaggeredRevealState extends State<StaggeredReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _started = false;

  Duration get _totalDuration {
    final steps = math.min(widget.index, widget.maxDelaySteps);
    return widget.duration + widget.step * steps;
  }

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: _totalDuration,
      value: 0,
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) {
      return;
    }
    _started = true;
    _controller.duration = _totalDuration;
    if (interactionMotionEnabled(context)) {
      _controller.forward();
    } else {
      _controller.value = 1;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final delayMs =
        widget.step.inMilliseconds *
        math.min(widget.index, widget.maxDelaySteps);
    final totalMs = delayMs + widget.duration.inMilliseconds;
    final start = totalMs <= 0 ? 0.0 : delayMs / totalMs;
    final curve = Interval(
      start.clamp(0.0, 0.92).toDouble(),
      1.0,
      curve: Curves.easeOutCubic,
    );
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = curve.transform(_controller.value);
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, 16 * (1 - t)),
            child: Transform.scale(scale: 0.985 + 0.015 * t, child: child),
          ),
        );
      },
    );
  }
}

/// Describes one drag-revealed card action.
class SwipeAction {
  const SwipeAction({
    required this.id,
    required this.label,
    required this.icon,
    required this.color,
    required this.onPressed,
  });

  final String id;
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onPressed;
}

/// Dependency-free swipe-action pane inspired by flutter_slidable.
///
/// Swiping right reveals [leftActions]; swiping left reveals [rightActions].
/// The drag has rubber-band resistance past the action extent, snaps with a
/// short curve, closes when the card is tapped, and exposes accessibility
/// custom actions for screen-reader users. Vertical scrolling is left to the
/// parent list because only horizontal drags are recognised here.
class SwipeActions extends StatefulWidget {
  const SwipeActions({
    required this.child,
    this.leftActions = const <SwipeAction>[],
    this.rightActions = const <SwipeAction>[],
    this.actionExtent = 68,
    this.borderRadius = const BorderRadius.all(Radius.circular(30)),
    super.key,
  });

  final Widget child;
  final List<SwipeAction> leftActions;
  final List<SwipeAction> rightActions;
  final double actionExtent;
  final BorderRadius borderRadius;

  @override
  State<SwipeActions> createState() => _SwipeActionsState();
}

class _SwipeActionsState extends State<SwipeActions>
    with SingleTickerProviderStateMixin {
  late final AnimationController _offset = AnimationController.unbounded(
    vsync: this,
    value: 0,
  );
  bool _open = false;

  double get _leftExtent => widget.leftActions.length * widget.actionExtent;
  double get _rightExtent => widget.rightActions.length * widget.actionExtent;

  @override
  void dispose() {
    _offset.dispose();
    super.dispose();
  }

  void _snapTo(double target) {
    final motionEnabled = interactionMotionEnabled(context);
    if (!motionEnabled || target == 0 && _offset.value.abs() < 0.5) {
      _offset.value = target;
      if (mounted) {
        setState(() => _open = target.abs() > 0.5);
      }
      return;
    }
    if (mounted) {
      setState(() => _open = target.abs() > 0.5);
    }
    _offset.animateTo(
      target,
      duration: Duration(milliseconds: target == 0 ? 230 : 270),
      curve: Curves.easeOutCubic,
    );
  }

  void _close() => _snapTo(0);

  void _handleDragStart(DragStartDetails details) {
    _offset.stop();
    if (_open && mounted) {
      setState(() => _open = false);
    }
  }

  void _handleDragUpdate(DragUpdateDetails details) {
    final proposed = _offset.value + details.delta.dx;
    final maxLeft = _leftExtent;
    final maxRight = _rightExtent;
    double next;
    if (proposed > maxLeft) {
      next = maxLeft + (proposed - maxLeft) * 0.22;
    } else if (proposed < -maxRight) {
      next = -maxRight + (proposed + maxRight) * 0.22;
    } else {
      next = proposed;
    }
    final hardLimit = math.max(maxLeft, maxRight) + 22;
    _offset.stop();
    _offset.value = next.clamp(-hardLimit, hardLimit).toDouble();
  }

  void _handleDragEnd(DragEndDetails details) {
    final velocity = details.velocity.pixelsPerSecond.dx;
    final current = _offset.value;
    double target;
    if (velocity < -320 && _rightExtent > 0) {
      target = -_rightExtent;
    } else if (velocity > 320 && _leftExtent > 0) {
      target = _leftExtent;
    } else if (current < -_rightExtent * 0.32) {
      target = -_rightExtent;
    } else if (current > _leftExtent * 0.32) {
      target = _leftExtent;
    } else {
      target = 0;
    }
    _snapTo(target);
  }

  void _trigger(SwipeAction action) {
    _close();
    action.onPressed();
  }

  Widget _buildActionLayer(List<SwipeAction> actions, bool alignEnd) {
    if (actions.isEmpty) {
      return const SizedBox.shrink();
    }
    final baseColor = actions.first.color;
    return Positioned.fill(
      child: IgnorePointer(
        ignoring: !_open,
        child: ExcludeSemantics(
          excluding: !_open,
          child: ClipRRect(
            borderRadius: widget.borderRadius,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: baseColor.withValues(alpha: 0.92),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisAlignment: alignEnd
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                children: actions
                    .map(
                      (action) => SizedBox(
                        width: widget.actionExtent,
                        child: Material(
                          color: action.color.withValues(alpha: 0.92),
                          child: InkWell(
                            key: ValueKey('swipe-action-${action.id}'),
                            onTap: () => _trigger(action),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  action.icon,
                                  size: 20,
                                  color: Colors.white,
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  action.label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    height: 1.1,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    )
                    .toList(growable: false),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final customActions = <CustomSemanticsAction, VoidCallback>{
      for (final action in <SwipeAction>[
        ...widget.leftActions,
        ...widget.rightActions,
      ])
        CustomSemanticsAction(label: action.label): action.onPressed,
    };
    return Semantics(
      customSemanticsActions: customActions,
      child: AnimatedBuilder(
        animation: _offset,
        child: widget.child,
        builder: (context, child) {
          final offset = _offset.value;
          final showLeftActions = widget.leftActions.isNotEmpty && offset > 0.5;
          final showRightActions =
              widget.rightActions.isNotEmpty && offset < -0.5;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              if (showLeftActions) _buildActionLayer(widget.leftActions, false),
              if (showRightActions)
                _buildActionLayer(widget.rightActions, true),
              Transform.translate(
                offset: Offset(offset, 0),
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onHorizontalDragStart: _handleDragStart,
                  onHorizontalDragUpdate: _handleDragUpdate,
                  onHorizontalDragEnd: _handleDragEnd,
                  onHorizontalDragCancel: _close,
                  child: child,
                ),
              ),
              if (_open)
                Positioned(
                  left: offset > 0 ? offset : 0,
                  right: offset < 0 ? -offset : 0,
                  top: 0,
                  bottom: 0,
                  child: GestureDetector(
                    key: const ValueKey('swipe-close-barrier'),
                    behavior: HitTestBehavior.translucent,
                    onTap: _close,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// A brief, damped horizontal shake used when a form cannot be submitted.
///
/// Runs only on demand (no idle ticker) and never moves a focused text field
/// off-screen; the maximum deflection is deliberately tiny.
class ShakeOnInvalid extends StatefulWidget {
  const ShakeOnInvalid({required this.child, super.key});

  final Widget child;

  @override
  State<ShakeOnInvalid> createState() => ShakeOnInvalidState();
}

class ShakeOnInvalidState extends State<ShakeOnInvalid>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );

  void shake() {
    if (!interactionMotionEnabled(context)) {
      return;
    }
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final envelope = 1 - t;
        final dx = math.sin(t * math.pi * 6) * 7 * envelope;
        return Transform.translate(
          key: const ValueKey('shake-on-invalid-transform'),
          offset: Offset(dx, 0),
          child: child,
        );
      },
    );
  }
}
