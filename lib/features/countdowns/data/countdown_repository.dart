import 'dart:async';

import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class CountdownRepository {
  /// Returns `null` when the app has never created its event store.
  Future<List<CountdownEvent>?> load();

  Future<void> save(List<CountdownEvent> events);

  /// Writes a checksummed snapshot outside the active store and returns its
  /// path, or `null` when the repository cannot expose a file path.
  ///
  /// Used before destructive operations such as a full JSON import.
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  });
}

typedef CountdownDirectoryProvider = Future<Directory> Function();

class JsonFileCountdownRepository implements CountdownRepository {
  JsonFileCountdownRepository({
    CountdownDirectoryProvider? directoryProvider,
    DateTime Function()? clock,
  }) : _directoryProvider =
           directoryProvider ?? getCountdownApplicationSupportDirectory,
       _clock = clock ?? DateTime.now;

  /// Schema written by this build. Version 1 stores remain readable and are
  /// upgraded atomically on the next successful save.
  static const int currentSchemaVersion =
      CountdownStoreCodec.currentSchemaVersion;
  static const int legacySchemaVersion =
      CountdownStoreCodec.legacySchemaVersion;
  // The on-disk name predates schemaVersion 2 and is kept for backwards
  // compatibility with existing installations. The schema version inside the
  // file is authoritative; renaming it would orphan existing user data.
  static const String _fileName = 'countdowns.v1.json';
  static const int _maximumSnapshotsPerReason = 10;

  final CountdownDirectoryProvider _directoryProvider;
  final DateTime Function() _clock;
  Future<void> _operationQueue = Future<void>.value();
  bool _primaryNeedsRecovery = false;

  @override
  Future<List<CountdownEvent>?> load() => _enqueue(_load);

  Future<List<CountdownEvent>?> _load() async {
    final files = await _files();
    final recoveredEvents = await _recoverTemporary(files);
    if (recoveredEvents != null) {
      return recoveredEvents;
    }

    if (await files.primary.exists()) {
      try {
        final events = await _read(files.primary);
        _primaryNeedsRecovery = false;
        return events;
      } on FormatException {
        if (await files.backup.exists()) {
          _primaryNeedsRecovery = true;
          return _read(files.backup);
        }
        rethrow;
      }
    }

    if (await files.backup.exists()) {
      return _read(files.backup);
    }
    return null;
  }

  @override
  Future<void> save(List<CountdownEvent> events) {
    final snapshot = List<CountdownEvent>.unmodifiable(events);
    return _enqueue(() => _write(snapshot));
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) {
    final snapshot = List<CountdownEvent>.unmodifiable(events);
    return _enqueue(() => _writeBackupSnapshot(snapshot, reason));
  }

  /// Serializes reads and writes so startup/load can never observe a save in
  /// progress and later writes cannot interleave with a pending read.
  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<void> _write(List<CountdownEvent> events) async {
    final files = await _files(createDirectory: true);
    final payload = CountdownStoreCodec.encode(events);

    try {
      // A leftover temp entry may be a symlink or a directory. Remove a
      // regular file/link first so writes never follow an existing link, while
      // a directory still fails and is reported instead of being wiped.
      await deleteTemporaryArtifactQuietly(files.temporary);
      await files.temporary.writeAsString(payload, flush: true);
      if (await files.primary.exists()) {
        if (_primaryNeedsRecovery) {
          await files.primary.delete();
        } else {
          if (await files.backup.exists()) {
            await files.backup.delete();
          }
          await files.primary.rename(files.backup.path);
        }
      }

      await files.temporary.rename(files.primary.path);
      _primaryNeedsRecovery = false;
    } on Object {
      try {
        if (!await files.primary.exists() && await files.backup.exists()) {
          await files.backup.copy(files.primary.path);
        }
      } on FileSystemException {
        // Recovery from the .bak file remains available on the next load.
      }
      // A failed save must never leave a valid .tmp behind that a later load
      // would promote as if the save had succeeded.
      await deleteTemporaryArtifactQuietly(files.temporary);
      rethrow;
    }
  }

