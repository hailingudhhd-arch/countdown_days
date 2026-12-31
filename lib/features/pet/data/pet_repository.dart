import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class PetRepository {
  Future<PetCompanion?> load();

  Future<void> save(PetCompanion companion);
}

/// File-backed pet storage with the same atomic-write and backup guarantees
/// as the main countdown repository.
///
/// The historical `pet-companion.v1.json` filename is kept intentionally so an
/// upgrade never loses the user's companion. Versioning lives in the JSON
/// payload (`schemaVersion: 2`); legacy schema versions 1 and files without a
/// version marker remain readable.
class JsonFilePetRepository implements PetRepository {
  JsonFilePetRepository({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  static const _fileName = 'pet-companion.v1.json';
  static const _maximumSchemaVersion = 2;
  static const _unsupportedSchemaVersionPrefix =
      'Unsupported pet companion schema version';

  final Future<Directory> Function() _directoryProvider;
  Future<void> _operationQueue = Future<void>.value();

  @override
  Future<PetCompanion?> load() => _enqueue(_load);

  @override
  Future<void> save(PetCompanion companion) =>
      _enqueue(() => _write(companion));

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<PetCompanion?> _load() async {
    final files = await _files();
    final recovered = await _recoverTemporary(files);
    if (recovered != null) {
      return recovered;
    }

    if (await files.primary.exists()) {
      try {
        final companion = await _read(files.primary);
        return companion;
      } on FormatException catch (error) {
        // A newer pet schema must fail closed instead of silently loading an
        // older backup and then overwriting the newer primary on next save.
        if (_isUnsupportedSchemaVersionError(error)) {
          rethrow;
        }
        if (await files.backup.exists()) {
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

  Future<void> _write(PetCompanion companion) async {
    final files = await _files(createDirectory: true);
    final payload = jsonEncode(companion.toJson());
    await _checkNoFutureSchemaVersion(files.temporary);
    final hasPendingTemporary =
        await FileSystemEntity.type(files.temporary.path, followLinks: false) ==
        FileSystemEntityType.file;
    if (!await files.primary.exists()) {
      await _checkNoFutureSchemaVersion(files.backup);
    } else if (hasPendingTemporary) {
      await _checkNoFutureSchemaVersion(files.primary);
    }

    try {
      await deleteTemporaryArtifactQuietly(files.temporary);
      await files.temporary.writeAsString(payload, flush: true);
      final persisted = await files.temporary.readAsString();
      if (persisted != payload) {
        throw const FileSystemException('Pet state verification failed.');
      }
      _decode(persisted);

      if (await files.primary.exists()) {
        await _rotatePrimaryToBackup(files);
      }
      await files.temporary.rename(files.primary.path);
      final primaryPayload = await files.primary.readAsString();
      if (primaryPayload != payload) {
        throw const FileSystemException('Pet state verification failed.');
      }
      _decode(primaryPayload);
    } on Object {
      await _restorePrimaryFromBackupIfMissing(files);
      await deleteTemporaryArtifactQuietly(files.temporary);
      rethrow;
    }
  }

  Future<void> _rotatePrimaryToBackup(_PetFiles files) async {
    if (!await _isValidPetFile(files.primary)) {
      await _checkNoFutureSchemaVersion(files.primary);
      if (!await preserveDamagedRegularFile(files.primary)) {
        throw const FileSystemException(
          'Damaged pet companion could not be preserved.',
        );
      }
      await files.primary.delete();
      return;
    }
    if (await files.backup.exists()) {
      if (!await _isValidPetFile(files.backup)) {
        await _checkNoFutureSchemaVersion(files.backup);
      }
      if (!await _isValidPetFile(files.backup) &&
          !await preserveDamagedRegularFile(files.backup)) {
        throw const FileSystemException(
          'Damaged pet companion backup could not be preserved.',
        );
      }
      await files.backup.delete();
    }
    await files.primary.rename(files.backup.path);
  }

  Future<void> _restorePrimaryFromBackupIfMissing(_PetFiles files) async {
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
          return;
        } on Object {
          if (!await preserveDamagedRegularFile(files.primary)) {
            return;
          }
          await files.primary.delete();
        }
      } else if (primaryType != FileSystemEntityType.notFound) {
        return;
      }
      if (!await files.backup.exists()) {
        return;
      }
      final backupPayload = await files.backup.readAsString();
      _decode(backupPayload);
      await files.backup.copy(files.primary.path);
      final restoredPayload = await files.primary.readAsString();
      if (restoredPayload != backupPayload) {
        throw const FileSystemException('Restored pet companion differs.');
      }
      _decode(restoredPayload);
    } on Object {
      try {
        if (await files.primary.exists()) {
          await deleteTemporaryArtifactQuietly(files.primary);
        }
      } on Object {
        // Keep the original save failure and the verified backup intact.
      }
    }
  }

  Future<bool> _isValidPetFile(File file) async {
    try {
      await _read(file);
      return true;
    } on Object {
      return false;
    }
  }

  Future<PetCompanion?> _recoverTemporary(_PetFiles files) async {
    // Never follow a symlink left at the temporary path; only a regular file
    // may be promoted as crash recovery.
    if (await FileSystemEntity.type(files.temporary.path, followLinks: false) !=
        FileSystemEntityType.file) {
      return null;
    }
    if (await _futureSchemaVersionIn(files.primary) != null) {
      return null;
    }

    final PetCompanion temporaryCompanion;
    try {
      temporaryCompanion = await _read(files.temporary);
    } on FormatException {
      return null;
    }

    if (await files.primary.exists()) {
      var primaryIsValid = false;
      try {
        await _read(files.primary);
        primaryIsValid = true;
      } on FormatException catch (error) {
        if (_isUnsupportedSchemaVersionError(error)) {
          return null;
        }
        // The valid temporary file supersedes a corrupt primary file.
      }
      if (primaryIsValid) {
        await _rotatePrimaryToBackup(files);
      } else {
        if (!await preserveDamagedRegularFile(files.primary)) {
          return null;
        }
        await files.primary.delete();
      }
    }

    try {
      await files.temporary.rename(files.primary.path);
      return temporaryCompanion;
    } on Object {
      await _restorePrimaryFromBackupIfMissing(files);
      rethrow;
    }
  }

  Future<PetCompanion> _read(File file) async {
    return _decode(await file.readAsString());
  }

  PetCompanion _decode(String source) {
    final decoded = jsonDecode(source);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Pet companion data must be a JSON object.');
    }
    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion != null &&
        (schemaVersion is! int ||
            schemaVersion < 1 ||
            schemaVersion > _maximumSchemaVersion)) {
      throw FormatException('$_unsupportedSchemaVersionPrefix: $schemaVersion');
    }
    return PetCompanion.fromJson(decoded);
  }

  static bool _isUnsupportedSchemaVersionError(FormatException error) {
    return error.message.toString().startsWith(_unsupportedSchemaVersionPrefix);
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
        if (version is int && version > _maximumSchemaVersion) {
          return version;
        }
      }
    } on Object {
      // Malformed files follow the existing corruption-preservation paths.
    }
    return null;
  }

  Future<void> _checkNoFutureSchemaVersion(File file) async {
    final version = await _futureSchemaVersionIn(file);
    if (version != null) {
      throw FormatException('$_unsupportedSchemaVersionPrefix: $version');
    }
  }

  Future<_PetFiles> _files({bool createDirectory = false}) async {
    final root = await _directoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days',
    );
    if (createDirectory) {
      await directory.create(recursive: true);
    }
    final primaryPath = '${directory.path}${Platform.pathSeparator}$_fileName';
    return _PetFiles(
      primary: File(primaryPath),
      temporary: File('$primaryPath.tmp'),
      backup: File('$primaryPath.bak'),
    );
  }
}

class _PetFiles {
  const _PetFiles({
    required this.primary,
    required this.temporary,
    required this.backup,
  });

  final File primary;
  final File temporary;
  final File backup;
}

class MemoryPetRepository implements PetRepository {
  MemoryPetRepository({PetCompanion? initialCompanion})
    : _companion = initialCompanion;

  PetCompanion? _companion;

  @override
  Future<PetCompanion?> load() async => _companion;

  @override
  Future<void> save(PetCompanion companion) async {
    _companion = companion;
  }
}
