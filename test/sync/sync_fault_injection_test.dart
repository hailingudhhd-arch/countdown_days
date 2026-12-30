import 'dart:convert';

import 'package:countdown_days/sync/cross_device_sync.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _event(String id, String title) => <String, dynamic>{
  'id': id,
  'title': title,
  'targetAt': '2027-01-01T09:00:00.000',
  'allDay': false,
  'repeatRule': 'none',
  'emoji': '⌚',
  'colorValue': 4280391411,
  'isPinned': false,
  'createdAt': '2026-12-01T08:00:00.000',
};

SyncEventRevision _rev(
  int revision,
  String deviceId, {
  String updatedAt = '2026-12-29T09:00:00.000Z',
}) => SyncEventRevision(
  revision: revision,
  deviceId: deviceId,
  updatedAt: updatedAt,
);

SyncEnvelope _env({
  int schemaVersion = 2,
  required String deviceId,
  int baseRevision = 1,
  int revision = 2,
  bool fullSnapshot = false,
  String generatedAt = '2026-12-29T09:00:00.000Z',
  List<Map<String, dynamic>> events = const [],
  List<String> deleted = const [],
  List<SyncPendingOperation> ops = const [],
  List<SyncConflict> conflicts = const [],
  Map<String, SyncEventRevision> eventRevisions = const {},
  List<SyncTombstone> tombstones = const [],
  String transferId = 'transfer',
}) {
  return SyncEnvelope(
    schemaVersion: schemaVersion,
    sourcePlatform: 'wearos',
    deviceId: deviceId,
    baseRevision: baseRevision,
    revision: revision,
    generatedAt: generatedAt,
    fullSnapshot: fullSnapshot,
    events: events,
    deletedEventIds: deleted,
    pendingOps: ops,
    conflicts: conflicts,
    resources: const [],
    transferId: transferId,
    chunkIndex: 0,
    chunkCount: 1,
    eventRevisions: eventRevisions,
    tombstones: tombstones,
  );
}