  Future<List<CountdownEvent>?> _recoverTemporary(
    _RepositoryFiles files,
  ) async {
    // Only a regular temporary file is eligible for crash recovery. Following
    // a symlink here could promote an external file into the active store.
    if (await FileSystemEntity.type(files.temporary.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }

    final List<CountdownEvent> temporaryEvents;
    try {
      temporaryEvents = await _read(files.temporary);
    } on FormatException {
      return null;
    }

    if (await files.primary.exists()) {
      var primaryIsValid = false;
      try {
        await _read(files.primary);
        primaryIsValid = true;
      } on FormatException {
        // The valid temporary file supersedes a corrupt primary file.
      }

      if (primaryIsValid) {
        if (await files.backup.exists()) {
          await files.backup.delete();
        }
        await files.primary.rename(files.backup.path);
      } else {
        await files.primary.delete();
      }
    }

    try {
      await files.temporary.rename(files.primary.path);
      _primaryNeedsRecovery = false;
      return temporaryEvents;
    } on Object {
      if (!await files.primary.exists() && await files.backup.exists()) {
        await files.backup.copy(files.primary.path);
      }
      rethrow;
    }
  }

  Future<List<CountdownEvent>> _read(File file) async {
    return CountdownStoreCodec.decode(await file.readAsString()).events;
  }

  Future<String> _writeBackupSnapshot(
    List<CountdownEvent> events,
    String reason,
  ) async {
    final files = await _files(createDirectory: true);
    final backupDirectory = Directory(
      '${files.primary.parent.path}${Platform.pathSeparator}backups',
    );
    await backupDirectory.create(recursive: true);
    final safeReason = _sanitizeReason(reason);
    final timestamp = _snapshotTimestamp(_clock().toUtc());
    final path =
        '${backupDirectory.path}${Platform.pathSeparator}'
        '$safeReason-$timestamp.json';
    final temporary = File('$path.tmp');
    try {
      final payload = CountdownStoreCodec.encode(events);
      await deleteTemporaryArtifactQuietly(temporary);
      await temporary.writeAsString(payload, flush: true);
      final persisted = await temporary.readAsString();
      if (persisted != payload) {
        throw const FileSystemException('Backup snapshot verification failed.');
      }
      CountdownStoreCodec.decode(persisted);
      await temporary.rename(path);
    } on Object {
      await deleteTemporaryArtifactQuietly(temporary);
      rethrow;
    }
    await _pruneBackupSnapshots(backupDirectory, safeReason);
    return path;
  }

  Future<void> _pruneBackupSnapshots(
    Directory backupDirectory,
    String reason,
  ) async {
    try {
      final prefix = '$reason-';
      final snapshots = await backupDirectory
          .list()
          .where((entity) => entity is File)
          .cast<File>()
          .where((file) {
            final name = file.uri.pathSegments.last;
            return name.startsWith(prefix) &&
                name.endsWith('.json') &&
                !name.endsWith('.tmp');
          })
          .toList();
      snapshots.sort((left, right) => right.path.compareTo(left.path));
      for (final stale in snapshots.skip(_maximumSnapshotsPerReason)) {
        try {
          await stale.delete();
        } on FileSystemException {
          // A stale snapshot is harmless; never fail an import over cleanup.
        }
      }
    } on FileSystemException {
      // Cleanup is best-effort.
    }
  }

  static String _sanitizeReason(String reason) {
    final sanitized = reason
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9-]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return sanitized.isEmpty ? 'backup' : sanitized;
  }

  static String _snapshotTimestamp(DateTime time) {
    String two(int value) => value.toString().padLeft(2, '0');
    String three(int value) => value.toString().padLeft(3, '0');
    String six(int value) => value.toString().padLeft(6, '0');
    return '${time.year.toString().padLeft(4, '0')}'
        '${two(time.month)}${two(time.day)}-'
        '${two(time.hour)}${two(time.minute)}${two(time.second)}-'
        '${three(time.millisecond)}${six(time.microsecond)}';
  }

  Future<_RepositoryFiles> _files({bool createDirectory = false}) async {
    final root = await _directoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days',
    );
    if (createDirectory) {
      await directory.create(recursive: true);
    }

    final primary = File(
      '${directory.path}${Platform.pathSeparator}$_fileName',
    );
    return _RepositoryFiles(
      primary: primary,
      backup: File('${primary.path}.bak'),
      temporary: File('${primary.path}.tmp'),
    );
  }
}

class MemoryCountdownRepository implements CountdownRepository {
  MemoryCountdownRepository({List<CountdownEvent>? initialEvents})
    : _events = initialEvents == null
          ? null
          : List<CountdownEvent>.of(initialEvents);

  List<CountdownEvent>? _events;
  Future<void> _operationQueue = Future<void>.value();
  final List<List<CountdownEvent>> backupSnapshots = <List<CountdownEvent>>[];

  @override
  Future<List<CountdownEvent>?> load() => _enqueue(() async {
    final events = _events;
    return events == null ? null : List<CountdownEvent>.of(events);
  });

  @override
  Future<void> save(List<CountdownEvent> events) {
    final snapshot = List<CountdownEvent>.of(events);
    return _enqueue(() async {
      _events = snapshot;
    });
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) {
    final snapshot = List<CountdownEvent>.of(events);
    return _enqueue(() async {
      backupSnapshots.add(snapshot);
      return 'memory://countdown_days/$reason-${backupSnapshots.length}.json';
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }
}

class _RepositoryFiles {
  const _RepositoryFiles({
    required this.primary,
    required this.backup,
    required this.temporary,
  });

  final File primary;
  final File backup;
  final File temporary;
}
