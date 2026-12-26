import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

/// App-wide switch for the spring-back button response, exposed in settings.
class GlassMotionScope extends InheritedWidget {
  const GlassMotionScope({
    required this.buttonBounceEnabled,
    required super.child,
    super.key,
  });

  final bool buttonBounceEnabled;

  static GlassMotionScope? maybeOf(BuildContext context) {
    return context.dependOnInheritedWidgetOfExactType<GlassMotionScope>();
  }

  @override
  bool updateShouldNotify(GlassMotionScope oldWidget) {
    return oldWidget.buttonBounceEnabled != buttonBounceEnabled;
  }
}

/// Adds an iOS-style press-and-spring-back response to every tappable glass
/// control.
///
/// [glass.GlassPressMotion] still owns the subtle optical pressure response.
/// On top of that, this wrapper drives an interruptible [SpringSimulation] on
/// release so buttons visibly bounce back (a small overshoot past 100%) instead
/// of stopping flat. The motion is disabled when the platform asks for reduced
/// animation.
class JellyButton extends StatefulWidget {
  const JellyButton({
    required this.child,
    this.glowColor,
    this.borderRadius = const BorderRadius.all(Radius.circular(999)),
    this.pressedScale = 0.92,
    super.key,
  });

  final Widget child;
  final Color? glowColor;
  final BorderRadius borderRadius;
  final double pressedScale;

  @override
  State<JellyButton> createState() => _JellyButtonState();
}

class _JellyButtonState extends State<JellyButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController.unbounded(
    vsync: this,
    value: 1,
  );
  int? _activePointer;

  SpringDescription get _spring => SpringDescription.withDampingRatio(
    mass: 0.72,
    stiffness: 430,
    ratio: 0.40,
  );

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener(_handleAnimationStatus);
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (!mounted || _activePointer != null) return;
    if (status == AnimationStatus.completed) {
      _controller.value = 1;
    }
  }

  void _handlePointerDown(PointerDownEvent event) {
    if (_activePointer != null) return;
    _activePointer = event.pointer;
    _controller.stop();
    _controller.animateTo(
      widget.pressedScale,
      duration: const Duration(milliseconds: 95),
      curve: Curves.easeOutCubic,
    );
  }

  void _releasePointer(PointerEvent event) {
    if (_activePointer != event.pointer) return;
    _activePointer = null;
    final currentVelocity = _controller.velocity;
    final simulation = SpringSimulation(
      _spring,
      _controller.value,
      1.0,
      currentVelocity.clamp(-3.0, 0.0).toDouble(),
      tolerance: const Tolerance(distance: 0.0015, velocity: 0.02),
    );
    _controller.animateWith(simulation);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    final bounceEnabled =
        GlassMotionScope.maybeOf(context)?.buttonBounceEnabled ?? true;
    if (reduceMotion || !bounceEnabled) return widget.child;
    final child = glass.GlassPressMotion(child: widget.child);
    return Listener(
      behavior: HitTestBehavior.deferToChild,
      onPointerDown: _handlePointerDown,
      onPointerUp: _releasePointer,
      onPointerCancel: _releasePointer,
      child: AnimatedBuilder(
        animation: _controller,
        child: child,
        builder: (context, child) {
          final scale = _controller.value.clamp(0.86, 1.08);
          return Transform.scale(scale: scale, child: child);
        },
      ),
    );
  }
}
