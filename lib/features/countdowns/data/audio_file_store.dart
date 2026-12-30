import 'dart:typed_data';

import 'package:countdown_days/features/countdowns/data/managed_blob_store.dart';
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

abstract interface class AudioFileReader {
  Future<List<int>?> read(String path);
}

typedef AudioDirectoryProvider = Future<Directory> Function();

const Set<String> allowedAudioFileExtensions = <String>{
  'mp3',
  'wav',
  'm4a',
  'aac',
  'ogg',
};

const int maximumAudioBytes = 50 * 1024 * 1024;

class FileAudioFileStore implements AudioFileStore, AudioFileReader {
  FileAudioFileStore({AudioDirectoryProvider? directoryProvider})
    : _store = ManagedFileStore(
        directoryProvider:
            directoryProvider ?? getCountdownApplicationSupportDirectory,
        subdirectory: 'sounds',
        allowedExtensions: allowedAudioFileExtensions,
        label: 'Audio',
        maximumBytes: maximumAudioBytes,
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

class MemoryAudioFileStore implements AudioFileStore, AudioFileReader {
  static const _root = 'memory://countdown_days/sounds/';

  final ManagedMemoryStore _store = ManagedMemoryStore(
    root: _root,
    allowedExtensions: allowedAudioFileExtensions,
    label: 'Audio',
    maximumBytes: maximumAudioBytes,
  );

  Map<String, Uint8List> get sounds => _store.bytesByPath;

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
