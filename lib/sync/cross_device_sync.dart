import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Shared Flutter / HarmonyOS / Wear OS sync protocol version.
const int syncProtocolVersion = 2;
const String syncEnvelopeFormat = 'countdown-days-sync-envelope';
const List<String> syncSourcePlatforms = <String>[
  'android',
  'ios',
  'windows',
  'linux',
  'macos',
  'harmonyos',
  'wearos',
];
const List<String> syncOperationTypes = <String>[
  'upsert',
  'delete',
  'complete',
  'restore',
];
const List<String> syncConflictResolutions = <String>[
  'pending',
  'keepLocal',
  'keepRemote',
  'merged',
];

/// Recursive key-sorted, compact-separator canonical JSON used for shared
/// event integrity and sync payload digests.
String canonicalSyncJson(Object? value) {
  return jsonEncode(_canonical(value));
}

Object? _canonical(Object? value) {
  if (value is Map) {
    final keys = value.keys.map((key) => key.toString()).toList()..sort();
    return <String, Object?>{
      for (final key in keys) key: _canonical(value[key]),
    };
  }
  if (value is List) {
    return value.map(_canonical).toList(growable: false);
  }
  return value;
}

String syncPayloadDigest(Map<String, dynamic> payload) {
  return sha256.convert(utf8.encode(canonicalSyncJson(payload))).toString();
}

bool _isSha256(String value) => RegExp(r'^[0-9a-f]{64}$').hasMatch(value);

class SyncResource {
  const SyncResource({
    required this.path,
    required this.sha256,
    required this.byteSize,
  });

  factory SyncResource.fromJson(Map<String, dynamic> json) {
    final path = json['path'];
    final digest = json['sha256'];
    final size = json['byteSize'];
    if (path is! String || path.isEmpty) {
      throw const FormatException('sync resource path is required');
    }
    if (digest is! String || !_isSha256(digest)) {
      throw FormatException('sync resource sha256 is invalid: $path');
    }
    if (size is! int || size < 0) {
      throw FormatException('sync resource byteSize is invalid: $path');
    }
    return SyncResource(path: path, sha256: digest, byteSize: size);
  }

  final String path;
  final String sha256;
  final int byteSize;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'path': path,
    'sha256': sha256,
    'byteSize': byteSize,
  };
}

class SyncPendingOperation {
  const SyncPendingOperation({
    required this.opId,
    required this.type,
    required this.eventId,
    required this.baseRevision,
    required this.createdAt,
    this.event,
  });

  factory SyncPendingOperation.fromJson(Map<String, dynamic> json) {
    final opId = json['opId'];
    final type = json['type'];
    final eventId = json['eventId'];
    final baseRevision = json['baseRevision'];
    final event = json['event'];
    if (opId is! String || opId.isEmpty) {
      throw const FormatException('sync pending opId is required');
    }
    if (type is! String || !syncOperationTypes.contains(type)) {
      throw FormatException('sync pending op type is invalid: $type');
    }
    if (eventId is! String || eventId.isEmpty) {
      throw FormatException('sync pending op eventId is invalid: $opId');
    }
    if (baseRevision is! int || baseRevision < 0) {
      throw FormatException('sync pending op baseRevision is invalid: $opId');
    }
    if (event != null && event is! Map) {
      throw FormatException('sync pending op event must be an object: $opId');
    }
    if ((type == 'upsert' || type == 'restore') && event is! Map) {
      throw FormatException('sync $type op requires an event: $opId');
    }
    return SyncPendingOperation(
      opId: opId,
      type: type,
      eventId: eventId,
      baseRevision: baseRevision,
      createdAt: json['createdAt']?.toString() ?? '',
      event: event is Map
          ? Map<String, dynamic>.from(event.cast<String, Object?>())
          : null,
    );
  }

  final String opId;
  final String type;
  final String eventId;
  final int baseRevision;
  final String createdAt;
  final Map<String, dynamic>? event;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'opId': opId,
    'type': type,
    'eventId': eventId,
    'baseRevision': baseRevision,
    'createdAt': createdAt,
    if (event != null) 'event': event,
  };
}

