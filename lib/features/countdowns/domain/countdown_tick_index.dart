import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';

/// One-scan, identity-cached lookup tables for the home screen's per-second
/// tick path.
///
/// The event list is rebuilt only when countdown data changes. Caching the
/// sound-bearing events, the timed-event flag and the sorted one-off
/// completion boundaries avoids walking tens of thousands of events on every
/// timer tick while keeping completion semantics identical to
/// [CountdownEvent.isCompletedAt].
class CountdownTickIndex {
  CountdownTickIndex(List<CountdownEvent> events)
    : source = events,
      soundEvents = _collectSoundEvents(events),
      hasTimedEvents = _collectHasTimedEvents(events),
      _oneOffBoundaries = _collectOneOffBoundaries(events);

  final List<CountdownEvent> source;
  final List<CountdownEvent> soundEvents;
  final bool hasTimedEvents;
  final List<_CompletionEntry> _oneOffBoundaries;

  int _settledPrefixCount = 0;
  int _settledCompletedIdCount = 0;
  List<String>? _settledCompletedIdsSource;

  bool canReuseFor(List<CountdownEvent> events) => identical(source, events);

  /// Number of one-off events completed at [now]. Completion boundaries are
  /// sorted ascending, so this is a binary search rather than an O(n) scan.
  int completedCountAt(DateTime now) {
    var low = 0;
    var high = _oneOffBoundaries.length;
    while (low < high) {
      final mid = (low + high) >> 1;
      if (_oneOffBoundaries[mid].boundary.compareTo(now) <= 0) {
        low = mid + 1;
      } else {
        high = mid;
      }
    }
    return low;
  }

  /// Whether any completed event still lacks a reward entry.
  ///
  /// In the steady state every completed event is already in
  /// [completedIds], so the cached cursor makes this O(log n). The prefix is
  /// re-scanned only when time advances past another boundary, the event list
  /// changes (new index), or the pet ledger shrinks (restore/import).
  bool hasUnprocessedCompleted({
    required DateTime now,
    required List<String> completedIds,
    Set<String> excludedIds = const <String>{},
  }) {
    final completedCount = completedCountAt(now);
    if (completedCount == 0) {
      return false;
    }
    // The settled ledger is only valid for the exact list instance it was
    // settled against and while it keeps growing. A replaced ledger of the
    // same length (restore/import/sync) must be rescanned instead of being
    // masked by the previous count.
    if (completedCount <= _settledPrefixCount &&
        identical(completedIds, _settledCompletedIdsSource) &&
        completedIds.length >= _settledCompletedIdCount) {
      return false;
    }
    final completedSet = completedIds.isEmpty
        ? const <String>{}
        : completedIds.toSet();
    for (var i = 0; i < completedCount; i += 1) {
      final id = _oneOffBoundaries[i].event.id;
      if (completedSet.contains(id) || excludedIds.contains(id)) {
        continue;
      }
      return true;
    }
    if (excludedIds.isNotEmpty) {
      // Pending rewards are still owned by the queued/in-flight ledger; do
      // not mark them settled in case that transaction fails and requeues.
      return false;
    }
    if (completedCount > _settledPrefixCount) {
      _settledPrefixCount = completedCount;
    }
    _settledCompletedIdCount = completedIds.length;
    _settledCompletedIdsSource = completedIds;
    return false;
  }

  static List<CountdownEvent> _collectSoundEvents(List<CountdownEvent> events) {
    List<CountdownEvent>? sounds;
    for (final event in events) {
      if (event.soundPath != null) {
        (sounds ??= <CountdownEvent>[]).add(event);
      }
    }
    return sounds ?? const <CountdownEvent>[];
  }

  static bool _collectHasTimedEvents(List<CountdownEvent> events) {
    for (final event in events) {
      if (!event.allDay) {
        return true;
      }
    }
    return false;
  }

  static List<_CompletionEntry> _collectOneOffBoundaries(
    List<CountdownEvent> events,
  ) {
    final entries = <_CompletionEntry>[];
    for (final event in events) {
      if (event.repeatRule != RepeatRule.none) {
        continue;
      }
      entries.add(_CompletionEntry(event, _completionBoundary(event)));
    }
    entries.sort((a, b) => a.boundary.compareTo(b.boundary));
    return entries;
  }

  static DateTime _completionBoundary(CountdownEvent event) {
    final target = event.targetAt;
    if (!event.allDay) {
      // [CountdownEvent.isCompletedAt] uses the strict `targetAt.isBefore(now)`
      // comparison; adding one microsecond keeps boundary search inclusive.
      return target.add(const Duration(microseconds: 1));
    }
    // All-day completion is calendar-date based (see isCompletedAt): the
    // date fields are interpreted in the local calendar regardless of whether
    // a legacy/imported target carries the UTC flag. Using DateTime.utc here
    // would shift the boundary by the device's UTC offset.
    return DateTime(target.year, target.month, target.day + 1);
  }
}

class _CompletionEntry {
  const _CompletionEntry(this.event, this.boundary);

  final CountdownEvent event;
  final DateTime boundary;
}