void main() {
  group('sync fault injection', () {
    test('replaying the same event request is idempotent, not a conflict', () {
      final envelope = _env(
        deviceId: 'phone',
        baseRevision: 1,
        revision: 2,
        events: [_event('e1', '一次写入')],
        eventRevisions: {'e1': _rev(1, 'phone')},
        transferId: 'retry-1',
      );
      final first = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: const [],
        localRevision: 1,
      );
      expect(first.status, SyncApplyStatus.synced);
      expect(first.events, hasLength(1));
      expect(first.appliedOperations, 1);

      final replay = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: first.events,
        localRevision: first.revision,
        localEventRevisions: {
          for (final entry in first.eventRevisions.entries)
            entry.key: entry.value.revision,
        },
        localTombstones: first.tombstones,
      );
      expect(replay.status, SyncApplyStatus.upToDate);
      expect(replay.events, hasLength(1));
      expect(replay.appliedOperations, 0);
      expect(replay.conflicts, isEmpty);
    });

    test('replaying pendingOps request is idempotent and keeps one record', () {
      final op = SyncPendingOperation(
        opId: 'op-upsert-1',
        type: 'upsert',
        eventId: 'e1',
        baseRevision: 1,
        event: _event('e1', '队列重试'),
        createdAt: '2026-12-29T09:00:00.000Z',
      );
      final envelope = _env(
        deviceId: 'watch',
        baseRevision: 1,
        revision: 2,
        ops: [op],
        transferId: 'retry-ops',
      );
      final first = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: const [],
        localRevision: 1,
      );
      final replay = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: first.events,
        localRevision: first.revision,
        localEventRevisions: {
          for (final entry in first.eventRevisions.entries)
            entry.key: entry.value.revision,
        },
        localTombstones: first.tombstones,
      );
      expect(first.status, SyncApplyStatus.synced);
      expect(replay.status, SyncApplyStatus.upToDate);
      expect(replay.events, hasLength(1));
      expect(replay.appliedOperations, 0);
    });

    test('device clock skew never overrides revision ordering', () {
      final newerWithOldClock = _env(
        deviceId: 'phone',
        baseRevision: 5,
        revision: 6,
        generatedAt: '1999-01-01T00:00:00.000Z',
        events: [_event('e1', '新修订')],
        eventRevisions: {'e1': _rev(6, 'phone', updatedAt: '1999-01-01')},
      );
      final accepted = CrossDeviceSyncEngine.apply(
        envelope: newerWithOldClock,
        localEvents: [_event('e1', '旧修订')],
        localRevision: 5,
        localEventRevisions: {'e1': 5},
      );
      expect(accepted.status, SyncApplyStatus.synced);
      expect(accepted.events.single['title'], '新修订');

      final olderWithFutureClock = _env(
        deviceId: 'phone',
        baseRevision: 5,
        revision: 6,
        generatedAt: '2099-01-01T00:00:00.000Z',
        events: [_event('e1', '未来时间戳的旧修订')],
        eventRevisions: {'e1': _rev(4, 'phone', updatedAt: '2099-01-01')},
      );
      final conflict = CrossDeviceSyncEngine.apply(
        envelope: olderWithFutureClock,
        localEvents: [_event('e1', '本地新修订')],
        localRevision: 6,
        localEventRevisions: {'e1': 6},
      );
      expect(conflict.status, SyncApplyStatus.conflictPending);
      expect(conflict.events.single['title'], '本地新修订');
      expect(conflict.conflicts.single.eventId, 'e1');
    });

    test('legacy v1 device cannot resurrect a v2 tombstone', () {
      final legacy = _env(
        schemaVersion: 1,
        deviceId: 'old-phone',
        baseRevision: 0,
        revision: 9,
        fullSnapshot: true,
        events: [_event('deleted', '旧版缓存')],
        transferId: 'legacy-full',
      );
      final result = CrossDeviceSyncEngine.apply(
        envelope: legacy,
        localEvents: const [],
        localRevision: 8,
        localEventRevisions: {'deleted': 8},
        localTombstones: [
          SyncTombstone(
            eventId: 'deleted',
            revision: 8,
            deviceId: 'new-phone',
            deletedAt: '2026-12-29T08:00:00.000Z',
          ),
        ],
      );
      expect(result.status, SyncApplyStatus.conflictPending);
      expect(result.events, isEmpty);
      expect(
        result.tombstones.where((item) => item.eventId == 'deleted'),
        hasLength(1),
      );
      expect(result.conflicts.single.eventId, 'deleted');
    });

    test(
      'offline queue survives failed attempts, restart and duplicate acks',
      () {
        final queue = OfflineSyncQueue();
        final first = SyncPendingOperation(
          opId: 'op-1',
          type: 'upsert',
          eventId: 'e1',
          baseRevision: 2,
          event: _event('e1', '离线一'),
          createdAt: '2026-12-29T09:00:00.000Z',
        );
        final second = SyncPendingOperation(
          opId: 'op-2',
          type: 'delete',
          eventId: 'e2',
          baseRevision: 3,
          createdAt: '2026-12-29T09:01:00.000Z',
        );
        queue
          ..enqueue(first)
          ..enqueue(second);
        // Simulate network failure: no ack, then process exits and restarts.
        final persisted = jsonEncode(queue.toJson());
        final restored = OfflineSyncQueue.fromJson(
          jsonDecode(persisted) as Map<String, dynamic>,
        );
        expect(restored.operations.map((op) => op.opId), ['op-1', 'op-2']);

        // First ack response only covers op-1; retrying the ack is a no-op.
        expect(restored.acknowledgeOperations(['op-1']), 1);
        expect(restored.acknowledgeOperations(['op-1']), 0);
        expect(restored.operations.map((op) => op.opId), ['op-2']);

        // Another restart keeps the unacknowledged delete pending.
        final restartedAgain = OfflineSyncQueue.fromJson(
          jsonDecode(jsonEncode(restored.toJson())) as Map<String, dynamic>,
        );
        expect(restartedAgain.operations.single.opId, 'op-2');
        expect(restartedAgain.acknowledgeOperations(['op-2']), 1);
        expect(restartedAgain.isEmpty, isTrue);
      },
    );

    test(
      'chunked transfer resumes after mid-transfer exit without corruption',
      () {
        final digest = 'a' * 64;
        final transfer = ChunkedSyncTransfer(
          transferId: 'chunked-1',
          chunkCount: 3,
        );
        expect(
          transfer.acceptChunk(
            chunkIndex: 0,
            payloadSha256: digest,
            chunkSha256: digest,
          ),
          isTrue,
        );
        // Duplicate already committed chunk is accepted without advancing.
        expect(
          transfer.acceptChunk(
            chunkIndex: 0,
            payloadSha256: digest,
            chunkSha256: digest,
          ),
          isTrue,
        );
        expect(transfer.nextChunkIndex, 1);
        // Simulate process exit and resume from persisted state.
        final resumed = ChunkedSyncTransfer.fromResumeJson(
          jsonDecode(jsonEncode(transfer.toResumeJson()))
              as Map<String, dynamic>,
        );
        expect(resumed.nextChunkIndex, 1);
        // Out-of-order chunk is rejected and does not advance.
        expect(
          resumed.acceptChunk(
            chunkIndex: 2,
            payloadSha256: digest,
            chunkSha256: digest,
          ),
          isFalse,
        );
        expect(resumed.nextChunkIndex, 1);
        expect(
          resumed.acceptChunk(
            chunkIndex: 1,
            payloadSha256: digest,
            chunkSha256: digest,
          ),
          isTrue,
        );
        expect(
          resumed.acceptChunk(
            chunkIndex: 2,
            payloadSha256: digest,
            chunkSha256: digest,
          ),
          isTrue,
        );
        expect(resumed.isComplete, isTrue);
        expect(resumed.toResumeJson()['complete'], isTrue);
      },
    );
  });
}
