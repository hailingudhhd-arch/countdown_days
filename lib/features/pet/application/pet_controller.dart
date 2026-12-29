import 'dart:async';

import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter/foundation.dart';

typedef PetClock = DateTime Function();

class PetController extends ChangeNotifier {
  PetController({required this.repository, PetClock? clock})
    : _clock = clock ?? DateTime.now,
      _companion = PetCompanion.starter((clock ?? DateTime.now)());

  final PetRepository repository;
  final PetClock _clock;
  Future<void> _writeQueue = Future<void>.value();
  Future<void>? _initialization;
  Completer<void>? _restoreGate;
  bool _isLoading = true;
  bool _isDisposed = false;
  String? _loadError;
  PetCompanion _companion;

  bool get isLoading => _isLoading;
  bool get canWrite => !_isLoading && _loadError == null;
  String? get loadError => _loadError;
  PetCompanion get companion => _companion.withTimeDecay(_clock());

  String get statusMessage {
    final pet = companion;
    if (pet.energy < 30) {
      return '有点困，想安静休息一下。';
    }
    if (pet.happiness < 35) {
      return '想和你一起玩一会儿。';
    }
    return switch (pet.lastAction) {
      PetAction.feed => '吃得很满足，陪你继续等待。',
      PetAction.play => '开心地围着你的倒数日转圈。',
      PetAction.rest => '精神饱满，准备好迎接重要时刻。',
      null => '今天也会陪你等待重要时刻。',
    };
  }

  bool canAfford(PetAction action) => companion.coins >= action.coinCost;

  bool get canCheckIn => !_sameDay(companion.lastCheckInAt, _clock());

  bool get canClaimInvite =>
      companion.inviteRewardCount < PetCompanion.maximumInviteRewards &&
      !_sameDay(companion.lastInviteAt, _clock());

  Future<void> initialize() async {
    final pending = _initialization;
    if (pending != null) {
      await pending;
      return;
    }

    final completer = Completer<void>();
    _initialization = completer.future;
    _isLoading = true;
    _loadError = null;
    _notifySafely();
    try {
      _companion = await repository.load() ?? PetCompanion.starter(_clock());
    } on Object {
      // Do not replace a damaged or unreadable file with a fresh starter pet.
      // Mutations stay blocked until a later load succeeds so the original
      // bytes remain available for recovery.
      _loadError = '宠物数据读取失败，已暂停保存以保护原文件。';
    } finally {
      _isLoading = false;
      _initialization = null;
      _notifySafely();
      completer.complete();
    }
  }

  Future<void> careFor(PetAction action) {
    if (!canAfford(action)) {
      return Future<void>.error(const PetInsufficientCoinsException());
    }
    return _mutate((pet) {
      if (pet.coins < action.coinCost) {
        throw const PetInsufficientCoinsException();
      }
      return pet.caredFor(action, _clock());
    });
  }

  Future<bool> checkIn() async {
    var awarded = false;
    await _mutate((pet) {
      final now = _clock();
      if (_sameDay(pet.lastCheckInAt, now)) {
        return pet;
      }
      awarded = true;
      return pet.copyWith(coins: pet.coins + 10, lastCheckInAt: now);
    });
    return awarded;
  }

  Future<bool> claimInviteReward() async {
    var awarded = false;
    await _mutate((pet) {
      final now = _clock();
      if (pet.inviteRewardCount >= PetCompanion.maximumInviteRewards ||
          _sameDay(pet.lastInviteAt, now)) {
        return pet;
      }
      awarded = true;
      return pet.copyWith(
        coins: pet.coins + 30,
        lastInviteAt: now,
        inviteRewardCount: pet.inviteRewardCount + 1,
      );
    });
    return awarded;
  }

  Future<bool> rewardForCountdownCreated() async {
    var awarded = false;
    await _mutate((pet) {
      awarded = true;
      return pet.copyWith(
        coins: pet.coins + 12,
        createdCountdownRewards: pet.createdCountdownRewards + 1,
      );
    });
    return awarded;
  }

  Future<bool> rewardForCountdownCompletion(String eventId) async {
    final result = await rewardForCountdownCompletions(<String>[eventId]);
    return result.awardedEventIds.isNotEmpty;
  }

