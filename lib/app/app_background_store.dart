import 'dart:collection';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';

const int maximumBackgroundBytes = 10 * 1024 * 1024;

/// Owns the one optional photograph used behind the whole application.
///
/// Keeping it separate from per-countdown cover files makes resetting the
/// global background safe and prevents a future countdown deletion from
/// affecting the chosen application background.
abstract interface class AppBackgroundStore {
  Future<String> save({required List<int> bytes, required String extension});

  /// Returns a readable managed path, restoring the previous image from its
  /// `.bak` copy when the primary file is missing or empty.
  Future<String?> recover(String path);

  /// Reads the current managed image bytes so a caller can restore them when a
  /// follow-up settings write fails. Returns null when the managed file is
  /// missing.
  Future<Uint8List?> read(String path);

  Future<void> delete(String path);
}

class FileAppBackgroundStore implements AppBackgroundStore {
  FileAppBackgroundStore({
    Future<Directory> Function()? directoryProvider,
    this.afterTemporaryWritten,
    this.afterTargetReplaced,
  }) : _directoryProvider =
           directoryProvider ?? getCountdownApplicationSupportDirectory;

  /// Test hooks used to inject read-back verification failures.
  final Future<void> Function(File temporary)? afterTemporaryWritten;
  final Future<void> Function(File target)? afterTargetReplaced;

  static const _safeExtensions = <String>{'jpg', 'jpeg', 'png'};

  final Future<Directory> Function() _directoryProvider;
  Future<void> _operationQueue = Future<void>.value();

  @override
  Future<String> save({required List<int> bytes, required String extension}) {
    final normalizedExtension = _validateExtension(extension);
    _validateBytes(bytes);
    final imageBytes = Uint8List.fromList(bytes);
    return _enqueue(() => _save(imageBytes, normalizedExtension));
  }

  @override
  Future<void> delete(String path) => _enqueue(() => _delete(path));

  @override
  Future<String?> recover(String path) => _enqueue(() => _recover(path));

  @override
  Future<Uint8List?> read(String path) => _enqueue(() => _read(path));

