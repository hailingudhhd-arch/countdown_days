import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _CountingBatchPetRepository implements PetRepository {
  _CountingBatchPetRepository({this.failNextSaves = 0});

  int failNextSaves;
  int attemptedSaves = 0;
  int successfulSaves = 0;
  PetCompanion? _stored;

  @override
  Future<PetCompanion?> load() async => _stored;

  @override
  Future<void> save(PetCompanion companion) async {
    attemptedSaves++;
    if (failNextSaves > 0) {
      failNextSaves--;
      throw const FileSystemException('simulated pet save failure');
    }
    _stored = companion;
    successfulSaves++;
  }
}

CountdownEvent _event({
  required String id,
  required String title,
  required DateTime targetAt,
  bool allDay = true,
}) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: targetAt,
    createdAt: DateTime(2026, 1, 1),
    allDay: allDay,
    emoji: '📅',
    colorValue: 0xFF0061A4,
  );
}

void main() {
  testWidgets('730 overdue events settle in one pet save and one summary', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 28, 9);
    final events = <CountdownEvent>[
      for (var index = 0; index < 730; index++)
        _event(
          id: 'past-$index',
          title: '过期倒数日 $index',
          targetAt: now.subtract(Duration(days: 730 - index)),
          allDay: true,
        ),
      for (var index = 0; index < 270; index++)
        _event(
          id: 'future-$index',
          title: '未来倒数日 $index',
          targetAt: DateTime(2027, 1, 1).add(Duration(days: index)),
        ),
    ];
    final pets = _CountingBatchPetRepository();
    final stopwatch = Stopwatch()..start();

    await tester.pumpWidget(
      App(
        now: now,
        repository: MemoryCountdownRepository(initialEvents: events),
        petRepository: pets,
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();
    stopwatch.stop();

    expect(pets.attemptedSaves, 1);
    expect(pets.successfulSaves, 1);
    final stored = await pets.load();
    expect(stored!.completedCountdownIds, hasLength(730));
    expect(stored.completedCountdownIds.toSet(), <String>{
      for (var index = 0; index < 730; index++) 'past-$index',
    });
    expect(stored.coins, 40 + 730 * 50);
    expect(find.text('已发放 730 条倒数日完成奖励，共获得 36500 积分。'), findsOneWidget);
    expect(
      stopwatch.elapsed,
      lessThan(const Duration(seconds: 20)),
      reason: 'batch settlement must not approach the previous 45s stall',
    );
    // An extra refresh tick must not enqueue a second batch.
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(pets.attemptedSaves, 1);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('failed startup reward batch retries cleanly on a later tick', (
    tester,
  ) async {
    final now = DateTime(2026, 12, 28, 9);
    final events = <CountdownEvent>[
      for (var index = 0; index < 3; index++)
        _event(
          id: 'past-$index',
          title: '已完成 $index',
          targetAt: now.subtract(Duration(days: index + 1)),
        ),
      _event(
        id: 'future-live',
        title: '未来实时倒数',
        targetAt: now.add(const Duration(days: 2)),
        allDay: false,
      ),
    ];
    final pets = _CountingBatchPetRepository(failNextSaves: 1);

    await tester.pumpWidget(
      App(
        now: now,
        repository: MemoryCountdownRepository(initialEvents: events),
        petRepository: pets,
      ),
    );
    await tester.pumpAndSettle();

    expect(pets.attemptedSaves, 1);
    expect(pets.successfulSaves, 0);
    expect(
      (await pets.load())?.completedCountdownIds ?? const <String>[],
      isEmpty,
    );
    expect(find.textContaining('完成奖励'), findsNothing);

    // The one-second refresh retries the same batch once (non-all-day event).
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();

    expect(pets.attemptedSaves, 2);
    expect(pets.successfulSaves, 1);
    final stored = await pets.load();
    expect(stored!.completedCountdownIds, const <String>[
      'past-0',
      'past-1',
      'past-2',
    ]);
    expect(stored.coins, 40 + 3 * 50);
    expect(find.text('已发放 3 条倒数日完成奖励，共获得 150 积分。'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
