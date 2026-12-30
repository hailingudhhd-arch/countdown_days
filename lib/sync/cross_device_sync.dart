import 'dart:convert';
import 'dart:math' as math;

import 'package:crypto/crypto.dart';

/// Shared Flutter / HarmonyOS / Wear OS sync protocol version.
const int syncProtocolVersion = 2;
const String syncEnvelopeFormat = 'countdown-days-sync-envelope';
const int syncPerEventRevisionVersion = 2;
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

/// Per-event logical clock. A device increments this only for the event it
/// edits, so concurrent edits to different events never collide.
class SyncEventRevision {
  const SyncEventRevision({
    required this.revision,
    required this.deviceId,
    required this.updatedAt,
  });

  factory SyncEventRevision.fromJson(Map<String, dynamic> json) {
    final revision = json['revision'];
    final deviceId = json['deviceId'];
    if (revision is! int || revision < 1) {
      throw const FormatException('sync event revision must be a positive int');
    }
    if (deviceId is! String || deviceId.isEmpty) {
      throw const FormatException('sync event revision deviceId is required');
    }
    return SyncEventRevision(
      revision: revision,
      deviceId: deviceId,
      updatedAt: json['updatedAt']?.toString() ?? '',
    );
  }

  final int revision;
  final String deviceId;
  final String updatedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'revision': revision,
    'deviceId': deviceId,
    'updatedAt': updatedAt,
  };
}

/// A retained delete marker. Tombstones prevent a stale device from
/// resurrecting an event after reconnecting from a long offline period.
class SyncTombstone {
  const SyncTombstone({
    required this.eventId,
    required this.revision,
    required this.deviceId,
    required this.deletedAt,
  });

  factory SyncTombstone.fromJson(Map<String, dynamic> json) {
    final eventId = json['eventId'];
    final revision = json['revision'];
    final deviceId = json['deviceId'];
    if (eventId is! String || eventId.isEmpty) {
      throw const FormatException('sync tombstone eventId is required');
    }
    if (revision is! int || revision < 1) {
      throw const FormatException('sync tombstone revision must be positive');
    }
    if (deviceId is! String || deviceId.isEmpty) {
      throw const FormatException('sync tombstone deviceId is required');
    }
    return SyncTombstone(
      eventId: eventId,
      revision: revision,
      deviceId: deviceId,
      deletedAt: json['deletedAt']?.toString() ?? '',
    );
  }

