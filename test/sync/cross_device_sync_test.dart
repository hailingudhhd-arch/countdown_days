import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/sync/cross_device_sync.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _readJson(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

Map<String, dynamic> _event(String id, String title, {String? target}) =>
    <String, dynamic>{
      'id': id,
      'title': title,
      'targetAt': target ?? '2027-01-01T09:00:00.000',
      'allDay': false,
      'repeatRule': 'none',
      'emoji': '⌚',
      'colorValue': 4280391411,
      'isPinned': false,
      'createdAt': '2026-12-01T08:00:00.000',
    };

SyncEnvelope _envelope({
  int schemaVersion = 2,
  int baseRevision = 1,
  int revision = 2,
  bool fullSnapshot = false,
  List<Map<String, dynamic>> events = const [],
  List<String> deleted = const [],
  List<SyncPendingOperation> ops = const [],
  List<SyncConflict> conflicts = const [],
  List<SyncResource> resources = const [],
  String transferId = 'test-transfer',
}) {
  return SyncEnvelope(
    schemaVersion: schemaVersion,
    sourcePlatform: 'wearos',
    deviceId: 'wear-test',
    baseRevision: baseRevision,
    revision: revision,
    generatedAt: '2026-12-29T09:00:00.000Z',
    fullSnapshot: fullSnapshot,
    events: events,
    deletedEventIds: deleted,
    pendingOps: ops,
    conflicts: conflicts,
    resources: resources,
    transferId: transferId,
    chunkIndex: 0,
    chunkCount: 1,
  );
}

void main() {
  group('shared sync envelope contract', () {
    test('decodes valid fixtures and matches the Python canonical digest', () {
      for (final name in <String>[
        'sync-envelope-incremental.json',
        'sync-envelope-wear-offline-queue.json',
        'sync-envelope-legacy-v1.json',
      ]) {
        final raw = _readJson('shared_contracts/fixtures/valid/$name');
        final envelope = SyncEnvelope.fromJson(raw);
        expect(envelope.payloadSha256, raw['payloadSha256'], reason: name);
        expect(envelope.toJson()['payloadSha256'], raw['payloadSha256']);
        expect(
          envelope.toJson()['pendingOps'],
          hasLength(raw['pendingOps'].length),
        );
      }
      final contract = _readJson(
        'shared_contracts/contracts/platform-contract.json',
      );
      final sync = contract['sync'] as Map<String, dynamic>;
      expect(sync['protocolVersion'], syncProtocolVersion);
      expect(sync['sourcePlatforms'], syncSourcePlatforms);
      expect(sync['operationTypes'], syncOperationTypes);
      expect(sync['conflictResolutions'], syncConflictResolutions);
    });

    test('rejects corrupt digest, platform, chunk and revision fixtures', () {
      final badDigest = _readJson(
        'shared_contracts/fixtures/invalid/sync-envelope-bad-digest.json',
      );
      expect(
        () => SyncEnvelope.fromJson(badDigest),
        throwsA(isA<FormatException>()),
      );
      final badPlatform = _readJson(
        'shared_contracts/fixtures/invalid/sync-envelope-bad-platform.json',
      );
      expect(
        () => SyncEnvelope.fromJson(badPlatform),
        throwsA(isA<FormatException>()),
      );
      final badChunk = _readJson(
        'shared_contracts/fixtures/invalid/sync-envelope-bad-chunk.json',
      );
      expect(
        () => SyncEnvelope.fromJson(badChunk),
        throwsA(isA<FormatException>()),
      );
      final regressed = _readJson(
        'shared_contracts/fixtures/invalid/sync-envelope-revision-regression.json',
      );
      expect(
        () => SyncEnvelope.fromJson(regressed),
        throwsA(isA<FormatException>()),
      );
    });

    test(
      'legacy schemaVersion=1 envelope migrates without rewriting events',
      () {
        final legacy = SyncEnvelope.fromJson(
          _readJson(
            'shared_contracts/fixtures/valid/sync-envelope-legacy-v1.json',
          ),
        );
        expect(legacy.schemaVersion, 1);
        final upcast = legacy.upcastToCurrent();
        expect(upcast.schemaVersion, 2);
        expect(upcast.events, legacy.events);
        expect(upcast.payloadSha256, isNot(legacy.payloadSha256));
        expect(upcast.computePayloadSha256(), upcast.payloadSha256);
        expect(() => SyncEnvelope.fromJson(upcast.toJson()), returnsNormally);
      },
    );
  });

  group('incremental apply, conflicts and resource checks', () {
    test(
      'applies offline upsert and delete incrementally from baseRevision',
      () {
        final queue = OfflineSyncQueue()
          ..enqueue(
            SyncPendingOperation(
              opId: 'op-upsert',
              type: 'upsert',
              eventId: 'future',
              baseRevision: 1,
              createdAt: '2026-12-29T09:00:00.000Z',
              event: _event('future', '新事件'),
            ),
          )
          ..enqueue(
            SyncPendingOperation(
              opId: 'op-delete',
              type: 'delete',
              eventId: 'old',
              baseRevision: 1,
              createdAt: '2026-12-29T09:00:01.000Z',
            ),
          );
        final roundTrip = OfflineSyncQueue.fromJson(
          jsonDecode(jsonEncode(queue.toJson())) as Map<String, dynamic>,
        );
        expect(roundTrip.length, 2);
        final envelope = _envelope(
          events: <Map<String, dynamic>>[_event('future', '新事件')],
          deleted: <String>['old'],
          ops: roundTrip.operations,
        );
        final result = CrossDeviceSyncEngine.apply(
          envelope: envelope,
          localEvents: <Map<String, dynamic>>[
            _event('old', '旧事件'),
            _event('keep', '保留事件'),
          ],
          localRevision: 1,
        );
        expect(result.status, SyncApplyStatus.synced);
        expect(result.revision, 2);
        expect(result.appliedOperations, 2);
        expect(
          result.events.map((event) => event['id']),
          containsAll(<String>['future', 'keep']),
        );
        expect(result.events.any((event) => event['id'] == 'old'), isFalse);
      },
    );

    test(
      'baseRevision mismatch surfaces pending conflict instead of overwrite',
      () {
        final envelope = _envelope(
          events: <Map<String, dynamic>>[_event('shared', '手表改动')],
          baseRevision: 4,
          revision: 5,
        );
        final result = CrossDeviceSyncEngine.apply(
          envelope: envelope,
          localEvents: <Map<String, dynamic>>[_event('shared', '手机改动')],
          localRevision: 5,
        );
        expect(result.status, SyncApplyStatus.conflictPending);
        expect(result.hasPendingConflict, isTrue);
        expect(result.conflicts, isNotEmpty);
        expect(result.conflicts.first.resolution, 'pending');
        expect(result.events.single['title'], '手机改动');
        expect(result.message, contains('冲突'));
      },
    );

    test('envelope conflict can be resolved keepRemote or keepLocal', () {
      final remote = _event('shared', '远端胜出');
      final keepRemote = SyncConflict(
        conflictId: 'c1',
        eventId: 'shared',
        resolution: 'keepRemote',
        localRevision: 4,
        remoteRevision: 5,
        remoteEvent: remote,
      );
      final applied = CrossDeviceSyncEngine.apply(
        envelope: _envelope(
          baseRevision: 4,
          revision: 5,
          conflicts: <SyncConflict>[keepRemote],
        ),
        localEvents: <Map<String, dynamic>>[_event('shared', '本地')],
        localRevision: 4,
      );
      expect(applied.status, SyncApplyStatus.synced);
      expect(applied.events.single['title'], '远端胜出');

      final keepLocal = SyncConflict(
        conflictId: 'c2',
        eventId: 'shared',
        resolution: 'keepLocal',
        localRevision: 4,
        remoteRevision: 5,
        remoteEvent: remote,
      );
      final localWins = CrossDeviceSyncEngine.apply(
        envelope: _envelope(
          baseRevision: 4,
          revision: 5,
          conflicts: <SyncConflict>[keepLocal],
        ),
        localEvents: <Map<String, dynamic>>[_event('shared', '本地')],
        localRevision: 4,
      );
      expect(localWins.status, SyncApplyStatus.synced);
      expect(localWins.events.single['title'], '本地');
    });

    test('resource digest mismatch and missing resource freeze apply', () {
      final resource = SyncResource(
        path: 'assets/sounds/alert.wav',
        sha256: 'a' * 64,
        byteSize: 42,
      );
      final envelope = _envelope(
        events: <Map<String, dynamic>>[_event('future', '新事件')],
        ops: <SyncPendingOperation>[
          SyncPendingOperation(
            opId: 'op-sync',
            type: 'upsert',
            eventId: 'future',
            baseRevision: 1,
            createdAt: '2026-12-29T09:00:00.000Z',
            event: _event('future', '新事件'),
          ),
        ],
        resources: <SyncResource>[resource],
      );
      final mismatch = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: const [],
        localRevision: 1,
        localResourceDigests: <String, String>{
          'assets/sounds/alert.wav': 'b' * 64,
        },
      );
      expect(mismatch.status, SyncApplyStatus.resourceIntegrityFailure);
      expect(mismatch.message, contains('校验失败'));
      expect(mismatch.events, isEmpty);

      final missing = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: const [],
        localRevision: 1,
      );
      expect(missing.status, SyncApplyStatus.resourceIntegrityFailure);
      expect(missing.missingResources, <String>['assets/sounds/alert.wav']);

      final ok = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: const [],
        localRevision: 1,
        localResourceDigests: <String, String>{
          'assets/sounds/alert.wav': 'a' * 64,
        },
      );
      expect(ok.status, SyncApplyStatus.synced);
      expect(ok.events.single['id'], 'future');
    });

    test('full snapshot replaces local state and legacy v1 applies', () {
      final snapshot = _envelope(
        fullSnapshot: true,
        baseRevision: 0,
        revision: 3,
        events: <Map<String, dynamic>>[_event('snap', '快照事件')],
      );
      final replaced = CrossDeviceSyncEngine.apply(
        envelope: snapshot,
        localEvents: <Map<String, dynamic>>[_event('old', '旧')],
        localRevision: 2,
      );
      expect(replaced.status, SyncApplyStatus.synced);
      expect(replaced.events.single['id'], 'snap');

      final legacy = _envelope(
        schemaVersion: 1,
        baseRevision: 3,
        revision: 4,
        events: <Map<String, dynamic>>[_event('migrated', '旧版迁移')],
        ops: <SyncPendingOperation>[
          SyncPendingOperation(
            opId: 'op-legacy-migrated',
            type: 'upsert',
            eventId: 'migrated',
            baseRevision: 3,
            createdAt: '2026-12-29T09:00:00.000Z',
            event: _event('migrated', '旧版迁移'),
          ),
        ],
      );
      final migrated = CrossDeviceSyncEngine.apply(
        envelope: legacy,
        localEvents: replaced.events,
        localRevision: 3,
      );
      expect(migrated.status, SyncApplyStatus.synced);
      expect(
        migrated.events.firstWhere(
          (event) => event['id'] == 'migrated',
        )['title'],
        '旧版迁移',
      );
    });
  });

  group('offline queue and interrupted transfer recovery', () {
    test('offline queue deduplicates op ids and acknowledges revisions', () {
      final queue = OfflineSyncQueue();
      SyncPendingOperation op(String id, int revision) => SyncPendingOperation(
        opId: id,
        type: 'delete',
        eventId: 'e-$id',
        baseRevision: revision,
        createdAt: '2026-12-29T09:00:00.000Z',
      );
      queue.enqueue(op('a', 1));
      queue.enqueue(op('b', 2));
      queue.enqueue(op('a', 3));
      expect(queue.length, 2);
      queue.acknowledgeThroughRevision(2);
      expect(queue.operations.single.opId, 'a');
      expect(queue.operations.single.baseRevision, 3);
    });

    test(
      'chunked transfer ignores duplicates and resumes after interruption',
      () {
        final transfer = ChunkedSyncTransfer(transferId: 't-1', chunkCount: 3);
        expect(
          transfer.acceptChunk(
            chunkIndex: 0,
            payloadSha256: 'a' * 64,
            chunkSha256: '1' * 64,
          ),
          isTrue,
        );
        // Retransmitted chunk is idempotent.
        expect(
          transfer.acceptChunk(
            chunkIndex: 0,
            payloadSha256: 'a' * 64,
            chunkSha256: '1' * 64,
          ),
          isTrue,
        );
        // Out-of-order chunk is rejected and leaves the cursor unchanged.
        expect(
          transfer.acceptChunk(
            chunkIndex: 2,
            payloadSha256: 'a' * 64,
            chunkSha256: '3' * 64,
          ),
          isFalse,
        );
        final resume = jsonDecode(
          jsonEncode(transfer.toResumeJson()),
        ) as Map<String, dynamic>;
        final restored = ChunkedSyncTransfer.fromResumeJson(resume);
        expect(restored.nextChunkIndex, 1);
        expect(restored.isComplete, isFalse);

        expect(
          restored.acceptChunk(
            chunkIndex: 1,
            payloadSha256: 'a' * 64,
            chunkSha256: '2' * 64,
          ),
          isTrue,
        );
        // Corrupt final payload digest rejects the last chunk.
        expect(
          restored.acceptChunk(
            chunkIndex: 2,
            payloadSha256: 'not-a-sha',
            chunkSha256: '3' * 64,
          ),
          isFalse,
        );
        expect(restored.nextChunkIndex, 2);
        expect(
          restored.acceptChunk(
            chunkIndex: 2,
            payloadSha256: 'a' * 64,
            chunkSha256: 'not-a-sha',
          ),
          isFalse,
        );
        expect(
          restored.acceptChunk(
            chunkIndex: 2,
            payloadSha256: 'a' * 64,
            chunkSha256: '3' * 64,
          ),
          isTrue,
        );
        expect(restored.isComplete, isTrue);
      },
    );
  });
}
