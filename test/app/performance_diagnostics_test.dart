import 'dart:convert';

import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final center = PerformanceDiagnosticsCenter.instance;

  setUp(() {
    center.debugEnableForTesting();
    center.resetForTesting();
  });

  tearDown(() {
    center.detach();
    center.debugDisableForTesting();
  });

  test('release gate is always off outside debug builds', () {
    expect(
      PerformanceDiagnosticsCenter.resolveEnabled(
        debugMode: false,
        compiledIn: true,
        overrideEnabled: true,
      ),
      isFalse,
    );
    expect(
      PerformanceDiagnosticsCenter.resolveEnabled(
        debugMode: true,
        compiledIn: false,
        overrideEnabled: false,
      ),
      isFalse,
    );
    expect(
      PerformanceDiagnosticsCenter.resolveEnabled(
        debugMode: true,
        compiledIn: true,
        overrideEnabled: false,
      ),
      isTrue,
    );
  });

  test('disabled diagnostics are no-ops and never attach timers', () {
    center.debugDisableForTesting();
    center.attach();
    center.recordWidgetRebuild('X');
    center.recordOperation(
      operation: 'load',
      duration: const Duration(seconds: 2),
    );
    center.sampleMemoryNow();
    final snapshot = center.snapshot();
    expect(center.isEnabled, isFalse);
    expect(center.isAttached, isFalse);
    expect(snapshot['frames']['recorded'], 0);
    expect(snapshot['widgetRebuilds']['total'], 0);
    expect(snapshot['memory']['count'], 0);
    expect((snapshot['operations'] as Map<String, dynamic>), isEmpty);
  });

  test('frame ring buffer is bounded and computes P50/P95/max', () {
    final ring = FrameTimingRingBuffer(capacity: 4);
    for (var i = 1; i <= 6; i += 1) {
      ring.record(
        FrameTimingSample(
          timestampMicros: i,
          buildMicros: i * 1000,
          rasterMicros: i * 500,
          totalMicros: i * 1500,
        ),
      );
    }
    expect(ring.length, 4);
    final summary = ring.summaryOf((sample) => sample.totalMicros);
    expect(summary.count, 4);
    // Retained frames are 3,4,5,6 ms -> p50 index round(3*0.5)=2 -> 5ms.
    expect(summary.p50Us, 7500);
    expect(summary.maxUs, 9000);
    expect(ring.samples.first.timestampMicros, 3);
  });

  test('memory ring reports trend without growing unbounded', () {
    final ring = RssRingBuffer(capacity: 3);
    ring.record(const RssSample(timestampMicros: 1, rssBytes: 100));
    ring.record(const RssSample(timestampMicros: 2, rssBytes: 120));
    ring.record(const RssSample(timestampMicros: 3, rssBytes: 110));
    ring.record(const RssSample(timestampMicros: 4, rssBytes: 130));
    expect(ring.backingListLength, 3);
    final trend = ring.trend();
    expect(trend['firstBytes'], 120);
    expect(trend['lastBytes'], 130);
    expect(trend['deltaBytes'], 10);
    expect(trend['minBytes'], 110);
    expect(trend['maxBytes'], 130);
  });

  test('records rebuilds, operations and exports valid JSON', () async {
    center.attach();
    expect(center.isAttached, isTrue);
    center.recordFrame(
      build: const Duration(milliseconds: 4),
      raster: const Duration(milliseconds: 2),
      total: const Duration(milliseconds: 7),
    );
    center.recordWidgetRebuild('CountdownHomeScreen');
    center.recordWidgetRebuild('CountdownHomeScreen');
    center.recordWidgetRebuild('CountdownCard');
    center.recordOperation(
      operation: 'exportFullBackup',
      duration: const Duration(milliseconds: 30),
      eventCount: 100,
    );
    center.recordOperation(
      operation: 'exportFullBackup',
      duration: const Duration(milliseconds: 50),
      eventCount: 100,
    );
    final sum = await center.timed<int>('importFullBackup', () async => 3);
    expect(sum, 3);
    center.audioStatsProvider = () => <String, dynamic>{
      'playerCreatedCount': 1,
    };
    final decoded = jsonDecode(center.exportJson()) as Map<String, dynamic>;
    expect(decoded['frames']['recorded'], 1);
    expect(decoded['widgetRebuilds']['total'], 3);
    expect(decoded['widgetRebuilds']['byWidget']['CountdownCard'], 1);
    final ops = decoded['operations'] as Map<String, dynamic>;
    expect(ops['exportFullBackup']['count'], 2);
    expect(ops['exportFullBackup']['maxUs'], 50000);
    expect(ops['importFullBackup']['count'], 1);
    expect((decoded['audio'] as Map<String, dynamic>)['playerCreatedCount'], 1);
    expect(decoded['imageCache'], isA<Map<String, dynamic>>());
    center.detach();
    expect(center.isAttached, isFalse);
  });
}