  final String eventId;
  final int revision;
  final String deviceId;
  final String deletedAt;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'eventId': eventId,
    'revision': revision,
    'deviceId': deviceId,
    'deletedAt': deletedAt,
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
    Map<String, SyncEventRevision> eventRevisions =
        const <String, SyncEventRevision>{},
    List<SyncTombstone> tombstones = const <SyncTombstone>[],
    String? payloadSha256,
  }) : eventRevisions = Map<String, SyncEventRevision>.unmodifiable(
         eventRevisions,
       ),
       tombstones = List<SyncTombstone>.unmodifiable(tombstones) {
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
    final rawRevisions = json['eventRevisions'];
    final eventRevisions = <String, SyncEventRevision>{};
    if (rawRevisions != null) {
      if (rawRevisions is! Map) {
        throw const FormatException('sync eventRevisions must be an object');
      }
      for (final entry in rawRevisions.entries) {
        if (entry.value is! Map) {
          throw const FormatException('sync event revision must be an object');
        }
        eventRevisions[entry.key.toString()] = SyncEventRevision.fromJson(
          Map<String, dynamic>.from(
            (entry.value as Map).cast<String, Object?>(),
          ),
        );
      }
    }
    final tombstones = _objectList(
      json['tombstones'] ?? const <Object?>[],
      'tombstones',
    ).map(SyncTombstone.fromJson).toList(growable: false);
    final tombstoneIds = tombstones.map((item) => item.eventId).toSet();
    if (tombstoneIds.length != tombstones.length) {
      throw const FormatException('sync tombstones must be unique by eventId');
    }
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
      eventRevisions: eventRevisions,
      tombstones: tombstones,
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
  final Map<String, SyncEventRevision> eventRevisions;
  final List<SyncTombstone> tombstones;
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
      eventRevisions: eventRevisions,
      tombstones: tombstones,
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
    if (schemaVersion >= syncPerEventRevisionVersion) ...<String, dynamic>{
      'eventRevisions': <String, dynamic>{
        for (final key in eventRevisions.keys.toList()..sort())
          key: eventRevisions[key]!.toJson(),
      },
      'tombstones': tombstones
          .map((item) => item.toJson())
          .toList(growable: false),
    },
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
      if (schemaVersion >= syncPerEventRevisionVersion) ...<String, dynamic>{
        'eventRevisions': <String, dynamic>{
          for (final key in eventRevisions.keys.toList()..sort())
            key: eventRevisions[key]!.toJson(),
        },
        'tombstones': tombstones
            .map((item) => item.toJson())
            .toList(growable: false),
      },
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
    this.eventRevisions = const <String, SyncEventRevision>{},
    this.tombstones = const <SyncTombstone>[],
  });

  final SyncApplyStatus status;
  final List<Map<String, dynamic>> events;
  final int revision;
  final int appliedOperations;
  final List<SyncConflict> conflicts;
  final List<String> missingResources;
  final String message;
  final Map<String, SyncEventRevision> eventRevisions;
  final List<SyncTombstone> tombstones;

  bool get isSynced => status == SyncApplyStatus.synced;
  bool get hasPendingConflict =>
      status == SyncApplyStatus.conflictPending || conflicts.isNotEmpty;
}

/// Applies an incremental or full sync envelope to local event maps.
///
/// * Global `baseRevision` mismatch never overwrites local state; it becomes a
///   pending conflict for display/resolution.
/// * `eventRevisions` is an independent logical clock per event, so a stale
///   device editing a different event can still sync without clobbering this
///   device's newer event.
/// * Tombstones are retained locally and prevent long-offline devices from
///   resurrecting deleted events. Delete-vs-edit is surfaced as a conflict.
/// * Duplicate `opId` values inside one envelope and duplicate retries are
///   idempotent.
/// * Resource digests must either exist locally with the same SHA-256 or be
///   absent from the local index; a digest mismatch freezes the apply.
/// * `schemaVersion=1` envelopes are upcast before validation/apply.
class CrossDeviceSyncEngine {
  const CrossDeviceSyncEngine._();

