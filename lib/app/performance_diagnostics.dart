import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:flutter/scheduler.dart';

/// Compile-time switch for the debug performance diagnostics center.
///
/// Enable in debug builds with `--dart-define=COUNTDOWN_DIAGNOSTICS=true`.
/// Release builds always resolve [PerformanceDiagnosticsCenter.isEnabled] to
/// false, so no callback, timer, ring buffer entry or JSON export cost is
/// incurred outside debug/profile diagnostics sessions.
const bool kPerformanceDiagnosticsCompiledIn = bool.fromEnvironment(
  'COUNTDOWN_DIAGNOSTICS',
  defaultValue: false,
);

@immutable
class FrameTimingSample {
  const FrameTimingSample({
    required this.timestampMicros,
    required this.buildMicros,
    required this.rasterMicros,
    required this.totalMicros,
  });

  final int timestampMicros;
  final int buildMicros;
  final int rasterMicros;
  final int totalMicros;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'timestampMicros': timestampMicros,
    'buildMicros': buildMicros,
    'rasterMicros': rasterMicros,
    'totalMicros': totalMicros,
  };
}

@immutable
class TimingSummary {
  const TimingSummary({
    required this.count,
    required this.p50Us,
    required this.p95Us,
    required this.p99Us,
    required this.maxUs,
  });

  final int count;
  final double p50Us;
  final double p95Us;
  final double p99Us;
  final double maxUs;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'count': count,
    'p50Us': p50Us,
    'p95Us': p95Us,
    'p99Us': p99Us,
    'maxUs': maxUs,
  };
}

/// Fixed-capacity ring buffer for frame timings. Recording never allocates
/// beyond the initial backing list and never retains old frames.
class FrameTimingRingBuffer {
  FrameTimingRingBuffer({this.capacity = 240})
    : assert(capacity > 0),
      _samples = List<FrameTimingSample?>.filled(capacity, null);

  final int capacity;
  final List<FrameTimingSample?> _samples;
  int _nextIndex = 0;
  int _count = 0;

  int get length => _count;

  void record(FrameTimingSample sample) {
    _samples[_nextIndex] = sample;
    _nextIndex = (_nextIndex + 1) % capacity;
    if (_count < capacity) {
      _count += 1;
    }
  }

  List<FrameTimingSample> get samples {
    if (_count == 0) {
      return const <FrameTimingSample>[];
    }
    final result = <FrameTimingSample>[];
    final start = _count < capacity ? 0 : _nextIndex;
    for (var i = 0; i < _count; i += 1) {
      final sample = _samples[(start + i) % capacity];
      if (sample != null) {
        result.add(sample);
      }
    }
    return result;
  }

  void clear() {
    for (var i = 0; i < _samples.length; i += 1) {
      _samples[i] = null;
    }
    _nextIndex = 0;
    _count = 0;
  }

  TimingSummary summaryOf(int Function(FrameTimingSample) selector) {
    if (_count == 0) {
      return const TimingSummary(
        count: 0,
        p50Us: 0,
        p95Us: 0,
        p99Us: 0,
        maxUs: 0,
      );
    }
    final values = samples.map(selector).toList(growable: false)..sort();
    double percentile(double p) {
      final index = ((values.length - 1) * p).round().clamp(
        0,
        values.length - 1,
      );
      return values[index].toDouble();
    }

    return TimingSummary(
      count: values.length,
      p50Us: percentile(0.50),
      p95Us: percentile(0.95),
      p99Us: percentile(0.99),
      maxUs: values.last.toDouble(),
    );
  }

  Map<String, dynamic> debugSummary() {
    final count = length;
    final frame = summaryOf((sample) => sample.totalMicros);
    final build = summaryOf((sample) => sample.buildMicros);
    final raster = summaryOf((sample) => sample.rasterMicros);
    return <String, dynamic>{
      'capacity': capacity,
      'recorded': count,
      'total': frame.toJson(),
      'build': build.toJson(),
      'raster': raster.toJson(),
      'memoryFootprintHintBytes': capacity * 32,
    };
  }
}

@immutable
class RssSample {
  const RssSample({required this.timestampMicros, required this.rssBytes});
  final int timestampMicros;
  final int rssBytes;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'timestampMicros': timestampMicros,
    'rssBytes': rssBytes,
  };
}

