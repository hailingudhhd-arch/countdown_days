import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class CountdownRepository {
  /// Returns `null` when the app has never created its event store.
  Future<List<CountdownEvent>?> load();

  Future<void> save(List<CountdownEvent> events);
}

typedef CountdownDirectoryProvider = Future<Directory> Function();

class JsonFileCountdownRepository implements CountdownRepository {
  JsonFileCountdownRepository({CountdownDirectoryProvider? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  static const _schemaVersion = 1;
  static const _fileName = 'countdowns.v1.json';

  final CountdownDirectoryProvider _directoryProvider;
  Future<void> _writeQueue = Future<void>.value();
  bool _primaryNeedsRecovery = false;

  @override
  Future<List<CountdownEvent>?> load() async {
    await _writeQueue;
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
    final operation = _writeQueue.then((_) => _write(snapshot));
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<void> _write(List<CountdownEvent> events) async {
    final files = await _files(createDirectory: true);
    final payload = jsonEncode(<String, Object>{
      'schemaVersion': _schemaVersion,
      'events': events.map((event) => event.toJson()).toList(),
    });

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

    try {
      await files.temporary.rename(files.primary.path);
      _primaryNeedsRecovery = false;
    } on Object {
      if (!await files.primary.exists() && await files.backup.exists()) {
        await files.backup.copy(files.primary.path);
      }
      if (await files.temporary.exists()) {
        await files.temporary.delete();
      }
      rethrow;
    }
  }

  Future<List<CountdownEvent>?> _recoverTemporary(
    _RepositoryFiles files,
  ) async {
    if (!await files.temporary.exists()) {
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
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Countdown store must be a JSON object.');
    }
    if (decoded['schemaVersion'] != _schemaVersion) {
      throw FormatException(
        'Unsupported countdown schema version: ${decoded['schemaVersion']}',
      );
    }

    final rawEvents = decoded['events'];
    if (rawEvents is! List<Object?>) {
      throw const FormatException('Countdown store events must be a list.');
    }

    return rawEvents
        .map((rawEvent) {
          if (rawEvent is! Map<String, dynamic>) {
            throw const FormatException('A countdown event must be an object.');
          }
          return CountdownEvent.fromJson(rawEvent);
        })
        .toList(growable: false);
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

  @override
  Future<List<CountdownEvent>?> load() async {
    final events = _events;
    return events == null ? null : List<CountdownEvent>.of(events);
  }

  @override
  Future<void> save(List<CountdownEvent> events) async {
    _events = List<CountdownEvent>.of(events);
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
