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

  final Future<Directory> Function() _directoryProvider;
  Future<void> _operationQueue = Future<void>.value();
  bool _primaryNeedsRecovery = false;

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
        _primaryNeedsRecovery = false;
        return companion;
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

  Future<void> _write(PetCompanion companion) async {
    final files = await _files(createDirectory: true);
    final payload = jsonEncode(companion.toJson());

    try {
      await deleteTemporaryArtifactQuietly(files.temporary);
      await files.temporary.writeAsString(payload, flush: true);
      final persisted = await files.temporary.readAsString();
      if (persisted != payload) {
        throw const FileSystemException('Pet state verification failed.');
      }
      _decode(persisted);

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
      await deleteTemporaryArtifactQuietly(files.temporary);
      rethrow;
    }
  }

  Future<PetCompanion?> _recoverTemporary(_PetFiles files) async {
    // Never follow a symlink left at the temporary path; only a regular file
    // may be promoted as crash recovery.
    if (await FileSystemEntity.type(files.temporary.path, followLinks: false) !=
        FileSystemEntityType.file) {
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
      return temporaryCompanion;
    } on Object {
      try {
        if (!await files.primary.exists() && await files.backup.exists()) {
          await files.backup.copy(files.primary.path);
        }
      } on FileSystemException {
        // Recovery from the .bak file remains available on the next load.
      }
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
      throw FormatException(
        'Unsupported pet companion schema version: $schemaVersion',
      );
    }
    return PetCompanion.fromJson(decoded);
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
