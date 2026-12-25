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
