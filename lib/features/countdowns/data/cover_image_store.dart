import 'dart:collection';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class CoverImageStore {
  /// Saves [bytes] as the cover for [eventId] and returns its absolute path.
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  });

  /// Deletes a cover previously returned by [save].
  ///
  /// Implementations must reject paths outside their managed cover directory.
  Future<void> delete(String path);
}

typedef CoverImageDirectoryProvider = Future<Directory> Function();

class FileCoverImageStore implements CoverImageStore {
  FileCoverImageStore({CoverImageDirectoryProvider? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  final CoverImageDirectoryProvider _directoryProvider;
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
  Future<void> delete(String path) {
    return _enqueue(() => _delete(path));
  }

  Future<String> _save({
    required String eventId,
    required Uint8List bytes,
    required String extension,
  }) async {
    final covers = await _coversDirectory(create: true);
    final target = File(
      '${covers.path}${Platform.pathSeparator}$eventId.$extension',
    );
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');

    await temporary.writeAsBytes(bytes, flush: true);

    try {
      await _recoverBackup(target: target, backup: backup);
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
      covers: covers,
      eventId: eventId,
      retainedExtension: extension,
    );
    return _normalizedAbsoluteFilePath(target.path);
  }

  Future<void> _delete(String path) async {
    final covers = await _coversDirectory();
    final candidatePath = _normalizedAbsoluteFilePath(path);
    final candidate = File(candidatePath);
    final candidateParent = _normalizedAbsoluteDirectoryPath(
      candidate.parent.path,
    );
    final coversPath = _normalizedAbsoluteDirectoryPath(covers.path);

    if (!_samePath(candidateParent, coversPath)) {
      throw ArgumentError.value(
        path,
        'path',
        'Cover deletion is restricted to the managed covers directory.',
      );
    }
    _validateManagedFileName(_fileName(candidatePath), originalPath: path);

    if (await candidate.exists()) {
      await candidate.delete();
    }
  }

  Future<Directory> _coversDirectory({bool create = false}) async {
    final root = await _directoryProvider();
    final covers = Directory(
      '${_normalizedAbsoluteDirectoryPath(root.path)}'
      '${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}covers',
    );
    if (create) {
      await covers.create(recursive: true);
    }
    return covers;
  }

  Future<void> _recoverBackup({
    required File target,
    required File backup,
  }) async {
    if (!await backup.exists()) {
      return;
    }
    if (await target.exists()) {
      await backup.delete();
    } else {
      await backup.rename(target.path);
    }
  }

  Future<void> _deleteOtherExtensions({
    required Directory covers,
    required String eventId,
    required String retainedExtension,
  }) async {
    for (final extension in _allowedExtensions) {
      if (extension == retainedExtension) {
        continue;
      }
      final staleCover = File(
        '${covers.path}${Platform.pathSeparator}$eventId.$extension',
      );
      if (await staleCover.exists()) {
        await staleCover.delete();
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

/// A deterministic cover store for controller and widget tests.
class MemoryCoverImageStore implements CoverImageStore {
  static final String _root = Platform.isWindows
      ? 'C:${Platform.pathSeparator}memory${Platform.pathSeparator}'
            'countdown_days${Platform.pathSeparator}covers'
            '${Platform.pathSeparator}'
      : '${Platform.pathSeparator}memory${Platform.pathSeparator}'
            'countdown_days${Platform.pathSeparator}covers'
            '${Platform.pathSeparator}';

  final Map<String, Uint8List> _images = <String, Uint8List>{};

  Map<String, Uint8List> get images {
    return UnmodifiableMapView<String, Uint8List>(
      _images.map(
        (path, bytes) =>
            MapEntry<String, Uint8List>(path, Uint8List.fromList(bytes)),
      ),
    );
  }

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) async {
    final safeEventId = _validatedEventId(eventId);
    final safeExtension = _normalizedExtension(extension);
    final path = '$_root$safeEventId.$safeExtension';

    _images.removeWhere(
      (candidate, _) =>
          candidate.startsWith('$_root$safeEventId.') && candidate != path,
    );
    _images[path] = _byteSnapshot(bytes);
    return path;
  }

  @override
  Future<void> delete(String path) async {
    if (!path.startsWith(_root)) {
      throw ArgumentError.value(
        path,
        'path',
        'Cover deletion is restricted to the memory covers directory.',
      );
    }
    final fileName = path.substring(_root.length);
    if (fileName.contains('/') || fileName.contains(r'\')) {
      throw ArgumentError.value(path, 'path', 'Cover path is not managed.');
    }
    _validateManagedFileName(fileName, originalPath: path);
    _images.remove(path);
  }
}

const Set<String> _allowedExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'webp',
  'gif',
  'bmp',
};

final RegExp _safeEventIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

String _validatedEventId(String eventId) {
  final candidate = eventId.trim();
  if (candidate.isEmpty ||
      candidate.length > 128 ||
      !_safeEventIdPattern.hasMatch(candidate)) {
    throw ArgumentError.value(
      eventId,
      'eventId',
      'Event IDs may only contain 1-128 ASCII letters, digits, hyphens, and '
          'underscores.',
    );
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
      'Supported cover extensions are jpg, jpeg, png, webp, gif, and bmp.',
    );
  }
  return candidate;
}

Uint8List _byteSnapshot(List<int> bytes) {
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
      'Cover path does not have a managed file name.',
    );
  }
  _validatedEventId(fileName.substring(0, separatorIndex));
  _normalizedExtension(fileName.substring(separatorIndex + 1));
}

String _normalizedAbsoluteFilePath(String path) {
  if (path.trim().isEmpty) {
    throw ArgumentError.value(path, 'path', 'Cover path cannot be empty.');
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
