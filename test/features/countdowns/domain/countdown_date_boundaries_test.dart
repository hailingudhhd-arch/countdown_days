import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('leap year and short-month boundaries', () {
    test('counts the extra leap day between February 28 and March 1', () {
      final leapYearEvent = _allDayEvent(DateTime(2024, 3, 1));
      final commonYearEvent = _allDayEvent(DateTime(2023, 3, 1));

      expect(leapYearEvent.statusAt(DateTime(2024, 2, 28, 23)).value, 2);
      expect(commonYearEvent.statusAt(DateTime(2023, 2, 28, 23)).value, 1);
    });

    test('treats February 29 as today only in leap years', () {
      final event = _allDayEvent(DateTime(2024, 2, 29));

      expect(event.statusAt(DateTime(2024, 2, 29, 22)).isToday, isTrue);
      expect(event.statusAt(DateTime(2024, 2, 28, 22)).value, 1);
      expect(event.statusAt(DateTime(2024, 3, 1, 8)).isPast, isTrue);
      expect(event.statusAt(DateTime(2024, 3, 1, 8)).value, 1);
    });

    test('rolls a 31st monthly event through 30-day and 29-day months', () {
      final event = _timedEvent(
        DateTime(2028, 1, 31, 9),
        repeatRule: RepeatRule.monthly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2028, 2, 1)),
        DateTime(2028, 2, 29, 9),
      );
      expect(
        event.effectiveTargetAt(DateTime(2028, 3, 1)),
        DateTime(2028, 3, 31, 9),
      );
      expect(
        event.effectiveTargetAt(DateTime(2028, 4, 1)),
        DateTime(2028, 4, 30, 9),
      );
      expect(
        event.effectiveTargetAt(DateTime(2028, 5, 1)),
        DateTime(2028, 5, 31, 9),
      );
    });

    test('keeps monthly clamping stable after a short month', () {
      final event = _allDayEvent(
        DateTime(2026, 1, 31),
        repeatRule: RepeatRule.monthly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2026, 2, 28)),
        DateTime(2026, 2, 28),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 3, 1)),
        DateTime(2026, 3, 31),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 4, 1)),
        DateTime(2026, 4, 30),
      );
    });

    test(
      'keeps a February 29 yearly event on February 28 in non-leap years',
      () {
        final event = _allDayEvent(
          DateTime(2024, 2, 29),
          repeatRule: RepeatRule.yearly,
        );

        expect(
          event.effectiveTargetAt(DateTime(2025, 2, 27)),
          DateTime(2025, 2, 28),
        );
        expect(
          event.effectiveTargetAt(DateTime(2025, 2, 28, 20)),
          DateTime(2025, 2, 28),
        );
        expect(
          event.effectiveTargetAt(DateTime(2025, 3, 1)),
          DateTime(2026, 2, 28),
        );
        expect(
          event.effectiveTargetAt(DateTime(2028, 2, 1)),
          DateTime(2028, 2, 29),
        );
      },
    );

    test('clamps monthly occurrences to the real end of each month', () {
      final event = _allDayEvent(
        DateTime(2026, 1, 31),
        repeatRule: RepeatRule.monthly,
      );

      expect(event.occurrenceOn(DateTime(2026, 2, 28)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 2, 29)), isNull);
      expect(event.occurrenceOn(DateTime(2026, 4, 30)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 4, 31)), isNull);
    });

    test('treats 2100 as a common year and 2000 as a leap year', () {
      final commonCentury = _allDayEvent(DateTime(2100, 3, 1));
      final leapCentury = _allDayEvent(DateTime(2000, 3, 1));
      final leapDay = _allDayEvent(DateTime(2000, 2, 29));

      expect(commonCentury.statusAt(DateTime(2100, 2, 28, 23)).value, 1);
      expect(leapCentury.statusAt(DateTime(2000, 2, 28, 23)).value, 2);
      expect(leapDay.occurrenceOn(DateTime(2000, 2, 29)), isNotNull);
    });
  });

  group('year rollover and week boundaries', () {
    test('rolls a weekly event across the new year', () {
      final event = _timedEvent(
        DateTime(2025, 12, 30, 9),
        repeatRule: RepeatRule.weekly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 2)),
        DateTime(2026, 1, 6, 9),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 6, 8, 59)),
        DateTime(2026, 1, 6, 9),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 6, 9)),
        DateTime(2026, 1, 6, 9),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 6, 9, 1)),
        DateTime(2026, 1, 13, 9),
      );
    });

    test('rolls a yearly event across the new year', () {
      final event = _allDayEvent(
        DateTime(2025, 12, 31),
        repeatRule: RepeatRule.yearly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 1)),
        DateTime(2026, 12, 31),
      );
      expect(event.occurrenceOn(DateTime(2025, 12, 31)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 12, 31)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 1, 1)), isNull);
    });

    test('handles the 29-30-31 month sequence without drift', () {
      final event = _allDayEvent(
        DateTime(2024, 2, 29),
        repeatRule: RepeatRule.monthly,
      );

      expect(event.occurrenceOn(DateTime(2024, 3, 29)), isNotNull);
      expect(event.occurrenceOn(DateTime(2024, 4, 29)), isNotNull);
      expect(event.occurrenceOn(DateTime(2024, 4, 30)), isNull);
    });

    test('keeps a 31st monthly all-day event clamped across year rollover', () {
      final event = _allDayEvent(
        DateTime(2026, 10, 31),
        repeatRule: RepeatRule.monthly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2026, 11, 1)),
        DateTime(2026, 11, 30),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 12, 1)),
        DateTime(2026, 12, 31),
      );
      expect(
        event.effectiveTargetAt(DateTime(2027, 1, 1)),
        DateTime(2027, 1, 31),
      );
      expect(
        event.effectiveTargetAt(DateTime(2027, 2, 1)),
        DateTime(2027, 2, 28),
      );
    });

    test(
      'recomputes status when the system clock moves backward or forward',
      () {
        final event = _allDayEvent(DateTime(2026, 12, 31));

        final afterTarget = event.statusAt(DateTime(2027, 1, 2, 8));
        final rolledBack = event.statusAt(DateTime(2026, 12, 31, 8));
        final earlier = event.statusAt(DateTime(2026, 12, 30, 23, 59));

        expect(afterTarget.isPast, isTrue);
        expect(rolledBack.isToday, isTrue);
        expect(rolledBack.isPast, isFalse);
        expect(earlier.isPast, isFalse);
        expect(earlier.value, 1);
      },
    );
  });

  group('time zones and day-length boundaries', () {
    test(
      'keeps an all-day calendar count stable across a 23-hour DST date',
      () {
        // 2026-03-08 is the US spring-forward date. All-day counting uses
        // calendar dates rather than elapsed hours, so it remains one day.
        final event = _allDayEvent(DateTime(2026, 3, 9));

        final status = event.statusAt(DateTime(2026, 3, 8, 23, 30));

        expect(status.value, 1);
        expect(status.unit, '天');
        expect(status.isToday, isFalse);
      },
    );

    test(
      'keeps an all-day calendar count stable across a 25-hour DST date',
      () {
        // 2026-11-01 is the US fall-back date. An all-day event must not become
        // two days because of the extra hour.
        final event = _allDayEvent(DateTime(2026, 11, 2));

        final status = event.statusAt(DateTime(2026, 11, 1, 23, 30));

        expect(status.value, 1);
        expect(status.unit, '天');
      },
    );

    test('uses absolute instants for timed events across UTC dates', () {
      final event = _timedEvent(DateTime.utc(2026, 3, 9, 0, 30));

      final status = event.statusAt(DateTime.utc(2026, 3, 8, 23, 30));

      expect(status.value, 1);
      expect(status.unit, '小时');
      expect(status.minutes, 0);
      expect(status.seconds, 0);
    });

    test('counts a timed event across midnight by calendar date', () {
      final event = _timedEvent(DateTime(2026, 12, 31, 23, 59));

      final status = event.statusAt(DateTime(2026, 12, 30, 23, 58));

      expect(status.days, 1);
      expect(status.hours, 0);
      expect(status.minutes, 1);
      expect(status.seconds, 0);
      expect(status.isToday, isFalse);
    });

    test('reports today for a timed event later on the same calendar day', () {
      final event = _timedEvent(DateTime(2026, 12, 31, 23, 59));

      final status = event.statusAt(DateTime(2026, 12, 31, 0, 1));

      expect(status.isToday, isTrue);
      expect(status.value, 23);
      expect(status.unit, '小时');
    });
  });
}

CountdownEvent _allDayEvent(
  DateTime targetAt, {
  RepeatRule repeatRule = RepeatRule.none,
}) {
  return CountdownEvent(
    id: 'boundary-all-day',
    title: '全天事件',
    targetAt: targetAt,
    createdAt: DateTime(2024, 1, 1),
    allDay: true,
    repeatRule: repeatRule,
  );
}

CountdownEvent _timedEvent(
  DateTime targetAt, {
  RepeatRule repeatRule = RepeatRule.none,
}) {
  return CountdownEvent(
    id: 'boundary-timed',
    title: '定时事件',
    targetAt: targetAt,
    createdAt: DateTime(2024, 1, 1),
    allDay: false,
    repeatRule: repeatRule,
  );
}
