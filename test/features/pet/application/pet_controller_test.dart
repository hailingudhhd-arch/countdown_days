import 'dart:async';
import 'dart:io';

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

  test(
    'a mutation before initialize loads stored pet before writing',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final stored = PetCompanion.starter(now)
          .copyWith(name: '已保存团子', coins: 100);
      final repository = MemoryPetRepository(initialCompanion: stored);
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );

      await controller.careFor(PetAction.play);

      final saved = await repository.load();
      expect(saved!.name, '已保存团子');
      expect(saved.coins, 97);
      expect(saved.happiness, 92);
      expect(saved.energy, 74);
    },
  );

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

  test('caring for the pet preserves reward and progression fields', () async {
    final now = DateTime(2026, 8, 21, 9);
    final lastCheckIn = DateTime(2026, 8, 20, 8);
    final lastInvite = DateTime(2026, 8, 19, 8);
    final repository = MemoryPetRepository(
      initialCompanion: PetCompanion.starter(now).copyWith(
        coins: 80,
        createdCountdownRewards: 4,
        completedCountdownIds: const ['done-1', 'done-2'],
        inviteRewardCount: 3,
        lastCheckInAt: lastCheckIn,
        lastInviteAt: lastInvite,
      ),
    );
    final controller = PetController(repository: repository, clock: () => now);
    await controller.initialize();

    await controller.careFor(PetAction.play);

    final pet = controller.companion;
    expect(pet.createdCountdownRewards, 4);
    expect(pet.completedCountdownIds, const ['done-1', 'done-2']);
    expect(pet.inviteRewardCount, 3);
    expect(pet.lastCheckInAt, lastCheckIn);
    expect(pet.lastInviteAt, lastInvite);
    final restored = await repository.load();
    expect(restored!.createdCountdownRewards, 4);
    expect(restored.completedCountdownIds, const ['done-1', 'done-2']);
    expect(restored.inviteRewardCount, 3);
  });

  test('failed save keeps the previous pet state and retries safely', () async {
    var now = DateTime(2026, 8, 21, 9);
    final repository = _FlakyPetRepository(failNextSaves: 2);
    final controller = PetController(repository: repository, clock: () => now);
    await controller.initialize();

    final before = controller.companion;
    await expectLater(
      controller.checkIn(),
      throwsA(isA<FileSystemException>()),
    );
    expect(controller.companion.coins, before.coins);
    expect(controller.companion.lastCheckInAt, before.lastCheckInAt);
    expect(await repository.load(), isNull);

    await expectLater(
      controller.rewardForCountdownCompletion('done-1'),
      throwsA(isA<FileSystemException>()),
    );
    expect(controller.companion.completedCountdownIds, isEmpty);
    expect(controller.companion.coins, before.coins);

    expect(await controller.checkIn(), isTrue);
    expect(controller.companion.coins, before.coins + 10);
    expect(controller.companion.lastCheckInAt, now);
  });

  test('load failure blocks writes instead of overwriting the file', () async {
    final repository = _FailingLoadPetRepository();
    final controller = PetController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21, 9),
    );

    await controller.initialize();

    expect(controller.isLoading, isFalse);
    expect(controller.canWrite, isFalse);
    expect(controller.loadError, isNotNull);
    await expectLater(
      controller.checkIn(),
      throwsA(isA<PetStorageUnavailableException>()),
    );
    await expectLater(
      controller.careFor(PetAction.play),
      throwsA(isA<PetStorageUnavailableException>()),
    );
    expect(repository.saveCount, 0);
  });

  test('mutations wait for an in-flight startup load', () async {
    final now = DateTime(2026, 8, 21, 9);
    final loadCompleter = Completer<PetCompanion?>();
    final repository = _ManualLoadPetRepository(loadCompleter.future);
    final controller = PetController(repository: repository, clock: () => now);

    final initialization = controller.initialize();
    final checkIn = controller.checkIn();
    await Future<void>.delayed(Duration.zero);
    expect(repository.saveCount, 0);
    expect(controller.isLoading, isTrue);

    loadCompleter.complete(
      PetCompanion.starter(now).copyWith(coins: 100, name: '旧宠物'),
    );
    await initialization;
    expect(await checkIn, isTrue);
    expect(controller.companion.name, '旧宠物');
    expect(controller.companion.coins, 110);
    expect(repository.saveCount, 1);

    final secondInitialize = controller.initialize();
    final concurrentInitialize = controller.initialize();
    await Future.wait([secondInitialize, concurrentInitialize]);
    expect(controller.companion.coins, 110);
  });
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

class _FlakyPetRepository implements PetRepository {
  _FlakyPetRepository({required this.failNextSaves});

  int failNextSaves;
  PetCompanion? _companion;

  @override
  Future<PetCompanion?> load() async => _companion;

  @override
  Future<void> save(PetCompanion companion) async {
    if (failNextSaves > 0) {
      failNextSaves--;
      throw const FileSystemException('simulated pet save failure');
    }
    _companion = companion;
  }
}

class _FailingLoadPetRepository implements PetRepository {
  int saveCount = 0;

  @override
  Future<PetCompanion?> load() async {
    throw const FormatException('corrupt pet data');
  }

  @override
  Future<void> save(PetCompanion companion) async {
    saveCount++;
  }
}

class _ManualLoadPetRepository implements PetRepository {
  _ManualLoadPetRepository(this._firstLoad);

  final Future<PetCompanion?> _firstLoad;
  bool _firstLoadConsumed = false;
  int saveCount = 0;
  PetCompanion? _saved;

  @override
  Future<PetCompanion?> load() {
    if (!_firstLoadConsumed) {
      _firstLoadConsumed = true;
      return _firstLoad;
    }
    return Future<PetCompanion?>.value(_saved);
  }

  @override
  Future<void> save(PetCompanion companion) async {
    saveCount++;
    _saved = companion;
  }
}