class SyncConflict {
  const SyncConflict({
    required this.conflictId,
    required this.eventId,
    required this.resolution,
    required this.localRevision,
    required this.remoteRevision,
    this.localEvent,
    this.remoteEvent,
  });

  factory SyncConflict.fromJson(Map<String, dynamic> json) {
    final resolution = json['resolution'];
    if (resolution is! String ||
        !syncConflictResolutions.contains(resolution)) {
      throw FormatException('invalid sync conflict resolution: $resolution');
    }
    return SyncConflict(
      conflictId: json['conflictId'] as String? ?? '',
      eventId: json['eventId'] as String? ?? '',
      resolution: resolution,
      localRevision: json['localRevision'] as int? ?? 0,
      remoteRevision: json['remoteRevision'] as int? ?? 0,
      localEvent: _mapOrNull(json['localEvent']),
      remoteEvent: _mapOrNull(json['remoteEvent']),
    );
  }

  final String conflictId;
  final String eventId;
  final String resolution;
  final int localRevision;
  final int remoteRevision;
  final Map<String, dynamic>? localEvent;
  final Map<String, dynamic>? remoteEvent;

  bool get isPending => resolution == 'pending';

  Map<String, dynamic> toJson() => <String, dynamic>{
    'conflictId': conflictId,
    'eventId': eventId,
    'resolution': resolution,
    'localRevision': localRevision,
    'remoteRevision': remoteRevision,
    if (localEvent != null) 'localEvent': localEvent,
    if (remoteEvent != null) 'remoteEvent': remoteEvent,
  };

  static Map<String, dynamic>? _mapOrNull(Object? value) {
    if (value is Map) {
      return Map<String, dynamic>.from(value.cast<String, Object?>());
    }
    return null;
  }
}

class SyncEnvelope {
  SyncEnvelope({
    this.protocolVersion = syncProtocolVersion,
    required this.schemaVersion,
    required this.sourcePlatform,
    required this.deviceId,
    required this.baseRevision,
    required this.revision,
    required this.generatedAt,
    required this.fullSnapshot,
    required this.events,
    required this.deletedEventIds,
    required this.pendingOps,
    required this.conflicts,
    required this.resources,
    required this.transferId,
    required this.chunkIndex,
    required this.chunkCount,
    String? payloadSha256,
  }) {
    this.payloadSha256 = payloadSha256 ?? computePayloadSha256();
  }

