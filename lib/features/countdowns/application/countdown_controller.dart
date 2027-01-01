import 'dart:async';
import 'dart:math';

import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/domain/event_lifecycle_tracker.dart';
import 'package:flutter/foundation.dart';

typedef CountdownClock = DateTime Function();

class CountdownImportOutcome {
  const CountdownImportOutcome({
    required this.mode,
    required this.importedCount,
    required this.skippedDuplicateCount,
    required this.totalCount,
    required this.backupPath,
  });

  final CountdownImportMode mode;
  final int importedCount;
  final int skippedDuplicateCount;
  final int totalCount;
  final String? backupPath;
}

/// In-memory snapshot of one committed deletion. Media bytes are retained only
/// so an immediate single-level undo can restore them after the cleanup pass;
/// nothing here is persisted or written to the event file.
class CountdownDeletionUndo {
  const CountdownDeletionUndo({
    required this.event,
    required this.dataEpoch,
    this.coverBytes,
    this.coverExtension,
    this.soundBytes,
    this.soundExtension,
  });

  final CountdownEvent event;
  final int dataEpoch;
  final List<int>? coverBytes;
  final String? coverExtension;
  final List<int>? soundBytes;
  final String? soundExtension;
}

class CountdownDataChangedException implements Exception {
  const CountdownDataChangedException(this.message);

  final String message;

  @override
  String toString() => message;
}

class CountdownController extends ChangeNotifier {
  CountdownController({
    required this.repository,
    CoverImageStore? coverImageStore,
    AudioFileStore? audioFileStore,
    this.fullBackupService,
    this.dataHealthRepairService,
    this.onFullBackupRestored,
    CountdownClock? clock,
  }) : coverImageStore = coverImageStore ?? FileCoverImageStore(),
       audioFileStore = audioFileStore ?? FileAudioFileStore(),
       _clock = clock ?? DateTime.now;

  final CountdownRepository repository;
  final CoverImageStore coverImageStore;
  final AudioFileStore audioFileStore;
  final FullBackupService? fullBackupService;
  final DataHealthRepairService? dataHealthRepairService;
  final Future<void> Function(FullBackupImportOutcome outcome)?
  onFullBackupRestored;
  final CountdownClock _clock;
  final List<CountdownEvent> _events = <CountdownEvent>[];
  final EventLifecycleTracker _eventLifecycle = EventLifecycleTracker();
  List<CountdownEvent>? _sortedEventsCache;
  DateTime? _sortedEventsEvaluatedAt;
  DateTime? _sortedEventsValidUntil;
  int? _sortedEventsClockZone;

  Future<void> _mutationQueue = Future<void>.value();
  Future<void>? _initializationFuture;
  bool _isLoading = true;
  bool _hasReadError = false;
  bool _isDisposed = false;
  String? _errorMessage;
  int _idSequence = 0;
  final Random _idRandom = Random.secure();
  int _coverSequence = 0;
  int _dataEpoch = 0;
  CountdownDeletionUndo? _lastDeletion;

  bool get isLoading => _isLoading;
  bool get hasReadError => _hasReadError;
  bool get canMutate => !_isLoading && !_hasReadError;
  bool get supportsFullBackup => fullBackupService != null;
  String? get errorMessage => _errorMessage;
  DateTime get now => _clock();

  /// A single-level undo token for the latest committed deletion. It expires
  /// when another deletion replaces it or when the data epoch changes
  /// (import/full restore). The operation still requires an explicit user
  /// action; nothing is restored automatically.
  CountdownDeletionUndo? get lastDeletion {
    final token = _lastDeletion;
    return token != null && token.dataEpoch == _dataEpoch ? token : null;
  }

  bool get canUndoDelete => lastDeletion != null;

  /// Increments whenever events are replaced or restored from an external
  /// snapshot. Editors capture this token before opening and reject stale
  /// saves instead of overwriting newly restored data.
  int get dataEpoch => _dataEpoch;

  /// Lightweight counters for retention diagnostics and large-library soak
  /// runs. The tracker stores counts only, never references to old events.
  EventLifecycleSnapshot get eventLifecycleSnapshot =>
      _eventLifecycle.snapshot();

