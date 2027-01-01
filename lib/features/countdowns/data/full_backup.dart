import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:crypto/crypto.dart';

const String fullBackupFormat = 'countdown-days-full-backup';
const int legacyFullBackupFormatVersion = 1;
const int fullBackupFormatVersion = 2;
const String fullBackupFileExtension = 'cdbak';
const String fullBackupAppName = '倒数日';
const int maximumFullBackupArchiveBytes = 256 * 1024 * 1024;
const int maximumFullBackupUncompressedBytes = 512 * 1024 * 1024;
const int maximumFullBackupEntries = 5000;
const int maximumFullBackupCentralDirectoryBytes = 4 * 1024 * 1024;
const int maximumFullBackupJsonBytes = 20 * 1024 * 1024;
const int maximumFullBackupCoverBytes = 10 * 1024 * 1024;
const int maximumFullBackupAudioBytes = maximumAudioBytes;
const int maximumFullBackupBackgroundBytes = 10 * 1024 * 1024;
const String fullBackupPetFileName = 'pet-companion.v1.json';
const String fullBackupSettingsFileName = 'glass-settings.v1.json';
const int maximumSnapshotAttempts = 5;

const List<String> _requiredArchiveFilesV1 = <String>[
  'manifest.json',
  'countdowns.json',
  'checksums.json',
];
const List<String> _requiredArchiveFilesV2 = <String>[
  'manifest.json',
  'countdowns.json',
  fullBackupPetFileName,
  fullBackupSettingsFileName,
];

const Set<String> _allowedDirectoryNames = <String>{
  'assets/',
  'assets/covers/',
  'assets/audio/',
  'assets/backgrounds/',
};
const String _backgroundArchivePrefix = 'assets/backgrounds/';
const String _backgroundArchiveNamePattern =
    r'^custom-background\.(jpg|jpeg|png)$';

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

class FullBackupFileEntry {
  const FullBackupFileEntry({
    required this.path,
    required this.role,
    required this.required,
    required this.byteSize,
    required this.sha256,
  });

  final String path;
  final String role;
  final bool required;
  final int byteSize;
  final String sha256;

  Map<String, Object> toJson() => <String, Object>{
    'path': path,
    'role': role,
    'required': required,
    'byteSize': byteSize,
    'sha256': sha256,
  };
}

class FullBackupReference {
  const FullBackupReference({
    required this.from,
    required this.to,
    required this.type,
  });

  final String from;
  final String to;
  final String type;

  Map<String, Object> toJson() => <String, Object>{
    'from': from,
    'to': to,
    'type': type,
  };
}

class FullBackupManifest {
  const FullBackupManifest({
    required this.formatVersion,
    required this.appName,
    required this.createdAt,
    required this.eventCount,
    required this.coverCount,
    required this.audioCount,
    this.appVersion = '',
    this.dataFiles = const <FullBackupFileEntry>[],
    this.resourceFiles = const <FullBackupFileEntry>[],
    this.references = const <FullBackupReference>[],
    this.moduleRevisions = const <String, String>{},
    this.snapshotAttempt = 1,
  });

  final int formatVersion;
  final String appName;
  final DateTime createdAt;
  final int eventCount;
  final int coverCount;
  final int audioCount;
  final String appVersion;
  final List<FullBackupFileEntry> dataFiles;
  final List<FullBackupFileEntry> resourceFiles;
  final List<FullBackupReference> references;

  /// Revision markers captured for each module when the backup snapshot was
  /// read. They are diagnostic evidence for cross-module consistency and are
  /// validated as strings, never treated as paths.
  final Map<String, String> moduleRevisions;
  final int snapshotAttempt;

  bool get isV2 => formatVersion >= 2;

  Map<String, Object> toJson() {
    return <String, Object>{
      'format': fullBackupFormat,
      'formatVersion': formatVersion,
      'appName': appName,
      if (isV2) 'appVersion': appVersion,
      'createdAt': createdAt.toUtc().toIso8601String(),
      'eventCount': eventCount,
      'coverCount': coverCount,
      'audioCount': audioCount,
      if (isV2) ...<String, Object>{
        'dataFiles': dataFiles.map((entry) => entry.toJson()).toList(),
        'resourceFiles': resourceFiles.map((entry) => entry.toJson()).toList(),
        'references': references.map((entry) => entry.toJson()).toList(),
        'moduleRevisions': moduleRevisions,
        'snapshotAttempt': snapshotAttempt,
      },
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
    Map<String, Uint8List> backgroundFiles = const <String, Uint8List>{},
    this.petBytes,
    this.settingsBytes,
  }) : coverFiles = Map<String, Uint8List>.unmodifiable(coverFiles),
       audioFiles = Map<String, Uint8List>.unmodifiable(audioFiles),
       backgroundFiles = Map<String, Uint8List>.unmodifiable(backgroundFiles);

  final FullBackupManifest manifest;
  final String countdownsJson;
  final List<CountdownEvent> events;
  final Map<String, Uint8List> coverFiles;
  final Map<String, Uint8List> audioFiles;
  final Map<String, Uint8List> backgroundFiles;
  final Uint8List? petBytes;
  final Uint8List? settingsBytes;

  String? get backgroundArchivePath {
    if (backgroundFiles.isEmpty) {
      return null;
    }
    return backgroundFiles.keys.single;
  }

  Uint8List? get backgroundBytes {
    final path = backgroundArchivePath;
    return path == null ? null : backgroundFiles[path];
  }
}

class FullBackupInspection {
  const FullBackupInspection({
    required this.manifest,
    required this.preview,
    required this.archiveByteCount,
    this.petSummary,
    this.backgroundIncluded = false,
    this.hasSettings = false,
  });

  final FullBackupManifest manifest;
  final CountdownImportPreview preview;
  final int archiveByteCount;
  final String? petSummary;
  final bool backgroundIncluded;
  final bool hasSettings;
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
    this.formatVersion = legacyFullBackupFormatVersion,
    this.restoredPet = false,
    this.restoredSettings = false,
    this.restoredBackground = false,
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
  final int formatVersion;
  final bool restoredPet;
  final bool restoredSettings;
  final bool restoredBackground;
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

enum _ArchiveEntryKind { jsonFile, cover, audio, background }

class _PlannedResource {
  _PlannedResource({
    required this.kind,
    required this.archivePath,
    required this.storageId,
    required this.extension,
    required this.stagedPath,
    required this.expectedManagedPath,
    required this.digest,
  });

  final _ArchiveEntryKind kind;
  final String archivePath;
  final String storageId;
  final String extension;
  final String stagedPath;
  final String expectedManagedPath;
  final String digest;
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
  const _JournalResource({required this.kind, required this.path, this.sha256});

  final _ArchiveEntryKind kind;
  final String path;

  /// Content digest recorded by v2 transactions so crash recovery can tell a
  /// committed resource from a missing or altered one. Older journals omit it.
  final String? sha256;
}

class _RestoreModulePlan {
  _RestoreModulePlan({
    required this.key,
    required this.targetPath,
    required this.newStagedPath,
    required this.newDigest,
    required this.previousExisted,
    required this.previousStagedPath,
    required this.previousDigest,
  });

  final String key;
  final String targetPath;
  final String newStagedPath;
  final String newDigest;
  final bool previousExisted;
  final String? previousStagedPath;
  final String? previousDigest;
}

class _ImportJournalV2 {
  const _ImportJournalV2({
    required this.transactionId,
    required this.stagingDirectory,
    required this.previousCountdowns,
    required this.previousEvents,
    required this.plannedResources,
    required this.moduleFiles,
    required this.newEventsDigest,
    required this.previousEventsDigest,
  });

  final String transactionId;
  final String stagingDirectory;
  final String previousCountdowns;
  final List<CountdownEvent> previousEvents;
  final List<_JournalResource> plannedResources;
  final List<_RestoreModulePlan> moduleFiles;
  final String newEventsDigest;
  final String previousEventsDigest;
}

class _ReferencedPaths {
  const _ReferencedPaths({required this.covers, required this.sounds});

  final Map<String, String> covers;
  final Map<String, String> sounds;
}

class _SnapshotSource {
  const _SnapshotSource({
    required this.path,
    required this.signature,
    required this.digest,
    required this.verifyDigestOnRecheck,
  });

  final String path;
  final String signature;
  final String digest;
  final bool verifyDigestOnRecheck;
}

class _SnapshotChanged implements Exception {
  const _SnapshotChanged();
}

class _FullBackupSnapshot {
  _FullBackupSnapshot({
    required this.relativeEvents,
    required this.covers,
    required this.audio,
    required this.petBytes,
    required this.settingsBytes,
    required this.backgroundBytes,
    required this.backgroundArchivePath,
    required this.references,
    required this.sources,
    required this.attempt,
  });

