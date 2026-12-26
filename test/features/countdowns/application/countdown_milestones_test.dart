import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persists milestones on add and copies them on duplicate', () async {
    final repository = MemoryCountdownRepository(
      initialEvents: const <CountdownEvent>[],
    );
    final controller = CountdownController(
      repository: repository,
      clock: () => DateTime(2026, 12, 26, 10),
    );
    addTearDown(controller.dispose);
    await controller.initialize();

    final milestones = <CountdownMilestone>[
      CountdownMilestone(label: '基础复习', targetAt: DateTime(2027, 1, 2)),
      CountdownMilestone(label: '模拟冲刺', targetAt: DateTime(2027, 1, 13)),
    ];
    await controller.add(
      title: '期末考试',
      targetAt: DateTime(2027, 1, 25),
      allDay: true,
      repeatRule: RepeatRule.none,
      emoji: '📝',
      colorValue: 0xFF0061A4,
      startAt: DateTime(2026, 12, 26),
      milestones: milestones,
    );

    final saved = (await repository.load())!.single;
    expect(saved.milestones, milestones);
    expect(saved.startAt, DateTime(2026, 12, 26));

    await controller.duplicate(saved.id);
    final duplicated = (await repository.load())!;
    expect(duplicated, hasLength(2));
    final copy = duplicated.singleWhere((event) => event.id != saved.id);
    expect(copy.milestones, milestones);
    expect(copy.startAt, saved.startAt);
  });
}
