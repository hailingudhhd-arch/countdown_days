import 'dart:async';
import 'dart:convert';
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

  test(
    'can reload after an initial load failure without losing data',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _RetryableLoadPetRepository(
        stored: PetCompanion.starter(now).copyWith(name: '恢复宠物', coins: 50),
      );
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );

      await controller.initialize();
      expect(controller.canWrite, isFalse);
      expect(controller.loadError, isNotNull);
      expect(repository.saveCount, 0);

      repository.failLoad = false;
      await controller.initialize();

      expect(controller.canWrite, isTrue);
      expect(controller.loadError, isNull);
      expect(controller.companion.name, '恢复宠物');
      expect(await controller.checkIn(), isTrue);
      expect(controller.companion.coins, 60);
      expect((await repository.load())!.name, '恢复宠物');
      expect(repository.saveCount, 1);
    },
  );

  test(
    'overlapping care actions persist in order without lost updates',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _DelayedSavePetRepository();
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();

      await Future.wait<void>([
        controller.careFor(PetAction.play),
        controller.careFor(PetAction.feed),
      ]);

      expect(repository.savedSnapshots, hasLength(2));
      expect(repository.savedSnapshots[0].lastAction, PetAction.play);
      expect(repository.savedSnapshots[0].happiness, 92);
      expect(repository.savedSnapshots[1].lastAction, PetAction.feed);
      expect(repository.savedSnapshots[1].happiness, 98);
      expect(repository.savedSnapshots[1].energy, 92);
      expect(repository.savedSnapshots[1].coins, 29);
      final stored = await repository.load();
      expect(stored!.happiness, 98);
      expect(stored.energy, 92);
      expect(stored.coins, 29);
    },
  );

  test(
    'a save already in flight still commits when the page disposes',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _GatedSavePetRepository();
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();

      final care = controller.careFor(PetAction.play);
      await repository.firstSaveStarted.future;
      controller.dispose();
      repository.firstSaveGate.complete();
      await care;

      final stored = await repository.load();
      expect(stored, isNotNull);
      expect(stored!.happiness, 92);
      expect(stored.energy, 74);
      expect(stored.coins, 37);
    },
  );

  for (final eventCount in const <int>[100, 1000, 10000]) {
    test('settles $eventCount completion rewards in one idempotent write', () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _BatchPetRepository();
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();

      final ids = <String>[
        for (var index = 0; index < eventCount; index++) 'done-$index',
      ];
      final result = await controller.rewardForCountdownCompletions(ids);

      expect(result.awardedEventIds, ids);
      expect(result.coinsAwarded, eventCount * 50);
      expect(controller.companion.coins, 40 + eventCount * 50);
      expect(controller.companion.completedCountdownIds, ids);
      expect(repository.attemptedSaves, 1);
      expect(repository.successfulSaves, 1);

      // Replaying the same batch (same process) must not write or award twice.
      final replay = await controller.rewardForCountdownCompletions(ids);
      expect(replay.awardedAny, isFalse);
      expect(repository.attemptedSaves, 1);

      // A restart loads the same ledger from JSON and still skips the batch.
      final decoded = PetCompanion.fromJson(
        jsonDecode(jsonEncode(controller.companion.toJson()))
            as Map<String, dynamic>,
      );
      expect(decoded.completedCountdownIds, ids);
      final restarted = PetController(repository: repository, clock: () => now);
      await restarted.initialize();
      expect(restarted.companion.completedCountdownIds, ids);
      final afterRestart = await restarted.rewardForCountdownCompletions(ids);
      expect(afterRestart.awardedAny, isFalse);
      expect(repository.attemptedSaves, 1);
      expect(repository.successfulSaves, 1);
    });
  }

  test(
    'partial ledger and duplicate IDs award only missing events in order',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _BatchPetRepository(
        initialCompanion: PetCompanion.starter(now).copyWith(
          coins: 80,
          completedCountdownIds: const <String>['already-done'],
        ),
      );
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();

      final result = await controller.rewardForCountdownCompletions(
        const <String>[
          'already-done',
          'new-1',
          'new-1',
          '',
          'new-2',
          'already-done',
        ],
      );

      expect(result.awardedEventIds, const <String>['new-1', 'new-2']);
      expect(result.coinsAwarded, 100);
      expect(controller.companion.coins, 180);
      expect(controller.companion.completedCountdownIds, const <String>[
        'already-done',
        'new-1',
        'new-2',
      ]);
      expect(repository.attemptedSaves, 1);
      expect(repository.successfulSaves, 1);
      expect(repository.lastCommitted!.coins, 180);
      expect(repository.lastCommitted!.completedCountdownIds, hasLength(3));
    },
  );

  test(
    'failed batch save commits no partial reward and retries cleanly',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _BatchPetRepository(
        initialCompanion: PetCompanion.starter(now).copyWith(
          coins: 40,
          completedCountdownIds: const <String>['old-done'],
        ),
        failNextSaves: 1,
      );
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();
      final before = controller.companion;
      final ids = <String>[
        for (var index = 0; index < 100; index++) 'batch-$index',
      ];

      await expectLater(
        controller.rewardForCountdownCompletions(ids),
        throwsA(isA<FileSystemException>()),
      );

      expect(controller.companion.coins, before.coins);
      expect(
        controller.companion.completedCountdownIds,
        before.completedCountdownIds,
      );
      expect(repository.attemptedSaves, 1);
      expect(repository.successfulSaves, 0);
      expect(repository.lastCommitted, isNull);

      final retry = await controller.rewardForCountdownCompletions(ids);
      expect(retry.awardedEventIds, ids);
      expect(retry.coinsAwarded, 5000);
      expect(controller.companion.coins, 5040);
      expect(controller.companion.completedCountdownIds, hasLength(101));
      expect(repository.attemptedSaves, 2);
      expect(repository.successfulSaves, 1);
      expect(repository.lastCommitted!.completedCountdownIds, hasLength(101));
    },
  );

  test(
    'repeated startup trigger while a batch save is in flight awards only once',
    () async {
      final now = DateTime(2026, 8, 21, 9);
      final repository = _BatchPetRepository(gateNextSave: true);
      final controller = PetController(
        repository: repository,
        clock: () => now,
      );
      await controller.initialize();
      final ids = <String>[
        for (var index = 0; index < 600; index++) 'event-$index',
      ];

      final first = controller.rewardForCountdownCompletions(ids);
      await repository.saveStarted.future;
      final second = controller.rewardForCountdownCompletions(ids);
      final reinitialize = controller.initialize();
      repository.saveGate.complete();
      final results = await Future.wait<PetCompletionRewardResult>([
        first,
        second,
      ]);
      await reinitialize;

      expect(results.where((result) => result.awardedAny), hasLength(1));
      expect(controller.companion.coins, 40 + 600 * 50);
      expect(controller.companion.completedCountdownIds, ids);
      expect(repository.successfulSaves, 1);
      expect(repository.attemptedSaves, 1);
    },
  );

  test('exclusive restore drains prior writes and queues later mutations on restored state', () async {
    final now = DateTime(2026, 8, 21, 9);
    final repository = MemoryPetRepository(
      initialCompanion: PetCompanion.starter(now).copyWith(coins: 100),
    );
    final controller = PetController(repository: repository, clock: () => now);
    await controller.initialize();

    // A mutation requested before the restore gate starts must complete on
    // the pre-restore snapshot before the gate returns.
    final preRestore = controller.careFor(PetAction.play);
    final restoreStart = controller.beginExclusiveRestore();
    await restoreStart;
    expect(controller.companion.coins, 97);

    // Simulate the backup restore replacing the persisted pet payload.
    await repository.save(
      PetCompanion.starter(now)
          .copyWith(coins: 500, happiness: 100, energy: 100, lastCaredAt: now),
    );

    // A mutation requested during the restore must wait for the restored
    // companion instead of overwriting it from its stale local snapshot.
    final queuedDuringRestore = controller.careFor(PetAction.play);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(controller.companion.coins, 97);

    await controller.resumeAfterRestore();
    await queuedDuringRestore;
    expect(controller.companion.coins, 497);
    expect((await repository.load())!.coins, 497);
    await preRestore;

    // The gate is released and normal mutations continue to work.
    await controller.careFor(PetAction.play);
    expect(controller.companion.coins, 494);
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

class _RetryableLoadPetRepository implements PetRepository {
  _RetryableLoadPetRepository({required this.stored});

  final PetCompanion stored;
  bool failLoad = true;
  int saveCount = 0;
  PetCompanion? _saved;

  @override
  Future<PetCompanion?> load() async {
    if (failLoad) {
      throw const FileSystemException('temporary pet read failure');
    }
    return _saved ?? stored;
  }

  @override
  Future<void> save(PetCompanion companion) async {
    saveCount++;
    _saved = companion;
  }
}

class _DelayedSavePetRepository implements PetRepository {
  final List<PetCompanion> savedSnapshots = <PetCompanion>[];
  PetCompanion? _stored;

  @override
  Future<PetCompanion?> load() async => _stored;

  @override
  Future<void> save(PetCompanion companion) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    _stored = companion;
    savedSnapshots.add(companion);
  }
}

class _GatedSavePetRepository implements PetRepository {
  final Completer<void> firstSaveStarted = Completer<void>();
  final Completer<void> firstSaveGate = Completer<void>();
  bool _firstSave = true;
  PetCompanion? _stored;

  @override
  Future<PetCompanion?> load() async => _stored;

  @override
  Future<void> save(PetCompanion companion) async {
    if (_firstSave) {
      _firstSave = false;
      firstSaveStarted.complete();
      await firstSaveGate.future;
    }
    _stored = companion;
  }
}

class _BatchPetRepository implements PetRepository {
  _BatchPetRepository({
    PetCompanion? initialCompanion,
    this.failNextSaves = 0,
    this.gateNextSave = false,
  }) : _committed = initialCompanion;

  PetCompanion? _committed;
  PetCompanion? lastCommitted;
  int failNextSaves;
  bool gateNextSave;
  int attemptedSaves = 0;
  int successfulSaves = 0;
  final Completer<void> saveStarted = Completer<void>();
  final Completer<void> saveGate = Completer<void>();

  @override
  Future<PetCompanion?> load() async => _committed;

  @override
  Future<void> save(PetCompanion companion) async {
    attemptedSaves++;
    if (gateNextSave) {
      gateNextSave = false;
      if (!saveStarted.isCompleted) {
        saveStarted.complete();
      }
      await saveGate.future;
    }
    if (failNextSaves > 0) {
      failNextSaves--;
      throw const FileSystemException('simulated batch save failure');
    }
    _committed = companion;
    lastCommitted = companion;
    successfulSaves++;
  }
}