  static SyncApplyResult apply({
    required SyncEnvelope envelope,
    required List<Map<String, dynamic>> localEvents,
    required int localRevision,
    Map<String, String> localResourceDigests = const <String, String>{},
    Map<String, int> localEventRevisions = const <String, int>{},
    List<SyncTombstone> localTombstones = const <SyncTombstone>[],
  }) {
    final fromLegacySchema =
        envelope.schemaVersion < syncPerEventRevisionVersion;
    final ready = fromLegacySchema ? envelope.upcastToCurrent() : envelope;
    final localEventsCopy = _copyEvents(localEvents);
    final localRevisionMap = <String, int>{
      ...localEventRevisions,
      for (final tombstone in localTombstones)
        if ((localEventRevisions[tombstone.eventId] ?? 0) < tombstone.revision)
          tombstone.eventId: tombstone.revision,
    };
    final localTombstoneMap = <String, SyncTombstone>{
      for (final tombstone in localTombstones) tombstone.eventId: tombstone,
    };
    SyncApplyResult unchanged(
      SyncApplyStatus status,
      String message, {
      List<SyncConflict> conflicts = const <SyncConflict>[],
      List<String> missingResources = const <String>[],
      int appliedOperations = 0,
    }) {
      return SyncApplyResult(
        status: status,
        events: localEventsCopy,
        revision: localRevision,
        appliedOperations: appliedOperations,
        conflicts: conflicts,
        missingResources: missingResources,
        message: message,
        eventRevisions: _revisionObjects(
          localRevisionMap,
          ready.generatedAt,
          ready.eventRevisions,
        ),
        tombstones: List<SyncTombstone>.unmodifiable(localTombstoneMap.values),
      );
    }

    if (ready.revision < ready.baseRevision) {
      return unchanged(SyncApplyStatus.revisionMismatch, '同步版本回退，已拒绝覆盖');
    }
    if (ready.revision == localRevision &&
        ready.baseRevision == localRevision) {
      return unchanged(SyncApplyStatus.upToDate, '已是最新');
    }
    final pendingConflicts = ready.conflicts
        .where((conflict) => conflict.isPending)
        .toList(growable: false);
    if (pendingConflicts.isNotEmpty) {
      return unchanged(
        SyncApplyStatus.conflictPending,
        '存在未处理的同步冲突',
        conflicts: pendingConflicts,
      );
    }
    final missing = <String>[];
    for (final resource in ready.resources) {
      final localDigest = localResourceDigests[resource.path];
      if (localDigest != null && localDigest != resource.sha256) {
        return unchanged(
          SyncApplyStatus.resourceIntegrityFailure,
          '资源校验失败：${resource.path}',
          missingResources: <String>[resource.path],
        );
      }
      if (localDigest == null) {
        missing.add(resource.path);
      }
    }
    if (missing.isNotEmpty) {
      return unchanged(
        SyncApplyStatus.resourceIntegrityFailure,
        '缺少同步资源：${missing.join(', ')}',
        missingResources: missing,
      );
    }

    final byId = <String, Map<String, dynamic>>{
      for (final event in localEvents)
        if (event['id'] is String)
          event['id'] as String: Map<String, dynamic>.from(event),
    };
    final conflicts = <SyncConflict>[];
    final appliedOps = <String>{};
    var applied = 0;
    int incomingRevisionFor(String eventId) =>
        ready.eventRevisions[eventId]?.revision ?? ready.revision;
    bool sameEvent(Map<String, dynamic> left, Map<String, dynamic> right) =>
        canonicalSyncJson(left) == canonicalSyncJson(right);
    void addConflict(String eventId, {SyncTombstone? remoteTombstone}) {
      final localEvent = byId[eventId];
      conflicts.add(
        SyncConflict(
          conflictId: remoteTombstone == null
              ? 'event-${ready.transferId}-$eventId'
              : 'tombstone-${ready.transferId}-$eventId',
          eventId: eventId,
          resolution: 'pending',
          localRevision: localRevisionMap[eventId] ?? 0,
          remoteRevision:
              remoteTombstone?.revision ?? incomingRevisionFor(eventId),
          localEvent: localEvent == null
              ? null
              : Map<String, dynamic>.from(localEvent),
        ),
      );
    }

    bool applyUpsert(
      String eventId,
      Map<String, dynamic>? event,
      int incomingRevision, {
      String? tombstoneDeviceId,
    }) {
      if (eventId.isEmpty || event == null) {
        return true;
      }
      final localEvent = byId[eventId];
      final localEventRevision = localRevisionMap[eventId] ?? 0;
      final tombstone = localTombstoneMap[eventId];
      // Legacy v1 envelopes only carry global revisions and no tombstones, so
      // they cannot prove an edit is newer than a v2 delete marker. Preserve
      // the local deletion and surface a conflict instead of resurrecting.
      if (fromLegacySchema && tombstone != null) {
        addConflict(eventId);
        return false;
      }
      if (localEventRevision > incomingRevision) {
        addConflict(eventId);
        return false;
      }
      if (localEventRevision == incomingRevision && localEvent != null) {
        if (!sameEvent(localEvent, event)) {
          addConflict(eventId);
          return false;
        }
        return true;
      }
      if (localEventRevision == incomingRevision &&
          localEvent == null &&
          tombstone != null &&
          tombstone.revision == incomingRevision) {
        addConflict(eventId);
        return false;
      }
      byId[eventId] = Map<String, dynamic>.from(event);
      localRevisionMap[eventId] = incomingRevision;
      localTombstoneMap.remove(eventId);
      applied += 1;
      return true;
    }

    bool applyDelete(SyncTombstone tombstone) {
      final existingTombstone = localTombstoneMap[tombstone.eventId];
      if (existingTombstone != null &&
          existingTombstone.revision >= tombstone.revision) {
        return true; // Idempotent retry or stale tombstone: never regress.
      }
      final localEvent = byId[tombstone.eventId];
      final localEventRevision = localRevisionMap[tombstone.eventId] ?? 0;
      if (localEvent != null && localEventRevision > tombstone.revision) {
        addConflict(tombstone.eventId, remoteTombstone: tombstone);
        return false;
      }
      final removed = byId.remove(tombstone.eventId) != null;
      localRevisionMap[tombstone.eventId] = tombstone.revision;
      localTombstoneMap[tombstone.eventId] = tombstone;
      if (removed) {
        applied += 1;
      }
      return true;
    }

    // A retried request can arrive after the first response was lost. It has
    // the same transfer revision but an older base revision, so the generic
    // base-revision guard below would misread it as a concurrent edit. Detect
    // an exact replay of already-applied state and acknowledge it
    // idempotently instead of creating conflict records.
    bool isExactReplay() {
      bool sameEventJson(
        Map<String, dynamic> left,
        Map<String, dynamic> right,
      ) => canonicalSyncJson(left) == canonicalSyncJson(right);
      bool hasWork = false;
      final synthesized = <SyncTombstone>[...ready.tombstones];
      final explicitIds = ready.tombstones.map((item) => item.eventId).toSet();
      for (final id in ready.deletedEventIds) {
        if (explicitIds.contains(id)) {
          continue;
        }
        synthesized.add(
          SyncTombstone(
            eventId: id,
            revision: ready.revision,
            deviceId: ready.deviceId,
            deletedAt: ready.generatedAt,
          ),
        );
      }
      for (final event in ready.events) {
        final id = event['id'];
        if (id is! String || id.isEmpty) {
          continue;
        }
        hasWork = true;
        final rev = ready.eventRevisions[id]?.revision ?? ready.revision;
        final local = byId[id];
        if (local == null ||
            localRevisionMap[id] != rev ||
            !sameEventJson(local, event)) {
          return false;
        }
      }
      for (final tombstone in synthesized) {
        hasWork = true;
        final localTombstone = localTombstoneMap[tombstone.eventId];
        if (localTombstone == null ||
            localTombstone.revision < tombstone.revision ||
            byId.containsKey(tombstone.eventId)) {
          return false;
        }
      }
      for (final op in ready.pendingOps) {
        hasWork = true;
        final rev = incomingRevisionFor(op.eventId);
        switch (op.type) {
          case 'upsert':
          case 'restore':
            final local = byId[op.eventId];
            if (local == null ||
                localRevisionMap[op.eventId] != rev ||
                op.event == null ||
                !sameEventJson(local, op.event!)) {
              return false;
            }
          case 'delete':
            final localTombstone = localTombstoneMap[op.eventId];
            if (localTombstone == null ||
                localTombstone.revision < rev ||
                byId.containsKey(op.eventId)) {
              return false;
            }
          case 'complete':
            final local = byId[op.eventId];
            if (local == null ||
                localRevisionMap[op.eventId] != rev ||
                local['completedAt'] != ready.generatedAt) {
              return false;
            }
        }
      }
      return hasWork;
    }

    if (ready.revision == localRevision &&
        ready.conflicts.isEmpty &&
        isExactReplay()) {
      return unchanged(SyncApplyStatus.upToDate, '重复请求，已幂等忽略');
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
      return unchanged(
        SyncApplyStatus.conflictPending,
        '设备版本不一致，等待冲突处理',
        conflicts: conflicts,
      );
    }
    // Full snapshots are still bounded by per-event revisions: a stale
    // snapshot must never delete a local event edited offline at a newer
    // revision. Missing local events at <= snapshot revision are tombstoned.
    if (ready.fullSnapshot) {
      final incomingIds = <String>{
        for (final event in ready.events)
          if (event['id'] is String) event['id'] as String,
        for (final tombstone in ready.tombstones) tombstone.eventId,
        ...ready.deletedEventIds,
      };
      for (final id in byId.keys.toList(growable: false)) {
        if (incomingIds.contains(id)) {
          continue;
        }
        final existingTombstone = ready.tombstones
            .where((item) => item.eventId == id)
            .fold<SyncTombstone?>(
              null,
              (best, item) =>
                  best == null || item.revision > best.revision ? item : best,
            );
        final tombstoneRevision = existingTombstone?.revision ?? ready.revision;
        if ((localRevisionMap[id] ?? 0) > tombstoneRevision) {
          addConflict(id);
        } else {
          byId.remove(id);
          localRevisionMap[id] = tombstoneRevision;
          localTombstoneMap[id] =
              existingTombstone ??
              SyncTombstone(
                eventId: id,
                revision: ready.revision,
                deviceId: ready.deviceId,
                deletedAt: ready.generatedAt,
              );
          applied += 1;
        }
      }
    }

    // Tombstones include the explicit v2 tombstone array and legacy
    // deletedEventIds (synthesized at the envelope revision).
    final tombstones = <SyncTombstone>[...ready.tombstones];
    final explicitTombstoneIds = tombstones.map((item) => item.eventId).toSet();
    for (final id in ready.deletedEventIds) {
      if (explicitTombstoneIds.contains(id)) {
        continue;
      }
      tombstones.add(
        SyncTombstone(
          eventId: id,
          revision: ready.revision,
          deviceId: ready.deviceId,
          deletedAt: ready.generatedAt,
        ),
      );
    }
    // Highest tombstone revision wins if both a tombstone and an event exist
    // in the same envelope; equal revisions are ambiguously conflicting.
    final tombstoneById = <String, SyncTombstone>{};
    for (final tombstone in tombstones) {
      final existing = tombstoneById[tombstone.eventId];
      if (existing == null || tombstone.revision > existing.revision) {
        tombstoneById[tombstone.eventId] = tombstone;
      }
    }
    for (final tombstone in tombstoneById.values) {
      applyDelete(tombstone);
    }

    for (final event in ready.events) {
      final id = event['id'];
      if (id is! String || id.isEmpty) {
        continue;
      }
      final tombstone = tombstoneById[id];
      // An event that carries no explicit per-event revision alongside a
      // tombstone is stale snapshot data (clock 0), not a fresh write at the
      // envelope's global revision.
      final eventRevision =
          ready.eventRevisions[id]?.revision ??
          (tombstone != null ? 0 : ready.revision);
      if (tombstone != null && tombstone.revision > eventRevision) {
        // Tombstone is newer than the snapshot event; do not resurrect.
        continue;
      }
      if (tombstone != null && tombstone.revision == eventRevision) {
        addConflict(id, remoteTombstone: tombstone);
        continue;
      }
      applyUpsert(id, event, eventRevision);
    }

    for (final op in ready.pendingOps) {
      if (!appliedOps.add(op.opId)) {
        continue; // Duplicate op in the same envelope: idempotent skip.
      }
      final incomingRevision = incomingRevisionFor(op.eventId);
      switch (op.type) {
        case 'upsert':
        case 'restore':
          applyUpsert(op.eventId, op.event, incomingRevision);
        case 'delete':
          applyDelete(
            SyncTombstone(
              eventId: op.eventId,
              revision: incomingRevision,
              deviceId: ready.deviceId,
              deletedAt: op.createdAt.isNotEmpty
                  ? op.createdAt
                  : ready.generatedAt,
            ),
          );
        case 'complete':
          final existing = byId[op.eventId];
          if (existing != null) {
            if ((localRevisionMap[op.eventId] ?? 0) > incomingRevision) {
              addConflict(op.eventId);
            } else {
              byId[op.eventId] = <String, dynamic>{
                ...existing,
                'completedAt': ready.generatedAt,
              };
              localRevisionMap[op.eventId] = incomingRevision;
              applied += 1;
            }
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
        localRevisionMap[conflict.eventId] = conflict.remoteRevision > 0
            ? conflict.remoteRevision
            : ready.revision;
        localTombstoneMap.remove(conflict.eventId);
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
        localRevisionMap[conflict.eventId] = conflict.remoteRevision > 0
            ? conflict.remoteRevision
            : ready.revision;
        localTombstoneMap.remove(conflict.eventId);
        applied += 1;
      }
    }

    if (conflicts.isNotEmpty) {
      return unchanged(
        SyncApplyStatus.conflictPending,
        '存在事件级并发冲突，已保留本地数据',
        conflicts: conflicts,
      );
    }
    return SyncApplyResult(
      status: SyncApplyStatus.synced,
      events: _copyEvents(byId.values.toList(growable: false)),
      revision: ready.revision,
      appliedOperations: applied,
      message: '同步完成',
      eventRevisions: _revisionObjects(
        localRevisionMap,
        ready.generatedAt,
        ready.eventRevisions,
      ),
      tombstones: List<SyncTombstone>.unmodifiable(localTombstoneMap.values),
    );
  }

  static Map<String, SyncEventRevision> _revisionObjects(
    Map<String, int> revisions,
    String fallbackUpdatedAt,
    Map<String, SyncEventRevision> incoming,
  ) {
    return <String, SyncEventRevision>{
      for (final entry in revisions.entries)
        entry.key: SyncEventRevision(
          revision: entry.value,
          deviceId: incoming[entry.key]?.deviceId ?? 'local',
          updatedAt: incoming[entry.key]?.updatedAt.isNotEmpty == true
              ? incoming[entry.key]!.updatedAt
              : fallbackUpdatedAt,
        ),
    };
  }

  static List<Map<String, dynamic>> _copyEvents(
    Iterable<Map<String, dynamic>> events,
  ) {
    return events
        .map((event) => Map<String, dynamic>.from(event))
        .toList(growable: false);
  }
}

/// Exponential retry schedule shared by phone and watch sync clients.
///
/// The caller owns persistence; this pure policy only decides whether another
/// attempt is allowed and how long to wait. A duplicate retry that returns
/// `upToDate` or the same acknowledged opIds is intentionally idempotent.
class SyncRetryPolicy {
  const SyncRetryPolicy({
    this.baseDelay = const Duration(seconds: 1),
    this.maxDelay = const Duration(minutes: 5),
    this.maxAttempts = 6,
  });

  final Duration baseDelay;
  final Duration maxDelay;
  final int maxAttempts;

  bool canRetry(int attempt) => attempt < maxAttempts;

  Duration delayForAttempt(int attempt) {
    final safeAttempt = attempt < 0 ? 0 : attempt;
    final factor = 1 << (safeAttempt > 20 ? 20 : safeAttempt);
    final millis = baseDelay.inMilliseconds * factor;
    return Duration(milliseconds: math.min(millis, maxDelay.inMilliseconds));
  }

  DateTime nextAttemptAt(DateTime now, int attempt) =>
      now.toUtc().add(delayForAttempt(attempt));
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

  /// Removes only the acknowledged operation ids. Retrying an already
  /// acknowledged id is a no-op, which makes retry responses idempotent.
  int acknowledgeOperations(Iterable<String> opIds) {
    final ids = opIds.toSet();
    if (ids.isEmpty) {
      return 0;
    }
    final before = _operations.length;
    _operations.removeWhere((op) => ids.contains(op.opId));
    return before - _operations.length;
  }

  List<SyncPendingOperation> operationsForEvent(String eventId) =>
      _operations.where((op) => op.eventId == eventId).toList(growable: false);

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
