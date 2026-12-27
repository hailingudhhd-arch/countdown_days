import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:crypto/crypto.dart';

const String fullBackupFormat = 'countdown-days-full-backup';
const int fullBackupFormatVersion = 1;
const String fullBackupFileExtension = 'cdbak';
const String fullBackupAppName = '倒数日';
const int maximumFullBackupArchiveBytes = 256 * 1024 * 1024;
const int maximumFullBackupUncompressedBytes = 512 * 1024 * 1024;
const int maximumFullBackupEntries = 5000;
const int maximumFullBackupJsonBytes = 20 * 1024 * 1024;
const int maximumFullBackupCoverBytes = 10 * 1024 * 1024;
const int maximumFullBackupAudioBytes = maximumAudioBytes;

const List<String> _requiredArchiveFiles = <String>[
  'manifest.json',
  'countdowns.json',
  'checksums.json',
];

const Set<String> _allowedDirectoryNames = <String>{
  'assets/',
  'assets/covers/',
  'assets/audio/',
};

final RegExp _sha256Pattern = RegExp(r'^[0-9a-f]{64}$');
final RegExp _safeArchiveFilePattern = RegExp(
  r'^[A-Za-z0-9_-]+\.[A-Za-z0-9]+$',
);
final RegExp _safeTransactionIdPattern = RegExp(r'^[A-Za-z0-9_-]+$');

enum FullBackupFailureState { unchanged, rolledBack, rollbackFailed }

class FullBackupException implements Exception {
  const FullBackupException(
    this.message, {
    this.failureState = FullBackupFailureState.unchanged,
  });

  final String message;
  final FullBackupFailureState failureState;

  @override
  String toString() => message;
}

class FullBackupManifest {
  const FullBackupManifest({
    required this.formatVersion,
    required this.appName,
    required this.createdAt,
    required this.eventCount,
    required this.coverCount,
    required this.audioCount,
  });

  final int formatVersion;
  final String appName;
  final DateTime createdAt;
  final int eventCount;
  final int coverCount;
  final int audioCount;

  Map<String, Object> toJson() {
    return <String, Object>{
      'format': fullBackupFormat,
      'formatVersion': formatVersion,
      'appName': appName,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'eventCount': eventCount,
      'coverCount': coverCount,
      'audioCount': audioCount,
    };
  }
}

class FullBackupExportResult {
  const FullBackupExportResult({
    required this.bytes,
    required this.fileName,
    required this.manifest,
  });

  final Uint8List bytes;
  final String fileName;
  final FullBackupManifest manifest;
}

class FullBackupArchive {
  FullBackupArchive({
    required this.manifest,
    required this.countdownsJson,
    required this.events,
    required Map<String, Uint8List> coverFiles,
    required Map<String, Uint8List> audioFiles,
  }) : coverFiles = Map<String, Uint8List>.unmodifiable(coverFiles),
       audioFiles = Map<String, Uint8List>.unmodifiable(audioFiles);

  final FullBackupManifest manifest;
  final String countdownsJson;
  final List<CountdownEvent> events;
  final Map<String, Uint8List> coverFiles;
  final Map<String, Uint8List> audioFiles;
}

class FullBackupInspection {
  const FullBackupInspection({
    required this.manifest,
    required this.preview,
    required this.archiveByteCount,
  });

  final FullBackupManifest manifest;
  final CountdownImportPreview preview;
  final int archiveByteCount;
}

class FullBackupImportOutcome {
  const FullBackupImportOutcome({
    required this.events,
    required this.mode,
    required this.importedCount,
    required this.skippedDuplicateCount,
    required this.totalCount,
    required this.backupPath,
    required this.restoredCoverCount,
    required this.restoredAudioCount,
    required this.cleanupWarnings,
  });

  final List<CountdownEvent> events;
  final CountdownImportMode mode;
  final int importedCount;
  final int skippedDuplicateCount;
  final int totalCount;
  final String? backupPath;
  final int restoredCoverCount;
  final int restoredAudioCount;
  final List<String> cleanupWarnings;
}

class FullBackupRecoveryResult {
  const FullBackupRecoveryResult({
    this.handled = false,
    this.rolledBack = false,
    this.restoredEventCount = 0,
    this.deletedResourceCount = 0,
  });

  final bool handled;
  final bool rolledBack;
  final int restoredEventCount;
  final int deletedResourceCount;
}

enum OrphanResourceKind { cover, audio }

/// A managed cover/audio file that is not referenced by any current event.
class OrphanResource {
  const OrphanResource({
    required this.kind,
    required this.path,
    required this.fileName,
    required this.byteSize,
    required this.modifiedAt,
  });

  final OrphanResourceKind kind;
  final String path;
  final String fileName;
  final int byteSize;
  final DateTime modifiedAt;

  String get kindLabel => kind == OrphanResourceKind.cover ? '封面' : '音频';

  String get relativeLabel =>
      '${kind == OrphanResourceKind.cover ? 'covers' : 'sounds'}/$fileName';

  @override
  bool operator ==(Object other) {
    return other is OrphanResource && other.kind == kind && other.path == path;
  }

  @override
  int get hashCode => Object.hash(kind, path);

  @override
  String toString() => 'OrphanResource($kind, $path, $byteSize bytes)';
}

class OrphanResourceScanResult {
  OrphanResourceScanResult({
    required List<OrphanResource> orphans,
    required this.scannedFileCount,
    required this.ignoredFileCount,
  }) : orphans = List<OrphanResource>.unmodifiable(orphans);

  /// Orphans sorted by kind (covers first) and then by normalized path.
  final List<OrphanResource> orphans;
  final int scannedFileCount;
  final int ignoredFileCount;

  int get coverCount =>
      orphans.where((orphan) => orphan.kind == OrphanResourceKind.cover).length;
  int get audioCount =>
      orphans.where((orphan) => orphan.kind == OrphanResourceKind.audio).length;
  int get totalCount => orphans.length;
  int get totalBytes =>
      orphans.fold(0, (total, orphan) => total + orphan.byteSize);
  bool get isEmpty => orphans.isEmpty;
}

class OrphanResourceCleanupFailure {
  const OrphanResourceCleanupFailure({
    required this.resource,
    required this.message,
  });

  final OrphanResource resource;
  final String message;
}

class OrphanResourceCleanupResult {
  OrphanResourceCleanupResult({
    required List<OrphanResource> deleted,
    required List<OrphanResource> skipped,
    required List<OrphanResourceCleanupFailure> failures,
  }) : deleted = List<OrphanResource>.unmodifiable(deleted),
       skipped = List<OrphanResource>.unmodifiable(skipped),
       failures = List<OrphanResourceCleanupFailure>.unmodifiable(failures);

  final List<OrphanResource> deleted;

  /// Files that were no longer orphans when re-checked (for example because an
  /// event started referencing them), already gone, or requested twice.
  final List<OrphanResource> skipped;
  final List<OrphanResourceCleanupFailure> failures;

  int get deletedCount => deleted.length;
  int get skippedCount => skipped.length;
  int get failedCount => failures.length;
  int get deletedBytes =>
      deleted.fold(0, (total, resource) => total + resource.byteSize);
  bool get hasFailures => failures.isNotEmpty;
}

enum _ArchiveEntryKind { jsonFile, cover, audio }

class _PlannedResource {
  _PlannedResource({
    required this.kind,
    required this.archivePath,
    required this.storageId,
    required this.extension,
    required this.stagedPath,
    required this.expectedManagedPath,
  });

  final _ArchiveEntryKind kind;
  final String archivePath;
  final String storageId;
  final String extension;
  final String stagedPath;
  final String expectedManagedPath;
  String? savedPath;

  String get kindName => kind == _ArchiveEntryKind.cover ? 'cover' : 'sound';
}

class _PreparedTransaction {
  _PreparedTransaction({
    required this.transactionId,
    required this.stagingDirectory,
    required this.resources,
  });

  final String transactionId;
  final Directory stagingDirectory;
  final List<_PlannedResource> resources;
}

class _ImportJournal {
  const _ImportJournal({
    required this.transactionId,
    required this.stagingDirectory,
    required this.previousCountdowns,
    required this.previousEvents,
    required this.plannedResources,
  });

  final String transactionId;
  final String stagingDirectory;
  final String previousCountdowns;
  final List<CountdownEvent> previousEvents;
  final List<_JournalResource> plannedResources;
}

class _JournalResource {
  const _JournalResource({required this.kind, required this.path});

  final _ArchiveEntryKind kind;
  final String path;
}

class _ReferencedPaths {
  const _ReferencedPaths({required this.covers, required this.sounds});