  List<CountdownEvent> get events {
    final currentTime = now;
    final cached = _sortedEventsCache;
    final evaluatedAt = _sortedEventsEvaluatedAt;
    final validUntil = _sortedEventsValidUntil;
    final clockMovedBack =
        evaluatedAt != null && currentTime.isBefore(evaluatedAt);
    final clockZoneChanged =
        evaluatedAt != null &&
        _sortedEventsClockZone != _clockZoneSignature(currentTime);
    final stillValid = validUntil == null || currentTime.isBefore(validUntil);
    if (cached != null && !clockMovedBack && !clockZoneChanged && stillValid) {
      return cached;
    }
    if (_events.isEmpty) {
      final empty = const <CountdownEvent>[];
      _sortedEventsCache = empty;
      _sortedEventsEvaluatedAt = currentTime;
      _sortedEventsValidUntil = null;
      _sortedEventsClockZone = _clockZoneSignature(currentTime);
      return empty;
    }

    // Decorate once with status snapshots instead of recomputing a status on
    // every comparison in the sort. The cache expires at the earliest status
    // boundary, so a crossing target still reorders cards without waiting for
    // the next mutation.
    final decorated = <({CountdownEvent event, CountdownStatus status})>[
      for (final event in _events)
        (event: event, status: event.statusAt(currentTime)),
    ];
    decorated.sort((left, right) {
      if (left.event.isPinned != right.event.isPinned) {
        return left.event.isPinned ? -1 : 1;
      }
      if (left.status.isPast != right.status.isPast) {
        return left.status.isPast ? 1 : -1;
      }
      if (left.status.isPast) {
        return right.status.target.compareTo(left.status.target);
      }
      final targetComparison = left.status.target.compareTo(
        right.status.target,
      );
      return targetComparison != 0
          ? targetComparison
          : left.event.createdAt.compareTo(right.event.createdAt);
    });

    DateTime? nextBoundary;
    for (final item in decorated) {
      final status = item.status;
      DateTime? boundary;
      if (status.isPast) {
        if (item.event.allDay || !status.isToday) {
          continue;
        }
        // A past timed event stays `isToday` until local midnight. Derived
        // consumers (for example the home filter counts cached by event-list
        // identity) depend on that flag, so expire at midnight instead of
        // letting the cache live until the next unrelated event boundary.
        boundary = _startOfNextDay(status.target, currentTime);
        if (!boundary.isAfter(currentTime)) {
          boundary = currentTime.add(const Duration(microseconds: 1));
        }
      } else {
        boundary = item.event.allDay
            ? _startOfNextDay(status.target, currentTime)
            : status.target;
        if (!boundary.isAfter(currentTime)) {
          // A timed event observed at its exact target instant is "now"; expire
          // the cache on the next microsecond so it can still become past
          // without waiting for another mutation or a clock rollback.
          boundary = currentTime.add(const Duration(microseconds: 1));
        }
      }
      if (nextBoundary == null || boundary.isBefore(nextBoundary)) {
        nextBoundary = boundary;
      }
    }

    final sorted = List<CountdownEvent>.unmodifiable(
      decorated.map((item) => item.event),
    );
    _sortedEventsCache = sorted;
    _sortedEventsEvaluatedAt = currentTime;
    _sortedEventsValidUntil = nextBoundary;
    _sortedEventsClockZone = _clockZoneSignature(currentTime);
    return sorted;
  }

  void _invalidateSortedEventsCache() {
    _sortedEventsCache = null;
    _sortedEventsEvaluatedAt = null;
    _sortedEventsValidUntil = null;
    _sortedEventsClockZone = null;
  }

  static int _clockZoneSignature(DateTime time) {
    // Timezone changes alter local calendar fields without necessarily moving
    // the absolute instant backwards (for example travelling across zones).
    // Include both the UTC offset and the UTC/local flag so cached ordering
    // and day boundaries are recomputed after a zone change.
    return (time.timeZoneOffset.inMinutes + 24 * 60) * 2 + (time.isUtc ? 1 : 0);
  }

  static DateTime _startOfNextDay(DateTime target, DateTime reference) {
    final year = target.year;
    final month = target.month;
    final day = target.day + 1;
    return reference.isUtc
        ? DateTime.utc(year, month, day)
        : DateTime(year, month, day);
  }

  Future<void> initialize() {
    return _initializationFuture ??= _load();
  }

  Future<void> retryLoad() {
    if (!_hasReadError) {
      return Future<void>.value();
    }
    _initializationFuture = _load();
    return _initializationFuture!;
  }

  /// Reloads persisted events after a confirmed data repair and invalidates
  /// editors that were opened against the pre-repair data epoch.
  Future<void> reloadAfterRepair() async {
    await _load();
    _dataEpoch += 1;
    _notifySafely();
  }