  factory SyncEnvelope.fromJson(
    Map<String, dynamic> json, {
    bool verifyDigest = true,
  }) {
    if (json['format'] != syncEnvelopeFormat) {
      throw FormatException(
        'unexpected sync envelope format: ${json['format']}',
      );
    }
    if (json['protocolVersion'] != syncProtocolVersion) {
      throw FormatException(
        'unsupported sync protocol version: ${json['protocolVersion']}',
      );
    }
    final schemaVersion = json['schemaVersion'];
    if (schemaVersion != 1 && schemaVersion != 2) {
      throw FormatException('unsupported sync schema version: $schemaVersion');
    }
    final sourcePlatform = json['sourcePlatform'];
    if (sourcePlatform is! String ||
        !syncSourcePlatforms.contains(sourcePlatform)) {
      throw FormatException(
        'unsupported sync source platform: $sourcePlatform',
      );
    }
    final deviceId = json['deviceId'];
    if (deviceId is! String || deviceId.isEmpty) {
      throw const FormatException('sync deviceId is required');
    }
    final baseRevision = json['baseRevision'];
    final revision = json['revision'];
    if (baseRevision is! int || baseRevision < 0) {
      throw const FormatException(
        'sync baseRevision must be a non-negative int',
      );
    }
    if (revision is! int || revision < 0) {
      throw const FormatException('sync revision must be a non-negative int');
    }
    final chunkIndex = json['chunkIndex'];
    final chunkCount = json['chunkCount'];
    if (chunkIndex is! int || chunkCount is! int || chunkCount < 1) {
      throw const FormatException('sync chunk metadata is invalid');
    }
    if (chunkIndex < 0 || chunkIndex >= chunkCount) {
      throw const FormatException('sync chunkIndex is outside chunkCount');
    }
    if (json['fullSnapshot'] is! bool) {
      throw const FormatException('sync fullSnapshot must be a bool');
    }
    final eventsRaw = json['events'];
    if (eventsRaw is! List) {
      throw const FormatException('sync events must be an array');
    }
    final events = <Map<String, dynamic>>[];
    for (final raw in eventsRaw) {
      if (raw is! Map) {
        throw const FormatException('sync event must be an object');
      }
      events.add(Map<String, dynamic>.from(raw.cast<String, Object?>()));
    }
    final deleted = _stringList(json['deletedEventIds'], 'deletedEventIds');
    if (deleted.toSet().length != deleted.length) {
      throw const FormatException('sync deletedEventIds must be unique');
    }
    final pendingOps = _objectList(
      json['pendingOps'],
      'pendingOps',
    ).map(SyncPendingOperation.fromJson).toList(growable: false);
    final conflicts = _objectList(
      json['conflicts'],
      'conflicts',
    ).map(SyncConflict.fromJson).toList(growable: false);
    final resources = _objectList(
      json['resources'],
      'resources',
    ).map(SyncResource.fromJson).toList(growable: false);
    final transferId = json['transferId'];
    if (transferId is! String || transferId.isEmpty) {
      throw const FormatException('sync transferId is required');
    }
    final digest = json['payloadSha256'];
    if (digest is! String || !_isSha256(digest)) {
      throw const FormatException('sync payloadSha256 is invalid');
    }
    final envelope = SyncEnvelope(
      schemaVersion: schemaVersion as int,
      sourcePlatform: sourcePlatform,
      deviceId: deviceId,
      baseRevision: baseRevision,
      revision: revision,
      generatedAt: json['generatedAt']?.toString() ?? '',
      fullSnapshot: json['fullSnapshot'] as bool,
      events: events,
      deletedEventIds: deleted,
      pendingOps: pendingOps,
      conflicts: conflicts,
      resources: resources,
      transferId: transferId,
      chunkIndex: chunkIndex,
      chunkCount: chunkCount,
      payloadSha256: digest,
    );
    if (revision < baseRevision) {
      throw const FormatException(
        'sync revision must not regress baseRevision',
      );
    }
    if (verifyDigest && digest != envelope.computePayloadSha256()) {
      throw const FormatException('sync payload digest mismatch');
    }
    return envelope;
  }

  final int protocolVersion;
  final int schemaVersion;
  final String sourcePlatform;
  final String deviceId;
  final int baseRevision;
  final int revision;
  final String generatedAt;
  final bool fullSnapshot;
  final List<Map<String, dynamic>> events;
  final List<String> deletedEventIds;
  final List<SyncPendingOperation> pendingOps;
  final List<SyncConflict> conflicts;
  final List<SyncResource> resources;
  final String transferId;
  final int chunkIndex;
  final int chunkCount;
  late final String payloadSha256;

  /// Legacy schemaVersion=1 envelopes are upcast without rewriting any event
  /// fields; only the version marker and canonical payload digest change.
  SyncEnvelope upcastToCurrent() {
    if (schemaVersion == syncProtocolVersion) {
      return this;
    }
    return SyncEnvelope(
      schemaVersion: syncProtocolVersion,
      sourcePlatform: sourcePlatform,
      deviceId: deviceId,
      baseRevision: baseRevision,
      revision: revision,
      generatedAt: generatedAt,
      fullSnapshot: fullSnapshot,
      events: events,
      deletedEventIds: deletedEventIds,
      pendingOps: pendingOps,
      conflicts: conflicts,
      resources: resources,
      transferId: transferId,
      chunkIndex: chunkIndex,
      chunkCount: chunkCount,
    );
  }

  Map<String, dynamic> digestPayload() => <String, dynamic>{
    'schemaVersion': schemaVersion,
    'sourcePlatform': sourcePlatform,
    'baseRevision': baseRevision,
    'revision': revision,
    'events': events,
    'deletedEventIds': deletedEventIds,
    'pendingOps': pendingOps.map((op) => op.toJson()).toList(growable: false),
    'conflicts': conflicts.map((item) => item.toJson()).toList(growable: false),
    'resources': resources.map((item) => item.toJson()).toList(growable: false),
  };

