import 'dart:async';
import 'dart:math' as math;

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
    super.key,
  });

  final int seed;
  final Color color;
  final bool isPlaying;
  final double height;
  final double progress;

  @override
  State<MusicWaveform> createState() => _MusicWaveformState();
}

class _MusicWaveformState extends State<MusicWaveform>
    with WidgetsBindingObserver {
  Timer? _animationTimer;
  double _phase = 0;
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
        setState(() {
          _phase = (_phase + (0.05 / 1.32)) % 1;
        });
      });
    } else {
      _phase = 0;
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
            ),
          ),
        ),
      ),
    );
  }
}

class _MusicWaveformPainter extends CustomPainter {
  const _MusicWaveformPainter({
    required this.phase,
    required this.seed,
    required this.color,
    required this.isPlaying,
    required this.progress,
  });

  final double phase;
  final int seed;
  final Color color;
  final bool isPlaying;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    const barCount = 40;
    const gap = 2.4;
    final barWidth = (size.width - gap * (barCount - 1)) / barCount;
    final normalizedProgress = progress.clamp(0.0, 1.0).toDouble();
    final activeBars = isPlaying
        ? (normalizedProgress * barCount).ceil().clamp(2, barCount)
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
    for (var index = 0; index < barCount; index++) {
      // Mirroring around the center gives the strip a recognizable spectrum
      // silhouette instead of 28 unrelated random bars.
      final mirroredIndex = math.min(index, barCount - 1 - index);
      final centerEnvelope = 1 - mirroredIndex / (barCount / 2);
      final harmonic = math.sin(
        phase * math.pi * 2 * (1.2 + (index % 5) * 0.18) +
            index * 0.53 +
            seed * 0.0007,
      );
      final secondary = math.sin(
        phase * math.pi * 2 * 0.55 + index * 0.31 + seed * 0.0013,
      );
      final pulse = (harmonic * 0.58 + secondary * 0.42 + 1) / 2;
      final amount = isPlaying
          ? 0.18 + centerEnvelope.clamp(0.0, 1.0) * 0.38 + pulse * 0.44
          : 0.18 + centerEnvelope.clamp(0.0, 1.0) * 0.14;
      final height = idleHeight + (size.height - idleHeight) * amount;
      final isActive = index < activeBars;
      final barColor = Color.lerp(
        color.withValues(alpha: isPlaying ? 0.27 : 0.22),
        Colors.white.withValues(alpha: 0.96),
        isActive ? 0.34 : 0,
      )!;
      final rect = RRect.fromRectAndRadius(
        Rect.fromLTWH(
          index * (barWidth + gap),
          (size.height - height) / 2,
          barWidth,
          height,
        ),
        Radius.circular(barWidth),
      );
      canvas.drawRRect(rect, Paint()..color = barColor);

      if (isActive && index == activeBars - 1) {
        final peakPaint = Paint()..color = Colors.white.withValues(alpha: 0.82);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(
              index * (barWidth + gap),
              (size.height - height) / 2 - 1,
              barWidth,
              2,
            ),
            Radius.circular(barWidth),
          ),
          peakPaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_MusicWaveformPainter oldDelegate) {
    return phase != oldDelegate.phase ||
        color != oldDelegate.color ||
        isPlaying != oldDelegate.isPlaying ||
        progress != oldDelegate.progress ||
        seed != oldDelegate.seed;
  }
}