class RssRingBuffer {
  RssRingBuffer({this.capacity = 120})
    : assert(capacity > 0),
      _samples = List<RssSample?>.filled(capacity, null);

  final int capacity;
  final List<RssSample?> _samples;
  int _nextIndex = 0;
  int _count = 0;

  int get length => _count;

  void record(RssSample sample) {
    _samples[_nextIndex] = sample;
    _nextIndex = (_nextIndex + 1) % capacity;
    if (_count < capacity) {
      _count += 1;
    }
  }

  List<RssSample> get samples {
    if (_count == 0) {
      return const <RssSample>[];
    }
    final result = <RssSample>[];
    final start = _count < capacity ? 0 : _nextIndex;
    for (var i = 0; i < _count; i += 1) {
      final sample = _samples[(start + i) % capacity];
      if (sample != null) {
        result.add(sample);
      }
    }
    return result;
  }

  void clear() {
    for (var i = 0; i < _samples.length; i += 1) {
      _samples[i] = null;
    }
    _nextIndex = 0;
    _count = 0;
  }

  Map<String, dynamic> trend() {
    final values = samples;
    if (values.isEmpty) {
      return const <String, dynamic>{
        'count': 0,
        'firstBytes': 0,
        'lastBytes': 0,
        'deltaBytes': 0,
        'minBytes': 0,
        'maxBytes': 0,
      };
    }
    var minBytes = values.first.rssBytes;
    var maxBytes = values.first.rssBytes;
    for (final sample in values) {
      if (sample.rssBytes < minBytes) minBytes = sample.rssBytes;
      if (sample.rssBytes > maxBytes) maxBytes = sample.rssBytes;
    }
    return <String, dynamic>{
      'count': values.length,
      'firstBytes': values.first.rssBytes,
      'lastBytes': values.last.rssBytes,
      'deltaBytes': values.last.rssBytes - values.first.rssBytes,
      'minBytes': minBytes,
      'maxBytes': maxBytes,
      'samples': values
          .map((sample) => sample.toJson())
          .toList(growable: false),
    };
  }

  @visibleForTesting
  int get backingListLength => _samples.length;
}

@immutable
class OperationTimingSample {
  const OperationTimingSample({
    required this.operation,
    required this.durationMicros,
    required this.timestampMicros,
    this.eventCount,
  });

  final String operation;
  final int durationMicros;
  final int timestampMicros;
  final int? eventCount;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'operation': operation,
    'durationMicros': durationMicros,
    'timestampMicros': timestampMicros,
    if (eventCount != null) 'eventCount': eventCount,
  };
}

/// Debug/profile diagnostics center. In release, all mutating methods are
/// cheap no-ops and [attach] never registers a binding callback or timer.
class PerformanceDiagnosticsCenter {
  PerformanceDiagnosticsCenter._();

  static final PerformanceDiagnosticsCenter instance =
      PerformanceDiagnosticsCenter._();

  static bool resolveEnabled({
    required bool debugMode,
    required bool compiledIn,
    required bool overrideEnabled,
  }) => debugMode && (overrideEnabled || compiledIn);

  bool? _debugOverride;
  bool _attached = false;
  Timer? _memoryTimer;
  int? _eventCount;
  final FrameTimingRingBuffer frameTimings = FrameTimingRingBuffer();
  final RssRingBuffer memorySamples = RssRingBuffer();
  final Map<String, int> _widgetRebuilds = <String, int>{};
  int _totalWidgetRebuilds = 0;
  final List<OperationTimingSample> _operations = <OperationTimingSample>[];
  Map<String, dynamic>? _capabilitySnapshot;
  Map<String, dynamic>? _layoutDecision;
  Map<String, dynamic>? _startupMediaCheck;
  Map<String, dynamic> Function()? audioStatsProvider;
  Map<String, dynamic> Function()? syncDiagnosticsProvider;
  Map<String, dynamic> Function()? memoryBreakdownProvider;

  bool get isEnabled {
    final diagnosticsBuild = kDebugMode || kProfileMode;
    if (!diagnosticsBuild) {
      return false;
    }
    return resolveEnabled(
      debugMode: diagnosticsBuild,
      compiledIn: kPerformanceDiagnosticsCompiledIn,
      overrideEnabled: _debugOverride ?? false,
    );
  }

  bool get isAttached => _attached;

  @visibleForTesting
  void debugEnableForTesting() {
    _debugOverride = true;
  }