  String computePayloadSha256() => syncPayloadDigest(digestPayload());

  Map<String, dynamic> toJson({bool recomputeDigest = false}) {
    final computed = recomputeDigest ? computePayloadSha256() : payloadSha256;
    return <String, dynamic>{
      'format': syncEnvelopeFormat,
      'protocolVersion': syncProtocolVersion,
      'schemaVersion': schemaVersion,
      'sourcePlatform': sourcePlatform,
      'deviceId': deviceId,
      'baseRevision': baseRevision,
      'revision': revision,
      'generatedAt': generatedAt,
      'fullSnapshot': fullSnapshot,
      'events': events,
      'deletedEventIds': deletedEventIds,
      'pendingOps': pendingOps.map((op) => op.toJson()).toList(growable: false),
      'conflicts': conflicts
          .map((item) => item.toJson())
          .toList(growable: false),
      'resources': resources
          .map((item) => item.toJson())
          .toList(growable: false),
      'transferId': transferId,
      'chunkIndex': chunkIndex,
      'chunkCount': chunkCount,
      'payloadSha256': computed,
    };
  }

  static List<String> _stringList(Object? value, String label) {
    if (value is! List || value.any((item) => item is! String)) {
      throw FormatException('sync $label must be an array of strings');
    }
    return value.cast<String>().toList(growable: false);
  }

  static List<Map<String, dynamic>> _objectList(Object? value, String label) {
    if (value is! List || value.any((item) => item is! Map)) {
      throw FormatException('sync $label must be an array of objects');
    }
    return value
        .map(
          (item) =>
              Map<String, dynamic>.from((item as Map).cast<String, Object?>()),
        )
        .toList(growable: false);
  }
}

enum SyncApplyStatus {
  synced,
  upToDate,
  conflictPending,
  revisionMismatch,
  resourceIntegrityFailure,
}

class SyncApplyResult {
  const SyncApplyResult({
    required this.status,
    required this.events,
    required this.revision,
    this.appliedOperations = 0,
    this.conflicts = const <SyncConflict>[],
    this.missingResources = const <String>[],
    this.message = '',
  });

  final SyncApplyStatus status;
  final List<Map<String, dynamic>> events;
  final int revision;
  final int appliedOperations;
  final List<SyncConflict> conflicts;
  final List<String> missingResources;
  final String message;

  bool get isSynced => status == SyncApplyStatus.synced;
  bool get hasPendingConflict =>
      status == SyncApplyStatus.conflictPending || conflicts.isNotEmpty;
}

/// Applies an incremental or full sync envelope to local event maps.
///
/// * A mismatched `baseRevision` never overwrites local state: it becomes a
///   pending conflict for display/resolution.
/// * Resource digests must either exist locally with the same SHA-256 or be
///   absent from the local index; a digest mismatch freezes the apply.
/// * `schemaVersion=1` envelopes are migrated before validation/apply.
class CrossDeviceSyncEngine {
  const CrossDeviceSyncEngine._();