  final Map<String, String> covers;
  final Map<String, String> sounds;
}

/// Versioned full backup (`.cdbak`) export, inspection, and transactional
/// import for events together with their managed cover and audio files.
class FullBackupService {
  FullBackupService({
    required this.directoryProvider,
    required this.coverImageStore,
    required this.audioFileStore,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final CountdownDirectoryProvider directoryProvider;
  final CoverImageStore coverImageStore;
  final AudioFileStore audioFileStore;
  final DateTime Function() _clock;
  int _transactionSequence = 0;

  Future<FullBackupExportResult> exportBackup(
    List<CountdownEvent> events,
  ) async {
    final eventSnapshot = List<CountdownEvent>.of(events);
    _validateEventsForExport(eventSnapshot);

    final relativeEvents = <CountdownEvent>[];
    final coverFiles = <String, Uint8List>{};
    final audioFiles = <String, Uint8List>{};
    final coverOrigins = <String, String>{};
    final audioOrigins = <String, String>{};

    for (final event in eventSnapshot) {
      final coverPath = event.coverImagePath;
      final soundPath = event.soundPath;
      String? archiveCoverPath;
      String? archiveSoundPath;
      if (coverPath != null && coverPath.isNotEmpty) {
        final asset = await _readResourceForExport(
          path: coverPath,
          kind: _ArchiveEntryKind.cover,
          archiveFiles: coverFiles,
          origins: coverOrigins,
        );
        archiveCoverPath = asset;
      }
      if (soundPath != null && soundPath.isNotEmpty) {
        final asset = await _readResourceForExport(
          path: soundPath,
          kind: _ArchiveEntryKind.audio,
          archiveFiles: audioFiles,
          origins: audioOrigins,
        );
        archiveSoundPath = asset;
      }
      relativeEvents.add(
        event.copyWith(
          coverImagePath: archiveCoverPath,
          soundPath: archiveSoundPath,
        ),
      );
    }

    final countdownsJson = CountdownStoreCodec.encode(relativeEvents);
    final countdownsBytes = Uint8List.fromList(utf8.encode(countdownsJson));
    if (countdownsBytes.length > maximumFullBackupJsonBytes) {
      throw const FullBackupException('事件数据超过完整备份允许的 20 MB 上限。');
    }

    final sortedCovers = coverFiles.keys.toList()..sort();
    final sortedAudio = audioFiles.keys.toList()..sort();
    final manifest = FullBackupManifest(
      formatVersion: fullBackupFormatVersion,
      appName: fullBackupAppName,
      createdAt: _clock().toUtc(),
      eventCount: relativeEvents.length,
      coverCount: sortedCovers.length,
      audioCount: sortedAudio.length,
    );
    final checksums = <String, Object>{
      'algorithm': 'sha256',
      'eventData': <String, Object>{
        'path': 'countdowns.json',
        'digest': _sha256Hex(countdownsBytes),
      },
      'covers': sortedCovers
          .map(
            (path) => <String, Object>{
              'path': path,
              'digest': _sha256Hex(coverFiles[path]!),
            },
          )
          .toList(growable: false),
      'audio': sortedAudio
          .map(
            (path) => <String, Object>{
              'path': path,
              'digest': _sha256Hex(audioFiles[path]!),
            },
          )
          .toList(growable: false),
    };

    final archive = Archive();
    archive.add(
      ArchiveFile.bytes(
        'manifest.json',
        utf8.encode(jsonEncode(manifest.toJson())),
      ),
    );
    archive.add(ArchiveFile.bytes('countdowns.json', countdownsBytes));
    archive.add(
      ArchiveFile.bytes('checksums.json', utf8.encode(jsonEncode(checksums))),
    );
    for (final path in sortedCovers) {
      archive.add(ArchiveFile.bytes(path, coverFiles[path]!));
    }
    for (final path in sortedAudio) {
      archive.add(ArchiveFile.bytes(path, audioFiles[path]!));
    }

    final Uint8List archiveBytes;
    try {
      archiveBytes = ZipEncoder().encodeBytes(archive);
    } on Object catch (error) {
      throw FullBackupException('无法生成完整备份压缩包：$error');
    }
    if (archiveBytes.length > maximumFullBackupArchiveBytes) {
      throw const FullBackupException('完整备份超过 256 MB 的单文件上限。');
    }
    return FullBackupExportResult(
      bytes: archiveBytes,
      fileName: fullBackupFileName(_clock()),
      manifest: manifest,
    );
  }

  FullBackupArchive parseArchive(Uint8List bytes) {
    if (bytes.isEmpty) {
      throw const FullBackupException('完整备份文件是空文件。');
    }
    if (bytes.length > maximumFullBackupArchiveBytes) {
      throw const FullBackupException('完整备份文件超过 256 MB 上限。');
    }

    final Map<String, Uint8List> files;
    try {
      final directory = ZipDirectory();
      directory.read(InputMemoryStream(bytes));
      final headers = directory.fileHeaders;
      if (headers.isEmpty) {
        throw const FullBackupException('所选文件不是有效的 .cdbak 完整备份压缩包或已损坏。');
      }
      if (headers.length !=
          headers.map((header) => header.filename).toSet().length) {
        throw const FullBackupException('备份包包含重复的文件条目。');
      }
      if (headers.length > maximumFullBackupEntries) {
        throw const FullBackupException('备份包内的文件条目数量超过上限。');
      }
      files = <String, Uint8List>{};
      var totalBytes = 0;
      for (final header in headers) {
        final name = header.filename;
        final zipFile = header.file;
        if (zipFile == null || zipFile.filename != name) {
          throw const FullBackupException('完整备份压缩包已损坏，无法读取文件目录。');
        }
        final isUnixSymlink =
            (header.versionMadeBy >> 8) == 3 &&
            ((header.externalFileAttributes >> 16) & 0xf000) == 0xa000;
        if (isUnixSymlink) {
          throw FullBackupException('备份包包含不支持的符号链接：$name');
        }
        _validateArchiveEntryPath(name);
        final isDirectory = name.endsWith('/') || name.endsWith('\\');
        if (isDirectory) {
          if (!_allowedDirectoryNames.contains(name)) {
            throw FullBackupException('备份包包含不支持的目录条目：$name');
          }
          continue;
        }
        final kind = _classifyArchiveFile(name);
        if (kind == null) {
          throw FullBackupException('备份包包含意外的文件条目：$name');
        }
        if (files.containsKey(name)) {
          throw FullBackupException('备份包包含重复的文件条目：$name');
        }
        if ((header.generalPurposeBitFlag & 0x1) != 0 ||
            (zipFile.flags & 0x1) != 0) {
          throw FullBackupException('备份包包含不支持的加密文件条目：$name');
        }
        if ((zipFile.compressionMethod != CompressionType.none &&
                zipFile.compressionMethod != CompressionType.deflate &&
                zipFile.compressionMethod != CompressionType.bzip2) ||
            zipFile.compressionMethod !=
                switch (header.compressionMethod) {
                  0 => CompressionType.none,
                  8 => CompressionType.deflate,
                  12 => CompressionType.bzip2,
                  _ => null,
                }) {
          throw FullBackupException('备份包包含不支持的压缩方式：$name');
        }
        final limit = _entrySizeLimit(kind);
        if (zipFile.uncompressedSize < 0 || zipFile.uncompressedSize > limit) {
          throw FullBackupException('备份包中的文件超过大小限制：$name');
        }
        if (zipFile.compressedSize < 0 ||
            zipFile.compressedSize > bytes.length) {
          throw FullBackupException('完整备份压缩包已损坏，无法读取文件内容：$name');
        }
        final Uint8List content;
        try {
          final output = _BoundedArchiveOutputStream(limit);
          zipFile.decompress(output);
          content = output.takeBytes();
        } on _ArchiveSizeLimitExceeded {
          throw FullBackupException('备份包中的文件解压后超过大小限制：$name');
        } on Object {
          throw FullBackupException('完整备份压缩包已损坏，无法读取文件内容：$name');
        }
        if (content.length > limit) {
          throw FullBackupException('备份包中的文件超过大小限制：$name');
        }
        if (content.length != zipFile.uncompressedSize) {
          throw FullBackupException('备份包中的文件大小与目录记录不一致：$name');
        }
        if (getCrc32(content) != zipFile.crc32) {
          throw FullBackupException('备份包中的文件 CRC 校验失败：$name');
        }
        totalBytes += content.length;
        if (totalBytes > maximumFullBackupUncompressedBytes) {
          throw const FullBackupException('完整备份解压后的总大小超过上限。');
        }
        files[name] = content;
      }
    } on FullBackupException {
      rethrow;
    } on Object {
      throw const FullBackupException('所选文件不是有效的 .cdbak 完整备份压缩包或已损坏。');
    }

    for (final requiredName in _requiredArchiveFiles) {
      if (!files.containsKey(requiredName)) {
        throw FullBackupException('完整备份缺少必要文件：$requiredName');
      }
    }

    final manifest = _parseManifest(files['manifest.json']!);
    _verifyChecksums(files, manifest);

    final String countdownsJson;
    try {
      countdownsJson = utf8.decode(files['countdowns.json']!);
    } on FormatException {
      throw const FullBackupException('完整备份中的 countdowns.json 不是有效的 UTF-8 文本。');
    }

    final String eventsSource = countdownsJson.startsWith('\uFEFF')
        ? countdownsJson.substring(1)
        : countdownsJson;
    try {
      final envelope = CountdownStoreCodec.parseEnvelope(eventsSource);
      if (envelope.rawEvents.length != manifest.eventCount) {
        throw const FullBackupException(
          'manifest.json 记录的事件数量与 countdowns.json 不一致。',
        );
      }
    } on FullBackupException {
      rethrow;
    } on FormatException catch (error) {
      if (error.message == CountdownStoreCodec.integrityFailedMessage) {
        throw const FullBackupException(
          'countdowns.json 内部的 events 完整性摘要校验失败，事件数据可能已损坏。',
        );
      }
      throw FullBackupException(
        '完整备份中的事件数据无效：${_friendlyCodecMessage(error.message)}',
      );
    }

    final preview = CountdownExchange.inspect(
      eventsSource,
      existing: const <CountdownEvent>[],
    );
    if (!preview.canImport) {
      final messages = preview.errors.map((issue) => issue.message).join('；');
      throw FullBackupException('完整备份中的事件数据无效：$messages');
    }

    final coverFiles = <String, Uint8List>{};
    final audioFiles = <String, Uint8List>{};
    for (final entry in files.entries) {
      if (entry.key.startsWith('assets/covers/')) {
        coverFiles[entry.key] = entry.value;
      } else if (entry.key.startsWith('assets/audio/')) {
        audioFiles[entry.key] = entry.value;
      }
    }
    for (final event in preview.events) {
      final coverPath = event.coverImagePath;
      if (coverPath != null &&
          coverPath.isNotEmpty &&
          !coverFiles.containsKey(coverPath)) {
        throw FullBackupException(
          '事件「${event.id}」引用了备份包中缺失或路径无效的封面资源：$coverPath',
        );
      }
      final soundPath = event.soundPath;
      if (soundPath != null &&
          soundPath.isNotEmpty &&
          !audioFiles.containsKey(soundPath)) {
        throw FullBackupException(
          '事件「${event.id}」引用了备份包中缺失或路径无效的音频资源：$soundPath',
        );
      }
    }

    return FullBackupArchive(
      manifest: manifest,
      countdownsJson: eventsSource,
      events: preview.events,
      coverFiles: coverFiles,
      audioFiles: audioFiles,
    );
  }

  FullBackupInspection inspectBackup(
    Uint8List bytes, {
    required List<CountdownEvent> existing,
  }) {
    final archive = parseArchive(bytes);
    final preview = CountdownExchange.inspect(
      archive.countdownsJson,
      existing: existing,
    );
    return FullBackupInspection(
      manifest: archive.manifest,
      preview: preview,
      archiveByteCount: bytes.length,
    );
  }

  Future<FullBackupImportOutcome> importArchive({
    required CountdownRepository repository,
    required Uint8List bytes,
    required List<CountdownEvent> existing,
    required CountdownImportMode mode,
  }) async {
    final previous = List<CountdownEvent>.of(existing);
    final archive = parseArchive(bytes);
    final inspection = CountdownExchange.inspect(
      archive.countdownsJson,
      existing: previous,
    );
    if (!inspection.canImport) {
      final messages = inspection.errors
          .map((issue) => issue.message)
          .join('；');
      throw FullBackupException('完整备份中的事件数据无效：$messages');
    }
    if (mode == CountdownImportMode.replace &&
        archive.events.isEmpty &&
        previous.isNotEmpty) {
      throw const FullBackupException('不能用空备份完整替换现有事件，本地数据未被修改。');
    }

    final plan = CountdownExchange.buildPlan(
      existing: previous,
      incoming: archive.events,
      mode: mode,
    );
    if (mode == CountdownImportMode.merge && plan.addedCount == 0) {
      return FullBackupImportOutcome(
        events: previous,
        mode: mode,
        importedCount: 0,
        skippedDuplicateCount: plan.skippedDuplicateCount,
        totalCount: previous.length,
        backupPath: null,
        restoredCoverCount: 0,
        restoredAudioCount: 0,
        cleanupWarnings: const <String>[],
      );
    }
    final eventsToImport = mode == CountdownImportMode.merge
        ? plan.result.sublist(previous.length)
        : archive.events;

    final workspace = await _workspaceDirectory(create: true);
    final stagingRoot = Directory(
      '${workspace.path}${Platform.pathSeparator}staging',
    );
    final backupDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}backups',
    );
    final journalFile = File(
      '${backupDirectory.path}${Platform.pathSeparator}'
      'full-import-journal.json',
    );
    if (await journalFile.exists()) {
      throw const FullBackupException('检测到尚未恢复的完整备份导入事务，请重启应用完成自动恢复后再试。');
    }

    _PreparedTransaction? transaction;
    final createdPaths = <String>[];
    final plannedPaths = <String>[];
    final cleanupWarnings = <String>[];

    Future<void> cleanupStagedArtifacts() async {
      final currentTransaction = transaction;
      if (currentTransaction != null) {
        await _cleanupStagingDirectory(
          currentTransaction.stagingDirectory,
          stagingRootPath: stagingRoot.path,
        );
      }
      await _deleteFileQuietly(journalFile);
    }

    Future<void> deleteCreatedResources(Iterable<String> paths) async {
      for (final path in paths) {
        try {
          await audioFileStore.delete(path);
        } on Object {
          // Cover and audio stores validate paths; try the matching store.
        }
        try {
          await coverImageStore.delete(path);
        } on Object {
          // Ignore cleanup failures; orphans can be reviewed later.
        }
      }
    }

    try {
      final prepared = await _prepareTransaction(
        workspace: workspace,
        stagingRoot: stagingRoot,
        archive: archive,
        eventsToImport: eventsToImport,
      );
      transaction = prepared;
      for (final resource in prepared.resources) {
        plannedPaths.add(resource.expectedManagedPath);
      }
    } on Object catch (error) {
      await cleanupStagedArtifacts();
      if (error is FullBackupException) {
        rethrow;
      }
      throw FullBackupException('无法将完整备份资源写入暂存区，本地数据未被修改：$error');
    }
    final prepared = transaction;

    String? backupPath;
    try {
      backupPath = await repository.createBackupSnapshot(
        previous,
        reason: 'pre-full-import',
      );
    } on Object {
      await cleanupStagedArtifacts();
      throw const FullBackupException('完整备份导入前自动备份失败，未修改本地数据。');
    }

    try {
      await _writeJournal(
        journalFile,
        _ImportJournal(
          transactionId: prepared.transactionId,
          stagingDirectory: prepared.stagingDirectory.path,
          previousCountdowns: CountdownStoreCodec.encode(previous),
          previousEvents: previous,
          plannedResources: prepared.resources
              .map(
                (resource) => _JournalResource(
                  kind: resource.kind,
                  path: resource.expectedManagedPath,
                ),
              )
              .toList(growable: false),
        ),
      );
    } on Object {
      await cleanupStagedArtifacts();
      throw const FullBackupException('无法写入完整备份事务日志，未修改本地数据。');
    }

    final savedCoverPaths = <String, String>{};
    final savedAudioPaths = <String, String>{};
    var jsonCommitted = false;
    List<CountdownEvent>? committedEvents;
    try {
      for (final resource in prepared.resources) {
        final stagedFile = File(resource.stagedPath);
        final resourceBytes = await stagedFile.readAsBytes();
        if (resourceBytes.isEmpty) {
          throw FullBackupException('暂存资源为空：${resource.archivePath}');
        }
        final String savedPath;
        if (resource.kind == _ArchiveEntryKind.cover) {
          savedPath = await coverImageStore.save(
            eventId: resource.storageId,
            bytes: resourceBytes,
            extension: resource.extension,
          );
          savedCoverPaths[resource.archivePath] = savedPath;
        } else {
          savedPath = await audioFileStore.save(
            eventId: resource.storageId,
            bytes: resourceBytes,
            extension: resource.extension,
          );
          savedAudioPaths[resource.archivePath] = savedPath;
        }
        resource.savedPath = savedPath;
        createdPaths.add(savedPath);
      }

      final resolvedEvents = eventsToImport
          .map(
            (event) =>
                _resolveImportedEvent(event, savedCoverPaths, savedAudioPaths),
          )
          .toList(growable: false);
      final finalEvents = mode == CountdownImportMode.merge
          ? <CountdownEvent>[...previous, ...resolvedEvents]
          : resolvedEvents;

      var commitAttempted = false;
      try {
        commitAttempted = true;
        await repository.save(finalEvents);
        final reloaded = await repository.load();
        if (reloaded == null ||
            CountdownStoreCodec.encode(reloaded) !=
                CountdownStoreCodec.encode(finalEvents)) {
          throw const FullBackupException('提交结果校验失败：重新读取的事件数据与导入结果不一致。');
        }
      } on Object catch (error) {
        final failureMessage = error is FullBackupException
            ? error.message
            : '写入事件数据失败。';
        final previousEncoded = CountdownStoreCodec.encode(previous);
        var rolledBack = false;
        if (commitAttempted) {
          try {
            await repository.save(previous);
            final reloaded = await repository.load();
            rolledBack =
                reloaded != null &&
                CountdownStoreCodec.encode(reloaded) == previousEncoded;
          } on Object {
            rolledBack = false;
          }
        }
        if (rolledBack) {
          await deleteCreatedResources(<String>{
            ...createdPaths,
            ...plannedPaths,
            ...savedCoverPaths.values,
            ...savedAudioPaths.values,
          });
          await cleanupStagedArtifacts();
          throw FullBackupException(
            '完整备份导入失败，已回滚到导入前的数据。$failureMessage',
            failureState: FullBackupFailureState.rolledBack,
          );
        }
        await _cleanupStagingDirectory(
          prepared.stagingDirectory,
          stagingRootPath: stagingRoot.path,
        );
        throw FullBackupException(
          '完整备份导入失败，自动回滚写入也失败，请使用导入前备份恢复。$failureMessage',
          failureState: FullBackupFailureState.rollbackFailed,
        );
      }

      jsonCommitted = true;
      committedEvents = finalEvents;
      final previousPaths = _collectReferencedPaths(previous);
      final finalPaths = _collectReferencedPaths(finalEvents);
      try {
        for (final entry in previousPaths.covers.entries) {
          if (finalPaths.covers.containsKey(entry.key)) {
            continue;
          }
          try {
            await coverImageStore.delete(entry.value);
          } on Object {
            cleanupWarnings.add('旧封面清理失败：${entry.value}');
          }
        }
        for (final entry in previousPaths.sounds.entries) {
          if (finalPaths.sounds.containsKey(entry.key)) {
            continue;
          }
          try {
            await audioFileStore.delete(entry.value);
          } on Object {
            cleanupWarnings.add('旧音频清理失败：${entry.value}');
          }
        }
      } on Object catch (error) {
        // JSON and its resources are already committed and verified. Cleanup
        // failures must never roll the committed event data back to the old
        // snapshot; leftover files are handled by the orphan resource scan.
        cleanupWarnings.add('导入已提交，但旧资源清理阶段出现异常：$error');
      }

      try {
        final stagingCleaned = await _cleanupStagingDirectory(
          prepared.stagingDirectory,
          stagingRootPath: stagingRoot.path,
        );
        if (!stagingCleaned) {
          cleanupWarnings.add('导入暂存目录清理失败，可稍后重试或重启应用。');
        }
      } on Object catch (error) {
        cleanupWarnings.add('导入暂存目录清理失败，可稍后重试或重启应用：$error');
      }
      try {
        final journalCleaned = await _deleteFileQuietly(journalFile);
        if (!journalCleaned) {
          cleanupWarnings.add('导入事务日志清理失败，下次启动时会自动核对。');
        }
      } on Object catch (error) {
        cleanupWarnings.add('导入事务日志清理失败，下次启动时会自动核对：$error');
      }

      return FullBackupImportOutcome(
        events: List<CountdownEvent>.unmodifiable(finalEvents),
        mode: mode,
        importedCount: eventsToImport.length,
        skippedDuplicateCount: plan.skippedDuplicateCount,
        totalCount: finalEvents.length,
        backupPath: backupPath,
        restoredCoverCount: savedCoverPaths.length,
        restoredAudioCount: savedAudioPaths.length,
        cleanupWarnings: List<String>.unmodifiable(cleanupWarnings),
      );
    } on FullBackupException {
      // Resource staging or commit failures are already handled above. Errors
      // before journal creation need staging cleanup, but never touch data.
      rethrow;
    } on Object catch (error) {
      // Unexpected failure after JSON and resources were committed and
      // verified (for example during cleanup bookkeeping). Never roll back
      // committed data or delete its referenced resources here.
      final committed = committedEvents;
      if (jsonCommitted && committed != null) {
        cleanupWarnings.add('导入已提交，但收尾阶段出现异常：$error');
        try {
          await cleanupStagedArtifacts();
        } on Object {
          cleanupWarnings.add('导入暂存目录或事务日志清理失败，可稍后重试或重启应用。');
        }
        return FullBackupImportOutcome(
          events: List<CountdownEvent>.unmodifiable(committed),
          mode: mode,
          importedCount: eventsToImport.length,
          skippedDuplicateCount: plan.skippedDuplicateCount,
          totalCount: committed.length,
          backupPath: backupPath,
          restoredCoverCount: savedCoverPaths.length,
          restoredAudioCount: savedAudioPaths.length,
          cleanupWarnings: List<String>.unmodifiable(cleanupWarnings),
        );
      }
      // Unexpected failure after the journal was written but before the JSON
      // commit completed. The JSON commit helper reports its own rollback
      // state, so anything reaching here must defensively verify and restore
      // the previous snapshot.
      final previousPayload = CountdownStoreCodec.encode(previous);
      var diskStillPrevious = false;
      try {
        final current = await repository.load();
        diskStillPrevious =
            current == null ||
            CountdownStoreCodec.encode(current) == previousPayload;
      } on Object {
        diskStillPrevious = false;
      }
      if (!diskStillPrevious) {
        try {
          await repository.save(previous);
          final reloaded = await repository.load();
          diskStillPrevious =
              reloaded != null &&
              CountdownStoreCodec.encode(reloaded) == previousPayload;
        } on Object {
          diskStillPrevious = false;
        }
      }
      if (diskStillPrevious) {
        await deleteCreatedResources(<String>{
          ...createdPaths,
          ...plannedPaths,
          ...savedCoverPaths.values,
          ...savedAudioPaths.values,
        });
        await cleanupStagedArtifacts();
        throw FullBackupException(
          '完整备份导入失败，已回滚到导入前的数据。$error',
          failureState: FullBackupFailureState.rolledBack,
        );
      }
      await _cleanupStagingDirectory(
        prepared.stagingDirectory,
        stagingRootPath: stagingRoot.path,
      );
      throw FullBackupException(
        '完整备份导入失败，自动回滚写入也失败，请使用导入前备份恢复。$error',
        failureState: FullBackupFailureState.rollbackFailed,
      );
    }
  }

