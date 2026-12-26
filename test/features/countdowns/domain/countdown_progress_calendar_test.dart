import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('start date progress', () {
    CountdownEvent buildEvent({
      DateTime? startAt,
      RepeatRule repeatRule = RepeatRule.none,
      DateTime? targetAt,
    }) {
      return CountdownEvent(
        id: 'progress',
        title: '项目上线',
        targetAt: targetAt ?? DateTime(2027, 1, 15, 9),
        createdAt: DateTime(2026, 11, 1),
        allDay: false,
        repeatRule: repeatRule,
        startAt: startAt,
      );
    }

    test('computes and clamps completion between start and target', () {
      final event = buildEvent(startAt: DateTime(2026, 12, 6));

      expect(event.progressAt(DateTime(2026, 12, 5)), 0.0);
      // Start to target spans 40 days 9 hours (969 h); elapsed is 490 h.
      expect(
        event.progressAt(DateTime(2026, 12, 26, 10)),
        closeTo(490 / 969, 1e-9),
      );
      expect(event.progressAt(DateTime(2027, 2, 1)), 1.0);
    });

    test('returns null without a usable one-off start date', () {
      expect(buildEvent().progressAt(DateTime(2026, 12, 26)), isNull);
      expect(
        buildEvent(startAt: DateTime(2026, 12, 6))
            .progressAt(DateTime(2026, 12, 26)),
        isNotNull,
      );
      expect(
        buildEvent(
          startAt: DateTime(2026, 12, 6),
          repeatRule: RepeatRule.yearly,
        ).progressAt(DateTime(2026, 12, 26)),
        isNull,
      );
      expect(
        buildEvent(
          startAt: DateTime(2027, 2, 1),
          targetAt: DateTime(2027, 1, 15),
        ).progressAt(DateTime(2026, 12, 26)),
        isNull,
      );
    });

    test('round-trips startAt in JSON and keeps legacy events readable', () {
      final event = buildEvent(startAt: DateTime(2026, 12, 6));
      final decoded = CountdownEvent.fromJson(event.toJson());
      expect(decoded.startAt, DateTime(2026, 12, 6));
      expect(decoded, event);

      final legacy = Map<String, dynamic>.of(event.toJson())..remove('startAt');
      expect(CountdownEvent.fromJson(legacy).startAt, isNull);
    });

    test('copyWith can set and explicitly clear startAt', () {
      final original = buildEvent();
      final scheduled = original.copyWith(startAt: DateTime(2026, 12, 6));
      expect(scheduled.startAt, DateTime(2026, 12, 6));
      final cleared = scheduled.copyWith(startAt: null);
      expect(cleared.startAt, isNull);
      expect(original.startAt, isNull);
    });
  });

  group('occurrenceOn calendar lookup', () {
    test('matches a single non-repeating event only on its target date', () {
      final event = CountdownEvent(
        id: 'single',
        title: '旅行',
        targetAt: DateTime(2026, 12, 25, 9, 30),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
      );
      final occurrence = event.occurrenceOn(DateTime(2026, 12, 25));
      expect(occurrence, DateTime(2026, 12, 25, 9, 30));
      expect(event.occurrenceOn(DateTime(2026, 12, 24)), isNull);
      expect(event.occurrenceOn(DateTime(2026, 12, 26)), isNull);
    });

    test('matches weekly events on the same weekday on and after target', () {
      final event = CountdownEvent(
        id: 'weekly',
        title: '例会',
        targetAt: DateTime(2026, 12, 3, 9),
        createdAt: DateTime(2026, 12, 1),
        allDay: false,
        repeatRule: RepeatRule.weekly,
      );
      expect(event.occurrenceOn(DateTime(2026, 12, 3)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 12, 10)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 12, 31)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 12, 4)), isNull);
      expect(event.occurrenceOn(DateTime(2026, 11, 26)), isNull);
    });

    test('monthly events clamp to the shorter month end', () {
      final event = CountdownEvent(
        id: 'monthly',
        title: '还款',
        targetAt: DateTime(2026, 1, 31, 8),
        createdAt: DateTime(2026, 1, 1),
        allDay: false,
        repeatRule: RepeatRule.monthly,
      );
      expect(event.occurrenceOn(DateTime(2026, 1, 31)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 2, 28)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 2, 27)), isNull);
      expect(event.occurrenceOn(DateTime(2026, 3, 31)), isNotNull);
      expect(event.occurrenceOn(DateTime(2026, 3, 30)), isNull);
    });

    test('yearly leap-day events clamp to February 28 in non-leap years', () {
      final event = CountdownEvent(
        id: 'leap',
        title: '纪念日',
        targetAt: DateTime(2024, 2, 29),
        createdAt: DateTime(2024, 1, 1),
        allDay: true,
        repeatRule: RepeatRule.yearly,
      );
      expect(event.occurrenceOn(DateTime(2024, 2, 29)), isNotNull);
      expect(event.occurrenceOn(DateTime(2025, 2, 28)), isNotNull);
      expect(event.occurrenceOn(DateTime(2025, 3, 1)), isNull);
      expect(event.occurrenceOn(DateTime(2028, 2, 29)), isNotNull);
      expect(event.occurrenceOn(DateTime(2024, 2, 28)), isNull);
    });
  });
}
