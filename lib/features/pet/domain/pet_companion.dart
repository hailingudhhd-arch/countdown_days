enum PetAction { feed, play, rest }

extension PetActionLabel on PetAction {
  String get label => switch (this) {
    PetAction.feed => '喂食',
    PetAction.play => '玩耍',
    PetAction.rest => '休息',
  };

  String get response => switch (this) {
    PetAction.feed => '吃得饱饱的，谢谢你！',
    PetAction.play => '和你玩真开心！',
    PetAction.rest => '睡醒后又元气满满啦！',
  };

  int get coinCost => switch (this) {
    PetAction.feed => 8,
    PetAction.play => 3,
    PetAction.rest => 0,
  };
}

class PetCompanion {
  const PetCompanion({
    required this.name,
    required this.level,
    required this.experience,
    required this.happiness,
    required this.energy,
    required this.lastCaredAt,
    this.coins = 40,
    this.lastCheckInAt,
    this.lastInviteAt,
    this.inviteRewardCount = 0,
    this.createdCountdownRewards = 0,
    this.completedCountdownIds = const <String>[],
    this.lastAction,
  });

  factory PetCompanion.starter(DateTime now) => PetCompanion(
    name: '团子',
    level: 1,
    experience: 0,
    happiness: 76,
    energy: 82,
    lastCaredAt: now,
    coins: 40,
  );

  factory PetCompanion.fromJson(Map<String, dynamic> json) {
    final name = json['name'];
    final level = json['level'];
    final experience = json['experience'];
    final happiness = json['happiness'];
    final energy = json['energy'];
    final lastCaredAt = json['lastCaredAt'];
    if (name is! String ||
        level is! int ||
        experience is! int ||
        happiness is! int ||
        energy is! int ||
        lastCaredAt is! String) {
      throw const FormatException('Invalid pet companion data.');
    }
    final caredAt = DateTime.tryParse(lastCaredAt);
    if (caredAt == null) {
      throw const FormatException('Invalid pet companion date.');
    }
    final rawCoins = json['coins'];
    final rawCheckIn = json['lastCheckInAt'];
    final rawInvite = json['lastInviteAt'];
    final rawInviteCount = json['inviteRewardCount'];
    final rawCreatedRewards = json['createdCountdownRewards'];
    final rawCompletedIds = json['completedCountdownIds'];
    final checkInAt = rawCheckIn is String
        ? DateTime.tryParse(rawCheckIn)
        : null;
    final inviteAt = rawInvite is String ? DateTime.tryParse(rawInvite) : null;
    // Keep the full completion ledger. Truncating it to 500 entries allowed
    // older completed events to be rewarded again after a restart. Preserve
    // first-seen order while dropping empty/duplicate IDs from legacy files.
    final completedIds = <String>[];
    if (rawCompletedIds is List) {
      final seen = <String>{};
      for (final rawId in rawCompletedIds.whereType<String>()) {
        if (rawId.isNotEmpty && seen.add(rawId)) {
          completedIds.add(rawId);
        }
      }
    }
    final rawAction = json['lastAction'];
    PetAction? action;
    if (rawAction is String) {
      for (final candidate in PetAction.values) {
        if (candidate.name == rawAction) {
          action = candidate;
          break;
        }
      }
    }
    return PetCompanion(
      name: _normalizeName(name),
      level: level.clamp(1, 999).toInt(),
      experience: experience.clamp(0, 999999).toInt(),
      happiness: happiness.clamp(0, 100).toInt(),
      energy: energy.clamp(0, 100).toInt(),
      lastCaredAt: caredAt,
      coins: (rawCoins is int ? rawCoins : 40).clamp(0, 999999).toInt(),
      lastCheckInAt: checkInAt,
      lastInviteAt: inviteAt,
      inviteRewardCount: (rawInviteCount is int ? rawInviteCount : 0)
          .clamp(0, 5)
          .toInt(),
      createdCountdownRewards:
          (rawCreatedRewards is int ? rawCreatedRewards : 0)
              .clamp(0, 999999)
              .toInt(),
      completedCountdownIds: completedIds,
      lastAction: action,
    );
  }

