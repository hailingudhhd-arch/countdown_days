import 'dart:convert';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('stores notes in JSON while keeping legacy events readable', () {
    final event = CountdownEvent(
      id: 'trip',
      title: '寒假旅行',
      targetAt: DateTime(2027, 1, 15),
      createdAt: DateTime(2026, 12, 26),
      note: '带相机和充电宝',
    );

    final encoded = jsonEncode(event.toJson());
    final decoded = jsonDecode(encoded) as Map<String, dynamic>;
    expect(decoded['note'], '带相机和充电宝');
    expect(CountdownEvent.fromJson(decoded), event);

    final legacy = Map<String, dynamic>.of(decoded)..remove('note');
    expect(CountdownEvent.fromJson(legacy).note, '');
    expect(event.copyWith(note: '新备注').note, '新备注');
    expect(event.copyWith(note: '新备注').title, '寒假旅行');
  });

  test('adds and updates a trimmed note persistently', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 12, 26, 10),
    );
    await controller.initialize();

    await controller.add(
      title: '寒假旅行',
      targetAt: DateTime(2027, 1, 15),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '✈️',
      colorValue: 0xFF8B5000,
      note: '  带相机和充电宝  ',
    );
    expect(controller.events.single.note, '带相机和充电宝');

    await controller.update(
      controller.events.single.copyWith(note: '  改成带礼物  '),
    );
    expect(controller.events.single.note, '改成带礼物');
    expect((await repository.load())!.single.note, '改成带礼物');
  });

  test('duplicates text fields without sharing media or pin state', () async {
    final source = CountdownEvent(
      id: 'trip',
      title: '寒假旅行',
      targetAt: DateTime(2027, 1, 15, 8, 30),
      createdAt: DateTime(2026, 12, 1),
      allDay: false,
      repeatRule: RepeatRule.yearly,
      emoji: '✈️',
      colorValue: 0xFF8B5000,
      isPinned: true,
      note: '带相机',
      coverImagePath: 'memory://countdown_days/covers/trip_cover.png',
      soundPath: 'memory://countdown_days/sounds/trip_sound.ogg',
      soundName: '出发铃声',
    );
    final repository = MemoryCountdownRepository(initialEvents: [source]);
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 12, 26, 10),
    );
    await controller.initialize();

    await controller.duplicate('trip');

    expect(controller.events, hasLength(2));
    final copy = controller.events.firstWhere((event) => event.id != 'trip');
    expect(copy.title, '寒假旅行 副本');
    expect(copy.targetAt, source.targetAt);
    expect(copy.allDay, source.allDay);
    expect(copy.repeatRule, source.repeatRule);
    expect(copy.emoji, source.emoji);
    expect(copy.colorValue, source.colorValue);
    expect(copy.note, '带相机');
    expect(copy.isPinned, isFalse);
    expect(copy.coverImagePath, isNull);
    expect(copy.soundPath, isNull);
    expect(copy.soundName, isNull);
    expect(copy.createdAt, DateTime(2026, 12, 26, 10));
    expect(await repository.load(), controller.events);
  });

  test('duplicate titles stay within the 40-character editor limit', () async {
    final longTitle = List<String>.filled(40, '长').join();
    final repository = MemoryCountdownRepository(
      initialEvents: [
        CountdownEvent(
          id: 'long',
          title: longTitle,
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 12, 1),
        ),
      ],
    );
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 12, 26, 10),
    );
    await controller.initialize();

    await controller.duplicate('long');

    final copy = controller.events.firstWhere((event) => event.id != 'long');
    expect(copy.title.runes.length, 40);
    expect(copy.title.endsWith(' 副本'), isTrue);
    expect(copy.title, '${List<String>.filled(37, '长').join()} 副本');
  });
}
