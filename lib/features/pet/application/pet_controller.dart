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
    if (_companion.completedCountdownIds.contains(eventId)) {
      return false;
    }
    var awarded = false;
    await _mutate((pet) {
      if (pet.completedCountdownIds.contains(eventId)) {
        return pet;
      }
      awarded = true;
      final ids = <String>[...pet.completedCountdownIds, eventId];
      if (ids.length > 500) {
        ids.removeRange(0, ids.length - 500);
      }
      return pet.copyWith(coins: pet.coins + 50, completedCountdownIds: ids);
    });
    return awarded;
  }

  Future<void> rename(String name) {
    return _mutate((pet) => pet.copyWith(name: name));
  }

  Future<void> _mutate(PetCompanion Function(PetCompanion) mutation) {
    final operation = _writeQueue.then((_) async {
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
