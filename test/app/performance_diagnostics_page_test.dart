import 'dart:convert';

import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:countdown_days/app/performance_diagnostics_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

  testWidgets('disabled diagnostics page never samples and explains the gate', (
    tester,
  ) async {
    center.debugDisableForTesting();
    await tester.pumpWidget(
      const MaterialApp(home: PerformanceDiagnosticsPage()),
    );
    expect(find.textContaining('Release 构建不采样'), findsOneWidget);
    expect(find.byKey(const ValueKey('diagnostics-refresh')), findsNothing);
    expect(find.byKey(const ValueKey('diagnostics-copy-json')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'enabled page shows capability, layout, memory, sync and copies JSON',
    (tester) async {
      center.recordLayoutObservation(
        capability: const <String, dynamic>{
          'revision': 7,
          'screenForm': 'largeDisplay',
          'orientation': 'landscape',
          'windowSize': <String, double>{'width': 1200, 'height': 900},
          'availableSize': <String, double>{'width': 1200, 'height': 540},
          'posture': 'flat',
          'panelMode': 'dualPanel',
          'panelCount': 2,
          'keyboardVisible': true,
          'window': <String, dynamic>{
            'multiWindow': false,
            'splitScreen': false,
            'resizable': true,
          },
          'inputs': <String, dynamic>{'touch': true, 'mouse': true},
          'externalDisplayActive': false,
          'decisions': <Map<String, dynamic>>[
            <String, dynamic>{
              'conflictSources': <String>['windowMetrics'],
            },
          ],
        },
        layout: const <String, dynamic>{
          'paneMode': 'single',
          'goldenSlug': 'dual_panel_flat',
          'reason': 'software-keyboard-visible-single-pane',
          'showDetailPane': false,
          'showTimelinePane': false,
          'detailPaneWidth': 0,
          'timelinePaneWidth': 0,
          'paneGap': 0,
          'usesNavigationRail': false,
          'availableContentHeight': 400,
        },
      );
      center.recordStartupMediaCheck(const <String, dynamic>{
        'checked': true,
        'availableBundledCount': 1,
        'silentFallbackActive': false,
      });
      center.memoryBreakdownProvider = () => const <String, dynamic>{
        'rssBytes': 10 * 1024 * 1024,
        'pssBytes': 8 * 1024 * 1024,
        'dartHeapBytes': 4 * 1024 * 1024,
        'nativeHeapBytes': 2 * 1024 * 1024,
      };
      center.syncDiagnosticsProvider = () => const <String, dynamic>{
        'available': true,
        'revision': 3,
        'opLogCount': 5,
        'requestCount': 4,
        'conflictCount': 1,
        'lastRequestedBaseRevision': 2,
      };
      center.recordOperation(
        operation: 'importFullBackup',
        duration: const Duration(milliseconds: 42),
        eventCount: 10,
      );

      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String?;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: PerformanceDiagnosticsPage(refreshInterval: Duration(hours: 1)),
        ),
      );
      expect(find.textContaining('revision 7'), findsOneWidget);
      expect(
        find.textContaining('software-keyboard-visible-single-pane'),
        findsOneWidget,
      );
      expect(find.textContaining('PSS 8.00 MB'), findsOneWidget);
      expect(find.textContaining('Dart Heap 4.00 MB'), findsOneWidget);
      expect(find.textContaining('Native Heap 2.00 MB'), findsOneWidget);
      expect(find.textContaining('冲突 1'), findsOneWidget);
      expect(
        find.textContaining('importFullBackup: 42.00 ms / 42.00 ms / 42.00 ms'),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('diagnostics-copy-json')));
      await tester.pump();
      expect(copied, isNotNull);
      final decoded = jsonDecode(copied!) as Map<String, dynamic>;
      expect(decoded['deviceCapability']['revision'], 7);
      expect(decoded['layoutDecision']['paneMode'], 'single');
      expect(decoded['memory']['breakdown']['pssBytes'], 8 * 1024 * 1024);
      expect(decoded['sync']['conflictCount'], 1);
      expect(find.text('已复制诊断 JSON 报告'), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
