import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// A compact, low-cost equalizer visualizer used by countdown cards and the
/// persistent player strip.
///
/// Each bar is bottom-anchored and moves independently with a held-and-attack
/// envelope plus a shared beat pulse, so the strip reads as a row of separate
/// equalizer bars instead of a smooth undulating line. A thin rail along the
/// bottom shows real playback progress.
class MusicWaveform extends StatefulWidget {
  const MusicWaveform({
    required this.seed,
    required this.color,
    required this.isPlaying,
    this.height = 26,
    this.progress = 0,
    this.progressListenable,
    super.key,
  });

  final int seed;
  final Color color;
  final bool isPlaying;
  final double height;
  final double progress;

  /// Optional high-frequency progress source. When provided (and playing), the
  /// painter listens to it directly so playback position updates repaint only
  /// the waveform instead of rebuilding parent cards or screens.
  final ValueListenable<double>? progressListenable;

  @override
  State<MusicWaveform> createState() => _MusicWaveformState();
}

class _MusicWaveformState extends State<MusicWaveform>
    with WidgetsBindingObserver {
  Timer? _animationTimer;
  // Clock seconds are published through a notifier consumed by the painter's
  // `repaint` listenable: each tick invalidates paint only, never the widget
  // tree.
  final ValueNotifier<double> _clock = ValueNotifier<double>(0);
  bool _applicationActive = true;
  bool _tickerModeEnabled = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _syncAnimation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final enabled = TickerMode.valuesOf(context).enabled;
    if (_tickerModeEnabled != enabled) {
      _tickerModeEnabled = enabled;
      _syncAnimation();
    }
  }

  @override
  void didUpdateWidget(MusicWaveform oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.isPlaying != widget.isPlaying) {
      _syncAnimation();
    }
  }

  void _syncAnimation() {
    _animationTimer?.cancel();
    _animationTimer = null;
    if (widget.isPlaying && _applicationActive && _tickerModeEnabled) {
      _animationTimer = Timer.periodic(const Duration(milliseconds: 33), (_) {
        if (!mounted) {
          return;
        }
        _clock.value = (_clock.value + 0.033) % 600;
      });
    } else if (_clock.value != 0) {
      _clock.value = 0;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final active = state == AppLifecycleState.resumed;
    if (_applicationActive == active) {
      return;
    }
    _applicationActive = active;
    _syncAnimation();
  }

  @override
  void dispose() {
    _animationTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _clock.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: widget.isPlaying ? '音乐律动正在播放' : '音乐律动待机',
      child: RepaintBoundary(
        child: SizedBox(
          height: widget.height,
          width: double.infinity,
          child: CustomPaint(
            painter: _MusicWaveformPainter(
              clock: _clock,
              seed: widget.seed,
              color: widget.color,
              isPlaying: widget.isPlaying,
              progress: widget.progress,
              progressListenable: widget.progressListenable,
            ),
          ),
        ),
      ),
    );
  }
}

class _MusicWaveformPainter extends CustomPainter {
  _MusicWaveformPainter({
    required ValueNotifier<double> clock,
    required this.seed,
    required this.color,
    required this.isPlaying,
    required this.progress,
    this.progressListenable,
  }) : _clock = clock,
       super(
         // High-frequency progress only drives the active waveform. Idle
         // waveforms stay subscribed to the clock notifier alone (which only
         // changes while they are actually animating).
         repaint: isPlaying
             ? Listenable.merge(<Listenable?>[clock, progressListenable])
             : clock,
       );

  static const double _slotTarget = 10.5;
  static const int _minBarCount = 12;
  static const int _maxBarCount = 28;
  static const double _maxBarWidth = 5.2;
  static const double _beatsPerSecond = 7.0;

  final ValueNotifier<double> _clock;
  final int seed;
  final Color color;
  final bool isPlaying;
  final double progress;
  final ValueListenable<double>? progressListenable;

  /// Deterministic per-bar, per-step pseudo-random value in `[0, 1]`.
  ///
  /// Keeping the noise as a pure function of `(bar, step, seed)` avoids
  /// allocating random state on every paint and makes the motion reproducible
  /// across platforms.
  double _noise(int bar, int step, int salt) {
    var x =
        ((bar + 1) * 0x9E3779B1) ^
        ((step + 1) * 0x85EBCA6B) ^
        ((salt + 1) * 0x27D4EB2F) ^
        ((seed & 0x7FFFFFFF) * 0x165667B1);
    x &= 0x7FFFFFFF;
    x = ((x ^ (x >> 15)) * 0x2C1B3C6D) & 0x7FFFFFFF;
    x = ((x ^ (x >> 12)) * 0x297A2D39) & 0x7FFFFFFF;
    x ^= x >> 15;
    return (x & 0xFFFF) / 65535.0;
  }