  final List<CountdownEvent> relativeEvents;
  final Map<String, Uint8List> covers;
  final Map<String, Uint8List> audio;
  final Uint8List petBytes;
  final Uint8List settingsBytes;
  final Uint8List? backgroundBytes;
  final String? backgroundArchivePath;
  final List<FullBackupReference> references;
  final List<_SnapshotSource> sources;
  final int attempt;
}

int _preflightZipCentralDirectory(Uint8List bytes) {
  const invalid = FullBackupException('所选文件不是有效的 .cdbak 完整备份压缩包或已损坏。');
  const eocdMinimumSize = 22;
  const maximumCommentLength = 0xffff;
  if (bytes.length < eocdMinimumSize) {
    throw invalid;
  }
  final searchStart = bytes.length > eocdMinimumSize + maximumCommentLength
      ? bytes.length - eocdMinimumSize - maximumCommentLength
      : 0;
  var eocdOffset = -1;
  for (
    var offset = bytes.length - eocdMinimumSize;
    offset >= searchStart;
    offset--
  ) {
    if (bytes[offset] == 0x50 &&
        bytes[offset + 1] == 0x4b &&
        bytes[offset + 2] == 0x05 &&
        bytes[offset + 3] == 0x06) {
      eocdOffset = offset;
      break;
    }
  }
  if (eocdOffset < 0) {
    throw invalid;
  }
  final data = ByteData.sublistView(bytes);
  final diskNumber = data.getUint16(eocdOffset + 4, Endian.little);
  final centralDirectoryDisk = data.getUint16(eocdOffset + 6, Endian.little);
  final entriesOnDisk = data.getUint16(eocdOffset + 8, Endian.little);
  final totalEntries = data.getUint16(eocdOffset + 10, Endian.little);
  final centralDirectorySize = data.getUint32(eocdOffset + 12, Endian.little);
  final centralDirectoryOffset = data.getUint32(eocdOffset + 16, Endian.little);
  final commentLength = data.getUint16(eocdOffset + 20, Endian.little);
  if (commentLength != bytes.length - eocdOffset - eocdMinimumSize) {
    throw invalid;
  }
  if (diskNumber == 0xffff ||
      centralDirectoryDisk == 0xffff ||
      entriesOnDisk == 0xffff ||
      totalEntries == 0xffff ||
      centralDirectorySize == 0xffffffff ||
      centralDirectoryOffset == 0xffffffff) {
    throw const FullBackupException('备份包使用 ZIP64 扩展格式，当前不支持读取。');
  }
  if (diskNumber != 0 ||
      centralDirectoryDisk != 0 ||
      entriesOnDisk != totalEntries) {
    throw const FullBackupException('备份包为分卷 ZIP 或中央目录记录不一致，无法读取。');
  }
  if (totalEntries == 0) {
    throw invalid;
  }
  if (totalEntries > maximumFullBackupEntries) {
    throw const FullBackupException('备份包内的文件条目数量超过上限。');
  }
  if (centralDirectorySize > maximumFullBackupCentralDirectoryBytes) {
    throw const FullBackupException('备份包中央目录过大，已拒绝读取。');
  }
  if (centralDirectoryOffset > eocdOffset ||
      centralDirectorySize > eocdOffset - centralDirectoryOffset) {
    throw const FullBackupException('备份包中央目录偏移或大小越界。');
  }
  if (centralDirectorySize < totalEntries * 46) {
    throw const FullBackupException('备份包中央目录大小与条目数量不一致。');
  }
  return totalEntries;
}

/// Versioned full backup (`.cdbak`) export, inspection, and transactional
/// import for events, pet state, settings, background, covers and custom audio.
///
/// Format version 1 remains readable and restorable. Version 2 adds an
/// independently verifiable manifest covering every data and resource file,
/// plus a cross-module consistency snapshot before the archive is encoded.
class FullBackupService {
  FullBackupService({
    required this.directoryProvider,
    required this.coverImageStore,
    required this.audioFileStore,
    DateTime Function()? clock,
    this.appVersion = countdownAppVersion,
    this.snapshotConsistencyHook,
    this.onModuleRestoreStart,
    this.onModuleRestoreEnd,
  }) : _clock = clock ?? DateTime.now;

  final CountdownDirectoryProvider directoryProvider;
  final CoverImageStore coverImageStore;
  final AudioFileStore audioFileStore;
  final DateTime Function() _clock;
  final String appVersion;

  /// Optional test hook invoked after a snapshot is read and before it is
  /// validated. Returning normally lets export retry if files changed.
  final Future<void> Function()? snapshotConsistencyHook;

  /// Optional coordination hooks used by the running app to pause independent
  /// module writers (for example the pet reward queue) during a full restore.
  final Future<void> Function()? onModuleRestoreStart;
  final Future<void> Function()? onModuleRestoreEnd;
  int _transactionSequence = 0;