  Future<void> _load() async {
    final diagnostics = PerformanceDiagnosticsCenter.instance;
    final loadWatch = diagnostics.isEnabled ? (Stopwatch()..start()) : null;
    _isLoading = true;
    _notifySafely();

    try {
      final fullBackup = fullBackupService;
      if (fullBackup != null) {
        await fullBackup.recoverInterruptedImport(repository: repository);
      }
      final repair = dataHealthRepairService;
      if (repair != null) {
        await repair.recoverInterruptedRepair();
      }
      final storedEvents = await repository.load();
      _events
        ..clear()
        ..addAll(storedEvents ?? <CountdownEvent>[]);
      if (storedEvents == null) {
        _events.add(_newYearSample(now));
        await repository.save(_events);
      }
      _lastDeletion = null;
      _invalidateSortedEventsCache();
      _hasReadError = false;
      _errorMessage = null;
    } on FullBackupException catch (error) {
      _events.clear();
      _invalidateSortedEventsCache();
      _hasReadError = true;
      _errorMessage = '完整备份自动恢复失败，为保护数据已暂停编辑：${error.message}';
    } on DataHealthRepairException catch (error) {
      _events.clear();
      _invalidateSortedEventsCache();
      _hasReadError = true;
      _errorMessage = '数据修复自动恢复失败，为保护数据已暂停编辑：${error.message}';
    } on Object {
      _events.clear();
      _invalidateSortedEventsCache();
      _hasReadError = true;
      _errorMessage = '无法读取本地倒数日。为保护原文件，当前已暂停编辑。';
    } finally {
      _isLoading = false;
      _eventLifecycle.recordReplacement(_events.length, reason: 'load');
      if (loadWatch != null) {
        loadWatch.stop();
        diagnostics.recordOperation(
          operation: 'load',
          duration: loadWatch.elapsed,
          eventCount: _events.length,
        );
        diagnostics.recordEventCount(_events.length);
      }
      _notifySafely();
    }
  }

  Future<void> add({
    required String title,
    required DateTime targetAt,
    required bool allDay,
    required RepeatRule repeatRule,
    required String emoji,
    required int colorValue,
    List<int>? coverBytes,
    String? coverExtension,
    List<int>? soundBytes,
    String? soundExtension,
    String? soundName,
    String note = '',
    DateTime? startAt,
    List<CountdownMilestone> milestones = const <CountdownMilestone>[],
  }) {
    final createdAt = now;
    String? newCoverPath;
    String? newSoundPath;
    return _mutate(
      (events) async {
        _validateCoverInput(bytes: coverBytes, extension: coverExtension);
        _validateSoundInput(
          bytes: soundBytes,
          extension: soundExtension,
          name: soundName,
        );
        final id = _nextId(createdAt);
        if (coverBytes != null) {
          newCoverPath = await coverImageStore.save(
            eventId: _nextCoverStorageId(),
            bytes: coverBytes,
            extension: coverExtension!,
          );
        }
        if (soundBytes != null) {
          newSoundPath = await audioFileStore.save(
            eventId: _nextSoundStorageId(),
            bytes: soundBytes,
            extension: soundExtension!,
          );
        }
        events.add(
          CountdownEvent(
            id: id,
            title: title.trim(),
            targetAt: targetAt,
            allDay: allDay,
            repeatRule: repeatRule,
            emoji: emoji,
            colorValue: colorValue,
            note: note.trim(),
            startAt: startAt,
            milestones: List<CountdownMilestone>.unmodifiable(milestones),
            createdAt: createdAt,
            coverImagePath: newCoverPath,
            soundPath: newSoundPath,
            soundName: soundName,
          ),
        );
      },
      rollback: () async {
        await _deleteCoverIfPresent(newCoverPath);
        await _deleteSoundIfPresent(newSoundPath);
      },
    );
  }

