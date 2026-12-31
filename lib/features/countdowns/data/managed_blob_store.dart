import 'dart:collection';
import 'dart:typed_data';

import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';

typedef BlobDirectoryProvider = Future<Directory> Function();

/// Shared atomic file storage for the app's private binary asset folders
/// (`countdown_days/sounds` and `countdown_days/covers`).
///
/// Writes are serialized, staged through a `.tmp` file, and rolled back from a
/// `.bak` file if swapping the new file in fails. Older files for the same
/// event with a different extension are removed after a successful save.
class ManagedFileStore {
  ManagedFileStore({
    required this.directoryProvider,
    required this.subdirectory,
    required this.allowedExtensions,
    required this.label,
    this.maximumBytes,
    this.afterTargetReplaced,
  });

  final BlobDirectoryProvider directoryProvider;
  final String subdirectory;
  final Set<String> allowedExtensions;
  final String label;
  final int? maximumBytes;

  /// Test-only seam to simulate storage corruption between rename and the
  /// mandatory read-back verification.
  final Future<void> Function(File target)? afterTargetReplaced;

  Future<void> _operationQueue = Future<void>.value();

  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) {
    final safeEventId = _validatedEventId(eventId, label);
    final safeExtension = _normalizedExtension(
      extension,
      allowedExtensions,
      label,
    );
    final byteSnapshot = _byteSnapshot(bytes, maximumBytes, label);
    return _enqueue(
      () => _save(
        eventId: safeEventId,
        bytes: byteSnapshot,
        extension: safeExtension,
      ),
    );
  }

  Future<void> delete(String path) => _enqueue(() => _delete(path));

  Future<Uint8List?> read(String path) => _enqueue(() => _read(path));

  Future<String> _save({
    required String eventId,
    required Uint8List bytes,
    required String extension,
  }) async {
    final directory = await _managedDirectory(create: true);
    final target = File(
      '${directory.path}${Platform.pathSeparator}$eventId.$extension',
    );
    final temporary = File('${target.path}.tmp');
    final backup = File('${target.path}.bak');
    var targetReplaced = false;

    try {
      await deleteTemporaryArtifactQuietly(temporary);
      await temporary.writeAsBytes(bytes, flush: true);
      await _recoverBackup(target: target, backup: backup);
      if (await target.exists()) {
        await target.rename(backup.path);
      }
      await temporary.rename(target.path);
      targetReplaced = true;
      await afterTargetReplaced?.call(target);
      // A successful rename does not prove the bytes are intact (truncated
      // temporary writes, filesystem corruption, or an interfering process).
      // Verify the managed target exactly before deleting the previous copy,
      // otherwise a bad cover/audio file could be committed silently.
      final written = await target.readAsBytes();
      if (!_bytesEqual(written, bytes)) {
        throw FileSystemException('$label 写入回读校验失败。', target.path);
      }
    } on Object catch (error, stackTrace) {
      try {
        if (targetReplaced && await target.exists()) {
          // Only delete when this transaction replaced the target; failures
          // before the swap must leave any existing original untouched.
          await target.delete();
        }
        if (!await target.exists() && await backup.exists()) {
          await backup.rename(target.path);
        }
      } on Object {
        // Keep the original write failure. The backup remains recoverable on
        // the next load/save even if restoring it here also fails.
      }
      await deleteTemporaryArtifactQuietly(temporary);
      Error.throwWithStackTrace(error, stackTrace);
    }

    // The new primary is already committed. Cleanup failures must not turn a
    // successful save into an apparent failure that makes the UI disagree
    // with what is actually on disk.
    try {
      if (await backup.exists()) {
        await backup.delete();
      }
    } on FileSystemException {
      // A stale backup is harmless and is replaced on the next save.
    }
    try {
      await _deleteOtherExtensions(
        directory: directory,
        eventId: eventId,
        retainedExtension: extension,
      );
    } on FileSystemException {
      // Old extension files are unreferenced; orphan cleanup can report them.
    }
    return _normalizedAbsoluteFilePath(target.path);
  }

  Future<void> _delete(String path) async {
    final directory = await _managedDirectory();
    final candidatePath = _normalizedAbsoluteFilePath(path);
    final candidate = File(candidatePath);
    final parent = _normalizedAbsoluteDirectoryPath(candidate.parent.path);
    final managedPath = _normalizedAbsoluteDirectoryPath(directory.path);
    if (!_samePath(parent, managedPath)) {
      throw ArgumentError.value(
        path,
        'path',
        '$label deletion is restricted to the managed $subdirectory directory.',
      );
    }
    _validateManagedFileName(
      _fileName(candidatePath),
      originalPath: path,
      allowedExtensions: allowedExtensions,
      label: label,
    );
    if (await candidate.exists()) {
      await candidate.delete();
    }
  }

  Future<Uint8List?> _read(String path) async {
    final directory = await _managedDirectory();
    final candidatePath = _normalizedAbsoluteFilePath(path);
    final candidate = File(candidatePath);
    final parent = _normalizedAbsoluteDirectoryPath(candidate.parent.path);
    final managedPath = _normalizedAbsoluteDirectoryPath(directory.path);
    if (!_samePath(parent, managedPath)) {
      throw ArgumentError.value(
        path,
        'path',
        '$label read is restricted to the managed $subdirectory directory.',
      );
    }
    _validateManagedFileName(
      _fileName(candidatePath),
      originalPath: path,
      allowedExtensions: allowedExtensions,
      label: label,
    );
    if (!await candidate.exists()) {
      return null;
    }
    return candidate.readAsBytes();
  }

  Future<Directory> _managedDirectory({bool create = false}) async {
    final root = await directoryProvider();
    final directory = Directory(
      '${_normalizedAbsoluteDirectoryPath(root.path)}'
      '${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}$subdirectory',
    );
    if (create) {
      await directory.create(recursive: true);
    }
    return directory;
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
    required Directory directory,
    required String eventId,
    required String retainedExtension,
  }) async {
    for (final extension in allowedExtensions) {
      if (extension == retainedExtension) {
        continue;
      }
      final stale = File(
        '${directory.path}${Platform.pathSeparator}$eventId.$extension',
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

/// In-memory counterpart used by deterministic controller and widget tests.
class ManagedMemoryStore {
  ManagedMemoryStore({
    required this.root,
    required this.allowedExtensions,
    required this.label,
    this.maximumBytes,
  });

  final String root;
  final Set<String> allowedExtensions;
  final String label;
  final int? maximumBytes;
  final Map<String, Uint8List> _entries = <String, Uint8List>{};

  Map<String, Uint8List> get bytesByPath =>
      UnmodifiableMapView<String, Uint8List>(
        _entries.map(
          (path, bytes) =>
              MapEntry<String, Uint8List>(path, Uint8List.fromList(bytes)),
        ),
      );

  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) async {
    final safeEventId = _validatedEventId(eventId, label);
    final safeExtension = _normalizedExtension(
      extension,
      allowedExtensions,
      label,
    );
    final snapshot = _byteSnapshot(bytes, maximumBytes, label);
    final path = '$root$safeEventId.$safeExtension';
    _entries.removeWhere(
      (candidate, _) =>
          candidate.startsWith('$root$safeEventId.') && candidate != path,
    );
    _entries[path] = snapshot;
    return path;
  }

  Future<Uint8List?> read(String path) async {
    if (!path.startsWith(root)) {
      throw ArgumentError.value(path, 'path', '$label path is not managed.');
    }
    final fileName = path.substring(root.length);
    if (fileName.contains('/') || fileName.contains(r'\')) {
      throw ArgumentError.value(path, 'path', '$label path is not managed.');
    }
    _validateManagedFileName(
      fileName,
      originalPath: path,
      allowedExtensions: allowedExtensions,
      label: label,
    );
    final bytes = _entries[path];
    return bytes == null ? null : Uint8List.fromList(bytes);
  }

  Future<void> delete(String path) async {
    if (!path.startsWith(root)) {
      throw ArgumentError.value(path, 'path', '$label path is not managed.');
    }
    final fileName = path.substring(root.length);
    if (fileName.contains('/') || fileName.contains(r'\')) {
      throw ArgumentError.value(path, 'path', '$label path is not managed.');
    }
    _validateManagedFileName(
      fileName,
      originalPath: path,
      allowedExtensions: allowedExtensions,
      label: label,
    );
    _entries.remove(path);
  }
}

final RegExp _safeEventIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

String _validatedEventId(String eventId, String label) {
  final candidate = eventId.trim();
  if (candidate.isEmpty ||
      candidate.length > 128 ||
      !_safeEventIdPattern.hasMatch(candidate)) {
    throw ArgumentError.value(
      eventId,
      'eventId',
      '$label event ID is invalid.',
    );
  }
  return candidate;
}

String _normalizedExtension(
  String extension,
  Set<String> allowedExtensions,
  String label,
) {
  var candidate = extension.trim().toLowerCase();
  if (candidate.startsWith('.')) {
    candidate = candidate.substring(1);
  }
  if (!allowedExtensions.contains(candidate)) {
    throw ArgumentError.value(
      extension,
      'extension',
      'Supported $label extensions are ${allowedExtensions.join(', ')}.',
    );
  }
  return candidate;
}

Uint8List _byteSnapshot(List<int> bytes, int? maximumBytes, String label) {
  if (maximumBytes != null && bytes.length > maximumBytes) {
    throw ArgumentError.value(
      bytes.length,
      'bytes',
      '$label file is too large.',
    );
  }
  for (final byte in bytes) {
    if (byte < 0 || byte > 255) {
      throw RangeError.range(byte, 0, 255, 'bytes');
    }
  }
  return Uint8List.fromList(bytes);
}

bool _bytesEqual(List<int> left, List<int> right) {
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index += 1) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

void _validateManagedFileName(
  String fileName, {
  required String originalPath,
  required Set<String> allowedExtensions,
  required String label,
}) {
  final separatorIndex = fileName.lastIndexOf('.');
  if (separatorIndex <= 0 || separatorIndex == fileName.length - 1) {
    throw ArgumentError.value(
      originalPath,
      'path',
      '$label file name is invalid.',
    );
  }
  _validatedEventId(fileName.substring(0, separatorIndex), label);
  _normalizedExtension(
    fileName.substring(separatorIndex + 1),
    allowedExtensions,
    label,
  );
}

String _normalizedAbsoluteFilePath(String path) {
  if (path.trim().isEmpty) {
    throw ArgumentError.value(path, 'path', 'File path cannot be empty.');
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