  /// Recovers a full-backup import that was interrupted by an app crash or
  /// power loss. Called before the repository is loaded.
  Future<FullBackupRecoveryResult> recoverInterruptedImport({
    required CountdownRepository repository,
  }) async {
    final workspace = await _workspaceDirectory(create: false);
    final stagingRoot = Directory(
      '${workspace.path}${Platform.pathSeparator}staging',
    );
    final journalFile = File(
      '${workspace.path}${Platform.pathSeparator}backups'
      '${Platform.pathSeparator}full-import-journal.json',
    );
    if (!await journalFile.exists()) {
      await _deleteStaleJournalTemporary(workspace);
      await _cleanupAllStagingDirectories(stagingRoot);
      return const FullBackupRecoveryResult();
    }

    final _ImportJournal journal;
    try {
      final raw = await journalFile.readAsString();
      journal = _parseJournal(
        raw,
        workspacePath: workspace.path,
        stagingRootPath: stagingRoot.path,
      );
    } on FullBackupException {
      rethrow;
    } on Object catch (error) {
      throw FullBackupException('完整备份自动恢复日志无法读取，未修改本地数据：$error');
    }

    final List<CountdownEvent>? current;
    try {
      current = await repository.load();
    } on Object {
      // Leave the journal in place so recovery can retry after the storage
      // problem is fixed. Never overwrite unreadable data blindly.
      rethrow;
    }
    final previousEncoded = CountdownStoreCodec.encode(journal.previousEvents);
    final committed =
        current != null &&
        CountdownStoreCodec.encode(current) != previousEncoded;

    if (committed) {
      await _deleteFileQuietly(journalFile);
      await _cleanupStagingDirectory(
        Directory(journal.stagingDirectory),
        stagingRootPath: stagingRoot.path,
      );
      await _cleanupAllStagingDirectories(stagingRoot);
      return FullBackupRecoveryResult(
        handled: true,
        rolledBack: false,
        restoredEventCount: current.length,
      );
    }

    var deletedResources = 0;
    for (final resource in journal.plannedResources) {
      try {
        if (resource.kind == _ArchiveEntryKind.cover) {
          await coverImageStore.delete(resource.path);
        } else {
          await audioFileStore.delete(resource.path);
        }
        deletedResources += 1;
      } on Object {
        // Best-effort cleanup; the JSON rollback below is the critical part.
      }
    }

    try {
      await repository.save(journal.previousEvents);
      final verified = await repository.load();
      if (verified == null ||
          CountdownStoreCodec.encode(verified) != previousEncoded) {
        throw StateError('Restored event data verification failed.');
      }
    } on Object {
      throw const FullBackupException(
        '检测到未完成的完整备份导入，但自动回滚事件数据失败；恢复日志已保留，请勿删除备份。',
      );
    }

    await _deleteFileQuietly(journalFile);
    await _cleanupStagingDirectory(
      Directory(journal.stagingDirectory),
      stagingRootPath: stagingRoot.path,
    );
    await _cleanupAllStagingDirectories(stagingRoot);
    return FullBackupRecoveryResult(
      handled: true,
      rolledBack: true,
      restoredEventCount: journal.previousEvents.length,
      deletedResourceCount: deletedResources,
    );
  }