  final String name;
  final int level;
  final int experience;
  final int happiness;
  final int energy;
  final DateTime lastCaredAt;
  final int coins;
  final DateTime? lastCheckInAt;
  final DateTime? lastInviteAt;
  final int inviteRewardCount;
  final int createdCountdownRewards;
  final List<String> completedCountdownIds;
  final PetAction? lastAction;

  static const maximumInviteRewards = 5;

  int get experienceForNextLevel => level * 24;

  PetCompanion withTimeDecay(DateTime now) {
    final elapsed = now.difference(lastCaredAt);
    final steps = elapsed.isNegative ? 0 : elapsed.inMinutes ~/ 45;
    if (steps == 0) {
      return this;
    }
    return copyWith(
      happiness: happiness - steps,
      energy: energy - steps * 2,
      lastCaredAt: lastCaredAt.add(Duration(minutes: steps * 45)),
    );
  }

  PetCompanion caredFor(PetAction action, DateTime now) {
    final current = withTimeDecay(now);
    final adjustment = switch (action) {
      PetAction.feed => (happiness: 6, energy: 18, experience: 4),
      PetAction.play => (happiness: 16, energy: -8, experience: 6),
      PetAction.rest => (happiness: 4, energy: 22, experience: 3),
    };
    var level = current.level;
    var experience = current.experience + adjustment.experience;
    while (level < 999 && experience >= level * 24) {
      experience -= level * 24;
      level += 1;
    }
    return current.copyWith(
      level: level,
      experience: experience,
      happiness: (current.happiness + adjustment.happiness)
          .clamp(0, 100)
          .toInt(),
      energy: (current.energy + adjustment.energy).clamp(0, 100).toInt(),
      lastCaredAt: now,
      coins: (current.coins - action.coinCost).clamp(0, 999999).toInt(),
      lastAction: action,
    );
  }

  PetCompanion copyWith({
    String? name,
    int? level,
    int? experience,
    int? happiness,
    int? energy,
    DateTime? lastCaredAt,
    int? coins,
    DateTime? lastCheckInAt,
    DateTime? lastInviteAt,
    int? inviteRewardCount,
    int? createdCountdownRewards,
    List<String>? completedCountdownIds,
    PetAction? lastAction,
  }) {
    return PetCompanion(
      name: name == null ? this.name : _normalizeName(name),
      level: (level ?? this.level).clamp(1, 999).toInt(),
      experience: (experience ?? this.experience).clamp(0, 999999).toInt(),
      happiness: (happiness ?? this.happiness).clamp(0, 100).toInt(),
      energy: (energy ?? this.energy).clamp(0, 100).toInt(),
      lastCaredAt: lastCaredAt ?? this.lastCaredAt,
      coins: (coins ?? this.coins).clamp(0, 999999).toInt(),
      lastCheckInAt: lastCheckInAt ?? this.lastCheckInAt,
      lastInviteAt: lastInviteAt ?? this.lastInviteAt,
      inviteRewardCount: (inviteRewardCount ?? this.inviteRewardCount)
          .clamp(0, maximumInviteRewards)
          .toInt(),
      createdCountdownRewards:
          (createdCountdownRewards ?? this.createdCountdownRewards)
              .clamp(0, 999999)
              .toInt(),
      completedCountdownIds:
          completedCountdownIds ?? this.completedCountdownIds,
      lastAction: lastAction ?? this.lastAction,
    );
  }

  Map<String, Object> toJson() => <String, Object>{
    'schemaVersion': 2,
    'name': name,
    'level': level,
    'experience': experience,
    'happiness': happiness,
    'energy': energy,
    'coins': coins,
    'lastCaredAt': lastCaredAt.toIso8601String(),
    if (lastCheckInAt != null)
      'lastCheckInAt': lastCheckInAt!.toIso8601String(),
    if (lastInviteAt != null) 'lastInviteAt': lastInviteAt!.toIso8601String(),
    'inviteRewardCount': inviteRewardCount,
    'createdCountdownRewards': createdCountdownRewards,
    'completedCountdownIds': completedCountdownIds,
    if (lastAction != null) 'lastAction': lastAction!.name,
  };
}

String _normalizeName(String value) {
  final normalized = value.trim();
  if (normalized.isEmpty) {
    return '团子';
  }
  return normalized.runes.take(16).map(String.fromCharCode).join();
}