  static SyncApplyResult apply({
    required SyncEnvelope envelope,
    required List<Map<String, dynamic>> localEvents,
    required int localRevision,
    Map<String, String> localResourceDigests = const <String, String>{},
  }) {
    final ready = envelope.schemaVersion == syncProtocolVersion
        ? envelope
        : envelope.upcastToCurrent();
    if (ready.revision < ready.baseRevision) {
      return SyncApplyResult(
        status: SyncApplyStatus.revisionMismatch,
        events: _copyEvents(localEvents),
        revision: localRevision,
        message: '同步版本回退，已拒绝覆盖',
      );
    }
    if (ready.revision == localRevision &&
        ready.baseRevision == localRevision) {
      return SyncApplyResult(
        status: SyncApplyStatus.upToDate,
        events: _copyEvents(localEvents),
        revision: localRevision,
        message: '已是最新',
      );
    }
    if (!ready.fullSnapshot && ready.baseRevision != localRevision) {
      final conflicts = ready.events
          .map(
            (event) => SyncConflict(
              conflictId: 'revision-${ready.transferId}-${event['id']}',
              eventId: event['id']?.toString() ?? '',
              resolution: 'pending',
              localRevision: localRevision,
              remoteRevision: ready.revision,
              remoteEvent: event,
            ),
          )
          .toList(growable: false);
      return SyncApplyResult(
        status: SyncApplyStatus.conflictPending,
        events: _copyEvents(localEvents),
        revision: localRevision,
        conflicts: conflicts,
        message: '设备版本不一致，等待冲突处理',
      );
    }
    final pendingConflicts = ready.conflicts
        .where((conflict) => conflict.isPending)
        .toList(growable: false);
    if (pendingConflicts.isNotEmpty) {
      return SyncApplyResult(
        status: SyncApplyStatus.conflictPending,
        events: _copyEvents(localEvents),
        revision: localRevision,
        conflicts: pendingConflicts,
        message: '存在未处理的同步冲突',
      );
    }
    final missing = <String>[];
    for (final resource in ready.resources) {
      final localDigest = localResourceDigests[resource.path];
      if (localDigest != null && localDigest != resource.sha256) {
        return SyncApplyResult(
          status: SyncApplyStatus.resourceIntegrityFailure,
          events: _copyEvents(localEvents),
          revision: localRevision,
          missingResources: <String>[resource.path],
          message: '资源校验失败：${resource.path}',
        );
      }
      if (localDigest == null) {
        missing.add(resource.path);
      }
    }
    if (missing.isNotEmpty) {
      return SyncApplyResult(
        status: SyncApplyStatus.resourceIntegrityFailure,
        events: _copyEvents(localEvents),
        revision: localRevision,
        missingResources: missing,
        message: '缺少同步资源：${missing.join(', ')}',
      );
    }

    final byId = <String, Map<String, dynamic>>{
      for (final event in localEvents)
        if (event['id'] is String)
          event['id'] as String: Map<String, dynamic>.from(event),
    };
    var applied = 0;
    if (ready.fullSnapshot) {
      byId.clear();
      for (final event in ready.events) {
        final id = event['id'];
        if (id is String && id.isNotEmpty) {
          byId[id] = Map<String, dynamic>.from(event);
          applied += 1;
        }
      }
    }
    for (final id in ready.deletedEventIds) {
      if (byId.remove(id) != null) {
        applied += 1;
      }
    }
    for (final op in ready.pendingOps) {
      switch (op.type) {
        case 'upsert':
        case 'restore':
          if (op.event != null) {
            byId[op.eventId] = Map<String, dynamic>.from(op.event!);
            applied += 1;
          }
        case 'delete':
          if (byId.remove(op.eventId) != null) {
            applied += 1;
          }
        case 'complete':
          final existing = byId[op.eventId];
          if (existing != null) {
            byId[op.eventId] = <String, dynamic>{
              ...existing,
              'completedAt': ready.generatedAt,
            };
            applied += 1;
          }
      }
    }
    // Resolved conflicts with an explicit remote winner are applied last.
    for (final conflict in ready.conflicts) {
      if (conflict.resolution == 'keepRemote' &&
          conflict.remoteEvent != null &&
          conflict.eventId.isNotEmpty) {
        byId[conflict.eventId] = Map<String, dynamic>.from(
          conflict.remoteEvent!,
        );
        applied += 1;
      } else if (conflict.resolution == 'keepLocal') {
        // Local map already holds the winner.
      } else if (conflict.resolution == 'merged' &&
          conflict.remoteEvent != null &&
          conflict.eventId.isNotEmpty) {
        byId[conflict.eventId] = <String, dynamic>{
          ...?byId[conflict.eventId],
          ...conflict.remoteEvent!,
        };
        applied += 1;
      }
    }
    return SyncApplyResult(
      status: SyncApplyStatus.synced,
      events: _copyEvents(byId.values.toList(growable: false)),
      revision: ready.revision,
      appliedOperations: applied,
      message: '同步完成',
    );
  }

