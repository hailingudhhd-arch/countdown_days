import 'dart:collection';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class AudioFileStore {
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  });

  Future<void> delete(String path);
}

typedef AudioDirectoryProvider = Future<Directory> Function();

class FileAudioFileStore implements AudioFileStore {
  FileAudioFileStore({AudioDirectoryProvider? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  final AudioDirectoryProvider _directoryProvider;
  Future<void> _operationQueue = Future<void>.value();

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) {
    final safeEventId = _validatedEventId(eventId);
    final safeExtension = _normalizedExtension(extension);
    final byteSnapshot = _byteSnapshot(bytes);
    return _enqueue(
      () => _save(
        eventId: safeEventId,
        bytes: byteSnapshot,
        extension: safeExtension,
      ),
    );
  }

  @override
  Future<void> delete(String path) => _enqueue(() => _delete(path));

  Future<String> _save({
    required String eventId,
    required Uint8List bytes,
    required String extension,
  }) async {
    final sounds = await _soundsDirectory(create: true);
    final target = File(
      '${sounds.path}${Platform.pathSeparator}$eventId.$extension',
    );
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');

    await temporary.writeAsBytes(bytes, flush: true);
    try {
      if (await backup.exists()) {
        await backup.delete();
      }
      if (await target.exists()) {
        await target.rename(backup.path);
      }
      await temporary.rename(target.path);
    } on Object {
      if (!await target.exists() && await backup.exists()) {
        await backup.rename(target.path);
      }
      if (await temporary.exists()) {
        await temporary.delete();
      }
      rethrow;
    }

    if (await backup.exists()) {
      await backup.delete();
    }
    await _deleteOtherExtensions(
      sounds: sounds,
      eventId: eventId,
      retainedExtension: extension,
    );
    return _normalizedAbsoluteFilePath(target.path);
  }

  Future<void> _delete(String path) async {
    final sounds = await _soundsDirectory();
    final candidatePath = _normalizedAbsoluteFilePath(path);
    final candidate = File(candidatePath);
    final parent = _normalizedAbsoluteDirectoryPath(candidate.parent.path);
    final soundsPath = _normalizedAbsoluteDirectoryPath(sounds.path);
    if (!_samePath(parent, soundsPath)) {
      throw ArgumentError.value(
        path,
        'path',
        'Audio deletion is restricted to the managed sounds directory.',
      );
    }
    _validateManagedFileName(_fileName(candidatePath), originalPath: path);
    if (await candidate.exists()) {
      await candidate.delete();
    }
  }

  Future<Directory> _soundsDirectory({bool create = false}) async {
    final root = await _directoryProvider();
    final sounds = Directory(
      '${_normalizedAbsoluteDirectoryPath(root.path)}'
      '${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}sounds',
    );
    if (create) {
      await sounds.create(recursive: true);
    }
    return sounds;
  }

  Future<void> _deleteOtherExtensions({
    required Directory sounds,
    required String eventId,
    required String retainedExtension,
  }) async {
    for (final extension in _allowedExtensions) {
      if (extension == retainedExtension) {
        continue;
      }
      final stale = File(
        '${sounds.path}${Platform.pathSeparator}$eventId.$extension',
      );
      if (await stale.exists()) {
        await stale.delete();
      }
    }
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

class MemoryAudioFileStore implements AudioFileStore {
  static const _root = 'memory://countdown_days/sounds/';

  final Map<String, Uint8List> _sounds = <String, Uint8List>{};

  Map<String, Uint8List> get sounds => UnmodifiableMapView<String, Uint8List>(
    _sounds.map(
      (path, bytes) =>
          MapEntry<String, Uint8List>(path, Uint8List.fromList(bytes)),
    ),
  );

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) async {
    final safeEventId = _validatedEventId(eventId);
    final safeExtension = _normalizedExtension(extension);
    final path = '$_root$safeEventId.$safeExtension';
    _sounds.removeWhere(
      (candidate, _) =>
          candidate.startsWith('$_root$safeEventId.') && candidate != path,
    );
    _sounds[path] = _byteSnapshot(bytes);
    return path;
  }

  @override
  Future<void> delete(String path) async {
    if (!path.startsWith(_root)) {
      throw ArgumentError.value(path, 'path', 'Audio path is not managed.');
    }
    final fileName = path.substring(_root.length);
    if (fileName.contains('/') || fileName.contains(r'\')) {
      throw ArgumentError.value(path, 'path', 'Audio path is not managed.');
    }
    _validateManagedFileName(fileName, originalPath: path);
    _sounds.remove(path);
  }
}

const Set<String> _allowedExtensions = <String>{
  'mp3',
  'wav',
  'm4a',
  'aac',
  'ogg',
};

const int maximumAudioBytes = 50 * 1024 * 1024;

final RegExp _safeEventIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

String _validatedEventId(String eventId) {
  final candidate = eventId.trim();
  if (candidate.isEmpty ||
      candidate.length > 128 ||
      !_safeEventIdPattern.hasMatch(candidate)) {
    throw ArgumentError.value(eventId, 'eventId', 'Audio event ID is invalid.');
  }
  return candidate;
}

String _normalizedExtension(String extension) {
  var candidate = extension.trim().toLowerCase();
  if (candidate.startsWith('.')) {
    candidate = candidate.substring(1);
  }
  if (!_allowedExtensions.contains(candidate)) {
    throw ArgumentError.value(
      extension,
      'extension',
      'Supported audio extensions are mp3, wav, m4a, aac, and ogg.',
    );
  }
  return candidate;
}

Uint8List _byteSnapshot(List<int> bytes) {
  if (bytes.length > maximumAudioBytes) {
    throw ArgumentError.value(
      bytes.length,
      'bytes',
      'Audio file is too large.',
    );
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      throw RangeError.range(byte, 0, 255, 'bytes');
    }
  }
  return Uint8List.fromList(bytes);
}

void _validateManagedFileName(String fileName, {required String originalPath}) {
  final separatorIndex = fileName.lastIndexOf('.');
  if (separatorIndex <= 0 || separatorIndex == fileName.length - 1) {
    throw ArgumentError.value(
      originalPath,
      'path',
      'Audio file name is invalid.',
    );
  }
  _validatedEventId(fileName.substring(0, separatorIndex));
  _normalizedExtension(fileName.substring(separatorIndex + 1));
}

String _normalizedAbsoluteFilePath(String path) {
  if (path.trim().isEmpty) {
    throw ArgumentError.value(path, 'path', 'Audio path cannot be empty.');
  }
  return _normalizePath(File(path).absolute.path);
}

String _normalizedAbsoluteDirectoryPath(String path) {
  if (path.trim().isEmpty) {
    throw ArgumentError.value(path, 'path', 'Directory path cannot be empty.');
  }
  return _normalizePath(Directory(path).absolute.path);
}

String _normalizePath(String path) {
  return Uri.file(
    path,
    windows: Platform.isWindows,
  ).normalizePath().toFilePath(windows: Platform.isWindows);
}

String _fileName(String path) {
  final separatorIndex = path.lastIndexOf(Platform.pathSeparator);
  return separatorIndex == -1 ? path : path.substring(separatorIndex + 1);
}

bool _samePath(String left, String right) {
  if (Platform.isWindows) {
    return left.toLowerCase() == right.toLowerCase();
  }
  return left == right;
}
