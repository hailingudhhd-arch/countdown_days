import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// A compact, low-cost spectrum-style visualizer used by countdown cards and
/// the persistent player strip. It follows playback progress and uses a
/// mirrored, rounded-bar rhythm envelope inspired by modern streaming players
/// (the player remains the source of truth for whether it is actually active).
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
  // Phase is published through a notifier consumed by the painter's `repaint`
  // listenable: each tick invalidates paint only, never the widget tree.
  final ValueNotifier<double> _phase = ValueNotifier<double>(0);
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
      _animationTimer = Timer.periodic(const Duration(milliseconds: 50), (_) {
        if (!mounted) {
          return;
        }
        _phase.value = (_phase.value + (0.05 / 1.32)) % 1;
      });
    } else if (_phase.value != 0) {
      _phase.value = 0;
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
    _phase.dispose();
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
              phase: _phase,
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
    required ValueNotifier<double> phase,
    required this.seed,
    required this.color,
    required this.isPlaying,
    required this.progress,
    this.progressListenable,
  }) : _phase = phase,
       super(
         // High-frequency progress only drives the active waveform. Idle
         // waveforms stay subscribed to the phase notifier alone (which only
         // changes while they are actually animating).
         repaint: isPlaying
             ? Listenable.merge(<Listenable?>[phase, progressListenable])
             : phase,
       ) {
    final seedPrimary = seed * 0.0007;
    final seedSecondary = seed * 0.0013;
    for (var index = 0; index < _barCount; index++) {
      final mirroredIndex = math.min(index, _barCount - 1 - index);
      _envelopes[index] = 1 - mirroredIndex / (_barCount / 2);
      _primaryRates[index] = math.pi * 2 * (1.2 + (index % 5) * 0.18);
      _primaryOffsets[index] = index * 0.53 + seedPrimary;
      _secondaryOffsets[index] = index * 0.31 + seedSecondary;
    }
  }

  static const int _barCount = 40;
  static const double _gap = 2.4;
  static const double _secondaryRate = math.pi * 2 * 0.55;

  final ValueNotifier<double> _phase;
  final int seed;
  final Color color;
  final bool isPlaying;
  final double progress;
  final ValueListenable<double>? progressListenable;

  // Static per-bar terms are computed once per configuration change instead of
  // on every animation frame.
  final List<double> _envelopes = List<double>.filled(_barCount, 0);
  final List<double> _primaryRates = List<double>.filled(_barCount, 0);
  final List<double> _primaryOffsets = List<double>.filled(_barCount, 0);
  final List<double> _secondaryOffsets = List<double>.filled(_barCount, 0);

  @override
  void paint(Canvas canvas, Size size) {
    final phase = _phase.value;
    final normalizedProgress = (progressListenable?.value ?? progress)
        .clamp(0.0, 1.0)
        .toDouble();
    final barWidth = (size.width - _gap * (_barCount - 1)) / _barCount;
    final activeBars = isPlaying
        ? (normalizedProgress * _barCount).ceil().clamp(2, _barCount)
        : 0;
    final idleHeight = math.min(3.0, size.height * 0.12);
    final trackPaint = Paint()..color = color.withValues(alpha: 0.10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(0, size.height / 2 - 1, size.width, 2),
        const Radius.circular(2),
      ),
      trackPaint,
    );
    // Two shared paints replace forty per-bar Paint allocations and color
    // interpolations on every frame.
    final inactiveColor = color.withValues(alpha: isPlaying ? 0.27 : 0.22);
    final activeColor = Color.lerp(
      inactiveColor,
      Colors.white.withValues(alpha: 0.96),
      0.34,
    )!;
    final barPaint = Paint();
    final peakPaint = Paint()..color = Colors.white.withValues(alpha: 0.82);
    final radius = Radius.circular(barWidth);
    for (var index = 0; index < _barCount; index++) {
      // Mirroring around the center gives the strip a recognizable spectrum
      // silhouette instead of 28 unrelated random bars.
      final envelope = _envelopes[index];
      final harmonic = math.sin(
        phase * _primaryRates[index] + _primaryOffsets[index],
      );
      final secondary = math.sin(
        phase * _secondaryRate + _secondaryOffsets[index],
      );
      final pulse = (harmonic * 0.58 + secondary * 0.42 + 1) / 2;
      final amount = isPlaying
          ? 0.18 + envelope * 0.38 + pulse * 0.44
          : 0.18 + envelope * 0.14;
      final height = idleHeight + (size.height - idleHeight) * amount;
      final isActive = index < activeBars;
      final left = index * (barWidth + _gap);
      barPaint.color = isActive ? activeColor : inactiveColor;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(left, (size.height - height) / 2, barWidth, height),
          radius,
        ),
        barPaint,
      );

      if (isActive && index == activeBars - 1) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              left,
              (size.height - height) / 2 - 1,
              barWidth,
              2,
            ),
            radius,
          ),
          peakPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MusicWaveformPainter oldDelegate) {
    return _phase != oldDelegate._phase ||
        color != oldDelegate.color ||
        isPlaying != oldDelegate.isPlaying ||
        progress != oldDelegate.progress ||
        progressListenable != oldDelegate.progressListenable ||
        seed != oldDelegate.seed;
  }
}