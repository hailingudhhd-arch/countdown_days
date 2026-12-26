import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:crypto/crypto.dart';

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

  /// Schema written by this build. Version 1 stores remain readable and are
  /// upgraded atomically on the next successful save.
  static const int currentSchemaVersion = 2;
  static const int legacySchemaVersion = 1;
  static const String _checksumAlgorithm = 'sha256';
  static const String _fileName = 'countdowns.v1.json';
  static final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');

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
    final rawEvents = events
        .map((event) => event.toJson())
        .toList(growable: false);
    final payload = jsonEncode(<String, Object>{
      'schemaVersion': currentSchemaVersion,
      'integrity': <String, Object>{
        'algorithm': _checksumAlgorithm,
        'digest': _digestFor(rawEvents),
      },
      'events': rawEvents,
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
    final schemaVersion = decoded['schemaVersion'];
    if (schemaVersion != currentSchemaVersion &&
        schemaVersion != legacySchemaVersion) {
      throw FormatException(
        'Unsupported countdown schema version: $schemaVersion',
      );
    }

    final rawEvents = decoded['events'];
    if (rawEvents is! List<Object?>) {
      throw const FormatException('Countdown store events must be a list.');
    }
    if (schemaVersion == currentSchemaVersion) {
      _verifyIntegrity(decoded, rawEvents);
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

  static void _verifyIntegrity(
    Map<String, dynamic> decoded,
    List<Object?> rawEvents,
  ) {
    final integrity = decoded['integrity'];
    if (integrity is! Map) {
      throw const FormatException(
        'Countdown store integrity metadata is missing.',
      );
    }
    final algorithm = integrity['algorithm'];
    if (algorithm != _checksumAlgorithm) {
      throw FormatException(
        'Unsupported countdown integrity algorithm: $algorithm',
      );
    }
    final digest = integrity['digest'];
    if (digest is! String || !_sha256Pattern.hasMatch(digest)) {
      throw const FormatException(
        'Countdown store integrity digest is malformed.',
      );
    }
    if (_digestFor(rawEvents) != digest) {
      throw const FormatException('Countdown store integrity check failed.');
    }
  }

  /// Stable SHA-256 over a canonical JSON encoding (object keys sorted at
  /// every depth), so harmless whitespace or key-order differences do not
  /// break integrity while any edited value does.
  static String _digestFor(Object? value) {
    final canonical = _canonicalJson(value);
    return sha256.convert(utf8.encode(canonical)).toString();
  }

  static String _canonicalJson(Object? value) {
    if (value == null || value is num || value is bool || value is String) {
      return jsonEncode(value);
    }
    if (value is List) {
      return '[${value.map(_canonicalJson).join(',')}]';
    }
    if (value is Map) {
      final entries =
          value.entries
              .map(
                (entry) => MapEntry<String, Object?>(
                  entry.key.toString(),
                  entry.value,
                ),
              )
              .toList(growable: false)
            ..sort((left, right) => left.key.compareTo(right.key));
      return '{${entries.map((entry) => '${jsonEncode(entry.key)}:${_canonicalJson(entry.value)}').join(',')}}';
    }
    throw FormatException(
      'Countdown store contains an unsupported JSON value: ${value.runtimeType}',
    );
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