  /// Scans the managed `covers/` and `sounds/` directories and returns files
  /// that are not referenced by any event in [events]. Read-only: never
  /// deletes anything.
  Future<OrphanResourceScanResult> scanOrphanResources(
    List<CountdownEvent> events,
  ) async {
    final references = _collectReferencedPaths(List<CountdownEvent>.of(events));
    final workspace = await _workspaceDirectory(create: false);
    final orphans = <OrphanResource>[];
    var scanned = 0;
    var ignored = 0;

    Future<void> scanDirectory({
      required Directory directory,
      required OrphanResourceKind kind,
      required Set<String> allowedExtensions,
      required Map<String, String> referenced,
    }) async {
      if (!await directory.exists()) {
        return;
      }
      try {
        await for (final entity in directory.list(followLinks: false)) {
          if (entity is! File) {
            continue;
          }
          final fileName = _fileBaseName(entity.path);
          if (!_isManagedResourceFileName(fileName, allowedExtensions)) {
            ignored += 1;
            continue;
          }
          final FileStat stat;
          try {
            stat = await entity.stat();
          } on FileSystemException {
            ignored += 1;
            continue;
          }
          if (stat.type != FileSystemEntityType.file) {
            ignored += 1;
            continue;
          }
          scanned += 1;
          if (referenced.containsKey(_pathKey(entity.path))) {
            continue;
          }
          orphans.add(
            OrphanResource(
              kind: kind,
              path: _normalizedPath(entity.path),
              fileName: fileName,
              byteSize: stat.size < 0 ? 0 : stat.size,
              modifiedAt: stat.modified,
            ),
          );
        }
      } on FileSystemException catch (error) {
        throw FullBackupException(
          '无法扫描${kind == OrphanResourceKind.cover ? '封面' : '音频'}资源目录：${error.message}',
        );
      }
    }

    await scanDirectory(
      directory: Directory('${workspace.path}${Platform.pathSeparator}covers'),
      kind: OrphanResourceKind.cover,
      allowedExtensions: allowedCoverImageExtensions,
      referenced: references.covers,
    );
    await scanDirectory(
      directory: Directory('${workspace.path}${Platform.pathSeparator}sounds'),
      kind: OrphanResourceKind.audio,
      allowedExtensions: allowedAudioFileExtensions,
      referenced: references.sounds,
    );
    orphans.sort((left, right) {
      final kindComparison = left.kind.index.compareTo(right.kind.index);
      if (kindComparison != 0) {
        return kindComparison;
      }
      return _pathKey(left.path).compareTo(_pathKey(right.path));
    });
    return OrphanResourceScanResult(
      orphans: orphans,
      scannedFileCount: scanned,
      ignoredFileCount: ignored,
    );
  }