  @visibleForTesting
  void debugDisableForTesting() {
    _debugOverride = false;
  }

  @visibleForTesting
  void resetForTesting() {
    if (!isEnabled) {
      return;
    }
    frameTimings.clear();
    memorySamples.clear();
    _widgetRebuilds.clear();
    _totalWidgetRebuilds = 0;
    _operations.clear();
    _eventCount = null;
    _capabilitySnapshot = null;
    _layoutDecision = null;
    _startupMediaCheck = null;
    audioStatsProvider = null;
    syncDiagnosticsProvider = null;
    memoryBreakdownProvider = null;
  }

  void attach() {
    if (!isEnabled || _attached) {
      return;
    }
    _attached = true;
    SchedulerBinding.instance.addTimingsCallback(_onFrameTimings);
    _sampleMemory();
    _memoryTimer = Timer.periodic(
      const Duration(seconds: 5),
      (_) => _sampleMemory(),
    );
  }

  void detach() {
    if (!_attached) {
      return;
    }
    _attached = false;
    try {
      SchedulerBinding.instance.removeTimingsCallback(_onFrameTimings);
    } on Object {
      // No scheduler binding in this host (e.g. pure Dart test teardown).
    }
    _memoryTimer?.cancel();
    _memoryTimer = null;
  }

  void _onFrameTimings(List<FrameTiming> timings) {
    if (!isEnabled) {
      return;
    }
    final now = DateTime.now().microsecondsSinceEpoch;
    for (final timing in timings) {
      final build = timing.buildDuration.inMicroseconds;
      final raster = timing.rasterDuration.inMicroseconds;
      frameTimings.record(
        FrameTimingSample(
          timestampMicros: now,
          buildMicros: build,
          rasterMicros: raster,
          totalMicros: timing.totalSpan.inMicroseconds,
        ),
      );
    }
  }

  void _sampleMemory() {
    if (!isEnabled) {
      return;
    }
    try {
      memorySamples.record(
        RssSample(
          timestampMicros: DateTime.now().microsecondsSinceEpoch,
          rssBytes: ProcessInfo.currentRss,
        ),
      );
    } on Object {
      // ProcessInfo is unavailable on some web/test hosts; diagnostics must
      // never affect app behavior.
    }
  }

  void sampleMemoryNow() => _sampleMemory();

  void recordFrame({
    required Duration build,
    required Duration raster,
    required Duration total,
    int? timestampMicros,
  }) {
    if (!isEnabled) {
      return;
    }
    frameTimings.record(
      FrameTimingSample(
        timestampMicros:
            timestampMicros ?? DateTime.now().microsecondsSinceEpoch,
        buildMicros: build.inMicroseconds,
        rasterMicros: raster.inMicroseconds,
        totalMicros: total.inMicroseconds,
      ),
    );
  }

  void recordWidgetRebuild(String name) {
    if (!isEnabled) {
      return;
    }
    _widgetRebuilds[name] = (_widgetRebuilds[name] ?? 0) + 1;
    _totalWidgetRebuilds += 1;
  }

  void recordOperation({
    required String operation,
    required Duration duration,
    int? eventCount,
    int? timestampMicros,
  }) {
    if (!isEnabled) {
      return;
    }
    _operations.add(
      OperationTimingSample(
        operation: operation,
        durationMicros: duration.inMicroseconds,
        timestampMicros:
            timestampMicros ?? DateTime.now().microsecondsSinceEpoch,
        eventCount: eventCount,
      ),
    );
    if (_operations.length > 240) {
      _operations.removeRange(0, _operations.length - 240);
    }
  }

  void recordEventCount(int count) {
    if (!isEnabled) {
      return;
    }
    _eventCount = count;
  }

  /// Stores the latest unified capability snapshot shown in diagnostics.
  /// Debug/profile-only: release calls return before copying any map.
  void recordLayoutObservation({
    required Map<String, dynamic> capability,
    required Map<String, dynamic> layout,
  }) {
    if (!isEnabled) {
      return;
    }
    _capabilitySnapshot = Map<String, dynamic>.unmodifiable(capability);
    _layoutDecision = Map<String, dynamic>.unmodifiable(layout);
  }

  void recordStartupMediaCheck(Map<String, dynamic> result) {
    if (!isEnabled) {
      return;
    }
    _startupMediaCheck = Map<String, dynamic>.unmodifiable(result);
  }