  Future<Uint8List?> _read(String path) async {
    final file = await _managedFile(path);
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type != FileSystemEntityType.file) {
      return null;
    }
    return file.readAsBytes();
  }

  Future<String> _save(Uint8List bytes, String extension) async {
    final directory = await _backgroundDirectory(create: true);
    final target = File(
      '${directory.path}${Platform.pathSeparator}custom-background.$extension',
    );
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');
    await _deleteQuietly(temporary);
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await afterTemporaryWritten?.call(temporary);
      final persistedTemporary = await temporary.readAsBytes();
      if (persistedTemporary.length != bytes.length ||
          !_bytesEqual(persistedTemporary, bytes)) {
        throw const FileSystemException('背景图片临时文件回读校验失败。');
      }
      if (await target.exists()) {
        await target.copy(backup.path);
      }
      try {
        await temporary.rename(target.path);
      } on FileSystemException {
        // Windows requires removing the destination before rename. Keep the
        // `.bak` copy until the replacement succeeds so a failure can restore
        // the previous background.
        if (await target.exists()) {
          await target.delete();
        }
        try {
          await temporary.rename(target.path);
        } on Object {
          try {
            if (!await target.exists() && await backup.exists()) {
              await backup.copy(target.path);
            }
          } on Object {
            // Preserve the original rename failure; the backup stays available
            // for the next recovery attempt.
          }
          rethrow;
        }
      }
      await afterTargetReplaced?.call(target);
      final persistedTarget = await target.readAsBytes();
      if (persistedTarget.length != bytes.length ||
          !_bytesEqual(persistedTarget, bytes)) {
        try {
          if (await backup.exists()) {
            await backup.copy(target.path);
          }
        } on Object {
          // Keep the verification failure; the backup remains recoverable.
        }
        throw const FileSystemException('背景图片写入回读校验失败。');
      }
    } on Object {
      await _deleteQuietly(temporary);
      rethrow;
    }

    for (final candidateExtension in _safeExtensions) {
      if (candidateExtension == extension) {
        continue;
      }
      final stale = File(
        '${directory.path}${Platform.pathSeparator}'
        'custom-background.$candidateExtension',
      );
      await _deleteQuietly(stale);
      await _deleteQuietly(File('${stale.path}.tmp'));
      await _deleteQuietly(File('${stale.path}.bak'));
    }
    return File(target.path).absolute.path;
  }

  static bool _bytesEqual(List<int> left, List<int> right) {
    for (var index = 0; index < left.length; index++) {
      if (left[index] != right[index]) {
        return false;
      }
    }
    return true;
  }

  static void _validateBytes(List<int> bytes) {
    if (bytes.isEmpty) {
      throw ArgumentError.value(
        bytes,
        'bytes',
        'Background image cannot be empty.',
      );
    }
    if (bytes.length > maximumBackgroundBytes) {
      throw const FormatException('背景图片不能超过 10 MB');
    }
  }

  static Future<void> _deleteQuietly(File file) =>
      deleteTemporaryArtifactQuietly(file);

  Future<File> _managedFile(String path) async {
    final directory = await _backgroundDirectory();
    final file = File(path).absolute;
    final expectedParent = Directory(directory.path).absolute.path;
    if (!_samePath(file.parent.path, expectedParent) ||
        !RegExp(
          r'^custom-background\.(jpg|jpeg|png)$',
          caseSensitive: false,
        ).hasMatch(file.uri.pathSegments.last)) {
      throw ArgumentError.value(
        path,
        'path',
        'Background path is not managed.',
      );
    }
    return file;
  }

  Future<void> _delete(String path) async {
    final file = await _managedFile(path);
    if (await file.exists()) {
      await file.delete();
    }
    await _deleteQuietly(File('${file.path}.bak'));
    await _deleteQuietly(File('${file.path}.tmp'));
  }

  Future<String?> _recover(String path) async {
    final file = await _managedFile(path);
    if (await _isUsableImageFile(file)) {
      return file.path;
    }
    final backup = File('${file.path}.bak');
    if (await _isUsableImageFile(backup)) {
      try {
        await _deleteQuietly(file);
        await backup.rename(file.path);
        await _deleteQuietly(File('${file.path}.tmp'));
        return file.path;
      } on FileSystemException {
        try {
          if (!await _isUsableImageFile(file) &&
              await _isUsableImageFile(backup)) {
            await backup.copy(file.path);
            return file.path;
          }
        } on FileSystemException {
          // Keep the original failure; the caller falls back to the default
          // background while the backup remains recoverable.
        }
        rethrow;
      }
    }
    await _deleteQuietly(File('${file.path}.tmp'));
    return null;
  }

  static Future<bool> _isUsableImageFile(File file) async {
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      return type == FileSystemEntityType.file && await file.length() > 0;
    } on FileSystemException {
      return false;
    }
  }

  Future<Directory> _backgroundDirectory({bool create = false}) async {
    final root = await _directoryProvider();
    final directory = Directory(
      '${root.absolute.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}backgrounds',
    );
    if (create) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final result = _operationQueue.then((_) => operation());
    _operationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  static String _validateExtension(String extension) {
    final value = extension.trim().toLowerCase().replaceFirst(
      RegExp(r'^\.'),
      '',
    );
    if (!_safeExtensions.contains(value)) {
      throw ArgumentError.value(
        extension,
        'extension',
        'Use a JPG or PNG image.',
      );
    }
    return value;
  }

  static bool _samePath(String first, String second) {
    return Platform.isWindows
        ? first.toLowerCase() == second.toLowerCase()
        : first == second;
  }
}

class MemoryAppBackgroundStore implements AppBackgroundStore {
  final Map<String, Uint8List> _images = <String, Uint8List>{};
  String? _currentPath;

  Map<String, Uint8List> get images => UnmodifiableMapView(_images);

  @override
  Future<String> save({
    required List<int> bytes,
    required String extension,
  }) async {
    final normalizedExtension = FileAppBackgroundStore._validateExtension(
      extension,
    );
    FileAppBackgroundStore._validateBytes(bytes);
    final path = 'memory://custom-background.$normalizedExtension';
    _images
      ..clear()
      ..[path] = Uint8List.fromList(bytes);
    _currentPath = path;
    return path;
  }

  @override
  Future<void> delete(String path) async {
    if (path != _currentPath) {
      throw ArgumentError.value(
        path,
        'path',
        'Background path is not managed.',
      );
    }
    _images.remove(path);
    _currentPath = null;
  }

  @override
  Future<String?> recover(String path) async {
    if (path != _currentPath || !_images.containsKey(path)) {
      return null;
    }
    return path;
  }

  @override
  Future<Uint8List?> read(String path) async {
    if (path != _currentPath) {
      throw ArgumentError.value(
        path,
        'path',
        'Background path is not managed.',
      );
    }
    final bytes = _images[path];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }
}
