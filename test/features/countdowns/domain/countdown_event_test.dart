import 'dart:convert';

import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('CountdownEvent status', () {
    test('describes a future all-day event', () {
      final event = _event(targetAt: DateTime(2026, 5, 20));

      final status = event.statusAt(DateTime(2026, 5, 15, 18));

      expect(status.value, 5);
      expect(status.unit, '天');
      expect(status.prefix, '还有');
      expect(status.target, DateTime(2026, 5, 20));
      expect(status.isPast, isFalse);
      expect(status.isToday, isFalse);
    });

    test('keeps an all-day event current for the whole target day', () {
      final event = _event(targetAt: DateTime(2026, 5, 20));

      final status = event.statusAt(DateTime(2026, 5, 20, 23, 59));

      expect(status.value, 0);
      expect(status.unit, '天');
      expect(status.prefix, '就是今天');
      expect(status.isPast, isFalse);
      expect(status.isToday, isTrue);
    });

    test('turns an expired non-repeating event into a count-up', () {
      final event = _event(targetAt: DateTime(2026, 5, 15));

      final status = event.statusAt(DateTime(2026, 5, 20, 12));

      expect(status.value, 5);
      expect(status.unit, '天');
      expect(status.prefix, '已经');
      expect(status.target, DateTime(2026, 5, 15));
      expect(status.isPast, isTrue);
      expect(status.isToday, isFalse);
    });

    test('uses UTC calendar dates for all-day DST-boundary counting', () {
      final event = _event(targetAt: DateTime(2026, 3, 9, 0, 30));

      final status = event.statusAt(DateTime(2026, 3, 8, 23, 30));

      expect(status.value, 1);
      expect(status.unit, '天');
    });

    test('uses an exact Duration for a timed event', () {
      final event = _event(
        targetAt: DateTime(2026, 3, 9, 0, 30),
        allDay: false,
      );

      final status = event.statusAt(DateTime(2026, 3, 8, 23, 30));

      expect(status.value, 1);
      expect(status.unit, '小时');
      expect(status.prefix, '还有');
      expect(status.isToday, isFalse);
      expect(status.days, 0);
      expect(status.hours, 1);
      expect(status.minutes, 0);
      expect(status.seconds, 0);
    });

    test('decomposes a future timed duration down to seconds', () {
      final now = DateTime(2026, 3, 8, 10, 20, 30);
      final event = _event(
        targetAt: now.add(
          const Duration(days: 1, hours: 2, minutes: 3, seconds: 4),
        ),
        allDay: false,
      );

      final status = event.statusAt(now);

      expect(status.days, 1);
      expect(status.hours, 2);
      expect(status.minutes, 3);
      expect(status.seconds, 4);
      expect(status.isPast, isFalse);
    });

    test('decomposes a timed event one second in the past', () {
      final now = DateTime(2026, 3, 8, 10, 20, 30);
      final event = _event(
        targetAt: now.subtract(const Duration(seconds: 1)),
        allDay: false,
      );

      final status = event.statusAt(now);

      expect(status.value, 1);
      expect(status.unit, '秒');
      expect(status.prefix, '已经');
      expect(status.days, 0);
      expect(status.hours, 0);
      expect(status.minutes, 0);
      expect(status.seconds, 1);
      expect(status.isPast, isTrue);
    });

    test('reports zero clock parts at the exact target instant', () {
      final now = DateTime(2026, 3, 8, 10, 20, 30);
      final event = _event(targetAt: now, allDay: false);

      final status = event.statusAt(now);

      expect(status.value, 0);
      expect(status.unit, '秒');
      expect(status.prefix, '就是现在');
      expect(status.days, 0);
      expect(status.hours, 0);
      expect(status.minutes, 0);
      expect(status.seconds, 0);
      expect(status.isPast, isFalse);
    });

    test('isCompletedAt agrees with statusAt().isPast across repeats', () {
      final instants = <DateTime>[
        DateTime(2026, 5, 14, 23, 59, 59),
        DateTime(2026, 5, 20),
        DateTime(2026, 5, 20, 23, 59, 59),
        DateTime(2026, 5, 21),
      ];
      final events = <CountdownEvent>[
        _event(targetAt: DateTime(2026, 5, 20)),
        _event(targetAt: DateTime(2026, 5, 20), allDay: false),
        _event(
          targetAt: DateTime(2026, 5, 20, 10),
          allDay: false,
          repeatRule: RepeatRule.weekly,
        ),
        _event(targetAt: DateTime(2026, 5, 20), repeatRule: RepeatRule.monthly),
        _event(
          targetAt: DateTime(2026, 5, 20),
          allDay: false,
          repeatRule: RepeatRule.yearly,
        ),
      ];
      for (final event in events) {
        for (final now in instants) {
          expect(
            event.isCompletedAt(now),
            event.statusAt(now).isPast,
            reason: '${event.repeatRule} allDay=${event.allDay} at $now',
          );
        }
      }
    });
  });

  group('CountdownEvent recurrence', () {
    test('does not create an occurrence before the original target', () {
      final event = _event(
        targetAt: DateTime(2026, 6, 10),
        repeatRule: RepeatRule.weekly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2026, 5, 1)),
        DateTime(2026, 6, 10),
      );
    });

    test('advances weekly and keeps today as the effective occurrence', () {
      final event = _event(
        targetAt: DateTime(2026, 1, 1),
        repeatRule: RepeatRule.weekly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 15, 22)),
        DateTime(2026, 1, 15),
      );
      expect(
        event.effectiveTargetAt(DateTime(2026, 1, 16)),
        DateTime(2026, 1, 22),
      );
    });

    test('clamps monthly occurrences to month end without drifting', () {
      final event = _event(
        targetAt: DateTime(2027, 1, 31),
        repeatRule: RepeatRule.monthly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2027, 2, 1)),
        DateTime(2027, 2, 28),
      );
      expect(
        event.effectiveTargetAt(DateTime(2027, 3, 1)),
        DateTime(2027, 3, 31),
      );
    });

    test('clamps a February 29 yearly event in non-leap years', () {
      final event = _event(
        targetAt: DateTime(2024, 2, 29),
        repeatRule: RepeatRule.yearly,
      );

      expect(
        event.effectiveTargetAt(DateTime(2025, 2, 1)),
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
    });
  });

  test('round-trips every field through JSON', () {
    final event = CountdownEvent(
      id: 'birthday-1',
      title: '生日',
      targetAt: DateTime.utc(2028, 2, 29, 8, 30),
      allDay: false,
      repeatRule: RepeatRule.yearly,
      emoji: '🎂',
      colorValue: 0xFFE91E63,
      isPinned: true,
      coverImagePath: r'C:\Users\me\Pictures\birthday.jpg',
      soundPath: r'C:\Users\me\AppData\sounds\birthday.ogg',
      soundName: '暮春（自定义音频）',
      createdAt: DateTime.utc(2026, 8, 21, 5, 30),
    );

    final encoded = jsonEncode(event.toJson());
    final decoded = jsonDecode(encoded) as Map<String, dynamic>;

    expect(CountdownEvent.fromJson(decoded), event);
  });

  test('reads legacy JSON without a cover image', () {
    final decoded = <String, dynamic>{
      'id': 'legacy-1',
      'title': '旧事件',
      'targetAt': '2028-02-29T08:30:00.000Z',
      'allDay': false,
      'repeatRule': 'yearly',
      'emoji': '📅',
      'colorValue': 0xFF6750A4,
      'isPinned': false,
      'createdAt': '2026-08-21T05:30:00.000Z',
    };

    final event = CountdownEvent.fromJson(decoded);

    expect(event.coverImagePath, isNull);
    expect(event.soundPath, isNull);
    expect(event.soundName, isNull);
    expect(CountdownEvent.fromJson(event.toJson()), event);
  });

  test('reads and preserves a custom sound in JSON', () {
    final event = _event(
      targetAt: DateTime(2026, 12, 31),
      soundPath: 'memory://countdown_days/sounds/event.ogg',
      soundName: '暮春（自定义音频）',
    );

    expect(CountdownEvent.fromJson(event.toJson()), event);
    expect(event.toJson()['soundName'], '暮春（自定义音频）');
  });

  test('copyWith changes selected fields and preserves the rest', () {
    final event = _event(
      targetAt: DateTime(2026, 12, 31),
      coverImagePath: '/pictures/original.jpg',
    );

    final updated = event.copyWith(title: '新年', isPinned: true);

    expect(updated.title, '新年');
    expect(updated.isPinned, isTrue);
    expect(updated.id, event.id);
    expect(updated.targetAt, event.targetAt);
    expect(updated.createdAt, event.createdAt);
    expect(updated.coverImagePath, '/pictures/original.jpg');
  });

  test('copyWith can set and explicitly clear a cover image', () {
    final event = _event(targetAt: DateTime(2026, 12, 31));

    final withCover = event.copyWith(coverImagePath: '/pictures/new.jpg');
    final withoutCover = withCover.copyWith(coverImagePath: null);

    expect(withCover.coverImagePath, '/pictures/new.jpg');
    expect(withoutCover.coverImagePath, isNull);
  });

  test('copyWith can set and explicitly clear a sound', () {
    final event = _event(targetAt: DateTime(2026, 12, 31));
    final withSound = event.copyWith(
      soundPath: 'memory://countdown_days/sounds/event.ogg',
      soundName: '本地音频',
    );
    final withoutSound = withSound.copyWith(soundPath: null, soundName: null);

    expect(withSound.soundPath, contains('event.ogg'));
    expect(withSound.soundName, '本地音频');
    expect(withoutSound.soundPath, isNull);
    expect(withoutSound.soundName, isNull);
  });

  test('normalizes imported timezone offsets for timed events', () {
    const targetAt = '2026-12-31T23:30:00+08:00';
    const createdAt = '2026-12-01T08:00:00+08:00';
    const startAt = '2026-12-01T09:00:00+08:00';
    const milestoneAt = '2026-12-30T18:00:00+08:00';
    final event = CountdownEvent.fromImportedJson(<String, dynamic>{
      'id': 'offset-timed',
      'title': '带时区的时间',
      'targetAt': targetAt,
      'allDay': false,
      'repeatRule': 'none',
      'emoji': '⏰',
      'colorValue': 0xFF6750A4,
      'isPinned': false,
      'note': '',
      'createdAt': createdAt,
      'startAt': startAt,
      'milestones': <Object>[
        <String, Object>{'label': '截止', 'targetAt': milestoneAt},
      ],
    });

    final expectedTarget = DateTime.parse(targetAt).toLocal();
    final expectedCreatedAt = DateTime.parse(createdAt).toLocal();
    final expectedStartAt = DateTime.parse(startAt).toLocal();
    final expectedMilestone = DateTime.parse(milestoneAt).toLocal();
    expect(event.targetAt.isUtc, isFalse);
    expect(event.targetAt, expectedTarget);
    expect(event.targetAt.hour, expectedTarget.hour);
    expect(event.createdAt.isUtc, isFalse);
    expect(event.createdAt, expectedCreatedAt);
    expect(event.startAt!.isUtc, isFalse);
    expect(event.startAt, expectedStartAt);
    expect(event.milestones.single.targetAt.isUtc, isFalse);
    expect(event.milestones.single.targetAt, expectedMilestone);
  });

  test('all-day imports keep written calendar dates across offsets', () {
    final event = CountdownEvent.fromImportedJson(<String, dynamic>{
      'id': 'offset-allday',
      'title': '带时区的全天事件',
      'targetAt': '2027-01-01T00:15:00+08:00',
      'allDay': true,
      'repeatRule': 'none',
      'emoji': '📅',
      'colorValue': 0xFF6750A4,
      'isPinned': false,
      'note': '',
      'createdAt': '2026-12-01T08:00:00+08:00',
      'startAt': '2026-12-01T00:00:00+08:00',
      'milestones': <Object>[
        <String, Object>{
          'label': '准备',
          'targetAt': '2026-12-15T00:00:00+08:00',
        },
      ],
    });

    expect(
      (event.targetAt.year, event.targetAt.month, event.targetAt.day),
      (2027, 1, 1),
    );
    expect((event.targetAt.hour, event.targetAt.minute), (0, 15));
    expect(
      (event.startAt!.year, event.startAt!.month, event.startAt!.day),
      (2026, 12, 1),
    );
    expect(
      (
        event.milestones.single.targetAt.year,
        event.milestones.single.targetAt.month,
        event.milestones.single.targetAt.day,
      ),
      (2026, 12, 15),
    );
    expect(event.createdAt.isUtc, isFalse);
  });
}

CountdownEvent _event({
  required DateTime targetAt,
  bool allDay = true,
  RepeatRule repeatRule = RepeatRule.none,
  String? coverImagePath,
  String? soundPath,
  String? soundName,
}) {
  return CountdownEvent(
    id: 'event-1',
    title: '纪念日',
    targetAt: targetAt,
    allDay: allDay,
    repeatRule: repeatRule,
    coverImagePath: coverImagePath,
    soundPath: soundPath,
    soundName: soundName,
    createdAt: DateTime(2026, 1, 1),
  );
}