  Map<String, dynamic> imageCacheStats() {
    try {
      final cache = PaintingBinding.instance.imageCache;
      return <String, dynamic>{
        'currentSize': cache.currentSize,
        'currentSizeBytes': cache.currentSizeBytes,
        'maximumSizeBytes': cache.maximumSizeBytes,
        'liveImageCount': cache.liveImageCount,
        'pendingImageCount': cache.pendingImageCount,
      };
    } on Object {
      return const <String, dynamic>{'available': false};
    }
  }

  Map<String, dynamic> operationSummary() {
    final byOperation = <String, List<int>>{};
    for (final entry in _operations) {
      byOperation
          .putIfAbsent(entry.operation, () => <int>[])
          .add(entry.durationMicros);
    }
    final result = <String, dynamic>{};
    for (final entry in byOperation.entries) {
      final values = entry.value..sort();
      double percentile(double p) {
        final index = ((values.length - 1) * p).round().clamp(
          0,
          values.length - 1,
        );
        return values[index].toDouble();
      }

      result[entry.key] = <String, dynamic>{
        'count': values.length,
        'p50Us': percentile(0.50),
        'p95Us': percentile(0.95),
        'maxUs': values.last.toDouble(),
      };
    }
    return result;
  }

  Future<T> timed<T>(
    String operation,
    Future<T> Function() action, {
    int? Function(T value)? eventCountOf,
  }) async {
    if (!isEnabled) {
      return action();
    }
    final stopwatch = Stopwatch()..start();
    final result = await action();
    stopwatch.stop();
    recordOperation(
      operation: operation,
      duration: stopwatch.elapsed,
      eventCount: eventCountOf?.call(result),
    );
    return result;
  }

  Map<String, dynamic> memoryBreakdown() {
    final trend = memorySamples.trend();
    final lastRss = (trend['lastBytes'] as num?)?.toInt() ?? 0;
    final provided = memoryBreakdownProvider?.call();
    int? intOrNull(String key) {
      final value = provided?[key];
      return value is num ? value.toInt() : null;
    }

    return <String, dynamic>{
      'rssBytes': intOrNull('rssBytes') ?? lastRss,
      'pssBytes': intOrNull('pssBytes'),
      'dartHeapBytes': intOrNull('dartHeapBytes'),
      'nativeHeapBytes': intOrNull('nativeHeapBytes'),
      'status': provided == null ? 'host-rss-only' : 'provider',
      'note': provided == null
          ? '当前仅主机/进程 RSS；PSS、Dart Heap、Native Heap 需真机或 VM Service 提供，不能混为同一个数字。'
          : '原生诊断 provider 上报',
    };
  }

  Map<String, dynamic> snapshot() {
    final audio = audioStatsProvider?.call();
    final sync = syncDiagnosticsProvider?.call();
    final memoryTrend = memorySamples.trend();
    return <String, dynamic>{
      'version': 1,
      'enabled': isEnabled,
      'attached': _attached,
      'generatedAt': DateTime.now().toUtc().toIso8601String(),
      'eventCount': _eventCount,
      'frames': frameTimings.debugSummary(),
      'widgetRebuilds': <String, dynamic>{
        'total': _totalWidgetRebuilds,
        'byWidget': Map<String, int>.unmodifiable(_widgetRebuilds),
      },
      'memory': <String, dynamic>{
        ...memoryTrend,
        'breakdown': memoryBreakdown(),
      },
      'operations': operationSummary(),
      'recentOperations': _operations
          .map((entry) => entry.toJson())
          .toList(growable: false),
      'imageCache': imageCacheStats(),
      'audio': audio ?? const <String, dynamic>{'available': false},
      'deviceCapability':
          _capabilitySnapshot ??
          const <String, dynamic>{'available': false, 'reason': '等待首页布局'},
      'layoutDecision':
          _layoutDecision ??
          const <String, dynamic>{'available': false, 'reason': '等待首页布局'},
      'startupMedia':
          _startupMediaCheck ??
          const <String, dynamic>{'checked': false, 'note': '尚未执行首次运行媒体检查'},
      'sync':
          sync ??
          const <String, dynamic>{
            'available': false,
            'reason': '当前平台未启用 Wear 同步桥',
          },
    };
  }

  String exportJson({bool pretty = true}) {
    final data = snapshot();
    return pretty
        ? const JsonEncoder.withIndent('  ').convert(data)
        : jsonEncode(data);
  }
}