  Future<FullBackupExportResult> exportBackup(
    List<CountdownEvent> events,
  ) async {
    final eventSnapshot = List<CountdownEvent>.of(events);
    _validateEventsForExport(eventSnapshot);
    final workspace = await _workspaceDirectory(create: false);

    _FullBackupSnapshot? snapshot;
    for (var attempt = 1; attempt <= maximumSnapshotAttempts; attempt++) {
      try {
        final captured = await _captureSnapshot(
          workspace: workspace,
          events: eventSnapshot,
          attempt: attempt,
        );
        if (snapshotConsistencyHook != null) {
          await snapshotConsistencyHook!();
        }
        if (await _snapshotStillCurrent(captured.sources)) {
          snapshot = captured;
          break;
        }
      } on _SnapshotChanged {
        // A file changed while it was being read; retry a fresh snapshot.
      }
    }
    if (snapshot == null) {
      throw const FullBackupException('备份期间本地数据持续发生变化，无法生成一致的快照，请稍后重试。');
    }

    final countdownsJson = CountdownStoreCodec.encode(snapshot.relativeEvents);
    final countdownsBytes = Uint8List.fromList(utf8.encode(countdownsJson));
    if (countdownsBytes.length > maximumFullBackupJsonBytes) {
      throw const FullBackupException('事件数据超过完整备份允许的 20 MB 上限。');
    }

    final sortedCovers = snapshot.covers.keys.toList()..sort();
    final sortedAudio = snapshot.audio.keys.toList()..sort();
    final sortedBackground = snapshot.backgroundArchivePath == null
        ? const <String>[]
        : <String>[snapshot.backgroundArchivePath!];
    final dataFiles = <FullBackupFileEntry>[
      _fileEntry('countdowns.json', 'events', true, countdownsBytes),
      _fileEntry(fullBackupPetFileName, 'pet', true, snapshot.petBytes),
      _fileEntry(
        fullBackupSettingsFileName,
        'settings',
        true,
        snapshot.settingsBytes,
      ),
    ];
    final resourceFiles = <FullBackupFileEntry>[
      for (final path in sortedCovers)
        _fileEntry(
          path,
          'cover',
          snapshot.references.any(
            (reference) =>
                reference.to == path && reference.type == 'event_cover',
          ),
          snapshot.covers[path]!,
        ),
      for (final path in sortedAudio)
        _fileEntry(path, 'audio', true, snapshot.audio[path]!),
      for (final path in sortedBackground)
        _fileEntry(path, 'background', true, snapshot.backgroundBytes!),
    ];
    final revisions = <String, String>{
      'events': _sha256Hex(countdownsBytes),
      'pet': _sha256Hex(snapshot.petBytes),
      'settings': _sha256Hex(snapshot.settingsBytes),
      'background': snapshot.backgroundBytes == null
          ? 'none'
          : _sha256Hex(snapshot.backgroundBytes!),
      'covers': _sha256Hex(
        utf8.encode(
          sortedCovers
              .map((path) => '$path:${_sha256Hex(snapshot!.covers[path]!)}')
              .join('\n'),
        ),
      ),
      'audio': _sha256Hex(
        utf8.encode(
          sortedAudio
              .map((path) => '$path:${_sha256Hex(snapshot!.audio[path]!)}')
              .join('\n'),
        ),
      ),
    };
    final manifest = FullBackupManifest(
      formatVersion: fullBackupFormatVersion,
      appName: fullBackupAppName,
      appVersion: appVersion,
      createdAt: _clock().toUtc(),
      eventCount: snapshot.relativeEvents.length,
      coverCount: sortedCovers.length,
      audioCount: sortedAudio.length,
      dataFiles: List<FullBackupFileEntry>.unmodifiable(dataFiles),
      resourceFiles: List<FullBackupFileEntry>.unmodifiable(resourceFiles),
      references: List<FullBackupReference>.unmodifiable(snapshot.references),
      moduleRevisions: Map<String, String>.unmodifiable(revisions),
      snapshotAttempt: snapshot.attempt,
    );

    final archive = Archive();
    archive.add(
      ArchiveFile.bytes(
        'manifest.json',
        utf8.encode(jsonEncode(manifest.toJson())),
      ),
    );
    archive.add(ArchiveFile.bytes('countdowns.json', countdownsBytes));
    archive.add(ArchiveFile.bytes(fullBackupPetFileName, snapshot.petBytes));
    archive.add(
      ArchiveFile.bytes(fullBackupSettingsFileName, snapshot.settingsBytes),
    );
    for (final path in sortedCovers) {
      archive.add(ArchiveFile.bytes(path, snapshot.covers[path]!));
    }
    for (final path in sortedAudio) {
      archive.add(ArchiveFile.bytes(path, snapshot.audio[path]!));
    }
    for (final path in sortedBackground) {
      archive.add(ArchiveFile.bytes(path, snapshot.backgroundBytes!));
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

  Future<_FullBackupSnapshot> _captureSnapshot({
    required Directory workspace,
    required List<CountdownEvent> events,
    required int attempt,
  }) async {
    final sources = <String, _SnapshotSource>{};
    final separator = Platform.pathSeparator;
    final coversDirectory = '${workspace.path}${separator}covers';
    final soundsDirectory = '${workspace.path}${separator}sounds';
    final backgroundsDirectory = '${workspace.path}${separator}backgrounds';

    Future<({Uint8List bytes, _SnapshotSource source})> readFile(
      String path, {
      required String label,
      required int maxBytes,
      bool allowEmpty = false,
      bool verifyDigestOnRecheck = false,
    }) async {
      final normalized = _normalizedPath(path);
      final key = _pathKey(path);
      final cached = sources[key];
      if (cached != null) {
        final file = File(path);
        final Uint8List bytes;
        try {
          bytes = await file.readAsBytes();
        } on Object catch (error) {
          throw FullBackupException('$label读取失败：$error');
        }
        return (bytes: bytes, source: cached);
      }
      final FileStat before;
      final Uint8List bytes;
      final FileStat after;
      try {
        final type = await FileSystemEntity.type(path, followLinks: false);
        if (type != FileSystemEntityType.file) {
          throw FullBackupException('$label文件不存在或不是普通文件：$path');
        }
        final file = File(path);
        before = await file.stat();
        if (before.size < 0 || before.size > maxBytes) {
          throw FullBackupException('$label文件超过完整备份允许的大小：$path');
        }
        bytes = await file.readAsBytes();
        after = await file.stat();
      } on FullBackupException {
        rethrow;
      } on Object catch (error) {
        throw FullBackupException('$label读取失败：$error');
      }
      if (bytes.length > maxBytes) {
        throw FullBackupException('$label文件超过完整备份允许的大小：$path');
      }
      if (bytes.isEmpty && !allowEmpty) {
        throw FullBackupException('$label文件为空，无法完整备份：$path');
      }
      if (_statSignature(before) != _statSignature(after)) {
        throw const _SnapshotChanged();
      }
      final source = _SnapshotSource(
        path: normalized,
        signature: _statSignature(after),
        digest: _sha256Hex(bytes),
        verifyDigestOnRecheck: verifyDigestOnRecheck,
      );
      sources[key] = source;
      return (bytes: bytes, source: source);
    }

    // Settings and the optional managed background are read as one logical
    // module. The archive stores an archive-relative background path and
    // rewrites it to the local managed path on restore.
    final settingsPath =
        '${workspace.path}$separator$fullBackupSettingsFileName';
    Uint8List rawSettingsBytes;
    final settingsExists =
        await FileSystemEntity.type(settingsPath, followLinks: false) ==
        FileSystemEntityType.file;
    if (settingsExists) {
      rawSettingsBytes = (await readFile(
        settingsPath,
        label: '应用设置文件',
        maxBytes: maximumFullBackupJsonBytes,
        verifyDigestOnRecheck: true,
      )).bytes;
    } else {
      rawSettingsBytes = Uint8List.fromList(
        utf8.encode(jsonEncode(<String, Object>{'schemaVersion': 2})),
      );
    }
    final Map<String, dynamic> settingsMap;
    try {
      final decoded = jsonDecode(utf8.decode(rawSettingsBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('settings root is not an object');
      }
      settingsMap = Map<String, dynamic>.from(decoded);
    } on Object catch (error) {
      throw FullBackupException('应用设置文件无法解析，无法生成完整备份：$error');
    }
    final rawBackgroundPath = settingsMap['backgroundPath'];
    if (rawBackgroundPath != null && rawBackgroundPath is! String) {
      throw const FullBackupException('应用设置中的背景路径字段无效，无法生成完整备份。');
    }
    final backgroundPath = (rawBackgroundPath as String?)?.trim() ?? '';
    String? backgroundArchivePath;
    Uint8List? backgroundBytes;
    if (backgroundPath.isNotEmpty) {
      final normalizedBackground = _normalizedPath(backgroundPath);
      if (!_isPathWithin(normalizedBackground, backgroundsDirectory)) {
        throw const FullBackupException('背景图片路径不在应用受管目录中，无法完整备份。');
      }
      final fileName = _fileBaseName(backgroundPath);
      if (!RegExp(_backgroundArchiveNamePattern).hasMatch(fileName)) {
        throw const FullBackupException('背景图片文件名或格式无效，无法完整备份。');
      }
      backgroundArchivePath = '$_backgroundArchivePrefix$fileName';
      backgroundBytes = (await readFile(
        normalizedBackground,
        label: '背景图片',
        maxBytes: maximumFullBackupBackgroundBytes,
      )).bytes;
    }

    // Pet state is always represented. A first-run store without a file uses
    // the same starter state the app would show; an existing but unreadable
    // file must fail the backup instead of silently resetting the companion.
    final petPath = '${workspace.path}$separator$fullBackupPetFileName';
    final Uint8List petBytes;
    final petExists =
        await FileSystemEntity.type(petPath, followLinks: false) ==
        FileSystemEntityType.file;
    if (petExists) {
      petBytes = (await readFile(
        petPath,
        label: '宠物存档',
        maxBytes: maximumFullBackupJsonBytes,
        verifyDigestOnRecheck: true,
      )).bytes;
      _validatePetBytes(petBytes);
    } else {
      petBytes = Uint8List.fromList(
        utf8.encode(jsonEncode(PetCompanion.starter(_clock()).toJson())),
      );
    }

    final allCovers = <String, Uint8List>{};
    final allCoverOrigins = <String, String>{};
    final allAudio = <String, Uint8List>{};
    final audioOrigins = <String, String>{};

    Future<void> scanManagedResources({
      required String directoryPath,
      required String prefix,
      required Set<String> allowedExtensions,
      required Map<String, Uint8List> target,
      required Map<String, String> origins,
    }) async {
      final directory = Directory(directoryPath);
      if (!await directory.exists()) {
        return;
      }
      final entities = await directory.list(followLinks: false).toList();
      entities.sort((left, right) => left.path.compareTo(right.path));
      for (final entity in entities) {
        if (entity is! File) {
          continue;
        }
        final fileName = _fileBaseName(entity.path);
        if (!_isManagedResourceFileName(fileName, allowedExtensions)) {
          continue;
        }
        final limit = prefix == 'assets/covers/'
            ? maximumFullBackupCoverBytes
            : maximumFullBackupAudioBytes;
        final read = await readFile(
          entity.path,
          label: prefix == 'assets/covers/' ? '封面' : '音频',
          maxBytes: limit,
        );
        final archivePath = '$prefix$fileName';
        target[archivePath] = read.bytes;
        origins[archivePath] = _normalizedPath(entity.path);
      }
    }

    await scanManagedResources(
      directoryPath: coversDirectory,
      prefix: 'assets/covers/',
      allowedExtensions: allowedCoverImageExtensions,
      target: allCovers,
      origins: allCoverOrigins,
    );
    await scanManagedResources(
      directoryPath: soundsDirectory,
      prefix: 'assets/audio/',
      allowedExtensions: allowedAudioFileExtensions,
      target: allAudio,
      origins: audioOrigins,
    );

    Future<String?> includeEventResource({
      required String? sourcePath,
      required String label,
      required String prefix,
      required Set<String> allowedExtensions,
      required Map<String, Uint8List> target,
      required Map<String, String> origins,
      required int maxBytes,
    }) async {
      if (sourcePath == null || sourcePath.isEmpty) {
        return null;
      }
      final fileName = _fileBaseName(sourcePath);
      if (!_safeArchiveFilePattern.hasMatch(fileName) ||
          !allowedExtensions.contains(_extensionOfFileName(fileName))) {
        throw FullBackupException('$label文件名或格式无效，无法完整备份：$sourcePath');
      }
      final archivePath = '$prefix$fileName';
      final normalizedSource = _normalizedPath(sourcePath);
      final existingOrigin = origins[archivePath];
      if (existingOrigin != null) {
        if (existingOrigin != normalizedSource) {
          throw FullBackupException('不同事件引用了同名但路径不同的$label文件：$fileName');
        }
        return archivePath;
      }
      final read = await readFile(
        normalizedSource,
        label: label,
        maxBytes: maxBytes,
      );
      target[archivePath] = read.bytes;
      origins[archivePath] = normalizedSource;
      return archivePath;
    }

    final relativeEvents = <CountdownEvent>[];
    final references = <FullBackupReference>[];
    for (final event in events) {
      final archiveCover = await includeEventResource(
        sourcePath: event.coverImagePath,
        label: '封面',
        prefix: 'assets/covers/',
        allowedExtensions: allowedCoverImageExtensions,
        target: allCovers,
        origins: allCoverOrigins,
        maxBytes: maximumFullBackupCoverBytes,
      );
      final archiveSound = await includeEventResource(
        sourcePath: event.soundPath,
        label: '音频',
        prefix: 'assets/audio/',
        allowedExtensions: allowedAudioFileExtensions,
        target: allAudio,
        origins: audioOrigins,
        maxBytes: maximumFullBackupAudioBytes,
      );
      if (archiveCover != null) {
        references.add(
          FullBackupReference(
            from: 'event:${event.id}',
            to: archiveCover,
            type: 'event_cover',
          ),
        );
      }
      if (archiveSound != null) {
        references.add(
          FullBackupReference(
            from: 'event:${event.id}',
            to: archiveSound,
            type: 'event_sound',
          ),
        );
      }
      relativeEvents.add(
        event.copyWith(coverImagePath: archiveCover, soundPath: archiveSound),
      );
    }
    if (backgroundArchivePath != null) {
      references.add(
        FullBackupReference(
          from: 'settings',
          to: backgroundArchivePath,
          type: 'background',
        ),
      );
    }

    final normalizedSettings = Map<String, dynamic>.from(settingsMap);
    normalizedSettings.putIfAbsent('schemaVersion', () => 2);
    if (backgroundArchivePath != null) {
      normalizedSettings['backgroundPath'] = backgroundArchivePath;
    } else if (normalizedSettings.containsKey('backgroundPath')) {
      normalizedSettings['backgroundPath'] = null;
    }
    final settingsBytes = Uint8List.fromList(
      utf8.encode(jsonEncode(normalizedSettings)),
    );
    return _FullBackupSnapshot(
      relativeEvents: relativeEvents,
      covers: Map<String, Uint8List>.unmodifiable(allCovers),
      audio: Map<String, Uint8List>.unmodifiable(allAudio),
      petBytes: petBytes,
      settingsBytes: settingsBytes,
      backgroundBytes: backgroundBytes,
      backgroundArchivePath: backgroundArchivePath,
      references: List<FullBackupReference>.unmodifiable(references),
      sources: List<_SnapshotSource>.unmodifiable(sources.values),
      attempt: attempt,
    );
  }

  Future<bool> _snapshotStillCurrent(List<_SnapshotSource> sources) async {
    for (final source in sources) {
      try {
        final type = await FileSystemEntity.type(
          source.path,
          followLinks: false,
        );
        if (type != FileSystemEntityType.file) {
          return false;
        }
        final stat = await File(source.path).stat();
        if (_statSignature(stat) != source.signature) {
          return false;
        }
        if (source.verifyDigestOnRecheck) {
          final bytes = await File(source.path).readAsBytes();
          if (_sha256Hex(bytes) != source.digest) {
            return false;
          }
        }
      } on Object {
        return false;
      }
    }
    return true;
  }

  static String _statSignature(FileStat stat) {
    return '${stat.type}:${stat.size}:'
        '${stat.modified.toUtc().microsecondsSinceEpoch}';
  }

  static void _validatePetBytes(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('pet root is not an object');
      }
      final version = decoded['schemaVersion'];
      if (version != null && (version is! int || version < 1 || version > 2)) {
        throw FormatException('unsupported pet schema version $version');
      }
      PetCompanion.fromJson(decoded);
    } on Object catch (error) {
      throw FullBackupException('宠物存档无法解析，无法生成完整备份：$error');
    }
  }

  static FullBackupFileEntry _fileEntry(
    String path,
    String role,
    bool required,
    List<int> bytes,
  ) {
    return FullBackupFileEntry(
      path: path,
      role: role,
      required: required,
      byteSize: bytes.length,
      sha256: _sha256Hex(bytes),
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
      final expectedEntries = _preflightZipCentralDirectory(bytes);
      final directory = ZipDirectory();
      directory.read(InputMemoryStream(bytes));
      final headers = directory.fileHeaders;
      if (headers.isEmpty) {
        throw const FullBackupException('所选文件不是有效的 .cdbak 完整备份压缩包或已损坏。');
      }
      if (headers.length != expectedEntries) {
        throw const FullBackupException('备份包中央目录条目数量与目录结束记录不一致。');
      }
      if (headers.length !=
          headers.map((header) => header.filename).toSet().length) {
        throw const FullBackupException('备份包包含重复的文件条目。');
      }
      if (headers.length > maximumFullBackupEntries) {
        throw const FullBackupException('备份包内的文件条目数量超过上限。');
      }
      // Reject an archive whose declared uncompressed payload exceeds the
      // total budget before decompressing any entry. Per-entry limits alone
      // still allow a small archive with many large declared entries to make
      // the parser decompress up to the cumulative cap.
      var declaredUncompressedBytes = 0;
      for (final header in headers) {
        final name = header.filename;
        if (name.endsWith('/') || name.endsWith('\\')) {
          continue;
        }
        declaredUncompressedBytes += header.uncompressedSize;
        if (declaredUncompressedBytes > maximumFullBackupUncompressedBytes) {
          throw const FullBackupException('完整备份声明解压后的总大小超过上限。');
        }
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
        } on ArchiveLimitException {
          // archive 4.8.x enforces the declared uncompressed size inside
          // ZipFile.decompress and throws ArchiveLimitException before our
          // output stream reaches its cap.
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

    if (!files.containsKey('manifest.json') ||
        !files.containsKey('countdowns.json')) {
      throw const FullBackupException(
        '完整备份缺少必要文件：manifest.json 或 countdowns.json',
      );
    }

    final manifest = _parseManifest(files['manifest.json']!);
    if (manifest.isV2) {
      for (final requiredName in _requiredArchiveFilesV2) {
        if (!files.containsKey(requiredName)) {
          throw FullBackupException('完整备份缺少必要文件：$requiredName');
        }
      }
      _verifyV2ManifestFiles(files, manifest);
    } else {
      for (final requiredName in _requiredArchiveFilesV1) {
        if (!files.containsKey(requiredName)) {
          throw FullBackupException('完整备份缺少必要文件：$requiredName');
        }
      }
      _verifyChecksums(files, manifest);
      for (final name in files.keys) {
        final allowed =
            name == 'manifest.json' ||
            name == 'countdowns.json' ||
            name == 'checksums.json' ||
            name.startsWith('assets/covers/') ||
            name.startsWith('assets/audio/');
        if (!allowed) {
          throw FullBackupException('旧版备份包包含意外的文件条目：$name');
        }
      }
    }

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
    final backgroundFiles = <String, Uint8List>{};
    for (final entry in files.entries) {
      if (entry.key.startsWith('assets/covers/')) {
        coverFiles[entry.key] = entry.value;
      } else if (entry.key.startsWith('assets/audio/')) {
        audioFiles[entry.key] = entry.value;
      } else if (entry.key.startsWith(_backgroundArchivePrefix)) {
        backgroundFiles[entry.key] = entry.value;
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
    if (manifest.isV2) {
      _verifyV2References(
        manifest: manifest,
        events: preview.events,
        backgroundFiles: backgroundFiles,
        files: files,
      );
    }

    return FullBackupArchive(
      manifest: manifest,
      countdownsJson: eventsSource,
      events: preview.events,
      coverFiles: coverFiles,
      audioFiles: audioFiles,
      backgroundFiles: backgroundFiles,
      petBytes: manifest.isV2 ? files[fullBackupPetFileName] : null,
      settingsBytes: manifest.isV2 ? files[fullBackupSettingsFileName] : null,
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
    String? petSummary;
    final petBytes = archive.petBytes;
    if (petBytes != null) {
      try {
        final decoded =
            jsonDecode(utf8.decode(petBytes)) as Map<String, dynamic>;
        final pet = PetCompanion.fromJson(decoded);
        petSummary = '${pet.name} · Lv.${pet.level} · 金币 ${pet.coins}';
      } on Object {
        petSummary = '宠物存档已包含';
      }
    }
    return FullBackupInspection(
      manifest: archive.manifest,
      preview: preview,
      archiveByteCount: bytes.length,
      petSummary: petSummary,
      backgroundIncluded: archive.backgroundFiles.isNotEmpty,
      hasSettings: archive.settingsBytes != null,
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
    if (archive.manifest.isV2 && mode == CountdownImportMode.replace) {
      return _importFullArchiveV2(
        repository: repository,
        archive: archive,
        previous: previous,
      );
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
        formatVersion: archive.manifest.formatVersion,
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
        formatVersion: archive.manifest.formatVersion,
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
          formatVersion: archive.manifest.formatVersion,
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

  Future<FullBackupImportOutcome> _importFullArchiveV2({
    required CountdownRepository repository,
    required FullBackupArchive archive,
    required List<CountdownEvent> previous,
  }) async {
    final workspace = await _workspaceDirectory(create: true);
    final separator = Platform.pathSeparator;
    final stagingRoot = Directory('${workspace.path}${separator}staging');
    final backupDirectory = Directory('${workspace.path}${separator}backups');
    final journalFile = File(
      '${backupDirectory.path}${separator}full-import-journal.json',
    );
    if (await journalFile.exists()) {
      throw const FullBackupException('检测到尚未恢复的完整备份导入事务，请重启应用完成自动恢复后再试。');
    }

    final cleanupWarnings = <String>[];
    final createdPaths = <String>[];
    final plannedPaths = <String>[];
    _PreparedTransaction? transaction;
    var moduleHookStarted = false;
    var journalWritten = false;
    var modulePlans = const <_RestoreModulePlan>[];
    var journalResources = const <_JournalResource>[];

    Future<void> releaseModuleHook() async {
      if (!moduleHookStarted) {
        return;
      }
      moduleHookStarted = false;
      try {
        await onModuleRestoreEnd?.call();
      } on Object catch (error) {
        cleanupWarnings.add('恢复后刷新模块状态失败：$error');
      }
    }

    Future<void> cleanupStagingAndJournal() async {
      final prepared = transaction;
      if (prepared != null) {
        await _cleanupStagingDirectory(
          prepared.stagingDirectory,
          stagingRootPath: stagingRoot.path,
        );
      }
      await _deleteFileQuietly(journalFile);
    }

    try {
      // 1. Stage every resource and every module payload before touching live
      // data. Building the complete new state first is what lets replace mode
      // commit event + pet + settings + background as one transaction.
      final prepared = await _prepareTransaction(
        workspace: workspace,
        stagingRoot: stagingRoot,
        archive: archive,
        eventsToImport: archive.events,
      );
      transaction = prepared;
      for (final resource in prepared.resources) {
        plannedPaths.add(resource.expectedManagedPath);
      }
      journalResources = prepared.resources
          .map(
            (resource) => _JournalResource(
              kind: resource.kind,
              path: resource.expectedManagedPath,
              sha256: resource.digest,
            ),
          )
          .toList(growable: false);

      final modulesDirectory = Directory(
        '${prepared.stagingDirectory.path}${separator}modules',
      );
      final previousDirectory = Directory(
        '${prepared.stagingDirectory.path}${separator}previous',
      );
      await modulesDirectory.create(recursive: true);
      await previousDirectory.create(recursive: true);

      final backgroundArchivePath = archive.backgroundArchivePath;
      final backgroundExtension = backgroundArchivePath == null
          ? null
          : _archiveExtension(backgroundArchivePath);
      final backgroundTargetPath = backgroundExtension == null
          ? null
          : '${workspace.path}${separator}backgrounds$separator'
                'custom-background.$backgroundExtension';

      final Map<String, dynamic> settingsMap;
      try {
        final decoded = jsonDecode(utf8.decode(archive.settingsBytes!));
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('settings root is not an object');
        }
        settingsMap = Map<String, dynamic>.from(decoded);
      } on Object catch (error) {
        throw FullBackupException('备份包中的应用设置无法解析：$error');
      }
      settingsMap['backgroundPath'] = backgroundTargetPath;
      final normalizedSettingsBytes = Uint8List.fromList(
        utf8.encode(jsonEncode(settingsMap)),
      );
      final newModuleBytes = <String, Uint8List>{
        'pet': archive.petBytes!,
        'settings': normalizedSettingsBytes,
      };
      if (backgroundArchivePath != null) {
        newModuleBytes['background'] = archive.backgroundBytes!;
      }
      final moduleTargets = <String, String>{
        'pet': '${workspace.path}$separator$fullBackupPetFileName',
        'settings': '${workspace.path}$separator$fullBackupSettingsFileName',
      };
      if (backgroundTargetPath != null) {
        moduleTargets['background'] = backgroundTargetPath;
      }
      final newStagedPaths = <String, String>{};
      for (final entry in newModuleBytes.entries) {
        final stagedPath =
            '${modulesDirectory.path}$separator${entry.key}.payload';
        final file = File(stagedPath);
        await file.writeAsBytes(entry.value, flush: true);
        if (_sha256Hex(await file.readAsBytes()) != _sha256Hex(entry.value)) {
          throw FullBackupException('写入${entry.key}模块暂存文件失败。');
        }
        newStagedPaths[entry.key] = stagedPath;
      }

      // 2. Pause independent module writers only for the short commit window,
      // after potentially large resource staging has already completed.
      if (onModuleRestoreStart != null) {
        await onModuleRestoreStart!();
        moduleHookStarted = true;
      }

      final plans = <_RestoreModulePlan>[];
      for (final key in newModuleBytes.keys) {
        final targetPath = moduleTargets[key]!;
        final previousBytes = await _readOptionalRegularFile(
          targetPath,
          label: '现有$key数据',
        );
        String? previousStagedPath;
        String? previousDigest;
        if (previousBytes != null) {
          previousStagedPath =
              '${previousDirectory.path}$separator$key.previous';
          final previousFile = File(previousStagedPath);
          await previousFile.writeAsBytes(previousBytes, flush: true);
          previousDigest = _sha256Hex(await previousFile.readAsBytes());
        }
        plans.add(
          _RestoreModulePlan(
            key: key,
            targetPath: targetPath,
            newStagedPath: newStagedPaths[key]!,
            newDigest: _sha256Hex(newModuleBytes[key]!),
            previousExisted: previousBytes != null,
            previousStagedPath: previousStagedPath,
            previousDigest: previousDigest,
          ),
        );
      }
      modulePlans = List<_RestoreModulePlan>.unmodifiable(plans);

      // Remember the previously active managed background so a successful
      // restore can remove the old file when the backup points elsewhere or
      // has no background at all.
      final backgroundsDirectory = '${workspace.path}${separator}backgrounds';
      String? previousBackgroundPath;
      final previousSettingsPlan = plans
          .where((plan) => plan.key == 'settings')
          .first;
      if (previousSettingsPlan.previousExisted &&
          previousSettingsPlan.previousStagedPath != null) {
        try {
          final previousSettings = jsonDecode(
            utf8.decode(
              await File(previousSettingsPlan.previousStagedPath!)
                  .readAsBytes(),
            ),
          ) as Map<String, dynamic>;
          final rawPreviousBackground = previousSettings['backgroundPath'];
          if (rawPreviousBackground is String &&
              rawPreviousBackground.trim().isNotEmpty) {
            final normalizedPreviousBackground = _normalizedPath(
              rawPreviousBackground.trim(),
            );
            if (_isPathWithin(
                  normalizedPreviousBackground,
                  backgroundsDirectory,
                ) &&
                RegExp(_backgroundArchiveNamePattern)
                    .hasMatch(_fileBaseName(normalizedPreviousBackground))) {
              previousBackgroundPath = normalizedPreviousBackground;
            }
          }
        } on Object {
          // Previous settings are opaque bytes for transactional rollback;
          // failing to parse them only skips optional old-background cleanup.
        }
      }

      String? backupPath;
      try {
        backupPath = await repository.createBackupSnapshot(
          previous,
          reason: 'pre-full-import',
        );
      } on Object {
        throw const FullBackupException('完整备份导入前自动备份失败，未修改本地数据。');
      }

      // The transaction stores events with managed paths, not the archive's
      // relative asset paths. Compute the digest from that resolved shape so
      // crash recovery can recognize a committed restore even when the
      // restored event JSON is byte-for-byte identical to the previous data.
      final expectedCoverPaths = <String, String>{
        for (final resource in prepared.resources)
          if (resource.kind == _ArchiveEntryKind.cover)
            resource.archivePath: resource.expectedManagedPath,
      };
      final expectedAudioPaths = <String, String>{
        for (final resource in prepared.resources)
          if (resource.kind == _ArchiveEntryKind.audio)
            resource.archivePath: resource.expectedManagedPath,
      };
      final expectedResolvedEvents = archive.events
          .map(
            (event) => _resolveImportedEvent(
              event,
              expectedCoverPaths,
              expectedAudioPaths,
            ),
          )
          .toList(growable: false);
      try {
        await _writeJournalV2(
          journalFile,
          _ImportJournalV2(
            transactionId: prepared.transactionId,
            stagingDirectory: prepared.stagingDirectory.path,
            previousCountdowns: CountdownStoreCodec.encode(previous),
            previousEvents: previous,
            plannedResources: journalResources,
            moduleFiles: modulePlans,
            newEventsDigest: _sha256Hex(
              utf8.encode(CountdownStoreCodec.encode(expectedResolvedEvents)),
            ),
            previousEventsDigest: _sha256Hex(
              utf8.encode(CountdownStoreCodec.encode(previous)),
            ),
          ),
        );
        journalWritten = true;
      } on Object {
        throw const FullBackupException('无法写入完整备份事务日志，未修改本地数据。');
      }

      // 3. Commit resources, then events, then the remaining modules. Any
      // failure before verification rolls all three groups back together.
      final savedCoverPaths = <String, String>{};
      final savedAudioPaths = <String, String>{};
      final resourceDigests = <String, String>{};
      for (final resource in prepared.resources) {
        final stagedBytes = await File(resource.stagedPath).readAsBytes();
        if (stagedBytes.isEmpty) {
          throw FullBackupException('暂存资源为空：${resource.archivePath}');
        }
        resourceDigests[resource.archivePath] = _sha256Hex(stagedBytes);
        final String savedPath;
        if (resource.kind == _ArchiveEntryKind.cover) {
          savedPath = await coverImageStore.save(
            eventId: resource.storageId,
            bytes: stagedBytes,
            extension: resource.extension,
          );
          savedCoverPaths[resource.archivePath] = savedPath;
        } else {
          savedPath = await audioFileStore.save(
            eventId: resource.storageId,
            bytes: stagedBytes,
            extension: resource.extension,
          );
          savedAudioPaths[resource.archivePath] = savedPath;
        }
        resource.savedPath = savedPath;
        createdPaths.add(savedPath);
      }

      final resolvedEvents = archive.events
          .map(
            (event) =>
                _resolveImportedEvent(event, savedCoverPaths, savedAudioPaths),
          )
          .toList(growable: false);
      await repository.save(resolvedEvents);
      final reloadedEvents = await repository.load();
      if (reloadedEvents == null ||
          CountdownStoreCodec.encode(reloadedEvents) !=
              CountdownStoreCodec.encode(resolvedEvents)) {
        throw const FullBackupException('提交结果校验失败：重新读取的事件数据与恢复结果不一致。');
      }

      for (final plan in modulePlans) {
        final newBytes = await File(plan.newStagedPath).readAsBytes();
        if (_sha256Hex(newBytes) != plan.newDigest) {
          throw FullBackupException('模块暂存文件校验失败：${plan.key}');
        }
        await _atomicReplaceBytes(
          File(plan.targetPath),
          newBytes,
          tempSuffix: '.restore-${prepared.transactionId}.tmp',
        );
        final writtenBytes = await File(plan.targetPath).readAsBytes();
        if (_sha256Hex(writtenBytes) != plan.newDigest) {
          throw FullBackupException('模块写入后校验失败：${plan.key}');
        }
      }

      // 4. Re-verify every committed file before declaring success.
      final finalEvents = await repository.load();
      if (finalEvents == null ||
          CountdownStoreCodec.encode(finalEvents) !=
              CountdownStoreCodec.encode(resolvedEvents)) {
        throw const FullBackupException('最终校验失败：事件数据与预期不一致。');
      }
      for (final plan in modulePlans) {
        final bytes = await File(plan.targetPath).readAsBytes();
        if (_sha256Hex(bytes) != plan.newDigest) {
          throw FullBackupException('最终校验失败：${plan.key}数据摘要不一致。');
        }
      }
      for (final resource in prepared.resources) {
        final path = resource.savedPath;
        if (path == null ||
            resourceDigests[resource.archivePath] == null ||
            !await File(path).exists()) {
          throw FullBackupException('最终校验失败：资源文件缺失：${resource.archivePath}');
        }
        final savedBytes = await File(path).readAsBytes();
        if (_sha256Hex(savedBytes) != resourceDigests[resource.archivePath]) {
          throw FullBackupException('最终校验失败：资源文件摘要不一致：${resource.archivePath}');
        }
      }

      final previousPaths = _collectReferencedPaths(previous);
      final finalPaths = _collectReferencedPaths(resolvedEvents);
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
        if (previousBackgroundPath != null &&
            !_samePath(previousBackgroundPath, backgroundTargetPath ?? '')) {
          try {
            final oldBackground = File(previousBackgroundPath);
            if (await oldBackground.exists()) {
              await oldBackground.delete();
            }
          } on Object {
            cleanupWarnings.add('旧背景图片清理失败：$previousBackgroundPath');
          }
        }
      } on Object catch (error) {
        cleanupWarnings.add('恢复已提交，但旧资源清理阶段出现异常：$error');
      }

      try {
        await cleanupStagingAndJournal();
        await _cleanupAllStagingDirectories(stagingRoot);
      } on Object catch (error) {
        cleanupWarnings.add('恢复已提交，但暂存目录或事务日志清理失败：$error');
      }
      await releaseModuleHook();
      return FullBackupImportOutcome(
        events: List<CountdownEvent>.unmodifiable(resolvedEvents),
        mode: CountdownImportMode.replace,
        importedCount: resolvedEvents.length,
        skippedDuplicateCount: 0,
        totalCount: resolvedEvents.length,
        backupPath: backupPath,
        restoredCoverCount: savedCoverPaths.length,
        restoredAudioCount: savedAudioPaths.length,
        cleanupWarnings: List<String>.unmodifiable(cleanupWarnings),
        formatVersion: archive.manifest.formatVersion,
        restoredPet: true,
        restoredSettings: true,
        restoredBackground: backgroundArchivePath != null,
      );
    } on Object catch (error) {
      if (!journalWritten) {
        await cleanupStagingAndJournal();
        await releaseModuleHook();
        if (error is FullBackupException) {
          rethrow;
        }
        throw FullBackupException(
          '完整备份恢复准备失败，本地数据未被修改：${_describeError(error)}',
        );
      }
      final rolledBack = await _rollbackV2FromStaging(
        repository: repository,
        previous: previous,
        restorePlans: modulePlans,
        plannedResources: journalResources,
        extraResourcePaths: createdPaths,
      );
      if (rolledBack) {
        await cleanupStagingAndJournal();
        await _cleanupAllStagingDirectories(stagingRoot);
        await releaseModuleHook();
        throw FullBackupException(
          '完整备份恢复失败，已回滚到恢复前的全部模块数据：${_describeError(error)}',
          failureState: FullBackupFailureState.rolledBack,
        );
      }
      await releaseModuleHook();
      throw FullBackupException(
        '完整备份恢复失败，自动回滚写入也失败，请使用恢复前快照或保留的恢复日志处理：${_describeError(error)}',
        failureState: FullBackupFailureState.rollbackFailed,
      );
    }
  }

  static String _describeError(Object error) {
    return error is FullBackupException ? error.message : '$error';
  }

  Future<void> _writeJournalV2(File file, _ImportJournalV2 journal) async {
    await file.parent.create(recursive: true);
    final payload = <String, Object>{
      'journalVersion': 2,
      'transactionId': journal.transactionId,
      'stagingDirectory': journal.stagingDirectory,
      'previousCountdowns': journal.previousCountdowns,
      'newEventsDigest': journal.newEventsDigest,
      'previousEventsDigest': journal.previousEventsDigest,
      'plannedResources': journal.plannedResources
          .map(
            (resource) => <String, Object>{
              'kind': resource.kind == _ArchiveEntryKind.cover
                  ? 'cover'
                  : 'sound',
              'path': resource.path,
              if (resource.sha256 != null) 'sha256': resource.sha256!,
            },
          )
          .toList(growable: false),
      'moduleFiles': journal.moduleFiles
          .map(
            (plan) => <String, Object?>{
              'key': plan.key,
              'targetPath': plan.targetPath,
              'newStagedPath': plan.newStagedPath,
              'newDigest': plan.newDigest,
              'previousExisted': plan.previousExisted,
              'previousStagedPath': plan.previousStagedPath,
              'previousDigest': plan.previousDigest,
            },
          )
          .toList(growable: false),
    };
    final expected = jsonEncode(payload);
    final temporary = File('${file.path}.tmp');
    try {
      await deleteTemporaryArtifactQuietly(temporary);
      await temporary.writeAsString(expected, flush: true);
      if (await temporary.readAsString() != expected) {
        throw const FileSystemException('完整备份事务日志临时文件回读校验失败。');
      }
      if (await file.exists()) {
        await file.delete();
      }
      await temporary.rename(file.path);
      if (await file.readAsString() != expected) {
        throw const FileSystemException('完整备份事务日志写入回读校验失败。');
      }
    } on Object {
      await deleteTemporaryArtifactQuietly(temporary);
      rethrow;
    }
  }

  Future<Uint8List?> _readOptionalRegularFile(
    String path, {
    required String label,
  }) async {
    final type = await FileSystemEntity.type(path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      return null;
    }
    if (type != FileSystemEntityType.file) {
      throw FullBackupException('$label不是普通文件：$path');
    }
    try {
      return await File(path).readAsBytes();
    } on Object catch (error) {
      throw FullBackupException('$label读取失败：$error');
    }
  }

  Future<void> _atomicReplaceBytes(
    File target,
    List<int> bytes, {
    required String tempSuffix,
  }) async {
    await target.parent.create(recursive: true);
    final temporary = File('${target.path}$tempSuffix');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      final persisted = await temporary.readAsBytes();
      if (persisted.length != bytes.length ||
          _sha256Hex(persisted) != _sha256Hex(bytes)) {
        throw const FileSystemException('暂存模块文件回读校验失败。');
      }
      try {
        await temporary.rename(target.path);
      } on FileSystemException {
        if (await target.exists()) {
          await target.delete();
        }
        await temporary.rename(target.path);
      }
    } on Object {
      await deleteTemporaryArtifactQuietly(temporary);
      rethrow;
    }
  }

  Future<bool> _rollbackV2FromStaging({
    required CountdownRepository repository,
    required List<CountdownEvent> previous,
    required List<_RestoreModulePlan> restorePlans,
    required List<_JournalResource> plannedResources,
    Iterable<String> extraResourcePaths = const <String>[],
  }) async {
    var ok = true;
    try {
      for (final plan in restorePlans) {
        try {
          if (plan.previousExisted) {
            final stagedPath = plan.previousStagedPath;
            final previousDigest = plan.previousDigest;
            if (previousDigest == null) {
              ok = false;
              continue;
            }
            // If startup recovery already restored (and cleaned) this module,
            // the live target matches the previous digest and rollback can be
            // idempotent even if the staged snapshot no longer exists.
            if (await _moduleMatchesDigest(plan.targetPath, previousDigest)) {
              continue;
            }
            if (stagedPath == null || !await File(stagedPath).exists()) {
              ok = false;
              continue;
            }
            final bytes = await File(stagedPath).readAsBytes();
            if (_sha256Hex(bytes) != previousDigest) {
              ok = false;
              continue;
            }
            await _atomicReplaceBytes(
              File(plan.targetPath),
              bytes,
              tempSuffix:
                  '.rollback-${DateTime.now().microsecondsSinceEpoch}.tmp',
            );
            if (!await _moduleMatchesDigest(plan.targetPath, previousDigest)) {
              ok = false;
            }
          } else if (await File(plan.targetPath).exists()) {
            await File(plan.targetPath).delete();
          }
        } on Object {
          ok = false;
        }
      }
      for (final resource in plannedResources) {
        if (resource.kind == _ArchiveEntryKind.cover) {
          try {
            await coverImageStore.delete(resource.path);
          } on Object {
            // Best effort; orphan resource scan can clean it up later.
          }
        } else {
          try {
            await audioFileStore.delete(resource.path);
          } on Object {
            // Best effort; orphan resource scan can clean it up later.
          }
        }
      }
      for (final path in extraResourcePaths) {
        try {
          await coverImageStore.delete(path);
        } on Object {
          // Try audio store as well; managed stores validate paths.
        }
        try {
          await audioFileStore.delete(path);
        } on Object {
          // Best effort cleanup of a store-specific saved path.
        }
      }
      try {
        await repository.save(previous);
        final reloaded = await repository.load();
        if (reloaded == null ||
            CountdownStoreCodec.encode(reloaded) !=
                CountdownStoreCodec.encode(previous)) {
          ok = false;
        }
      } on Object {
        ok = false;
      }
    } on Object {
      ok = false;
    }
    return ok;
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

    final _ImportJournal? journal;
    try {
      final raw = await journalFile.readAsString();
      final probe = jsonDecode(raw);
      if (probe is Map<String, dynamic> && probe['journalVersion'] == 2) {
        final journalV2 = _parseJournalV2(
          raw,
          workspacePath: workspace.path,
          stagingRootPath: stagingRoot.path,
        );
        return await _recoverInterruptedImportV2(
          repository: repository,
          journal: journalV2,
          journalFile: journalFile,
          stagingRoot: stagingRoot,
        );
      }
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
    // v1 transactions only touch event JSON and referenced resources. A
    // resource-bearing restore resolves to new managed paths, so its event
    // JSON differs from previous; a no-resource identical restore falling
    // into rollback writes back the same bytes and is a safe no-op. Keep the
    // journal schema unchanged for compatibility with older v1 journals.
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

  _ImportJournalV2 _parseJournalV2(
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
    if (decoded is! Map<String, dynamic> || decoded['journalVersion'] != 2) {
      throw const FullBackupException('完整备份自动恢复日志版本无效，未修改本地数据。');
    }
    final transactionId = decoded['transactionId'];
    final stagingDirectory = decoded['stagingDirectory'];
    final previousCountdowns = decoded['previousCountdowns'];
    final rawResources = decoded['plannedResources'];
    final rawModuleFiles = decoded['moduleFiles'];
    final newEventsDigest = decoded['newEventsDigest'];
    final previousEventsDigest = decoded['previousEventsDigest'];
    if (transactionId is! String ||
        transactionId.isEmpty ||
        !_safeTransactionIdPattern.hasMatch(transactionId) ||
        stagingDirectory is! String ||
        previousCountdowns is! String ||
        rawResources is! List<Object?> ||
        rawModuleFiles is! List<Object?> ||
        newEventsDigest is! String ||
        !_sha256Pattern.hasMatch(newEventsDigest) ||
        previousEventsDigest is! String ||
        !_sha256Pattern.hasMatch(previousEventsDigest)) {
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
      final rawSha256 = item['sha256'];
      if (rawSha256 != null &&
          (rawSha256 is! String || !_sha256Pattern.hasMatch(rawSha256))) {
        throw const FullBackupException('完整备份自动恢复日志的资源摘要无效，未修改本地数据。');
      }
      resources.add(
        _JournalResource(kind: kind, path: path, sha256: rawSha256 as String?),
      );
    }

    final petTarget =
        '$workspacePath${Platform.pathSeparator}$fullBackupPetFileName';
    final settingsTarget =
        '$workspacePath${Platform.pathSeparator}$fullBackupSettingsFileName';
    final backgroundsDirectory =
        '$workspacePath${Platform.pathSeparator}backgrounds';
    final modules = <_RestoreModulePlan>[];
    final seenKeys = <String>{};
    for (final item in rawModuleFiles) {
      if (item is! Map<String, dynamic>) {
        throw const FullBackupException('完整备份自动恢复日志的模块条目无效，未修改本地数据。');
      }
      final key = item['key'];
      final targetPath = item['targetPath'];
      final newStagedPath = item['newStagedPath'];
      final newDigest = item['newDigest'];
      final previousExisted = item['previousExisted'];
      final previousStagedPath = item['previousStagedPath'];
      final previousDigest = item['previousDigest'];
      if (key is! String ||
          !const <String>{'pet', 'settings', 'background'}.contains(key) ||
          !seenKeys.add(key) ||
          targetPath is! String ||
          newStagedPath is! String ||
          newDigest is! String ||
          !_sha256Pattern.hasMatch(newDigest) ||
          previousExisted is! bool) {
        throw const FullBackupException('完整备份自动恢复日志的模块字段无效，未修改本地数据。');
      }
      final targetValid = switch (key) {
        'pet' => _samePath(
          _normalizedPath(targetPath),
          _normalizedPath(petTarget),
        ),
        'settings' => _samePath(
          _normalizedPath(targetPath),
          _normalizedPath(settingsTarget),
        ),
        'background' =>
          _isPathWithin(targetPath, backgroundsDirectory) &&
              RegExp(_backgroundArchiveNamePattern)
                  .hasMatch(_fileBaseName(targetPath)),
        _ => false,
      };
      if (!targetValid ||
          !_isPathWithin(newStagedPath, stagingDirectory) ||
          _samePath(
            _normalizedPath(newStagedPath),
            _normalizedPath(stagingDirectory),
          )) {
        throw const FullBackupException('完整备份自动恢复日志的模块路径不合法，未修改本地数据。');
      }
      if (previousExisted) {
        if (previousStagedPath is! String ||
            previousDigest is! String ||
            !_sha256Pattern.hasMatch(previousDigest) ||
            !_isPathWithin(previousStagedPath, stagingDirectory)) {
          throw const FullBackupException('完整备份自动恢复日志的模块回滚快照无效，未修改本地数据。');
        }
      } else if (previousStagedPath != null || previousDigest != null) {
        throw const FullBackupException('完整备份自动恢复日志的模块回滚快照无效，未修改本地数据。');
      }
      modules.add(
        _RestoreModulePlan(
          key: key,
          targetPath: targetPath,
          newStagedPath: newStagedPath,
          newDigest: newDigest,
          previousExisted: previousExisted,
          previousStagedPath: previousStagedPath as String?,
          previousDigest: previousDigest as String?,
        ),
      );
    }
    if (!seenKeys.containsAll(const <String>{'pet', 'settings'})) {
      throw const FullBackupException('完整备份自动恢复日志缺少必需的模块恢复项，未修改本地数据。');
    }
    return _ImportJournalV2(
      transactionId: transactionId,
      stagingDirectory: stagingDirectory,
      previousCountdowns: previousCountdowns,
      previousEvents: previousEvents,
      plannedResources: resources,
      moduleFiles: modules,
      newEventsDigest: newEventsDigest,
      previousEventsDigest: previousEventsDigest,
    );
  }

  Future<bool> _moduleMatchesDigest(String path, String digest) async {
    try {
      final type = await FileSystemEntity.type(path, followLinks: false);
      if (type != FileSystemEntityType.file) {
        return false;
      }
      return _sha256Hex(await File(path).readAsBytes()) == digest;
    } on Object {
      return false;
    }
  }

  Future<bool> _moduleMatchesPrevious(_RestoreModulePlan plan) async {
    if (!plan.previousExisted) {
      return await FileSystemEntity.type(plan.targetPath, followLinks: false) ==
          FileSystemEntityType.notFound;
    }
    final digest = plan.previousDigest;
    return digest != null &&
        await _moduleMatchesDigest(plan.targetPath, digest);
  }

  Future<FullBackupRecoveryResult> _recoverInterruptedImportV2({
    required CountdownRepository repository,
    required _ImportJournalV2 journal,
    required File journalFile,
    required Directory stagingRoot,
  }) async {
    final List<CountdownEvent>? current;
    try {
      current = await repository.load();
    } on Object {
      // Leave the journal in place so recovery can retry after storage recovers.
      rethrow;
    }
    final previousEncoded = CountdownStoreCodec.encode(journal.previousEvents);
    final currentEncoded = current == null
        ? null
        : CountdownStoreCodec.encode(current);
    final currentIsPrevious =
        currentEncoded == null || currentEncoded == previousEncoded;
    final currentDigest = currentEncoded == null
        ? null
        : _sha256Hex(utf8.encode(currentEncoded));
    // Compare the actual persisted digest with the transaction's resolved
    // target instead of assuming committed data must differ from `previous`.
    // A restore that changes only pet/settings/background (or restores an
    // identical event list) is fully committed even though events did not
    // change; treating it as uncommitted would roll those modules back.
    final currentIsNew =
        currentDigest != null && currentDigest == journal.newEventsDigest;

    var allModulesNew = true;
    var allModulesPrevious = true;
    for (final plan in journal.moduleFiles) {
      if (!await _moduleMatchesDigest(plan.targetPath, plan.newDigest)) {
        allModulesNew = false;
      }
      if (!await _moduleMatchesPrevious(plan)) {
        allModulesPrevious = false;
      }
    }

    if (currentIsNew && allModulesNew) {
      // The event and module data is committed and must never be rolled back.
      // Still verify that the resources the committed events reference are
      // present and match the transaction digest before discarding the journal;
      // otherwise keep the journal and staging so the data health center can
      // report the broken resource instead of silently clearing the evidence.
      var resourcesIntact = true;
      for (final resource in journal.plannedResources) {
        try {
          final file = File(resource.path);
          if (!await file.exists()) {
            resourcesIntact = false;
            break;
          }
          final expected = resource.sha256;
          if (expected != null &&
              _sha256Hex(await file.readAsBytes()) != expected) {
            resourcesIntact = false;
            break;
          }
        } on Object {
          resourcesIntact = false;
          break;
        }
      }
      if (!resourcesIntact) {
        return FullBackupRecoveryResult(
          handled: true,
          rolledBack: false,
          restoredEventCount: current?.length ?? 0,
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
        rolledBack: false,
        restoredEventCount: current?.length ?? 0,
      );
    }

    // Partial or uncommitted restore: every module, including event JSON, is
    // returned to the exact pre-restore snapshot before the journal is removed.
    if (!currentIsPrevious) {
      try {
        await repository.save(journal.previousEvents);
        final verified = await repository.load();
        if (verified == null ||
            CountdownStoreCodec.encode(verified) != previousEncoded) {
          throw StateError('Restored event data verification failed.');
        }
      } on Object {
        throw const FullBackupException(
          '检测到未完成的完整备份恢复，但自动回滚事件数据失败；恢复日志已保留，请勿删除备份。',
        );
      }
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
        // Best-effort cleanup; verification below handles remaining state.
      }
    }

    for (final plan in journal.moduleFiles) {
      try {
        if (plan.previousExisted) {
          final previousBytes = await File(plan.previousStagedPath!)
              .readAsBytes();
          if (_sha256Hex(previousBytes) != plan.previousDigest!) {
            throw StateError('Previous module snapshot digest mismatch.');
          }
          await _atomicReplaceBytes(
            File(plan.targetPath),
            previousBytes,
            tempSuffix: '.recover-${journal.transactionId}.tmp',
          );
        } else if (await File(plan.targetPath).exists()) {
          await File(plan.targetPath).delete();
        }
        if (!await _moduleMatchesPrevious(plan)) {
          throw StateError('Module rollback verification failed.');
        }
      } on Object {
        throw const FullBackupException(
          '检测到未完成的完整备份恢复，但自动回滚宠物、设置或背景失败；恢复日志已保留，请勿删除备份。',
        );
      }
    }
    if (allModulesPrevious && currentIsPrevious) {
      // Already rolled back before a crash during recovery; cleanup only.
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
      final archiveReferencedAudioPaths = <String>{};
      for (final event in archive.events) {
        final soundPath = event.soundPath;
        if (soundPath != null && soundPath.isNotEmpty) {
          archiveReferencedAudioPaths.add(soundPath);
        }
      }
      final standaloneAudioPaths = archive.manifest.isV2
          ? archive.audioFiles.keys
                .where((path) => !archiveReferencedAudioPaths.contains(path))
                .toSet()
          : const <String>{};
      final sortedCoverRefs = referencedCoverPaths.toList()..sort();
      final sortedAudioRefs = (<String>{
        ...referencedAudioPaths,
        ...standaloneAudioPaths,
      }.toList()..sort());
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
            digest: _sha256Hex(archive.coverFiles[archivePath]!),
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
            digest: _sha256Hex(archive.audioFiles[archivePath]!),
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
    if (rawFormatVersion != legacyFullBackupFormatVersion &&
        rawFormatVersion != fullBackupFormatVersion) {
      throw FullBackupException(
        '不支持的完整备份格式版本：$rawFormatVersion'
        '（当前支持 $legacyFullBackupFormatVersion 和 $fullBackupFormatVersion）。',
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
    final eventCount = _requireCount(json, 'eventCount');
    final coverCount = _requireCount(json, 'coverCount');
    final audioCount = _requireCount(json, 'audioCount');
    if (rawFormatVersion == legacyFullBackupFormatVersion) {
      return FullBackupManifest(
        formatVersion: rawFormatVersion,
        appName: appName,
        createdAt: createdAt.toUtc(),
        eventCount: eventCount,
        coverCount: coverCount,
        audioCount: audioCount,
      );
    }

    final appVersion = json['appVersion'];
    if (appVersion is! String || appVersion.trim().isEmpty) {
      throw const FullBackupException('manifest.json 缺少有效的 appVersion 字段。');
    }
    final dataFiles = _parseManifestFileEntries(
      json['dataFiles'],
      label: 'dataFiles',
    );
    final resourceFiles = _parseManifestFileEntries(
      json['resourceFiles'],
      label: 'resourceFiles',
    );
    final rawReferences = json['references'];
    if (rawReferences is! List<Object?>) {
      throw const FullBackupException('manifest.json 缺少有效的 references 列表。');
    }
    final references = <FullBackupReference>[];
    for (final item in rawReferences) {
      if (item is! Map<String, dynamic>) {
        throw const FullBackupException('manifest.json 的引用关系条目无效。');
      }
      final from = item['from'];
      final to = item['to'];
      final type = item['type'];
      if (from is! String ||
          from.isEmpty ||
          to is! String ||
          to.isEmpty ||
          type is! String ||
          !const <String>{
            'event_cover',
            'event_sound',
            'background',
          }.contains(type)) {
        throw const FullBackupException('manifest.json 的引用关系字段无效。');
      }
      references.add(FullBackupReference(from: from, to: to, type: type));
    }
    final rawRevisions = json['moduleRevisions'];
    if (rawRevisions is! Map<String, dynamic>) {
      throw const FullBackupException('manifest.json 缺少有效的 moduleRevisions。');
    }
    final revisions = <String, String>{};
    for (final entry in rawRevisions.entries) {
      final value = entry.value;
      if (entry.key.isEmpty || value is! String) {
        throw const FullBackupException(
          'manifest.json 的 moduleRevisions 字段无效。',
        );
      }
      revisions[entry.key] = value;
    }
    final snapshotAttempt = json['snapshotAttempt'];
    if (snapshotAttempt is! int || snapshotAttempt < 1) {
      throw const FullBackupException('manifest.json 的 snapshotAttempt 字段无效。');
    }
    return FullBackupManifest(
      formatVersion: rawFormatVersion,
      appName: appName,
      appVersion: appVersion,
      createdAt: createdAt.toUtc(),
      eventCount: eventCount,
      coverCount: coverCount,
      audioCount: audioCount,
      dataFiles: List<FullBackupFileEntry>.unmodifiable(dataFiles),
      resourceFiles: List<FullBackupFileEntry>.unmodifiable(resourceFiles),
      references: List<FullBackupReference>.unmodifiable(references),
      moduleRevisions: Map<String, String>.unmodifiable(revisions),
      snapshotAttempt: snapshotAttempt,
    );
  }

  static List<FullBackupFileEntry> _parseManifestFileEntries(
    Object? raw, {
    required String label,
  }) {
    if (raw is! List<Object?>) {
      throw FullBackupException('manifest.json 缺少有效的 $label 列表。');
    }
    final entries = <FullBackupFileEntry>[];
    for (final item in raw) {
      if (item is! Map<String, dynamic>) {
        throw FullBackupException('manifest.json 的 $label 条目无效。');
      }
      final path = item['path'];
      final role = item['role'];
      final required = item['required'];
      final byteSize = item['byteSize'];
      final sha256Value = item['sha256'];
      if (path is! String ||
          path.isEmpty ||
          role is! String ||
          required is! bool ||
          byteSize is! int ||
          byteSize < 0 ||
          sha256Value is! String ||
          !_sha256Pattern.hasMatch(sha256Value)) {
        throw FullBackupException('manifest.json 的 $label 文件条目字段无效。');
      }
      final rolePathValid = switch (role) {
        'events' => path == 'countdowns.json',
        'pet' => path == fullBackupPetFileName,
        'settings' => path == fullBackupSettingsFileName,
        'cover' => _isAllowedResourceArchivePath(
          path,
          'assets/covers/',
          allowedCoverImageExtensions,
        ),
        'audio' => _isAllowedResourceArchivePath(
          path,
          'assets/audio/',
          allowedAudioFileExtensions,
        ),
        'background' => _isAllowedBackgroundArchivePath(path),
        _ => false,
      };
      if (!rolePathValid) {
        throw FullBackupException('manifest.json 的 $label 文件角色或路径无效：$path');
      }
      entries.add(
        FullBackupFileEntry(
          path: path,
          role: role,
          required: required,
          byteSize: byteSize,
          sha256: sha256Value,
        ),
      );
    }
    return entries;
  }

  static void _verifyV2ManifestFiles(
    Map<String, Uint8List> files,
    FullBackupManifest manifest,
  ) {
    final allEntries = <FullBackupFileEntry>[
      ...manifest.dataFiles,
      ...manifest.resourceFiles,
    ];
    final seenPaths = <String>{};
    for (final entry in allEntries) {
      if (!seenPaths.add(entry.path)) {
        throw FullBackupException('manifest.json 包含重复的文件条目：${entry.path}');
      }
    }
    final expectedDataRoles = <String, String>{
      'events': 'countdowns.json',
      'pet': fullBackupPetFileName,
      'settings': fullBackupSettingsFileName,
    };
    for (final mapEntry in expectedDataRoles.entries) {
      final matches = manifest.dataFiles
          .where((entry) => entry.role == mapEntry.key)
          .toList(growable: false);
      if (matches.length != 1 ||
          matches.single.path != mapEntry.value ||
          !matches.single.required) {
        throw FullBackupException('manifest.json 缺少必需的${mapEntry.key}数据文件定义。');
      }
    }
    for (final entry in manifest.dataFiles) {
      if (!entry.required || !expectedDataRoles.containsKey(entry.role)) {
        throw FullBackupException(
          'manifest.json 的 dataFiles 条目无效：${entry.path}',
        );
      }
    }

    var coverCount = 0;
    var audioCount = 0;
    var backgroundCount = 0;
    for (final entry in manifest.resourceFiles) {
      switch (entry.role) {
        case 'cover':
          coverCount += 1;
          break;
        case 'audio':
          audioCount += 1;
          if (!entry.required) {
            throw FullBackupException('自定义音频资源必须标记为必需：${entry.path}');
          }
          break;
        case 'background':
          backgroundCount += 1;
          if (!entry.required) {
            throw FullBackupException('背景图片资源必须标记为必需：${entry.path}');
          }
          break;
        default:
          throw FullBackupException('manifest.json 的资源角色无效：${entry.role}');
      }
    }
    if (backgroundCount > 1) {
      throw const FullBackupException('manifest.json 包含多个背景图片资源。');
    }
    if (manifest.coverCount != coverCount) {
      throw const FullBackupException('manifest.json 记录的封面数量与文件清单不一致。');
    }
    if (manifest.audioCount != audioCount) {
      throw const FullBackupException('manifest.json 记录的音频数量与文件清单不一致。');
    }

    final actualPaths = files.keys
        .where((path) => path != 'manifest.json')
        .toSet();
    if (actualPaths.length != allEntries.length ||
        !actualPaths.containsAll(seenPaths)) {
      final missing = seenPaths.difference(actualPaths);
      if (missing.isNotEmpty) {
        throw FullBackupException(
          '完整备份缺少 manifest.json 列出的文件：${missing.join('、')}',
        );
      }
      final unexpected = actualPaths.difference(seenPaths);
      throw FullBackupException(
        '备份包包含 manifest.json 未列出的文件：${unexpected.join('、')}',
      );
    }
    for (final entry in allEntries) {
      final bytes = files[entry.path];
      if (bytes == null) {
        throw FullBackupException('完整备份缺少 manifest.json 列出的文件：${entry.path}');
      }
      if (bytes.length != entry.byteSize) {
        throw FullBackupException('文件大小与 manifest.json 不一致：${entry.path}');
      }
      if (_sha256Hex(bytes) != entry.sha256) {
        throw FullBackupException(
          '文件 SHA-256 与 manifest.json 不一致：${entry.path}',
        );
      }
    }

    final petBytes = files[fullBackupPetFileName]!;
    try {
      final decoded = jsonDecode(utf8.decode(petBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('pet root is not an object');
      }
      final version = decoded['schemaVersion'];
      if (version != null && (version is! int || version < 1 || version > 2)) {
        throw FormatException('unsupported pet schema version $version');
      }
      PetCompanion.fromJson(decoded);
    } on Object catch (error) {
      throw FullBackupException('备份包中的宠物存档无效：$error');
    }

    final settings = _decodeJsonMap(
      files[fullBackupSettingsFileName]!,
      fullBackupSettingsFileName,
    );
    final schemaVersion = settings['schemaVersion'];
    if (schemaVersion != null &&
        (schemaVersion is! int || schemaVersion < 1 || schemaVersion > 2)) {
      throw const FullBackupException('备份包中的应用设置版本不受支持。');
    }
    final backgroundPath = settings['backgroundPath'];
    if (backgroundPath != null && backgroundPath is! String) {
      throw const FullBackupException('备份包中的应用设置背景路径字段无效。');
    }
    final backgroundEntry = manifest.resourceFiles
        .where((entry) => entry.role == 'background')
        .firstOrNull;
    if (backgroundEntry == null) {
      if (backgroundPath != null && (backgroundPath as String).isNotEmpty) {
        throw const FullBackupException(
          '备份包中的应用设置引用了背景图片，但 manifest.json 未列出背景资源。',
        );
      }
    } else if (backgroundPath != backgroundEntry.path) {
      throw const FullBackupException('备份包中的应用设置背景路径与 manifest.json 资源清单不一致。');
    }
  }

  static void _verifyV2References({
    required FullBackupManifest manifest,
    required List<CountdownEvent> events,
    required Map<String, Uint8List> backgroundFiles,
    required Map<String, Uint8List> files,
  }) {
    final allowedTargets = <String>{
      ...manifest.resourceFiles.map((entry) => entry.path),
    };
    final expected = <String>{};
    for (final event in events) {
      final coverPath = event.coverImagePath;
      if (coverPath != null && coverPath.isNotEmpty) {
        expected.add('event:${event.id}|$coverPath|event_cover');
      }
      final soundPath = event.soundPath;
      if (soundPath != null && soundPath.isNotEmpty) {
        expected.add('event:${event.id}|$soundPath|event_sound');
      }
    }
    final settings = _decodeJsonMap(
      files[fullBackupSettingsFileName]!,
      fullBackupSettingsFileName,
    );
    final settingsBackgroundPath = settings['backgroundPath'];
    final backgroundPaths = backgroundFiles.keys.toSet();
    if (backgroundPaths.isNotEmpty) {
      if (backgroundPaths.length != 1 ||
          settingsBackgroundPath != backgroundPaths.single) {
        throw const FullBackupException('备份包的背景引用关系与文件清单不一致。');
      }
      expected.add('settings|${backgroundPaths.single}|background');
    } else if (settingsBackgroundPath != null &&
        (settingsBackgroundPath as String).isNotEmpty) {
      throw const FullBackupException('备份包缺少设置引用的背景图片。');
    }

    final actual = <String>{};
    for (final reference in manifest.references) {
      if (!allowedTargets.contains(reference.to)) {
        throw FullBackupException(
          'manifest.json 的引用关系指向了未列出的文件：${reference.to}',
        );
      }
      final key = '${reference.from}|${reference.to}|${reference.type}';
      if (!actual.add(key)) {
        throw FullBackupException('manifest.json 包含重复的引用关系：$key');
      }
    }
    if (actual.length != expected.length || !actual.containsAll(expected)) {
      throw const FullBackupException('manifest.json 的引用关系与事件及资源实际引用不一致。');
    }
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
        name == 'checksums.json' ||
        name == fullBackupPetFileName ||
        name == fullBackupSettingsFileName) {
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
    if (_isAllowedBackgroundArchivePath(name)) {
      return _ArchiveEntryKind.background;
    }
    return null;
  }

  static bool _isAllowedBackgroundArchivePath(String path) {
    if (!path.startsWith(_backgroundArchivePrefix)) {
      return false;
    }
    final fileName = path.substring(_backgroundArchivePrefix.length);
    return RegExp(_backgroundArchiveNamePattern).hasMatch(fileName);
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
      _ArchiveEntryKind.background => maximumFullBackupBackgroundBytes,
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
    final expected = jsonEncode(payload);
    final temporary = File('${file.path}.tmp');
    try {
      await deleteTemporaryArtifactQuietly(temporary);
      await temporary.writeAsString(expected, flush: true);
      if (await temporary.readAsString() != expected) {
        throw const FileSystemException('完整备份事务日志临时文件回读校验失败。');
      }
      if (await file.exists()) {
        await file.delete();
      }
      await temporary.rename(file.path);
      if (await file.readAsString() != expected) {
        throw const FileSystemException('完整备份事务日志写入回读校验失败。');
      }
    } on Object {
      await deleteTemporaryArtifactQuietly(temporary);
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
    if (message.startsWith('Countdown store contains unknown field')) {
      return '事件数据包含当前版本不支持的未知字段：'
          '${message.split(':').last.trim()}。';
    }
    if (message.startsWith(
      'Countdown store integrity contains unknown field',
    )) {
      return '事件数据的 integrity 包含当前版本不支持的未知字段：'
          '${message.split(':').last.trim()}。';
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
