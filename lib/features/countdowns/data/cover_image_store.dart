import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/managed_blob_store.dart';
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

/// Optional capability used by the delete-undo flow to snapshot a managed
/// cover before the event row is committed. Stores that cannot read keep the
/// plain [CoverImageStore] contract.
abstract interface class CoverImageReader {
  Future<List<int>?> read(String path);
}

typedef CoverImageDirectoryProvider = Future<Directory> Function();

const Set<String> allowedCoverImageExtensions = <String>{
  'jpg',
  'jpeg',
  'png',
  'webp',
  'gif',
  'bmp',
};

const int maximumCoverBytes = 10 * 1024 * 1024;

class FileCoverImageStore implements CoverImageStore, CoverImageReader {
  FileCoverImageStore({CoverImageDirectoryProvider? directoryProvider})
    : _store = ManagedFileStore(
        directoryProvider:
            directoryProvider ?? getCountdownApplicationSupportDirectory,
        subdirectory: 'covers',
        allowedExtensions: allowedCoverImageExtensions,
        label: 'Cover',
        maximumBytes: maximumCoverBytes,
      );

  final ManagedFileStore _store;

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) {
    return _store.save(eventId: eventId, bytes: bytes, extension: extension);
  }

  @override
  Future<void> delete(String path) => _store.delete(path);

  @override
  Future<List<int>?> read(String path) => _store.read(path);
}

/// A deterministic cover store for controller and widget tests.
class MemoryCoverImageStore implements CoverImageStore, CoverImageReader {
  static final String _root = Platform.isWindows
      ? 'C:${Platform.pathSeparator}memory${Platform.pathSeparator}'
            'countdown_days${Platform.pathSeparator}covers'
            '${Platform.pathSeparator}'
      : '${Platform.pathSeparator}memory${Platform.pathSeparator}'
            'countdown_days${Platform.pathSeparator}covers'
            '${Platform.pathSeparator}';

  final ManagedMemoryStore _store = ManagedMemoryStore(
    root: _root,
    allowedExtensions: allowedCoverImageExtensions,
    label: 'Cover',
    maximumBytes: maximumCoverBytes,
  );

  Map<String, Uint8List> get images => _store.bytesByPath;

  @override
  Future<String> save({
    required String eventId,
    required List<int> bytes,
    required String extension,
  }) {
    return _store.save(eventId: eventId, bytes: bytes, extension: extension);
  }

  @override
  Future<void> delete(String path) => _store.delete(path);

  @override
  Future<List<int>?> read(String path) => _store.read(path);
}