  static List<Map<String, dynamic>> _copyEvents(
    Iterable<Map<String, dynamic>> events,
  ) {
    return events
        .map((event) => Map<String, dynamic>.from(event))
        .toList(growable: false);
  }
}

/// Offline pending-operation queue serialized to the same JSON shape as the
/// Wear OS cache and HarmonyOS store, enabling incremental upload after an
/// offline edit.
class OfflineSyncQueue {
  OfflineSyncQueue({List<SyncPendingOperation> operations = const []})
    : _operations = List<SyncPendingOperation>.of(operations);

  factory OfflineSyncQueue.fromJson(Map<String, dynamic> json) {
    final raw = json['operations'];
    if (raw is! List || json['schemaVersion'] != syncProtocolVersion) {
      throw const FormatException('invalid offline sync queue');
    }
    return OfflineSyncQueue(
      operations: raw
          .map(
            (item) => SyncPendingOperation.fromJson(
              Map<String, dynamic>.from((item as Map).cast<String, Object?>()),
            ),
          )
          .toList(growable: false),
    );
  }

  final List<SyncPendingOperation> _operations;

  List<SyncPendingOperation> get operations =>
      List<SyncPendingOperation>.unmodifiable(_operations);
  bool get isEmpty => _operations.isEmpty;
  int get length => _operations.length;

  void enqueue(SyncPendingOperation operation) {
    final existing = _operations.indexWhere((op) => op.opId == operation.opId);
    if (existing >= 0) {
      _operations[existing] = operation;
    } else {
      _operations.add(operation);
    }
  }

  void acknowledgeThroughRevision(int revision) {
    _operations.removeWhere((op) => op.baseRevision <= revision);
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'schemaVersion': syncProtocolVersion,
    'operations': _operations.map((op) => op.toJson()).toList(growable: false),
  };
}

class ChunkedSyncTransfer {
  ChunkedSyncTransfer({
    required this.transferId,
    required this.chunkCount,
    this.nextChunkIndex = 0,
  }) : assert(chunkCount > 0);

  factory ChunkedSyncTransfer.fromResumeJson(Map<String, dynamic> json) {
    final transferId = json['transferId'];
    final chunkCount = json['chunkCount'];
    final nextChunkIndex = json['nextChunkIndex'] ?? 0;
    if (transferId is! String ||
        transferId.isEmpty ||
        chunkCount is! int ||
        chunkCount < 1 ||
        nextChunkIndex is! int ||
        nextChunkIndex < 0 ||
        nextChunkIndex > chunkCount) {
      throw const FormatException('invalid sync transfer resume state');
    }
    return ChunkedSyncTransfer(
      transferId: transferId,
      chunkCount: chunkCount,
      nextChunkIndex: nextChunkIndex,
    );
  }

  final String transferId;
  final int chunkCount;
  int nextChunkIndex;

  bool get isComplete => nextChunkIndex == chunkCount;

  /// Accepts the next chunk in order. A duplicate of an already committed
  /// chunk is ignored; an out-of-order chunk rejects the transfer so the
  /// caller resumes from [toResumeJson] without corrupting partial data.
  bool acceptChunk({
    required int chunkIndex,
    required String payloadSha256,
    required String chunkSha256,
  }) {
    if (isComplete || chunkIndex < 0 || chunkIndex >= chunkCount) {
      return false;
    }
    if (chunkIndex < nextChunkIndex) {
      return true;
    }
    if (chunkIndex != nextChunkIndex || !_isSha256(chunkSha256)) {
      return false;
    }
    if (chunkIndex == chunkCount - 1 &&
        payloadSha256.isNotEmpty &&
        !_isSha256(payloadSha256)) {
      return false;
    }
    nextChunkIndex += 1;
    return true;
  }

  Map<String, dynamic> toResumeJson() => <String, dynamic>{
    'schemaVersion': syncProtocolVersion,
    'transferId': transferId,
    'chunkCount': chunkCount,
    'nextChunkIndex': nextChunkIndex,
    'complete': isComplete,
  };
}