  Future<void> update(
    CountdownEvent event, {
    List<int>? coverBytes,
    String? coverExtension,
    bool removeCover = false,
    List<int>? soundBytes,
    String? soundExtension,
    String? soundName,
    bool removeSound = false,
    int? expectedDataEpoch,
  }) {
    String? oldCoverPath;
    String? newCoverPath;
    String? oldSoundPath;
    String? newSoundPath;
    return _mutate(
      expectedDataEpoch: expectedDataEpoch,
      (events) async {
        _validateCoverInput(
          bytes: coverBytes,
          extension: coverExtension,
          removeCover: removeCover,
        );
        _validateSoundInput(
          bytes: soundBytes,
          extension: soundExtension,
          name: soundName,
          removeSound: removeSound,
        );
        final index = events.indexWhere(
          (candidate) => candidate.id == event.id,
        );
        if (index == -1) {
          throw StateError('Countdown event ${event.id} does not exist.');
        }
        oldCoverPath = events[index].coverImagePath;
        oldSoundPath = events[index].soundPath;
        if (coverBytes != null) {
          newCoverPath = await coverImageStore.save(
            eventId: _nextCoverStorageId(),
            bytes: coverBytes,
            extension: coverExtension!,
          );
        }
        if (soundBytes != null) {
          newSoundPath = await audioFileStore.save(
            eventId: _nextSoundStorageId(),
            bytes: soundBytes,
            extension: soundExtension!,
          );
        }
        final coverPath = coverBytes != null
            ? newCoverPath
            : removeCover
            ? null
            : oldCoverPath;
        final soundPath = soundBytes != null
            ? newSoundPath
            : removeSound
            ? null
            : oldSoundPath;
        final selectedSoundName = soundBytes != null
            ? soundName
            : removeSound
            ? null
            : events[index].soundName;
        events[index] = event.copyWith(
          title: event.title.trim(),
          note: event.note.trim(),
          coverImagePath: coverPath,
          soundPath: soundPath,
          soundName: selectedSoundName,
        );
      },
      rollback: () async {
        await _deleteCoverIfPresent(newCoverPath);
        await _deleteSoundIfPresent(newSoundPath);
      },
      afterCommit: () async {
        if ((newCoverPath != null || removeCover) &&
            oldCoverPath != newCoverPath) {
          await _deleteCoverIfUnreferenced(oldCoverPath);
        }
        if ((newSoundPath != null || removeSound) &&
            oldSoundPath != newSoundPath) {
          await _deleteSoundIfUnreferenced(oldSoundPath);
        }
      },
    );
  }

  Future<void> delete(String id) {
    String? removedCoverPath;
    String? removedSoundPath;
    return _mutate(
      (events) {
        final index = events.indexWhere((event) => event.id == id);
        if (index == -1) {
          throw StateError('Countdown event $id does not exist.');
        }
        removedCoverPath = events[index].coverImagePath;
        removedSoundPath = events[index].soundPath;
        events.removeAt(index);
      },
      afterCommit: () async {
        await _deleteCoverIfUnreferenced(removedCoverPath);
        await _deleteSoundIfUnreferenced(removedSoundPath);
      },
    );
  }

  /// Deletes [id] and returns an undo token that includes managed media bytes.
  ///
  /// The regular [delete] contract stays unchanged for import/migration
  /// callers; the interactive UI uses this method so the snackbar action can
  /// restore the event without relying on an orphan file that may have been
  /// cleaned up or overwritten.
  Future<CountdownDeletionUndo> deleteWithUndo(String id) async {
    CountdownDeletionUndo? token;
    String? removedCoverPath;
    String? removedSoundPath;
    await _mutate(
      (events) async {
        final index = events.indexWhere((event) => event.id == id);
        if (index == -1) {
          throw StateError('Countdown event $id does not exist.');
        }
        final event = events[index];
        removedCoverPath = event.coverImagePath;
        removedSoundPath = event.soundPath;
        final coverPath = event.coverImagePath;
        final soundPath = event.soundPath;
        List<int>? coverBytes;
        String? coverExtension;
        if (coverPath != null) {
          final reader = coverImageStore;
          if (reader is! CoverImageReader) {
            throw StateError('当前封面存储不支持撤销快照。');
          }
          try {
            coverBytes = await (reader as CoverImageReader).read(coverPath);
          } on ArgumentError {
            // Plain JSON imports may retain local paths outside the managed
            // store. They cannot be snapshotted or deleted; keep the event
            // deletable and let undo restore without the unresolvable path.
            coverBytes = null;
          }
          if (coverBytes != null) {
            coverExtension = _managedExtension(coverPath);
          }
        }
        List<int>? soundBytes;
        String? soundExtension;
        if (soundPath != null) {
          final reader = audioFileStore;
          if (reader is! AudioFileReader) {
            throw StateError('当前音频存储不支持撤销快照。');
          }
          try {
            soundBytes = await (reader as AudioFileReader).read(soundPath);
          } on ArgumentError {
            // See the cover snapshot above: unmanaged imported paths are not
            // recoverable, but must not block deleting the event.
            soundBytes = null;
          }
          if (soundBytes != null) {
            soundExtension = _managedExtension(soundPath);
          }
        }
        token = CountdownDeletionUndo(
          event: event,
          dataEpoch: _dataEpoch,
          coverBytes: coverBytes,
          coverExtension: coverExtension,
          soundBytes: soundBytes,
          soundExtension: soundExtension,
        );
        events.removeAt(index);
      },
      afterCommit: () async {
        await _deleteCoverIfUnreferenced(removedCoverPath);
        await _deleteSoundIfUnreferenced(removedSoundPath);
      },
    );
    final committed = token;
    if (committed == null) {
      throw StateError('删除未生成可撤销记录。');
    }
    _lastDeletion = committed;
    _notifySafely();
    return committed;
  }

