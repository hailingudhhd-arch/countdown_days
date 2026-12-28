import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('caches sorted events within a status window and invalidates on boundary, mutation, and clock rollback', () async {
    var currentTime = DateTime(2026, 12, 28, 8);
    final pinned = _allDay('pinned', DateTime(2026, 12, 31), isPinned: true);
    final late = _allDay('late', DateTime(2026, 12, 30));
    final soon = _allDay('soon', DateTime(2026, 12, 29));
    final timed = CountdownEvent(
      id: 'timed',
      title: '定时',
      targetAt: DateTime(2026, 12, 28, 10),
      createdAt: DateTime(2026, 12, 1),
      allDay: false,
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[late, soon, pinned, timed],
      ),
      clock: () => currentTime,
    );
    await controller.initialize();

    final first = controller.events;
    expect(first.map((event) => event.id), <String>[
      'pinned',
      'timed',
      'soon',
      'late',
    ]);
    expect(identical(first, controller.events), isTrue);

    // Crossing the timed target invalidates the cache and moves it to past.
    currentTime = DateTime(2026, 12, 28, 10, 1);
    final afterTimedTarget = controller.events;
    expect(identical(first, afterTimedTarget), isFalse);
    expect(afterTimedTarget.map((event) => event.id), <String>[
      'pinned',
      'soon',
      'late',
      'timed',
    ]);
    expect(identical(afterTimedTarget, controller.events), isTrue);

    // Crossing the all-day end-of-day boundary moves `soon` behind `late`.
    currentTime = DateTime(2026, 12, 30, 0, 1);
    expect(controller.events.map((event) => event.id), <String>[
      'pinned',
      'late',
      'soon',
      'timed',
    ]);

    // Simulated system clock moving backwards must not leave a stale order.
    currentTime = DateTime(2026, 12, 28, 8);
    expect(controller.events.map((event) => event.id), <String>[
      'pinned',
      'timed',
      'soon',
      'late',
    ]);

    currentTime = DateTime(2026, 12, 28, 8);
    final cachedBeforeMutation = controller.events;
    await controller.togglePinned('late');
    final afterMutation = controller.events;
    expect(identical(cachedBeforeMutation, afterMutation), isFalse);
    expect(afterMutation.map((event) => event.id), <String>[
      'late',
      'pinned',
      'timed',
      'soon',
    ]);
  });

  test(
    'expires the cache after observing a timed event at its exact target',
    () async {
      var currentTime = DateTime(2026, 12, 28, 10);
      final target = CountdownEvent(
        id: 'target',
        title: '此刻到期',
        targetAt: currentTime,
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final future = CountdownEvent(
        id: 'future',
        title: '稍后',
        targetAt: DateTime(2026, 12, 28, 11),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final past = CountdownEvent(
        id: 'past',
        title: '已结束',
        targetAt: DateTime(2026, 12, 28, 9),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final controller = CountdownController(
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[past, future, target],
        ),
        clock: () => currentTime,
      );
      await controller.initialize();

      expect(controller.events.map((event) => event.id), <String>[
        'target',
        'future',
        'past',
      ]);

      currentTime = currentTime.add(const Duration(seconds: 1));
      expect(controller.events.map((event) => event.id), <String>[
        'future',
        'target',
        'past',
      ]);
    },
  );

  test(
    'sorts 2000 events with warm-cache reuse under a generous budget',
    () async {
      final base = DateTime(2026, 12, 28, 8);
      final events = <CountdownEvent>[
        for (var index = 0; index < 2000; index++)
          CountdownEvent(
            id: 'bulk-$index',
            title: '事件 $index',
            targetAt: base.add(Duration(hours: index - 1000)),
            createdAt: DateTime(2025, 1, 1).add(Duration(minutes: index)),
            allDay: index % 3 == 0,
            repeatRule: index % 11 == 0 ? RepeatRule.yearly : RepeatRule.none,
            isPinned: index % 50 == 0,
          ),
      ];
      final controller = CountdownController(
        repository: MemoryCountdownRepository(initialEvents: events),
        clock: () => base,
      );
      await controller.initialize();

      final coldWatch = Stopwatch()..start();
      final cold = controller.events;
      coldWatch.stop();
      final warmWatch = Stopwatch()..start();
      final warm = controller.events;
      warmWatch.stop();

      expect(cold, hasLength(2000));
      expect(identical(cold, warm), isTrue);
      // Generous regression guards: actual runs are a few milliseconds; these
      // only catch accidental O(n^2) status recomputation or cache removal.
      expect(coldWatch.elapsedMilliseconds, lessThan(2000));
      expect(warmWatch.elapsedMicroseconds, lessThan(100000));
      // ignore: avoid_print
      print(
        'PERF sort_2000 cold_ms=${coldWatch.elapsedMilliseconds} '
        'warm_us=${warmWatch.elapsedMicroseconds}',
      );
    },
  );
}

CountdownEvent _allDay(String id, DateTime target, {bool isPinned = false}) {
  return CountdownEvent(
    id: id,
    title: id,
    targetAt: target,
    createdAt: DateTime(2026, 12, 1),
    allDay: true,
    isPinned: isPinned,
  );
}
