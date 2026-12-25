import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class PetRepository {
  Future<PetCompanion?> load();

  Future<void> save(PetCompanion companion);
}

class JsonFilePetRepository implements PetRepository {
  JsonFilePetRepository({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  static const _fileName = 'pet-companion.v1.json';

  final Future<Directory> Function() _directoryProvider;
  Future<void> _writeQueue = Future<void>.value();

  @override
  Future<PetCompanion?> load() async {
    await _writeQueue;
    final file = await _file();
    if (!await file.exists()) {
      return null;
    }
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      return PetCompanion.fromJson(decoded);
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  @override
  Future<void> save(PetCompanion companion) {
    final operation = _writeQueue.then((_) async {
      final file = await _file(createDirectory: true);
      await file.writeAsString(jsonEncode(companion.toJson()), flush: true);
    });
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<File> _file({bool createDirectory = false}) async {
    final root = await _directoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days',
    );
    if (createDirectory) {
      await directory.create(recursive: true);
    }
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }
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
