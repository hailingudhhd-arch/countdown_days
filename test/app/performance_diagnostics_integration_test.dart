import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

CountdownEvent _event(String id) => CountdownEvent(
  id: id,
  title: '事件 $id',
  targetAt: DateTime(2027, 1, 1),
  allDay: true,
  createdAt: DateTime(2026, 1, 1),
);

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

  test(
    'controller records load, save, import and memory breakdown contract',
    () async {
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[_event('a')],
      );
      final controller = CountdownController(repository: repository);
      addTearDown(controller.dispose);

      await controller.initialize();
      await controller.add(
        title: '新增',
        targetAt: DateTime(2027, 2, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '🎯',
        colorValue: 0xFF000000,
      );
      await controller.importEvents(<CountdownEvent>[
        _event('b'),
      ], mode: CountdownImportMode.merge);

      final snapshot = center.snapshot();
      final operations = snapshot['operations'] as Map<String, dynamic>;
      expect(operations, contains('load'));
      expect(operations, contains('save'));
      expect(operations, contains('importEvents'));
      expect(
        (operations['importEvents'] as Map<String, dynamic>)['count'],
        greaterThanOrEqualTo(1),
      );
      final memory = snapshot['memory'] as Map<String, dynamic>;
      final breakdown = memory['breakdown'] as Map<String, dynamic>;
      expect(breakdown['status'], 'host-rss-only');
      expect(breakdown['rssBytes'], isA<int>());
      expect(breakdown['pssBytes'], isNull);
      expect(breakdown['dartHeapBytes'], isNull);
      expect(breakdown['nativeHeapBytes'], isNull);
      expect('${breakdown['note']}', contains('不能混为同一个数字'));

      // Disabled mode records nothing and does not copy observation maps.
      center.debugDisableForTesting();
      center.recordLayoutObservation(
        capability: const <String, dynamic>{'revision': 99},
        layout: const <String, dynamic>{'paneMode': 'triple'},
      );
      final disabled = center.snapshot();
      expect(disabled['deviceCapability']['available'], isFalse);
    },
  );
}
