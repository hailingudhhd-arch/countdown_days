import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:crypto/crypto.dart';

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
    this.afterTemporaryWritten,
    this.afterPrimaryReplaced,
  }) : _directoryProvider =
           directoryProvider ?? getCountdownApplicationSupportDirectory,
       _clock = clock ?? DateTime.now;

  /// Test hooks used to inject read-back verification failures after the
  /// temporary file is flushed or after it is renamed over the primary file.
  final Future<void> Function(File temporary)? afterTemporaryWritten;
  final Future<void> Function(File primary)? afterPrimaryReplaced;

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
  _ValidatedFile? _primaryValidation;
  _ValidatedFile? _backupValidation;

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
        final validated = await _readValidated(files.primary);
        _markPrimaryValidated(validated.validation);
        return validated.events;
      } on FormatException catch (error) {
        // A store written by a newer schema is not corruption: fail closed
        // instead of showing stale backup data or overwriting it on save.
        if (CountdownStoreCodec.isUnsupportedSchemaVersionError(error)) {
          rethrow;
        }
        _clearPrimaryValidation();
        if (await files.backup.exists()) {
          final validated = await _readValidated(files.backup);
          _markBackupValidated(validated.validation);
          return validated.events;
        }
        rethrow;
      }
    }

    if (await files.backup.exists()) {
      final validated = await _readValidated(files.backup);
      _markBackupValidated(validated.validation);
      return validated.events;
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

    // A leftover temporary file would be deleted below, and a missing primary
    // would let the replace path bypass rotation, so guard those two cheaply.
    // Existing primary/backup files are checked only when validation rejects
    // them, keeping the normal save path free of extra full-file reads.
    await _checkNoFutureSchemaVersion(files.temporary);
    final hasPendingTemporary =
        await FileSystemEntity.type(files.temporary.path, followLinks: false) ==
        FileSystemEntityType.file;
    if (!await files.primary.exists()) {
      await _checkNoFutureSchemaVersion(files.backup);
    } else if (hasPendingTemporary) {
      // The pending temporary may be the only current-schema recovery copy;
      // do not overwrite it when the primary belongs to a newer schema.
      await _checkNoFutureSchemaVersion(files.primary);
    }

    try {
      // A leftover temp entry may be a symlink or a directory. Remove a
      // regular file/link first so writes never follow an existing link, while
      // a directory still fails and is reported instead of being wiped.
      await deleteTemporaryArtifactQuietly(files.temporary);
      await files.temporary.writeAsString(payload, flush: true);
      await afterTemporaryWritten?.call(files.temporary);
      final temporaryPayload = await files.temporary.readAsString();
      if (temporaryPayload != payload) {
        throw const FileSystemException(
          'Countdown store temporary write verification failed.',
        );
      }
      CountdownStoreCodec.decode(temporaryPayload);
      if (await files.primary.exists()) {
        await _rotatePrimaryToBackup(files);
      }

      await files.temporary.rename(files.primary.path);
      await afterPrimaryReplaced?.call(files.primary);
      final persistedPayload = await files.primary.readAsString();
      if (persistedPayload != payload) {
        throw const FileSystemException(
          'Countdown store persisted write verification failed.',
        );
      }
      CountdownStoreCodec.decode(persistedPayload);
      _markPrimaryValidated(
        await _validationForPayload(files.primary, persistedPayload),
      );
      if (!await files.backup.exists()) {
        _clearBackupValidation();
      }
    } on Object {
      _clearPrimaryValidation();
      _clearBackupValidation();
      await _restorePrimaryFromBackupIfMissing(files);
      // A failed save must never leave a valid .tmp behind that a later load
      // would promote as if the save had succeeded.
      await deleteTemporaryArtifactQuietly(files.temporary);
      rethrow;
    }
  }

  Future<void> _rotatePrimaryToBackup(_RepositoryFiles files) async {
    final primaryValidation = await _resolveValidation(
      files.primary,
      _primaryValidation,
    );
    if (primaryValidation == null) {
      await _checkNoFutureSchemaVersion(files.primary);
      _clearPrimaryValidation();
      if (!await preserveDamagedRegularFile(files.primary)) {
        throw const FileSystemException(
          'Damaged countdown store could not be preserved.',
        );
      }
      await files.primary.delete();
      return;
    }
    _markPrimaryValidated(primaryValidation);

    if (await files.backup.exists()) {
      final backupValidation = await _resolveValidation(
        files.backup,
        _backupValidation,
      );
      if (backupValidation == null) {
        await _checkNoFutureSchemaVersion(files.backup);
        _clearBackupValidation();
        if (!await preserveDamagedRegularFile(files.backup)) {
          throw const FileSystemException(
            'Damaged countdown backup could not be preserved.',
          );
        }
      } else {
        _markBackupValidated(backupValidation);
      }
      await files.backup.delete();
    }
    await files.primary.rename(files.backup.path);
    final backupSignature = await _signature(files.backup);
    _markBackupValidated(
      backupSignature == null
          ? null
          : _ValidatedFile(
              signature: backupSignature,
              sha256Hex: primaryValidation.sha256Hex,
            ),
    );
    _clearPrimaryValidation();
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
    // Never rotate a future-schema primary into `.bak` or archive it as
    // corrupt while a pending temporary file exists.
    if (await _futureSchemaVersionIn(files.primary) != null) {
      return null;
    }

    final List<CountdownEvent> temporaryEvents;
    try {
      temporaryEvents = await _read(files.temporary);
    } on FormatException {
      return null;
    }

    if (await files.primary.exists()) {
      final primaryValidation = await _resolveValidation(files.primary, null);
      if (primaryValidation != null) {
        _markPrimaryValidated(primaryValidation);
        await _rotatePrimaryToBackup(files);
      } else {
        // The valid temporary file supersedes a corrupt primary file.
        _clearPrimaryValidation();
        if (!await preserveDamagedRegularFile(files.primary)) {
          // Leave the damaged primary and pending temporary file untouched;
          // the regular load path can still fall back to a valid .bak.
          return null;
        }
        await files.primary.delete();
      }
    }

    try {
      await files.temporary.rename(files.primary.path);
      _markPrimaryValidated(await _validationForFile(files.primary));
      return temporaryEvents;
    } on Object {
      _clearPrimaryValidation();
      _clearBackupValidation();
      await _restorePrimaryFromBackupIfMissing(files);
      rethrow;
    }
  }

  void _markPrimaryValidated(_ValidatedFile? validation) {
    _primaryValidation = validation;
  }

  void _markBackupValidated(_ValidatedFile? validation) {
    _backupValidation = validation;
  }

  void _clearPrimaryValidation() {
    _primaryValidation = null;
  }

  void _clearBackupValidation() {
    _backupValidation = null;
  }

  Future<int?> _futureSchemaVersionIn(File file) async {
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type != FileSystemEntityType.file) {
        return null;
      }
      final raw = await file.readAsString();
      final normalized = raw.startsWith('\uFEFF') ? raw.substring(1) : raw;
      final decoded = jsonDecode(normalized);
      if (decoded is Map) {
        final version = decoded['schemaVersion'];
        if (version is int && version > currentSchemaVersion) {
          return version;
        }
      }
    } on Object {
      // Malformed or unreadable files are handled by the normal recovery and
      // corruption-preservation paths; only a valid future version blocks IO.
    }
    return null;
  }

  Future<void> _checkNoFutureSchemaVersion(File file) async {
    final version = await _futureSchemaVersionIn(file);
    if (version != null) {
      throw FormatException(
        '${CountdownStoreCodec.unsupportedSchemaVersionPrefix}: $version',
      );
    }
  }

  Future<_FileSignature?> _signature(File file) async {
    try {
      final stat = await file.stat();
      if (stat.type != FileSystemEntityType.file) {
        return null;
      }
      return (
        modifiedMicros: stat.modified.microsecondsSinceEpoch,
        changedMicros: stat.changed.microsecondsSinceEpoch,
        size: stat.size,
      );
    } on FileSystemException {
      return null;
    }
  }

  Future<_ValidatedFile?> _validationForPayload(
    File file,
    String payload,
  ) async {
    final signature = await _signature(file);
    if (signature == null) {
      return null;
    }
    return _ValidatedFile(
      signature: signature,
      sha256Hex: sha256.convert(utf8.encode(payload)).toString(),
    );
  }

  Future<_ValidatedFile?> _validationForFile(File file) async {
    try {
      return await _validationForPayload(file, await file.readAsString());
    } on Object {
      return null;
    }
  }

  /// Reuses a cached validation only when metadata still matches AND the
  /// current bytes hash to the previously validated payload digest. The
  /// signature alone is never trusted: an external writer can preserve both
  /// file size and modification time. Any mismatch falls back to a full
  /// schema/checksum decode.
  Future<_ValidatedFile?> _resolveValidation(
    File file,
    _ValidatedFile? cached,
  ) async {
    if (cached != null) {
      final signature = await _signature(file);
      if (signature != null && signature == cached.signature) {
        try {
          final digest = sha256.convert(await file.readAsBytes()).toString();
          if (digest == cached.sha256Hex) {
            return cached;
          }
        } on Object {
          // Fall through to a full read so the caller reports corruption or
          // preserves the damaged file instead of trusting stale metadata.
        }
      }
    }
    try {
      final payload = await file.readAsString();
      CountdownStoreCodec.decode(payload);
      return await _validationForPayload(file, payload);
    } on Object {
      return null;
    }
  }

  Future<({List<CountdownEvent> events, _ValidatedFile? validation})>
  _readValidated(File file) async {
    final payload = await file.readAsString();
    final events = CountdownStoreCodec.decode(payload).events;
    return (
      events: events,
      validation: await _validationForPayload(file, payload),
    );
  }

  Future<void> _restorePrimaryFromBackupIfMissing(
    _RepositoryFiles files,
  ) async {
    try {
      if (await _futureSchemaVersionIn(files.primary) != null) {
        return;
      }
      final primaryType = await FileSystemEntity.type(
        files.primary.path,
        followLinks: false,
      );
      if (primaryType == FileSystemEntityType.file) {
        try {
          await _read(files.primary);
          // A valid primary written by this save (or still untouched) must
          // never be replaced by an older backup after a late failure.
          return;
        } on Object {
          if (!await preserveDamagedRegularFile(files.primary)) {
            return;
          }
          await files.primary.delete();
        }
      } else if (primaryType != FileSystemEntityType.notFound) {
        // A directory or symlink at the primary path is not ours to replace.
        return;
      }
      if (!await files.backup.exists()) {
        return;
      }
      final backupPayload = await files.backup.readAsString();
      CountdownStoreCodec.decode(backupPayload);
      await files.backup.copy(files.primary.path);
      final restoredPayload = await files.primary.readAsString();
      if (restoredPayload != backupPayload) {
        throw const FileSystemException('Restored countdown store differs.');
      }
      CountdownStoreCodec.decode(restoredPayload);
      _markPrimaryValidated(
        await _validationForPayload(files.primary, restoredPayload),
      );
      _markBackupValidated(
        await _validationForPayload(files.backup, backupPayload),
      );
    } on Object {
      _clearPrimaryValidation();
      _clearBackupValidation();
      try {
        if (await files.primary.exists()) {
          await deleteTemporaryArtifactQuietly(files.primary);
        }
      } on Object {
        // Keep the original save failure and the verified backup intact.
      }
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

typedef _FileSignature = ({int modifiedMicros, int changedMicros, int size});

class _ValidatedFile {
  const _ValidatedFile({required this.signature, required this.sha256Hex});

  final _FileSignature signature;
  final String sha256Hex;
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
