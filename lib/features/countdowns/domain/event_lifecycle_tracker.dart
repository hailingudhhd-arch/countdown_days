import 'package:flutter/foundation.dart';

/// Lightweight counters for the event object graph managed by
/// [CountdownController]. These counters make replacements visible in
/// diagnostics and soak tests without retaining references to old events.
class EventLifecycleSnapshot {
  const EventLifecycleSnapshot({
    required this.generation,
    required this.liveCount,
    required this.peakLiveCount,
    required this.createdTotal,
    required this.releasedTotal,
    required this.mutations,
    required this.lastReason,
  });

  final int generation;
  final int liveCount;
  final int peakLiveCount;
  final int createdTotal;
  final int releasedTotal;
  final int mutations;
  final String lastReason;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'generation': generation,
    'liveCount': liveCount,
    'peakLiveCount': peakLiveCount,
    'createdTotal': createdTotal,
    'releasedTotal': releasedTotal,
    'mutations': mutations,
    'lastReason': lastReason,
  };
}

class EventLifecycleTracker {
  int _generation = 0;
  int _liveCount = 0;
  int _peakLiveCount = 0;
  int _createdTotal = 0;
  int _releasedTotal = 0;
  int _mutations = 0;
  String _lastReason = 'initial';

  EventLifecycleSnapshot snapshot() => EventLifecycleSnapshot(
    generation: _generation,
    liveCount: _liveCount,
    peakLiveCount: _peakLiveCount,
    createdTotal: _createdTotal,
    releasedTotal: _releasedTotal,
    mutations: _mutations,
    lastReason: _lastReason,
  );

  /// Replaces the whole in-memory event collection (load/import/restore).
  /// The previous collection is considered released; no old object is kept.
  void recordReplacement(int nextCount, {required String reason}) {
    _generation += 1;
    _applyCounts(_liveCount, nextCount);
    _liveCount = nextCount;
    _lastReason = reason;
    _peakLiveCount = _peakLiveCount < nextCount ? nextCount : _peakLiveCount;
  }

  /// Records an in-place mutation such as add/update/delete.
  void recordChange(int beforeCount, int afterCount, {required String reason}) {
    _mutations += 1;
    _applyCounts(beforeCount, afterCount);
    _liveCount = afterCount;
    _lastReason = reason;
    _peakLiveCount = _peakLiveCount < afterCount ? afterCount : _peakLiveCount;
  }

  void _applyCounts(int beforeCount, int afterCount) {
    if (afterCount > beforeCount) {
      _createdTotal += afterCount - beforeCount;
    } else if (beforeCount > afterCount) {
      _releasedTotal += beforeCount - afterCount;
    }
  }

  @visibleForTesting
  void reset() {
    _generation = 0;
    _liveCount = 0;
    _peakLiveCount = 0;
    _createdTotal = 0;
    _releasedTotal = 0;
    _mutations = 0;
    _lastReason = 'initial';
  }
}
