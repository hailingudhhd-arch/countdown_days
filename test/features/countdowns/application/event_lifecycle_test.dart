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
  test(
    'controller lifecycle tracks replacement, addition and deletion',
    () async {
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[_event('a'), _event('b')],
      );
      final controller = CountdownController(repository: repository);
      addTearDown(controller.dispose);

      await controller.initialize();
      var stats = controller.eventLifecycleSnapshot;
      expect(stats.generation, 1);
      expect(stats.liveCount, 2);
      expect(stats.peakLiveCount, 2);
      expect(stats.createdTotal, 2);

      await controller.add(
        title: '新增',
        targetAt: DateTime(2027, 2, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '🎯',
        colorValue: 0xFF000000,
      );
      stats = controller.eventLifecycleSnapshot;
      expect(stats.liveCount, 3);
      expect(stats.createdTotal, 3);
      expect(stats.mutations, 1);

      await controller.delete('a');
      stats = controller.eventLifecycleSnapshot;
      expect(stats.liveCount, 2);
      expect(stats.releasedTotal, 1);
      expect(stats.mutations, 2);
    },
  );

  test(
    'replacement releases previous collection without retaining it',
    () async {
      final repository = MemoryCountdownRepository(
        initialEvents: List<CountdownEvent>.generate(120, (i) => _event('e$i')),
      );
      final controller = CountdownController(repository: repository);
      addTearDown(controller.dispose);

      await controller.initialize();
      expect(controller.eventLifecycleSnapshot.liveCount, 120);
      expect(controller.eventLifecycleSnapshot.peakLiveCount, 120);

      await controller.importEvents(<CountdownEvent>[
        _event('incoming'),
      ], mode: CountdownImportMode.replace);
      final stats = controller.eventLifecycleSnapshot;
      expect(stats.liveCount, 1);
      expect(stats.peakLiveCount, 120);
      expect(stats.releasedTotal, 119);
      expect(stats.lastReason, 'import');
      expect(stats.generation, 2);
    },
  );
}
