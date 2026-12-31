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

  test('expires the sorted cache at midnight for a past timed event still marked today', () async {
    var currentTime = DateTime(2026, 12, 28, 10, 1);
    final endedToday = CountdownEvent(
      id: 'ended-today',
      title: '今天已结束',
      targetAt: DateTime(2026, 12, 28, 10),
      createdAt: DateTime(2026, 12, 1),
      allDay: false,
    );
    final future = CountdownEvent(
      id: 'future',
      title: '很久以后',
      targetAt: DateTime(2027, 1, 10, 9),
      createdAt: DateTime(2026, 12, 1),
      allDay: false,
    );
    final controller = CountdownController(
      repository: MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[endedToday, future],
      ),
      clock: () => currentTime,
    );
    await controller.initialize();

    final beforeMidnight = controller.events;
    expect(
      beforeMidnight
          .firstWhere((event) => event.id == 'ended-today')
          .statusAt(currentTime)
          .isToday,
      isTrue,
    );

    currentTime = DateTime(2026, 12, 29, 0, 1);
    final afterMidnight = controller.events;
    expect(identical(beforeMidnight, afterMidnight), isFalse);
    expect(
      afterMidnight
          .firstWhere((event) => event.id == 'ended-today')
          .statusAt(currentTime)
          .isToday,
      isFalse,
    );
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
    'refreshes an all-day order exactly when the calendar day crosses midnight',
    () async {
      var currentTime = DateTime(2026, 12, 29, 23, 59, 59, 999, 999);
      final today = _allDay('today', DateTime(2026, 12, 29));
      final tomorrow = _allDay('tomorrow', DateTime(2026, 12, 30));
      final controller = CountdownController(
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[tomorrow, today],
        ),
        clock: () => currentTime,
      );
      await controller.initialize();

      final beforeMidnight = controller.events;
      expect(beforeMidnight.map((event) => event.id), <String>[
        'today',
        'tomorrow',
      ]);
      expect(identical(beforeMidnight, controller.events), isTrue);

      currentTime = DateTime(2026, 12, 30);
      final afterMidnight = controller.events;
      expect(identical(beforeMidnight, afterMidnight), isFalse);
      expect(afterMidnight.map((event) => event.id), <String>[
        'tomorrow',
        'today',
      ]);
      expect(afterMidnight.last.statusAt(currentTime).isPast, isTrue);
    },
  );

  test(
    'updating a date and deleting an event both invalidate sorted cache',
    () async {
      final currentTime = DateTime(2026, 12, 28, 12);
      final first = CountdownEvent(
        id: 'first',
        title: '较晚事件',
        targetAt: DateTime(2026, 12, 30, 10),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final second = CountdownEvent(
        id: 'second',
        title: '较早事件',
        targetAt: DateTime(2026, 12, 29, 9),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final controller = CountdownController(
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[first, second],
        ),
        clock: () => currentTime,
      );
      await controller.initialize();

      final initialOrder = controller.events;
      expect(initialOrder.map((event) => event.id), <String>[
        'second',
        'first',
      ]);

      await controller.update(
        first.copyWith(targetAt: DateTime(2026, 12, 28, 13)),
      );
      final afterUpdate = controller.events;
      expect(identical(initialOrder, afterUpdate), isFalse);
      expect(afterUpdate.map((event) => event.id), <String>['first', 'second']);

      final cachedBeforeDelete = controller.events;
      await controller.delete('second');
      final afterDelete = controller.events;
      expect(identical(cachedBeforeDelete, afterDelete), isFalse);
      expect(afterDelete.map((event) => event.id), <String>['first']);
    },
  );

  test(
    'repeating event rolls over and rule edits refresh derived status',
    () async {
      var currentTime = DateTime(2026, 12, 28, 9, 55);
      final weekly = CountdownEvent(
        id: 'weekly',
        title: '每周例会',
        targetAt: DateTime(2026, 12, 28, 10),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
        repeatRule: RepeatRule.weekly,
      );
      final other = CountdownEvent(
        id: 'other',
        title: '明天',
        targetAt: DateTime(2026, 12, 29, 9),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final controller = CountdownController(
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[other, weekly],
        ),
        clock: () => currentTime,
      );
      await controller.initialize();

      final beforeOccurrence = controller.events;
      expect(beforeOccurrence.map((event) => event.id), <String>[
        'weekly',
        'other',
      ]);
      final beforeStatus = beforeOccurrence.first.statusAt(currentTime);
      expect(beforeStatus.isPast, isFalse);
      expect(beforeStatus.target, DateTime(2026, 12, 28, 10));

      currentTime = DateTime(2026, 12, 28, 10, 0, 1);
      final afterOccurrence = controller.events;
      expect(identical(beforeOccurrence, afterOccurrence), isFalse);
      expect(afterOccurrence.map((event) => event.id), <String>[
        'other',
        'weekly',
      ]);
      final rolled = afterOccurrence.last.statusAt(currentTime);
      expect(rolled.isPast, isFalse);
      expect(rolled.target, DateTime(2027, 1, 4, 10));
      expect(rolled.prefix, isNot('就是现在'));

      final cachedBeforeRuleChange = controller.events;
      await controller.update(
        weekly.copyWith(
          repeatRule: RepeatRule.none,
          targetAt: DateTime(2026, 12, 28, 10),
        ),
      );
      final afterRuleChange = controller.events;
      expect(identical(cachedBeforeRuleChange, afterRuleChange), isFalse);
      expect(afterRuleChange.last.id, 'weekly');
      expect(afterRuleChange.last.statusAt(currentTime).isPast, isTrue);
    },
  );

  test(
    'switching the clock timezone or UTC flag invalidates the cached order',
    () async {
      var currentTime = DateTime(2026, 12, 30, 23, 30);
      final timed = CountdownEvent(
        id: 'timed',
        title: '时区变化后的定时事件',
        targetAt: DateTime(2026, 12, 31, 1),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final allDay = _allDay('all-day', DateTime(2026, 12, 31));
      final controller = CountdownController(
        repository: MemoryCountdownRepository(
          initialEvents: <CountdownEvent>[allDay, timed],
        ),
        clock: () => currentTime,
      );
      await controller.initialize();

      final localCache = controller.events;
      expect(localCache.map((event) => event.id), <String>['all-day', 'timed']);
      expect(identical(localCache, controller.events), isTrue);

      // Same absolute instant, but the clock now carries UTC's timezone
      // signature. Real device timezone changes alter timeZoneOffset; this
      // deterministic switch exercises the same invalidation branch.
      currentTime = currentTime.toUtc();
      final zoneCache = controller.events;
      expect(identical(localCache, zoneCache), isFalse);
      expect(identical(zoneCache, controller.events), isTrue);
      expect(
        zoneCache.every((event) => event.statusAt(currentTime).isPast == false),
        isTrue,
      );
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