  /// Deletes only files in [orphans] that are still unreferenced managed
  /// orphans when re-scanned against [events] at cleanup time. Anything that
  /// became referenced, disappeared, or was not part of the fresh scan is
  /// skipped. Each deletion goes through the managed store for its kind.
  Future<OrphanResourceCleanupResult> cleanupOrphanResources({
    required List<CountdownEvent> events,
    required List<OrphanResource> orphans,
  }) async {
    final current = await scanOrphanResources(events);
    final freshByKey = <String, OrphanResource>{
      for (final orphan in current.orphans) _pathKey(orphan.path): orphan,
    };
    final deleted = <OrphanResource>[];
    final skipped = <OrphanResource>[];
    final failures = <OrphanResourceCleanupFailure>[];
    final processed = <String>{};
    for (final requested in orphans) {
      final key = _pathKey(requested.path);
      if (!processed.add(key)) {
        skipped.add(requested);
        continue;
      }
      final fresh = freshByKey[key];
      if (fresh == null || fresh.kind != requested.kind) {
        skipped.add(requested);
        continue;
      }
      try {
        if (fresh.kind == OrphanResourceKind.cover) {
          await coverImageStore.delete(fresh.path);
        } else {
          await audioFileStore.delete(fresh.path);
        }
        if (await File(fresh.path).exists()) {
          throw const FileSystemException('删除后文件仍然存在。');
        }
        deleted.add(fresh);
      } on Object catch (error) {
        failures.add(
          OrphanResourceCleanupFailure(resource: fresh, message: '$error'),
        );
      }
    }
    return OrphanResourceCleanupResult(
      deleted: deleted,
      skipped: skipped,
      failures: failures,
    );
  }

  static bool _isManagedResourceFileName(
    String fileName,
    Set<String> allowedExtensions,
  ) {
    final separatorIndex = fileName.lastIndexOf('.');
    if (separatorIndex <= 0 || separatorIndex == fileName.length - 1) {
      return false;
    }
    final stem = fileName.substring(0, separatorIndex);
    if (!_safeTransactionIdPattern.hasMatch(stem)) {
      return false;
    }
    final extension = fileName.substring(separatorIndex + 1).toLowerCase();
    return allowedExtensions.contains(extension);
  }

