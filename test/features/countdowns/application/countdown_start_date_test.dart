import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 12, 26, 10);

  test('adds, updates, clears, and duplicates startAt persistently', () async {
    final repository = MemoryCountdownRepository(initialEvents: const []);
    final controller = CountdownController(
      repository: repository,
      clock: () => now,
    );
    await controller.initialize();

    await controller.add(
      title: '项目上线',
      targetAt: DateTime(2027, 1, 15, 9),
      allDay: false,
      repeatRule: RepeatRule.none,
      emoji: '🚀',
      colorValue: 0xFF0061A4,
      startAt: DateTime(2026, 12, 6),
    );
    var saved = await repository.load();
    expect(saved!.single.startAt, DateTime(2026, 12, 6));

    await controller.update(
      saved.single.copyWith(startAt: DateTime(2026, 12, 10)),
    );
    saved = await repository.load();
    expect(saved!.single.startAt, DateTime(2026, 12, 10));

    await controller.duplicate(saved.single.id);
    final original = saved.single;
    final duplicate = controller.events.firstWhere(
      (event) => event.title.contains('副本'),
    );
    expect(duplicate.startAt, DateTime(2026, 12, 10));

    await controller.update(original.copyWith(startAt: null));
    saved = await repository.load();
    expect(saved!.length, 2);
    expect(
      saved.firstWhere((event) => event.id == original.id).startAt,
      isNull,
    );
    expect(
      saved.firstWhere((event) => event.id != original.id).startAt,
      DateTime(2026, 12, 10),
    );
  });
}