  /// Awards all not-yet-rewarded completion IDs in one persisted transaction.
  ///
  /// Ordering follows the first appearance in [eventIds], duplicates within
  /// the batch are ignored, and the entire ledger + coin update is written by
  /// a single repository save. If the save fails, no ID or coin is committed
  /// in memory or on disk, so retrying the same batch is safe.
  Future<PetCompletionRewardResult> rewardForCountdownCompletions(
    Iterable<String> eventIds,
  ) async {
    final orderedIds = <String>[];
    final seenInBatch = <String>{};
    for (final eventId in eventIds) {
      if (eventId.isNotEmpty && seenInBatch.add(eventId)) {
        orderedIds.add(eventId);
      }
    }
    if (orderedIds.isEmpty) {
      return PetCompletionRewardResult.empty;
    }

    var result = PetCompletionRewardResult.empty;
    await _mutate((pet) {
      final completed = pet.completedCountdownIds.toSet();
      final newlyAwarded = <String>[];
      for (final eventId in orderedIds) {
        if (completed.add(eventId)) {
          newlyAwarded.add(eventId);
        }
      }
      if (newlyAwarded.isEmpty) {
        return pet;
      }
      final nextCoins = (pet.coins + newlyAwarded.length * 50)
          .clamp(0, 999999)
          .toInt();
      result = PetCompletionRewardResult(
        awardedEventIds: List<String>.unmodifiable(newlyAwarded),
        coinsAwarded: nextCoins - pet.coins,
      );
      return pet.copyWith(
        coins: nextCoins,
        completedCountdownIds: <String>[
          ...pet.completedCountdownIds,
          ...newlyAwarded,
        ],
      );
    });
    return result;
  }

  Future<void> rename(String name) {
    return _mutate((pet) => pet.copyWith(name: name));
  }

  /// Pauses new pet mutations and waits for already queued saves to settle
  /// before an external full-restore transaction replaces the pet file.
  Future<void> beginExclusiveRestore() async {
    if (_restoreGate != null) {
      throw StateError('Pet restore lock is already held.');
    }
    final gate = Completer<void>();
    _restoreGate = gate;
    final pending = _writeQueue;
    try {
      await pending;
    } on Object {
      // Previous mutation failures have already been reported to callers.
    }
    final initialization = _initialization;
    if (initialization != null) {
      try {
        await initialization;
      } on Object {
        // Initialization errors are captured in _loadError.
      }
    }
  }

  /// Reloads pet state from the restored repository and releases the gate.
  /// Mutations queued during the restore wait on the gate and then operate on
  /// the restored companion rather than their stale pre-restore snapshot.
  Future<void> resumeAfterRestore() async {
    final gate = _restoreGate;
    if (gate == null) {
      return;
    }
    try {
      try {
        _companion = await repository.load() ?? PetCompanion.starter(_clock());
        _loadError = null;
      } on Object {
        _loadError = '宠物数据读取失败，已暂停保存以保护原文件。';
      }
    } finally {
      _restoreGate = null;
      if (!gate.isCompleted) {
        gate.complete();
      }
      _notifySafely();
    }
  }

  Future<void> _mutate(PetCompanion Function(PetCompanion) mutation) {
    // Capture the gate at call time: operations requested before a restore
    // began must finish first, while new requests wait for the restored state.
    final restoreGate = _restoreGate;
    final operation = _writeQueue.then((_) async {
      if (restoreGate != null) {
        await restoreGate.future;
      }
      final pending = _initialization;
      if (pending != null) {
        await pending;
      } else if (_isLoading) {
        // A mutation must never race a controller that has not attempted its
        // initial load yet; otherwise the starter pet could overwrite data.
        await initialize();
      }
      if (_loadError != null) {
        throw const PetStorageUnavailableException();
      }
      final next = mutation(_companion);
      // No-op mutations (duplicate check-in/reward, replayed completion) must
      // not notify listeners or rewrite the persisted JSON file. Previously a
      // rebuild that re-queued a completion caused a disk write every time.
      if (identical(next, _companion)) {
        return;
      }
      // Persist before exposing the new state. If the atomic save fails, the
      // in-memory companion, listeners and the on-disk file all keep the old
      // state, so retrying cannot double-charge coins or skip rewards.
      await repository.save(next);
      if (_isDisposed) {
        return;
      }
      _companion = next;
      _notifySafely();
    });
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  void _notifySafely() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  static bool _sameDay(DateTime? left, DateTime right) {
    return left != null &&
        left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}

class PetCompletionRewardResult {
  const PetCompletionRewardResult({
    required this.awardedEventIds,
    required this.coinsAwarded,
  });

  static const empty = PetCompletionRewardResult(
    awardedEventIds: <String>[],
    coinsAwarded: 0,
  );

  final List<String> awardedEventIds;
  final int coinsAwarded;

  bool get awardedAny => awardedEventIds.isNotEmpty;
}

class PetInsufficientCoinsException implements Exception {
  const PetInsufficientCoinsException();

  @override
  String toString() => 'PetInsufficientCoinsException';
}

class PetStorageUnavailableException implements Exception {
  const PetStorageUnavailableException();

  @override
  String toString() => 'PetStorageUnavailableException';
}