  Future<_PreparedTransaction> _prepareTransaction({
    required Directory workspace,
    required Directory stagingRoot,
    required FullBackupArchive archive,
    required List<CountdownEvent> eventsToImport,
  }) async {
    _transactionSequence += 1;
    final timestamp = _clock().toUtc().microsecondsSinceEpoch.toRadixString(36);
    final nonce = DateTime.now().microsecondsSinceEpoch.toRadixString(36);
    final transactionId = '$timestamp-$nonce-$_transactionSequence';
    final stagingDirectory = Directory(
      '${stagingRoot.path}${Platform.pathSeparator}$transactionId',
    );
    await stagingDirectory.create(recursive: true);

    try {
      final coverAssets =
          '${stagingDirectory.path}${Platform.pathSeparator}assets'
          '${Platform.pathSeparator}covers';
      final audioAssets =
          '${stagingDirectory.path}${Platform.pathSeparator}assets'
          '${Platform.pathSeparator}audio';
      await Directory(coverAssets).create(recursive: true);
      await Directory(audioAssets).create(recursive: true);

      final stagedCoverPaths = <String, String>{};
      for (final entry in archive.coverFiles.entries) {
        final fileName = entry.key.substring('assets/covers/'.length);
        final stagedPath = '$coverAssets${Platform.pathSeparator}$fileName';
        final file = File(stagedPath);
        await file.writeAsBytes(entry.value, flush: true);
        if ((await file.length()) != entry.value.length) {
          throw FullBackupException('写入封面暂存文件失败：${entry.key}');
        }
        stagedCoverPaths[entry.key] = stagedPath;
      }
      final stagedAudioPaths = <String, String>{};
      for (final entry in archive.audioFiles.entries) {
        final fileName = entry.key.substring('assets/audio/'.length);
        final stagedPath = '$audioAssets${Platform.pathSeparator}$fileName';
        final file = File(stagedPath);
        await file.writeAsBytes(entry.value, flush: true);
        if ((await file.length()) != entry.value.length) {
          throw FullBackupException('写入音频暂存文件失败：${entry.key}');
        }
        stagedAudioPaths[entry.key] = stagedPath;
      }

      final referencedCoverPaths = <String>{};
      final referencedAudioPaths = <String>{};
      for (final event in eventsToImport) {
        final coverPath = event.coverImagePath;
        if (coverPath != null && coverPath.isNotEmpty) {
          referencedCoverPaths.add(coverPath);
        }
        final soundPath = event.soundPath;
        if (soundPath != null && soundPath.isNotEmpty) {
          referencedAudioPaths.add(soundPath);
        }
      }
      final sortedCoverRefs = referencedCoverPaths.toList()..sort();
      final sortedAudioRefs = referencedAudioPaths.toList()..sort();
      final coversDirectory =
          '${workspace.path}${Platform.pathSeparator}covers';
      final soundsDirectory =
          '${workspace.path}${Platform.pathSeparator}sounds';

      final resources = <_PlannedResource>[];
      var coverIndex = 0;
      for (final archivePath in sortedCoverRefs) {
        coverIndex += 1;
        final stagedPath = stagedCoverPaths[archivePath];
        if (stagedPath == null) {
          throw FullBackupException('备份包缺少引用的封面资源：$archivePath');
        }
        final extension = _archiveExtension(archivePath);
        final storageId = 'full_${transactionId}_cover_$coverIndex';
        resources.add(
          _PlannedResource(
            kind: _ArchiveEntryKind.cover,
            archivePath: archivePath,
            storageId: storageId,
            extension: extension,
            stagedPath: stagedPath,
            expectedManagedPath:
                '$coversDirectory${Platform.pathSeparator}'
                '$storageId.$extension',
          ),
        );
      }
      var audioIndex = 0;
      for (final archivePath in sortedAudioRefs) {
        audioIndex += 1;
        final stagedPath = stagedAudioPaths[archivePath];
        if (stagedPath == null) {
          throw FullBackupException('备份包缺少引用的音频资源：$archivePath');
        }
        final extension = _archiveExtension(archivePath);
        final storageId = 'full_${transactionId}_sound_$audioIndex';
        resources.add(
          _PlannedResource(
            kind: _ArchiveEntryKind.audio,
            archivePath: archivePath,
            storageId: storageId,
            extension: extension,
            stagedPath: stagedPath,
            expectedManagedPath:
                '$soundsDirectory${Platform.pathSeparator}'
                '$storageId.$extension',
          ),
        );
      }
      return _PreparedTransaction(
        transactionId: transactionId,
        stagingDirectory: stagingDirectory,
        resources: resources,
      );
    } on Object {
      // The staging directory was created before it could be returned to the
      // caller. Clean it up here so a failed preparation never leaves an
      // untracked staging folder behind.
      await _cleanupStagingDirectory(
        stagingDirectory,
        stagingRootPath: stagingRoot.path,
      );
      rethrow;
    }
  }

  Future<String> _readResourceForExport({
    required String path,
    required _ArchiveEntryKind kind,
    required Map<String, Uint8List> archiveFiles,
    required Map<String, String> origins,
  }) async {
    final label = kind == _ArchiveEntryKind.cover ? '封面' : '音频';
    final fileName = _fileBaseName(path);
    if (!_safeArchiveFilePattern.hasMatch(fileName)) {
      throw FullBackupException('$label文件名无效，无法完整备份：$path');
    }
    final extension = _extensionOfFileName(fileName);
    final allowed = kind == _ArchiveEntryKind.cover
        ? allowedCoverImageExtensions
        : allowedAudioFileExtensions;
    if (!allowed.contains(extension)) {
      throw FullBackupException('$label文件格式不受支持，无法完整备份：$path');
    }
    final prefix = kind == _ArchiveEntryKind.cover
        ? 'assets/covers/'
        : 'assets/audio/';
    final archivePath = '$prefix$fileName';
    final normalizedSource = _normalizedPath(path);
    final existingOrigin = origins[archivePath];
    if (existingOrigin != null) {
      if (existingOrigin != normalizedSource) {
        throw FullBackupException('不同事件引用了同名但路径不同的$label文件：$fileName');
      }
      return archivePath;
    }
    final file = File(path);
    if (!await file.exists()) {
      throw FullBackupException('$label文件不存在，无法完整备份：$path');
    }
    final length = await file.length();
    final limit = kind == _ArchiveEntryKind.cover
        ? maximumFullBackupCoverBytes
        : maximumFullBackupAudioBytes;
    if (length <= 0) {
      throw FullBackupException('$label文件为空，无法完整备份：$path');
    }
    if (length > limit) {
      throw FullBackupException('$label文件超过完整备份允许的大小：$path');
    }
    final bytes = await file.readAsBytes();
    if (bytes.isEmpty || bytes.length > limit) {
      throw FullBackupException('$label文件读取失败或超过大小限制：$path');
    }
    origins[archivePath] = normalizedSource;
    archiveFiles[archivePath] = bytes;
    return archivePath;
  }

  static void _validateEventsForExport(List<CountdownEvent> events) {
    final ids = <String>{};
    for (final event in events) {
      final messages = CountdownExchange.validateEventFields(event);
      if (messages.isNotEmpty) {
        throw FullBackupException('当前事件数据无效，无法导出完整备份：${messages.join('；')}');
      }
      if (!ids.add(event.id)) {
        throw FullBackupException('当前事件 ID 重复，无法导出完整备份：${event.id}');
      }
    }
  }

  static CountdownEvent _resolveImportedEvent(
    CountdownEvent event,
    Map<String, String> savedCoverPaths,
    Map<String, String> savedAudioPaths,
  ) {
    final coverPath = event.coverImagePath;
    final soundPath = event.soundPath;
    String? resolvedCover = coverPath;
    if (coverPath != null && coverPath.isNotEmpty) {
      resolvedCover = savedCoverPaths[coverPath];
      if (resolvedCover == null) {
        throw FullBackupException('事件「${event.id}」的封面资源映射失败。');
      }
    }
    String? resolvedSound = soundPath;
    if (soundPath != null && soundPath.isNotEmpty) {
      resolvedSound = savedAudioPaths[soundPath];
      if (resolvedSound == null) {
        throw FullBackupException('事件「${event.id}」的音频资源映射失败。');
      }
    }
    return event.copyWith(
      coverImagePath: resolvedCover,
      soundPath: resolvedSound,
    );
  }

  static FullBackupManifest _parseManifest(Uint8List bytes) {
    final json = _decodeJsonMap(bytes, 'manifest.json');
    if (json['format'] != fullBackupFormat) {
      throw const FullBackupException('所选文件不是倒数日的完整备份包（format 不匹配）。');
    }
    final rawFormatVersion = json['formatVersion'];
    if (rawFormatVersion is! int) {
      throw const FullBackupException('manifest.json 缺少有效的 formatVersion 字段。');
    }
    if (rawFormatVersion != fullBackupFormatVersion) {
      throw FullBackupException(
        '不支持的完整备份格式版本：$rawFormatVersion（当前仅支持 $fullBackupFormatVersion）。',
      );
    }
    final appName = json['appName'];
    if (appName is! String || appName.trim().isEmpty) {
      throw const FullBackupException('manifest.json 缺少有效的 appName 字段。');
    }
    final rawCreatedAt = json['createdAt'];
    final createdAt = rawCreatedAt is String
        ? DateTime.tryParse(rawCreatedAt)
        : null;
    if (createdAt == null) {
      throw const FullBackupException('manifest.json 缺少有效的 createdAt 字段。');
    }
    return FullBackupManifest(
      formatVersion: rawFormatVersion,
      appName: appName,
      createdAt: createdAt.toUtc(),
      eventCount: _requireCount(json, 'eventCount'),
      coverCount: _requireCount(json, 'coverCount'),
      audioCount: _requireCount(json, 'audioCount'),
    );
  }