  /// Restores the latest deletion exactly once. Returns false when there is
  /// no valid undo token (for example after an import changed the data epoch).
  Future<bool> undoDelete() {
    final token = lastDeletion;
    if (token == null) {
      if (_lastDeletion != null) {
        _lastDeletion = null;
        _notifySafely();
      }
      return Future<bool>.value(false);
    }
    String? restoredCoverPath;
    String? restoredSoundPath;
    return _mutate(
      (events) async {
        if (events.any((event) => event.id == token.event.id)) {
          throw StateError('Countdown event ${token.event.id} already exists.');
        }
        if (token.coverBytes != null && token.coverExtension != null) {
          restoredCoverPath = await coverImageStore.save(
            eventId: _nextCoverStorageId(),
            bytes: token.coverBytes!,
            extension: token.coverExtension!,
          );
        }
        if (token.soundBytes != null && token.soundExtension != null) {
          restoredSoundPath = await audioFileStore.save(
            eventId: _nextSoundStorageId(),
            bytes: token.soundBytes!,
            extension: token.soundExtension!,
          );
        }
        events.add(
          token.event.copyWith(
            coverImagePath: token.coverBytes != null ? restoredCoverPath : null,
            soundPath: token.soundBytes != null ? restoredSoundPath : null,
            soundName: token.soundBytes != null ? token.event.soundName : null,
          ),
        );
      },
      rollback: () async {
        await _deleteCoverIfPresent(restoredCoverPath);
        await _deleteSoundIfPresent(restoredSoundPath);
      },
      afterCommit: () async {
        // Clear only after the new event row is safely committed.
        _lastDeletion = null;
      },
    ).then((_) {
      _notifySafely();
      return true;
    });
  }

  static String _managedExtension(String path) {
    final dot = path.lastIndexOf('.');
    if (dot < 0 || dot == path.length - 1) {
      throw StateError('Managed media path has no extension.');
    }
    return path.substring(dot + 1).toLowerCase();
  }

  /// Drops the in-memory delete snapshot when its undo surface is gone.
  /// The event and media were already removed at commit; this only releases
  /// the retained bytes so a large audio snapshot does not stay resident.
  void discardDeletionUndo() {
    if (_lastDeletion == null) {
      return;
    }
    _lastDeletion = null;
    _notifySafely();
  }

  Future<void> togglePinned(String id) {
    return _mutate((events) {
      final index = events.indexWhere((event) => event.id == id);
      if (index == -1) {
        throw StateError('Countdown event $id does not exist.');
      }
      events[index] = events[index].copyWith(isPinned: !events[index].isPinned);
    });
  }

  /// Creates an independent copy of [id] that shares only text fields.
  ///
  /// Managed cover and sound files belong to the original event, so the copy
  /// starts without media and is never pinned to avoid crowding the top list.
  /// The 40-character title limit is preserved by shortening the base title.
  Future<void> duplicate(String id) {
    final createdAt = now;
    return _mutate((events) {
      final index = events.indexWhere((event) => event.id == id);
      if (index == -1) {
        throw StateError('Countdown event $id does not exist.');
      }
      final source = events[index];
      const suffix = ' 副本';
      final maxBaseLength = 40 - suffix.runes.length;
      final baseTitle = String.fromCharCodes(
        source.title.runes.take(maxBaseLength),
      ).trimRight();
      events.add(
        source.copyWith(
          id: _nextId(createdAt),
          title: '$baseTitle$suffix',
          isPinned: false,
          createdAt: createdAt,
          coverImagePath: null,
          soundPath: null,
          soundName: null,
        ),
      );
    });
  }

