import 'dart:math' as math;

import 'package:countdown_days/app/glass_environment.dart';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// 凸透镜手感参数。半径使用 Flutter 逻辑像素，着色器绑定时转换为物理像素。
/// 约束强度和倍率，避免径向采样发生折叠；修改这些参数不影响倒计时数据。
@immutable
class HoverLensSettings {
  const HoverLensSettings({
    this.radius = 112,
    this.strength = 0.30,
    this.magnification = 1.20,
  }) : assert(radius > 0 && radius <= 512),
       assert(strength >= 0 && strength <= 1),
       assert(magnification >= 1 && magnification <= 2);

  final double radius;
  final double strength;
  final double magnification;
}

/// 每帧最多发布一次局部位置。指针事件只修改目标值，不重建整个卡片。
/// 指数插值使用真实帧间隔，因此 60 Hz 和高刷新率屏幕的手感一致。
class HoverLensController extends ChangeNotifier {
  HoverLensController({required TickerProvider vsync}) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Offset _center = const Offset(0.5, 0.5);
  Offset _target = const Offset(0.5, 0.5);
  Offset _backdropCenter = const Offset(0.5, 0.5);
  Offset _backdropTarget = const Offset(0.5, 0.5);
  double _amount = 0;
  double _targetAmount = 0;
  bool _enabled = false;
  bool _pointerInside = false;
  bool _disposed = false;
  Duration? _lastElapsed;

  Offset get center => _center;
  // BackdropFilter 读取共享的视口纹理；ImageFiltered 读取局部封面纹理。
  // 两者不能共用“卡片归一化坐标”，否则背景透镜会偏移。
  Offset get backdropCenter => _backdropCenter;
  double get amount => _amount;
  bool get enabled => _enabled;
  bool get isAnimating => _ticker.isActive;

  // 由父组件生命周期调用；父组件随后会 build，不在 build 阶段通知子组件。
  void setEnabled(bool value) {
    if (_disposed || _enabled == value) return;
    _enabled = value;
    if (!value) {
      _ticker.stop();
      _lastElapsed = null;
      _amount = 0;
      _targetAmount = 0;
    } else if (_pointerInside) {
      // 列表在进入事件后才把 GPU 预算交给此卡片；即使鼠标立即停住，
      // 也应从刚记录的位置渐显，而不是等待第二个 move 事件。
      _center = _target;
      _backdropCenter = _backdropTarget;
      _targetAmount = 1;
      _start();
    }
  }

  void moveTo(
    Offset localPosition,
    Size size, {
    Offset? globalPosition,
    Size? viewportSize,
  }) {
    if (_disposed ||
        size.isEmpty ||
        !localPosition.dx.isFinite ||
        !localPosition.dy.isFinite) {
      return;
    }
    _target = Offset(
      (localPosition.dx / size.width).clamp(0.0, 1.0),
      (localPosition.dy / size.height).clamp(0.0, 1.0),
    );
    _backdropTarget =
        globalPosition != null && viewportSize != null && !viewportSize.isEmpty
        ? Offset(
            (globalPosition.dx / viewportSize.width).clamp(0.0, 1.0),
            (globalPosition.dy / viewportSize.height).clamp(0.0, 1.0),
          )
        : _target;
    _pointerInside = true;
    if (!_enabled) return;
    // 首次进入从实际鼠标位置渐显，避免从卡片中央划出一道轨迹。
    if (_amount == 0) {
      _center = _target;
      _backdropCenter = _backdropTarget;
    }
    _targetAmount = 1;
    _start();
  }

  void exit() {
    if (_disposed) return;
    _pointerInside = false;
    _targetAmount = 0;
    if (!_enabled) return;
    _start();
  }

  void _start() {
    if (_ticker.isActive) return;
    if ((_target - _center).distanceSquared < 1e-10 &&
        (_backdropTarget - _backdropCenter).distanceSquared < 1e-10 &&
        (_targetAmount - _amount).abs() < 0.0001) {
      return;
    }
    _lastElapsed = null;
    _ticker.start();
  }

  void _tick(Duration elapsed) {
    final previous = _lastElapsed;
    _lastElapsed = elapsed;
    if (previous == null) return;
    // 限制恢复窗口后的首帧步长，避免暂停期间的时间让位置突然跳变。
    final dt = ((elapsed - previous).inMicroseconds / 1e6).clamp(0.0, 0.05);
    final positionMix = 1 - math.exp(-dt / 0.065);
    final amountMix = 1 - math.exp(-dt / 0.075);
    _center = Offset.lerp(_center, _target, positionMix)!;
    _backdropCenter = Offset.lerp(
      _backdropCenter,
      _backdropTarget,
      positionMix,
    )!;
    _amount += (_targetAmount - _amount) * amountMix;
    if ((_target - _center).distanceSquared < 1e-8 &&
        (_backdropTarget - _backdropCenter).distanceSquared < 1e-8 &&
        (_targetAmount - _amount).abs() < 0.001) {
      _center = _target;
      _backdropCenter = _backdropTarget;
      _amount = _targetAmount;
      _ticker.stop();
      _lastElapsed = null;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker.dispose();
    super.dispose();
  }
}

/// 让卡片背景和自定义封面共用一套鼠标坐标；不复制图片或倒计时内容。
class HoverLensScope extends InheritedWidget {
  const HoverLensScope({
    required this.controller,
    required this.settings,
    required this.enabled,
    this.environment,
    required super.child,
    super.key,
  });

  final HoverLensController controller;
  final HoverLensSettings settings;
  final bool enabled;
  // Covers share the parent card's light as well as its lens coordinates.
  final GlassEnvironmentController? environment;

  static HoverLensScope? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<HoverLensScope>();

  @override
  bool updateShouldNotify(HoverLensScope oldWidget) =>
      controller != oldWidget.controller ||
      settings != oldWidget.settings ||
      environment != oldWidget.environment ||
      enabled != oldWidget.enabled;
}