  static void _verifyChecksums(
    Map<String, Uint8List> files,
    FullBackupManifest manifest,
  ) {
    final json = _decodeJsonMap(files['checksums.json']!, 'checksums.json');
    if (json['algorithm'] != 'sha256') {
      throw const FullBackupException('checksums.json 使用了不支持的校验算法。');
    }
    final eventData = json['eventData'];
    if (eventData is! Map<String, dynamic>) {
      throw const FullBackupException('checksums.json 缺少 eventData 校验项。');
    }
    if (eventData['path'] != 'countdowns.json') {
      throw const FullBackupException('checksums.json 的 eventData 路径无效。');
    }
    final eventDigest = eventData['digest'];
    if (eventDigest is! String || !_sha256Pattern.hasMatch(eventDigest)) {
      throw const FullBackupException('checksums.json 的 eventData 摘要格式无效。');
    }
    if (_sha256Hex(files['countdowns.json']!) != eventDigest) {
      throw const FullBackupException('事件数据文件的 SHA-256 校验失败，备份包可能已损坏。');
    }

    final listedCovers = _verifyAssetChecksumList(
      rawList: json['covers'],
      prefix: 'assets/covers/',
      allowedExtensions: allowedCoverImageExtensions,
      files: files,
      label: '封面',
    );
    final listedAudio = _verifyAssetChecksumList(
      rawList: json['audio'],
      prefix: 'assets/audio/',
      allowedExtensions: allowedAudioFileExtensions,
      files: files,
      label: '音频',
    );
    final actualCovers = files.keys
        .where((path) => path.startsWith('assets/covers/'))
        .toSet();
    final actualAudio = files.keys
        .where((path) => path.startsWith('assets/audio/'))
        .toSet();
    if (listedCovers.length != actualCovers.length ||
        !listedCovers.containsAll(actualCovers)) {
      throw const FullBackupException('checksums.json 的封面清单与备份包内文件不一致。');
    }
    if (listedAudio.length != actualAudio.length ||
        !listedAudio.containsAll(actualAudio)) {
      throw const FullBackupException('checksums.json 的音频清单与备份包内文件不一致。');
    }
    if (manifest.coverCount != actualCovers.length) {
      throw const FullBackupException('manifest.json 记录的封面数量与备份包内文件不一致。');
    }
    if (manifest.audioCount != actualAudio.length) {
      throw const FullBackupException('manifest.json 记录的音频数量与备份包内文件不一致。');
    }
  }

  static Set<String> _verifyAssetChecksumList({
    required Object? rawList,
    required String prefix,
    required Set<String> allowedExtensions,
    required Map<String, Uint8List> files,
    required String label,
  }) {
    if (rawList is! List<Object?>) {
      throw FullBackupException('checksums.json 的$label校验列表无效。');
    }
    final seen = <String>{};
    for (final item in rawList) {
      if (item is! Map<String, dynamic>) {
        throw FullBackupException('checksums.json 的$label校验项无效。');
      }
      final path = item['path'];
      final digest = item['digest'];
      if (path is! String ||
          !_isAllowedResourceArchivePath(path, prefix, allowedExtensions)) {
        throw FullBackupException('checksums.json 包含无效的$label资源路径。');
      }
      if (!seen.add(path)) {
        throw FullBackupException('checksums.json 包含重复的$label资源项：$path');
      }
      if (digest is! String || !_sha256Pattern.hasMatch(digest)) {
        throw FullBackupException('checksums.json 的$label摘要格式无效：$path');
      }
      final bytes = files[path];
      if (bytes == null) {
        throw FullBackupException('checksums.json 引用了备份包中不存在的$label文件：$path');
      }
      if (_sha256Hex(bytes) != digest) {
        throw FullBackupException('$label资源 SHA-256 校验失败：$path');
      }
    }
    return seen;
  }

  static Map<String, dynamic> _decodeJsonMap(Uint8List bytes, String label) {
    final String text;
    try {
      text = utf8.decode(bytes);
    } on FormatException {
      throw FullBackupException('$label 不是有效的 UTF-8 文本。');
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(
        text.startsWith('\uFEFF') ? text.substring(1) : text,
      );
    } on FormatException {
      throw FullBackupException('$label 不是有效的 JSON 文件。');
    }
    if (decoded is! Map<String, dynamic>) {
      throw FullBackupException('$label 顶层必须是 JSON 对象。');
    }
    return decoded;
  }

