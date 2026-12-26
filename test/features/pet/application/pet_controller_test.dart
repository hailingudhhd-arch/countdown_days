import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('cares for, levels, renames, and persists the pet companion', () async {
    var now = DateTime(2026, 8, 21, 9);
    final repository = MemoryPetRepository();
    final controller = PetController(repository: repository, clock: () => now);

    await controller.initialize();
    expect(controller.companion.name, '团子');
    expect(controller.companion.level, 1);

    await controller.careFor(PetAction.play);
    expect(controller.companion.lastAction, PetAction.play);
    expect(controller.companion.happiness, 92);
    expect(controller.companion.energy, 74);

    await controller.rename('  小月亮  ');
    expect(controller.companion.name, '小月亮');

    now = now.add(const Duration(minutes: 90));
    expect(controller.companion.happiness, 90);
    expect(controller.companion.energy, 70);

    final reloaded = PetController(repository: repository, clock: () => now);
    await reloaded.initialize();
    expect(reloaded.companion.name, '小月亮');
    expect(reloaded.companion.lastAction, PetAction.play);
  });

  test('uses bounded rewards and prevents unlimited feeding', () async {
    var now = DateTime(2026, 8, 21, 9);
    final repository = MemoryPetRepository(
      initialCompanion: PetCompanion.starter(now).copyWith(coins: 0),
    );
    final controller = PetController(repository: repository, clock: () => now);
    await controller.initialize();

    expect(await controller.checkIn(), isTrue);
    expect(controller.companion.coins, 10);
    expect(await controller.checkIn(), isFalse);

    await controller.careFor(PetAction.feed);
    expect(controller.companion.coins, 2);
    await expectLater(
      controller.careFor(PetAction.feed),
      throwsA(isA<PetInsufficientCoinsException>()),
    );

    now = now.add(const Duration(days: 1));
    expect(await controller.claimInviteReward(), isTrue);
    expect(controller.companion.coins, 32);
    expect(await controller.claimInviteReward(), isFalse);

    expect(await controller.rewardForCountdownCreated(), isTrue);
    expect(controller.companion.coins, 44);
    expect(await controller.rewardForCountdownCompletion('done-1'), isTrue);
    expect(controller.companion.coins, 94);
    expect(await controller.rewardForCountdownCompletion('done-1'), isFalse);
  });

  test(
    'replayed rewards and duplicate check-ins skip storage writes',
    () async {
      var now = DateTime(2026, 8, 21, 9);
      final repository = _CountingPetRepository();
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();

      expect(await controller.rewardForCountdownCompletion('done-1'), isTrue);
      final savesAfterReward = repository.saveCount;
      expect(savesAfterReward, 1);
      expect(await controller.rewardForCountdownCompletion('done-1'), isFalse);
      expect(repository.saveCount, savesAfterReward);

      expect(await controller.checkIn(), isTrue);
      final savesAfterCheckIn = repository.saveCount;
      expect(await controller.checkIn(), isFalse);
      expect(repository.saveCount, savesAfterCheckIn);
    },
  );
}

class _CountingPetRepository implements PetRepository {
  PetCompanion? _companion;
  int saveCount = 0;

  @override
  Future<PetCompanion?> load() async => _companion;

  @override
  Future<void> save(PetCompanion companion) async {
    saveCount++;
    _companion = companion;
  }
}