  /// Imports already-validated events in a serialized, rollback-safe operation.
  ///
  /// A dedicated snapshot is written before any state changes. If the snapshot
  /// or the final save fails, the in-memory list and on-disk store stay at the
  /// pre-import revision.
  Future<CountdownImportOutcome> importEvents(
    List<CountdownEvent> incoming, {
    required CountdownImportMode mode,
  }) {
    final diagnostics = PerformanceDiagnosticsCenter.instance;
    final watch = diagnostics.isEnabled ? (Stopwatch()..start()) : null;
    final incomingSnapshot = List<CountdownEvent>.unmodifiable(incoming);
    final operation = _mutationQueue.then((_) async {
      await initialize();
      if (_hasReadError) {
        throw StateError('Countdown storage is in read-only recovery mode.');
      }
      _validateImportedEvents(incomingSnapshot);
      final previous = List<CountdownEvent>.of(_events);
      if (mode == CountdownImportMode.replace &&
          incomingSnapshot.isEmpty &&
          previous.isNotEmpty) {
        throw const FormatException('不能用空文件完整替换现有事件。');
      }
      final plan = CountdownExchange.buildPlan(
        existing: previous,
        incoming: incomingSnapshot,
        mode: mode,
      );
      if (mode == CountdownImportMode.merge && plan.addedCount == 0) {
        return CountdownImportOutcome(
          mode: mode,
          importedCount: 0,
          skippedDuplicateCount: plan.skippedDuplicateCount,
          totalCount: previous.length,
          backupPath: null,
        );
      }

      final String? backupPath;
      try {
        backupPath = await repository.createBackupSnapshot(
          previous,
          reason: 'pre-import',
        );
      } on Object catch (error, stackTrace) {
        _errorMessage = '导入前自动备份失败，未修改本地数据。';
        _notifySafely();
        Error.throwWithStackTrace(error, stackTrace);
      }

      try {
        _events
          ..clear()
          ..addAll(plan.result);
        _invalidateSortedEventsCache();
        _eventLifecycle.recordReplacement(_events.length, reason: 'import');
        _errorMessage = null;
        _notifySafely();
        await repository.save(_events);
      } on Object catch (error, stackTrace) {
        _events
          ..clear()
          ..addAll(previous);
        _invalidateSortedEventsCache();
        _eventLifecycle.recordReplacement(
          _events.length,
          reason: 'importRollback',
        );
        var diskRolledBack = false;
        try {
          await repository.save(previous);
          diskRolledBack = true;
        } on Object {
          // The pre-import snapshot remains available for manual recovery.
        }
        _errorMessage = diskRolledBack
            ? '导入失败，已回滚到导入前的数据。'
            : '导入失败，自动回滚写入也失败，请使用导入前备份恢复。';
        _notifySafely();
        Error.throwWithStackTrace(error, stackTrace);
      }

      _dataEpoch += 1;
      _lastDeletion = null;
      return CountdownImportOutcome(
        mode: mode,
        importedCount: plan.addedCount,
        skippedDuplicateCount: plan.skippedDuplicateCount,
        totalCount: _events.length,
        backupPath: backupPath,
      );
    });
    _mutationQueue = operation.then<void>((_) {}).catchError((Object _) {});
    if (watch == null) {
      return operation;
    }
    return operation.whenComplete(() {
      watch.stop();
      diagnostics.recordOperation(
        operation: 'importEvents',
        duration: watch.elapsed,
        eventCount: _events.length,
      );
    });
  }

  Future<FullBackupInspection> inspectFullBackup(Uint8List bytes) async {
    await initialize();
    if (_hasReadError) {
      throw StateError('Countdown storage is in read-only recovery mode.');
    }
    final service = _requireFullBackupService();
    return service.inspectBackup(
      Uint8List.fromList(bytes),
      existing: List<CountdownEvent>.of(_events),
    );
  }

  Future<FullBackupExportResult> exportFullBackup() {
    final diagnostics = PerformanceDiagnosticsCenter.instance;
    final watch = diagnostics.isEnabled ? (Stopwatch()..start()) : null;
    final operation = _mutationQueue.then((_) async {
      await initialize();
      if (_hasReadError) {
        throw StateError('Countdown storage is in read-only recovery mode.');
      }
      final service = _requireFullBackupService();
      return service.exportBackup(List<CountdownEvent>.of(_events));
    });
    _mutationQueue = operation.then<void>((_) {}).catchError((Object _) {});
    if (watch == null) {
      return operation;
    }
    return operation.whenComplete(() {
      watch.stop();
      diagnostics.recordOperation(
        operation: 'exportFullBackup',
        duration: watch.elapsed,
        eventCount: _events.length,
      );
    });
  }

