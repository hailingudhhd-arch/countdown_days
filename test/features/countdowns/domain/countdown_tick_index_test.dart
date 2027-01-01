import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_tick_index.dart';
import 'package:flutter_test/flutter_test.dart';

CountdownEvent _event(
  String id,
  DateTime target, {
  bool allDay = true,
  RepeatRule repeatRule = RepeatRule.none,
  String? soundPath,
}) {
  return CountdownEvent(
    id: id,
    title: id,
    targetAt: target,
    allDay: allDay,
    repeatRule: repeatRule,
    soundPath: soundPath,
    createdAt: DateTime(2025, 1, 1),
  );
}

void main() {
  group('CountdownTickIndex', () {
    test('matches isCompletedAt for timed, all-day and recurring events', () {
      final events = <CountdownEvent>[
        _event('timed-past', DateTime(2026, 5, 1, 12), allDay: false),
        _event('timed-future', DateTime(2026, 5, 1, 13), allDay: false),
        _event('all-day-today', DateTime(2026, 5, 1)),
        _event('all-day-yesterday', DateTime(2026, 4, 30)),
        _event('all-day-tomorrow', DateTime(2026, 5, 2)),
        _event('all-day-utc-flag', DateTime.utc(2026, 5, 1)),
        _event(
          'recurring',
          DateTime(2025, 1, 1),
          allDay: false,
          repeatRule: RepeatRule.yearly,
        ),
      ];
      final index = CountdownTickIndex(events);
      for (final now in <DateTime>[
        DateTime(2026, 5, 1, 11, 59),
        DateTime(2026, 5, 1, 12),
        DateTime(2026, 5, 1, 12, 59),
        DateTime(2026, 5, 1, 23, 59),
        DateTime(2026, 5, 2),
        DateTime(2026, 5, 3),
      ]) {
        final expected = events
            .where((event) => event.isCompletedAt(now))
            .length;
        expect(index.completedCountAt(now), expected, reason: '$now');
      }
    });

    test('treats UTC-flagged all-day events as local calendar dates', () {
      final event = _event('utc-all-day', DateTime.utc(2026, 5, 1));
      final index = CountdownTickIndex(<CountdownEvent>[event]);

      for (final now in <DateTime>[
        DateTime(2026, 5, 1, 0),
        DateTime(2026, 5, 1, 23, 59, 59),
        DateTime(2026, 5, 2, 0),
        DateTime(2026, 5, 2, 0, 30),
      ]) {
        expect(
          index.completedCountAt(now),
          event.isCompletedAt(now) ? 1 : 0,
          reason: '$now',
        );
      }
      expect(index.completedCountAt(DateTime(2026, 5, 1, 23, 59)), 0);
      expect(index.completedCountAt(DateTime(2026, 5, 2, 0, 0, 1)), 1);
    });

    test('collects only sound events and timed flags in one snapshot', () {
      final events = <CountdownEvent>[
        _event('plain', DateTime(2026, 5, 1)),
        _event('sound', DateTime(2026, 5, 1), soundPath: '/tmp/a.wav'),
        _event('timed', DateTime(2026, 5, 1, 8), allDay: false),
      ];
      final index = CountdownTickIndex(events);
      expect(index.soundEvents.map((event) => event.id), <String>['sound']);
      expect(index.hasTimedEvents, isTrue);
      expect(index.canReuseFor(events), isTrue);
      expect(index.canReuseFor(List<CountdownEvent>.of(events)), isFalse);

      final allDay = CountdownTickIndex(
        events.where((event) => event.allDay).toList(growable: false),
      );
      expect(allDay.hasTimedEvents, isFalse);
      expect(allDay.soundEvents, hasLength(1));
    });

    test('tracks unrewarded completed prefix and settles it incrementally', () {
      final events = <CountdownEvent>[
        _event('done-1', DateTime(2026, 1, 1)),
        _event('done-2', DateTime(2026, 2, 1)),
        _event('open', DateTime(2026, 12, 31)),
      ];
      final index = CountdownTickIndex(events);
      final now = DateTime(2026, 5, 1);

      expect(
        index.hasUnprocessedCompleted(now: now, completedIds: const <String>[]),
        isTrue,
      );
      expect(
        index.hasUnprocessedCompleted(
          now: now,
          completedIds: const <String>['done-1'],
        ),
        isTrue,
      );
      expect(
        index.hasUnprocessedCompleted(
          now: now,
          completedIds: const <String>['done-1', 'done-2'],
        ),
        isFalse,
      );
      // Steady state is answered by the cached prefix cursor without requiring
      // a rebuilt ID set on every tick.
      expect(
        index.hasUnprocessedCompleted(
          now: now,
          completedIds: const <String>['done-1', 'done-2'],
        ),
        isFalse,
      );
      // A queued/in-flight reward is excluded and leaves the cursor unsettled.
      expect(
        index.hasUnprocessedCompleted(
          now: now,
          completedIds: const <String>['done-1'],
          excludedIds: const <String>{'done-2'},
        ),
        isFalse,
      );
      expect(
        index.hasUnprocessedCompleted(now: now, completedIds: const <String>[]),
        isTrue,
      );
    });

    test(
      'rescans when the completed ledger is replaced by another same-size list',
      () {
        final events = <CountdownEvent>[
          _event('done-1', DateTime(2026, 1, 1)),
          _event('done-2', DateTime(2026, 2, 1)),
        ];
        final index = CountdownTickIndex(events);
        final now = DateTime(2026, 5, 1);
        final original = <String>['done-1', 'done-2'];

        expect(
          index.hasUnprocessedCompleted(now: now, completedIds: original),
          isFalse,
        );
        // A restore/import/sync can swap the ledger for a new list with the
        // same length that no longer records every completed event. The
        // cached cursor must not mask the missing id.
        final replaced = <String>['done-1', 'other'];
        expect(
          index.hasUnprocessedCompleted(now: now, completedIds: replaced),
          isTrue,
        );
        // The replaced ledger stays pending until it includes done-2.
        expect(
          index.hasUnprocessedCompleted(now: now, completedIds: replaced),
          isTrue,
        );
      },
    );

    test('handles a large 50k event list with fast binary search lookups', () {
      final base = DateTime(2020, 1, 1);
      final events = List<CountdownEvent>.generate(
        50000,
        (i) => _event(
          'e$i',
          base.add(Duration(hours: i)),
          allDay: i.isEven,
          soundPath: i % 5000 == 0 ? '/tmp/sound.wav' : null,
        ),
        growable: false,
      );
      final index = CountdownTickIndex(events);
      expect(index.soundEvents, hasLength(10));
      expect(index.hasTimedEvents, isTrue);
      final now = DateTime(2022, 1, 1);
      final completed = index.completedCountAt(now);
      expect(
        completed,
        events.where((event) => event.isCompletedAt(now)).length,
      );

      final ids = events
          .where((event) => event.isCompletedAt(now))
          .map((event) => event.id)
          .toList(growable: false);
      expect(
        index.hasUnprocessedCompleted(now: now, completedIds: ids),
        isFalse,
      );
      expect(
        index.hasUnprocessedCompleted(now: now, completedIds: const <String>[]),
        isTrue,
      );
    });
  });
}