  double _easeOutCubic(double t) {
    final inverse = 1 - t;
    return 1 - inverse * inverse * inverse;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0) {
      return;
    }

    final elapsed = isPlaying ? _clock.value : 0.0;
    final normalizedProgress = (progressListenable?.value ?? progress)
        .clamp(0.0, 1.0)
        .toDouble();
    final barCount = (size.width / _slotTarget).floor().clamp(
      _minBarCount,
      _maxBarCount,
    );
    final slot = size.width / barCount;
    final barWidth = math
        .min(_maxBarWidth, slot * 0.56)
        .clamp(2.4, _maxBarWidth)
        .toDouble();
    final baseline = math.max(4.0, size.height - 4.0);
    final maxBarHeight = math.max(4.0, baseline - 1.5);

    // A single vertical gradient paint covers every bar, so the tall tops read
    // brighter than the anchored bases without creating per-bar shaders.
    final barPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          Color.lerp(color, Colors.white, 0.46)!.withValues(alpha: 0.98),
          color.withValues(alpha: 0.93),
        ],
      ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));
    final idlePaint = Paint()..color = color.withValues(alpha: 0.28);

    // Held step values jump independently per bar; a cubic attack softens the
    // transition and an exponential beat kick adds a shared rhythmic accent.
    final stepPosition = elapsed * _beatsPerSecond;
    final step = stepPosition.floor();
    final attack = _easeOutCubic(stepPosition - step);
    final beatPhase = (elapsed * 1.85) % 1.0;
    final kick = math.pow(1 - beatPhase, 3).toDouble();

    for (var index = 0; index < barCount; index++) {
      final left = slot * index + (slot - barWidth) / 2;
      double amount;
      if (isPlaying) {
        final previous = _noise(index, step, 0);
        final next = _noise(index, step + 1, 0);
        final held = previous + (next - previous) * attack;
        final shimmer =
            (math.sin(
                  elapsed * (4.2 + _noise(index, 0, 7) * 3.6) +
                      _noise(index, 0, 8) * math.pi * 2,
                ) +
                1) /
            2;
        final contour = 0.84 + 0.16 * math.sin((index / barCount) * math.pi);
        final energy =
            held * 0.66 + shimmer * 0.20 + kick * 0.18 * (0.55 + held * 0.6);
        amount = (0.14 + energy * contour * 0.84).clamp(0.14, 1.0).toDouble();
      } else {
        final idleEnergy = _noise(index, 0, 0);
        amount = 0.18 + idleEnergy * 0.20;
      }

      final barHeight = math.max(barWidth, maxBarHeight * amount);
      final rect = Rect.fromLTRB(
        left,
        baseline - barHeight,
        left + barWidth,
        baseline,
      );
      final radius = Radius.circular(barWidth / 2);
      final bottomRadius = const Radius.circular(1.2);
      final rrect = RRect.fromLTRBAndCorners(
        rect.left,
        rect.top,
        rect.right,
        rect.bottom,
        topLeft: radius,
        topRight: radius,
        bottomLeft: bottomRadius,
        bottomRight: bottomRadius,
      );
      canvas.drawRRect(rrect, isPlaying ? barPaint : idlePaint);
    }

    // Thin playback rail underneath the bars; progress stays readable even
    // when a sound has just started and no bars have been "played" yet.
    final railTop = size.height - 2.4;
    final trackPaint = Paint()..color = color.withValues(alpha: 0.14);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, railTop, size.width, 2.0),
        const Radius.circular(1),
      ),
      trackPaint,
    );
    if (normalizedProgress > 0) {
      final fillWidth = math.max(2.0, size.width * normalizedProgress);
      final fillPaint = Paint()
        ..color = Color.lerp(color, Colors.white, 0.3)!.withValues(alpha: 0.9);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, railTop, fillWidth, 2.0),
          const Radius.circular(1),
        ),
        fillPaint,
      );
      canvas.drawCircle(
        Offset(fillWidth.clamp(1.2, size.width - 1.2).toDouble(), railTop + 1),
        1.8,
        fillPaint,
      );
    }
  }

  @override
  bool shouldRepaint(_MusicWaveformPainter oldDelegate) {
    return _clock != oldDelegate._clock ||
        color != oldDelegate.color ||
        isPlaying != oldDelegate.isPlaying ||
        progress != oldDelegate.progress ||
        progressListenable != oldDelegate.progressListenable ||
        seed != oldDelegate.seed;
  }
}