  Future<FullBackupImportOutcome> importFullBackup(
    Uint8List bytes, {
    required CountdownImportMode mode,
  }) {
    final diagnostics = PerformanceDiagnosticsCenter.instance;
    final watch = diagnostics.isEnabled ? (Stopwatch()..start()) : null;
    final snapshot = Uint8List.fromList(bytes);
    final operation = _mutationQueue.then((_) async {
      await initialize();
      if (_hasReadError) {
        throw StateError('Countdown storage is in read-only recovery mode.');
      }
      final service = _requireFullBackupService();
      final previous = List<CountdownEvent>.of(_events);
      try {
        final outcome = await service.importArchive(
          repository: repository,
          bytes: snapshot,
          existing: previous,
          mode: mode,
        );
        _events
          ..clear()
          ..addAll(outcome.events);
        _invalidateSortedEventsCache();
        _eventLifecycle.recordReplacement(
          _events.length,
          reason: 'fullBackupRestore',
        );
        _dataEpoch += 1;
        _lastDeletion = null;
        try {
          await onFullBackupRestored?.call(outcome);
        } on Object {
          // Module reload is best effort; the verified disk transaction stays
          // committed and settings will be reloaded on next app start too.
        }
        _errorMessage = null;
        _notifySafely();
        return outcome;
      } on FullBackupException catch (error, stackTrace) {
        _errorMessage = switch (error.failureState) {
          FullBackupFailureState.unchanged => error.message,
          FullBackupFailureState.rolledBack => '完整备份导入失败，已回滚到导入前的数据。',
          FullBackupFailureState.rollbackFailed =>
            '完整备份导入失败，自动回滚写入也失败，请使用导入前备份恢复。',
        };
        _notifySafely();
        Error.throwWithStackTrace(error, stackTrace);
      }
    });
    _mutationQueue = operation.then<void>((_) {}).catchError((Object _) {});
    if (watch == null) {
      return operation;
    }
    return operation.whenComplete(() {
      watch.stop();
      diagnostics.recordOperation(
        operation: 'importFullBackup',
        duration: watch.elapsed,
        eventCount: _events.length,
      );
    });
  }

  /// Read-only scan for managed cover/audio files that no event references.
  /// Enqueued on the mutation queue so it never observes a half-applied import.
  Future<OrphanResourceScanResult> scanOrphanResources() {
    final operation = _mutationQueue.then((_) async {
      await initialize();
      if (_hasReadError) {
        throw StateError('Countdown storage is in read-only recovery mode.');
      }
      final service = _requireFullBackupService();
      return service.scanOrphanResources(List<CountdownEvent>.of(_events));
    });
    _mutationQueue = operation.then<void>((_) {}).catchError((Object _) {});
    return operation;
  }

  /// Deletes previously previewed [orphans] only after re-checking them against
  /// the current events; callers must obtain explicit user confirmation first.
  Future<OrphanResourceCleanupResult> cleanupOrphanResources(
    List<OrphanResource> orphans,
  ) {
    final planned = List<OrphanResource>.of(orphans);
    final operation = _mutationQueue.then((_) async {
      await initialize();
      if (_hasReadError) {
        throw StateError('Countdown storage is in read-only recovery mode.');
      }
      final service = _requireFullBackupService();
      return service.cleanupOrphanResources(
        events: List<CountdownEvent>.of(_events),
        orphans: planned,
      );
    });
    _mutationQueue = operation.then<void>((_) {}).catchError((Object _) {});
    return operation;
  }

  FullBackupService _requireFullBackupService() {
    final service = fullBackupService;
    if (service == null) {
      throw StateError('完整备份在当前运行模式不可用。');
    }
    return service;
  }

  static void _validateImportedEvents(List<CountdownEvent> events) {
    final ids = <String>{};
    for (final event in events) {
      final messages = CountdownExchange.validateEventFields(event);
      if (messages.isNotEmpty) {
        throw FormatException('导入事件无效：${messages.join('；')}');
      }
      if (!ids.add(event.id)) {
        throw FormatException('导入事件 ID 重复：${event.id}');
      }
    }
  }

  void clearError() {
    if (_errorMessage == null || _hasReadError) {
      return;
    }
    _errorMessage = null;
    _notifySafely();
  }

  void refreshTime() {
    _notifySafely();
  }