  static int _requireCount(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is! int || value < 0) {
      throw FullBackupException('manifest.json 缺少有效的 $key 字段。');
    }
    return value;
  }

  static void _validateArchiveEntryPath(String name) {
    if (name.isEmpty ||
        name.contains('\u0000') ||
        name.contains('\\') ||
        name.startsWith('/') ||
        RegExp(r'^[A-Za-z]:').hasMatch(name)) {
      throw FullBackupException('备份包包含不安全的文件路径：$name');
    }
    final isDirectory = name.endsWith('/');
    final candidate = isDirectory ? name.substring(0, name.length - 1) : name;
    if (candidate.isEmpty) {
      throw FullBackupException('备份包包含不安全的文件路径：$name');
    }
    final segments = candidate.split('/');
    if (segments.any(
      (segment) => segment.isEmpty || segment == '.' || segment == '..',
    )) {
      throw FullBackupException('备份包包含不安全的文件路径：$name');
    }
  }

  static _ArchiveEntryKind? _classifyArchiveFile(String name) {
    if (name == 'manifest.json' ||
        name == 'countdowns.json' ||
        name == 'checksums.json') {
      return _ArchiveEntryKind.jsonFile;
    }
    if (_isAllowedResourceArchivePath(
      name,
      'assets/covers/',
      allowedCoverImageExtensions,
    )) {
      return _ArchiveEntryKind.cover;
    }
    if (_isAllowedResourceArchivePath(
      name,
      'assets/audio/',
      allowedAudioFileExtensions,
    )) {
      return _ArchiveEntryKind.audio;
    }
    return null;
  }

  static bool _isAllowedResourceArchivePath(
    String path,
    String prefix,
    Set<String> allowedExtensions,
  ) {
    if (!path.startsWith(prefix)) {
      return false;
    }
    final fileName = path.substring(prefix.length);
    if (fileName.contains('/') || !_safeArchiveFilePattern.hasMatch(fileName)) {
      return false;
    }
    return allowedExtensions.contains(_extensionOfFileName(fileName));
  }

  static int _entrySizeLimit(_ArchiveEntryKind kind) {
    return switch (kind) {
      _ArchiveEntryKind.jsonFile => maximumFullBackupJsonBytes,
      _ArchiveEntryKind.cover => maximumFullBackupCoverBytes,
      _ArchiveEntryKind.audio => maximumFullBackupAudioBytes,
    };
  }

  static String _extensionOfFileName(String fileName) {
    final index = fileName.lastIndexOf('.');
    if (index <= 0 || index == fileName.length - 1) {
      return '';
    }
    return fileName.substring(index + 1).toLowerCase();
  }

  static String _archiveExtension(String path) {
    return _extensionOfFileName(_fileBaseName(path));
  }

  static String _fileBaseName(String path) {
    final index = path.lastIndexOf(RegExp(r'[\\/]'));
    return index == -1 ? path : path.substring(index + 1);
  }

  static String _sha256Hex(List<int> bytes) {
    return sha256.convert(bytes).toString();
  }

  static _ReferencedPaths _collectReferencedPaths(List<CountdownEvent> events) {
    final covers = <String, String>{};
    final sounds = <String, String>{};
    for (final event in events) {
      final coverPath = event.coverImagePath;
      if (coverPath != null && coverPath.isNotEmpty) {
        covers.putIfAbsent(_pathKey(coverPath), () => coverPath);
      }
      final soundPath = event.soundPath;
      if (soundPath != null && soundPath.isNotEmpty) {
        sounds.putIfAbsent(_pathKey(soundPath), () => soundPath);
      }
    }
    return _ReferencedPaths(covers: covers, sounds: sounds);
  }

  Future<void> _writeJournal(File file, _ImportJournal journal) async {
    await file.parent.create(recursive: true);
    final payload = <String, Object>{
      'journalVersion': 1,
      'transactionId': journal.transactionId,
      'stagingDirectory': journal.stagingDirectory,
      'previousCountdowns': journal.previousCountdowns,
      'plannedResources': journal.plannedResources
          .map(
            (resource) => <String, Object>{
              'kind': resource.kind == _ArchiveEntryKind.cover
                  ? 'cover'
                  : 'sound',
              'path': resource.path,
            },
          )
          .toList(growable: false),
    };
    final temporary = File('${file.path}.tmp');
    try {
      await temporary.writeAsString(jsonEncode(payload), flush: true);
      if (await file.exists()) {
        await file.delete();
      }
      await temporary.rename(file.path);
    } on Object {
      if (await temporary.exists()) {
        try {
          await temporary.delete();
        } on FileSystemException {
          // Preserve the original journal write failure.
        }
      }
      rethrow;
    }
  }

  _ImportJournal _parseJournal(
    String raw, {
    required String workspacePath,
    required String stagingRootPath,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      throw const FullBackupException('完整备份自动恢复日志不是有效的 JSON，未修改本地数据。');
    }
    if (decoded is! Map<String, dynamic> || decoded['journalVersion'] != 1) {
      throw const FullBackupException('完整备份自动恢复日志版本无效，未修改本地数据。');
    }
    final transactionId = decoded['transactionId'];
    final stagingDirectory = decoded['stagingDirectory'];
    final previousCountdowns = decoded['previousCountdowns'];
    final rawResources = decoded['plannedResources'];
    if (transactionId is! String ||
        transactionId.isEmpty ||
        !_safeTransactionIdPattern.hasMatch(transactionId) ||
        stagingDirectory is! String ||
        previousCountdowns is! String ||
        rawResources is! List<Object?>) {
      throw const FullBackupException('完整备份自动恢复日志字段无效，未修改本地数据。');
    }
    if (!_isPathWithin(stagingDirectory, stagingRootPath) ||
        _samePath(
          _normalizedPath(stagingDirectory),
          _normalizedPath(stagingRootPath),
        )) {
      throw const FullBackupException('完整备份自动恢复日志的暂存路径不合法，未修改本地数据。');
    }
    final List<CountdownEvent> previousEvents;
    try {
      previousEvents = CountdownStoreCodec.decode(previousCountdowns).events;
    } on FormatException {
      throw const FullBackupException('完整备份自动恢复日志中的事件快照无效，未修改本地数据。');
    }

    final coversDirectory = '$workspacePath${Platform.pathSeparator}covers';
    final soundsDirectory = '$workspacePath${Platform.pathSeparator}sounds';
    final resources = <_JournalResource>[];
    for (final item in rawResources) {
      if (item is! Map<String, dynamic>) {
        throw const FullBackupException('完整备份自动恢复日志的资源条目无效，未修改本地数据。');
      }
      final kindName = item['kind'];
      final path = item['path'];
      if (path is! String) {
        throw const FullBackupException('完整备份自动恢复日志的资源路径无效，未修改本地数据。');
      }
      final _ArchiveEntryKind kind;
      final String managedDirectory;
      final Set<String> allowedExtensions;
      if (kindName == 'cover') {
        kind = _ArchiveEntryKind.cover;
        managedDirectory = coversDirectory;
        allowedExtensions = allowedCoverImageExtensions;
      } else if (kindName == 'sound') {
        kind = _ArchiveEntryKind.audio;
        managedDirectory = soundsDirectory;
        allowedExtensions = allowedAudioFileExtensions;
      } else {
        throw const FullBackupException('完整备份自动恢复日志的资源类型无效，未修改本地数据。');
      }
      if (!_isPathWithin(path, managedDirectory) ||
          _samePath(_normalizedPath(path), _normalizedPath(managedDirectory))) {
        throw const FullBackupException('完整备份自动恢复日志的资源路径超出受管目录，未修改本地数据。');
      }
      final fileName = _fileBaseName(path);
      final extension = _extensionOfFileName(fileName);
      if (!_safeArchiveFilePattern.hasMatch(fileName) ||
          !allowedExtensions.contains(extension)) {
        throw const FullBackupException('完整备份自动恢复日志的资源文件名不合法，未修改本地数据。');
      }
      resources.add(_JournalResource(kind: kind, path: path));
    }

    return _ImportJournal(
      transactionId: transactionId,
      stagingDirectory: stagingDirectory,
      previousCountdowns: previousCountdowns,
      previousEvents: previousEvents,
      plannedResources: resources,
    );
  }

  Future<Directory> _workspaceDirectory({required bool create}) async {
    final root = await directoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days',
    );
    if (create) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<bool> _cleanupStagingDirectory(
    Directory directory, {
    required String stagingRootPath,
  }) async {
    if (!_isPathWithin(directory.path, stagingRootPath) ||
        _samePath(
          _normalizedPath(directory.path),
          _normalizedPath(stagingRootPath),
        )) {
      return false;
    }
    try {
      if (await directory.exists()) {
        await directory.delete(recursive: true);
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<void> _cleanupAllStagingDirectories(Directory stagingRoot) async {
    try {
      if (!await stagingRoot.exists()) {
        return;
      }
      await for (final entity in stagingRoot.list(followLinks: false)) {
        if (entity is! Directory) {
          continue;
        }
        try {
          await entity.delete(recursive: true);
        } on FileSystemException {
          // Orphaned staging files are harmless and retried on next startup.
        }
      }
    } on FileSystemException {
      // Cleanup is best-effort.
    }
  }

  Future<void> _deleteStaleJournalTemporary(Directory workspace) async {
    final temp = File(
      '${workspace.path}${Platform.pathSeparator}backups'
      '${Platform.pathSeparator}full-import-journal.json.tmp',
    );
    await _deleteFileQuietly(temp);
  }

  static Future<bool> _deleteFileQuietly(File file) async {
    try {
      if (await file.exists()) {
        await file.delete();
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  static String _pathKey(String path) {
    final normalized = _normalizedPath(path);
    return Platform.isWindows ? normalized.toLowerCase() : normalized;
  }

  static String _normalizedPath(String path) {
    return Uri.file(
      File(path).absolute.path,
      windows: Platform.isWindows,
    ).normalizePath().toFilePath(windows: Platform.isWindows);
  }

  static bool _isPathWithin(String child, String parent) {
    final childPath = _normalizedPath(child);
    final parentPath = _normalizedPath(parent);
    final separator = Platform.pathSeparator;
    final prefix = parentPath.endsWith(separator)
        ? parentPath
        : '$parentPath$separator';
    if (Platform.isWindows) {
      return childPath.toLowerCase().startsWith(prefix.toLowerCase());
    }
    return childPath.startsWith(prefix);
  }

  static bool _samePath(String left, String right) {
    if (Platform.isWindows) {
      return left.toLowerCase() == right.toLowerCase();
    }
    return left == right;
  }

  static String fullBackupFileName(DateTime time) {
    final local = time.toLocal();
    final stamp =
        '${local.year.toString().padLeft(4, '0')}'
        '${local.month.toString().padLeft(2, '0')}'
        '${local.day.toString().padLeft(2, '0')}-'
        '${local.hour.toString().padLeft(2, '0')}'
        '${local.minute.toString().padLeft(2, '0')}'
        '${local.second.toString().padLeft(2, '0')}';
    return 'countdown-days-full-backup-$stamp.$fullBackupFileExtension';
  }

  static String _friendlyCodecMessage(String message) {
    if (message.startsWith('Unsupported countdown schema version')) {
      return '不支持的事件数据版本，仅支持 schemaVersion 1 和 2。';
    }
    if (message == 'Countdown store must be a JSON object.') {
      return 'JSON 顶层必须是对象，且包含 schemaVersion 与 events。';
    }
    if (message == 'Countdown store events must be a list.') {
      return 'events 字段必须是数组。';
    }
    if (message == CountdownStoreCodec.legacyIntegrityNotAllowedMessage) {
      return 'schemaVersion 1 文件不应包含 integrity 字段。';
    }
    if (message == 'Countdown store integrity metadata is missing.') {
      return 'schemaVersion 2 事件数据缺少 integrity 完整性摘要。';
    }
    if (message == 'Countdown store integrity digest is malformed.') {
      return 'SHA-256 摘要格式不正确。';
    }
    return '事件数据格式无效：$message';
  }
}

class _ArchiveSizeLimitExceeded implements Exception {
  const _ArchiveSizeLimitExceeded();
}

/// Bounds streamed ZIP inflation before any oversized content is buffered.
class _BoundedArchiveOutputStream extends OutputStream {
  _BoundedArchiveOutputStream(this.limit)
    : super(byteOrder: ByteOrder.littleEndian);

  final int limit;
  final OutputMemoryStream _delegate = OutputMemoryStream();

  @override
  int get length => _delegate.length;

  void _ensureCapacity(int additionalBytes) {
    if (additionalBytes < 0 || _delegate.length + additionalBytes > limit) {
      throw const _ArchiveSizeLimitExceeded();
    }
  }

  @override
  void clear() => _delegate.clear();

  @override
  void flush() => _delegate.flush();

  @override
  void writeByte(int value) {
    _ensureCapacity(1);
    _delegate.writeByte(value);
  }

  @override
  void writeBytes(List<int> bytes, {int? length}) {
    _ensureCapacity(length ?? bytes.length);
    _delegate.writeBytes(bytes, length: length);
  }

  @override
  void writeStream(InputStream stream) {
    _ensureCapacity(stream.length);
    _delegate.writeStream(stream);
  }

  @override
  void writeBackReference(int distance, int count) {
    _ensureCapacity(count);
    _delegate.writeBackReference(distance, count);
  }

  @override
  Uint8List subset(int start, [int? end]) => _delegate.subset(start, end);

  Uint8List takeBytes() => Uint8List.fromList(_delegate.getBytes());
}
