import 'dart:collection';
import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/platform/platform_io.dart';

/// Owns the one optional photograph used behind the whole application.
///
/// Keeping it separate from per-countdown cover files makes resetting the
/// global background safe and prevents a future countdown deletion from
/// affecting the chosen application background.
abstract interface class AppBackgroundStore {
  Future<String> save({required List<int> bytes, required String extension});

  Future<void> delete(String path);
}

class FileAppBackgroundStore implements AppBackgroundStore {
  FileAppBackgroundStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  static const _safeExtensions = <String>{'jpg', 'jpeg', 'png'};

  final Future<Directory> Function() _directoryProvider;
  Future<void> _operationQueue = Future<void>.value();

  @override
  Future<String> save({required List<int> bytes, required String extension}) {
    final normalizedExtension = _validateExtension(extension);
    final imageBytes = Uint8List.fromList(bytes);
    if (imageBytes.isEmpty) {
      throw ArgumentError.value(
        bytes,
        'bytes',
        'Background image cannot be empty.',
      );
    }
    return _enqueue(() => _save(imageBytes, normalizedExtension));
  }

  @override
  Future<void> delete(String path) => _enqueue(() => _delete(path));

  Future<String> _save(Uint8List bytes, String extension) async {
    final directory = await _backgroundDirectory(create: true);
    final target = File(
      '${directory.path}${Platform.pathSeparator}custom-background.$extension',
    );
    final temporary = File('${target.path}.tmp');
    await temporary.writeAsBytes(bytes, flush: true);
    if (await target.exists()) {
      await target.delete();
    }
    await temporary.rename(target.path);

    for (final candidateExtension in _safeExtensions) {
      if (candidateExtension == extension) {
        continue;
      }
      final stale = File(
        '${directory.path}${Platform.pathSeparator}'
        'custom-background.$candidateExtension',
      );
      if (await stale.exists()) {
        await stale.delete();
      }
    }
    return File(target.path).absolute.path;
  }

  Future<void> _delete(String path) async {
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
    if (await file.exists()) {
      await file.delete();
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
}