  Future<void> _mutate(
    FutureOr<void> Function(List<CountdownEvent>) change, {
    FutureOr<void> Function()? rollback,
    FutureOr<void> Function()? afterCommit,
    int? expectedDataEpoch,
  }) {
    final operation = _mutationQueue.then((_) async {
      await initialize();
      if (_hasReadError) {
        throw StateError('Countdown storage is in read-only recovery mode.');
      }
      if (expectedDataEpoch != null && expectedDataEpoch != _dataEpoch) {
        const message = '数据已从备份恢复或导入，当前编辑内容已过期，请重新打开后再保存。';
        _errorMessage = message;
        _notifySafely();
        throw const CountdownDataChangedException(message);
      }
      final previous = List<CountdownEvent>.of(_events);
      try {
        await change(_events);
        _invalidateSortedEventsCache();
        _eventLifecycle.recordChange(
          previous.length,
          _events.length,
          reason: 'mutation',
        );
        _errorMessage = null;
        _notifySafely();
        final diagnostics = PerformanceDiagnosticsCenter.instance;
        final saveWatch = diagnostics.isEnabled ? (Stopwatch()..start()) : null;
        try {
          await repository.save(_events);
        } finally {
          if (saveWatch != null) {
            saveWatch.stop();
            diagnostics.recordOperation(
              operation: 'save',
              duration: saveWatch.elapsed,
              eventCount: _events.length,
            );
          }
        }
      } on Object catch (error, stackTrace) {
        final failedCount = _events.length;
        _events
          ..clear()
          ..addAll(previous);
        _invalidateSortedEventsCache();
        _eventLifecycle.recordChange(
          failedCount,
          _events.length,
          reason: 'mutationRollback',
        );
        if (rollback != null) {
          try {
            await rollback();
          } on Object {
            // The event state has still been rolled back. A failed cleanup can
            // only leave an unreferenced cover, never lose the previous one.
          }
        }
        _errorMessage = '保存失败，刚才的更改没有写入本地。';
        _notifySafely();
        Error.throwWithStackTrace(error, stackTrace);
      }

      if (afterCommit != null) {
        try {
          await afterCommit();
        } on Object {
          // The event was committed successfully. Old orphaned covers are
          // harmless and can be cleaned up by a later replacement/deletion.
        }
      }
    });
    _mutationQueue = operation.catchError((Object _) {});
    return operation;
  }

  String _nextId(DateTime time) {
    String candidate;
    do {
      _idSequence += 1;
      final nonce = _idRandom.nextInt(1 << 32).toRadixString(36);
      candidate =
          '${time.microsecondsSinceEpoch.toRadixString(36)}-'
          '$_idSequence-$nonce';
    } while (_events.any((event) => event.id == candidate));
    return candidate;
  }

  String _nextCoverStorageId() {
    _coverSequence += 1;
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return 'media_${timestamp}_cover_$_coverSequence';
  }

  String _nextSoundStorageId() {
    _coverSequence += 1;
    final timestamp = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    return 'media_${timestamp}_sound_$_coverSequence';
  }

  static void _validateCoverInput({
    required List<int>? bytes,
    required String? extension,
    bool removeCover = false,
  }) {
    if ((bytes == null) != (extension == null)) {
      throw ArgumentError(
        'Cover bytes and extension must be provided together.',
      );
    }
    if (bytes != null && removeCover) {
      throw ArgumentError('A cover cannot be replaced and removed together.');
    }
  }

  static void _validateSoundInput({
    required List<int>? bytes,
    required String? extension,
    required String? name,
    bool removeSound = false,
  }) {
    if ((bytes == null) != (extension == null) ||
        (bytes == null) != (name == null)) {
      throw ArgumentError(
        'Sound bytes, extension, and name must be provided together.',
      );
    }
    if (bytes != null && removeSound) {
      throw ArgumentError('A sound cannot be replaced and removed together.');
    }
  }

  Future<void> _deleteCoverIfPresent(String? path) async {
    if (path != null) {
      await coverImageStore.delete(path);
    }
  }

  Future<void> _deleteSoundIfPresent(String? path) async {
    if (path != null) {
      await audioFileStore.delete(path);
    }
  }

  /// Deletes a managed cover only after the committed event list no longer
  /// references it. Imported events may legitimately share one resource path,
  /// so removing one event must never break another event's media.
  Future<void> _deleteCoverIfUnreferenced(String? path) async {
    if (path == null) {
      return;
    }
    if (_events.any((event) => event.coverImagePath == path)) {
      return;
    }
    await _deleteCoverIfPresent(path);
  }

  Future<void> _deleteSoundIfUnreferenced(String? path) async {
    if (path == null) {
      return;
    }
    if (_events.any((event) => event.soundPath == path)) {
      return;
    }
    await _deleteSoundIfPresent(path);
  }

  static CountdownEvent _newYearSample(DateTime now) {
    final year = now.year + 1;
    return CountdownEvent(
      id: 'welcome-new-year-$year',
      title: '新年',
      targetAt: DateTime(year),
      repeatRule: RepeatRule.yearly,
      emoji: '🎆',
      colorValue: 0xFF6750A4,
      createdAt: now,
      isPinned: true,
    );
  }

  void _notifySafely() {
    if (!_isDisposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _isDisposed = true;
    super.dispose();
  }
}
