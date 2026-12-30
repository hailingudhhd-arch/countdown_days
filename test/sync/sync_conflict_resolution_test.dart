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

SyncEventRevision _rev(int revision, String deviceId) => SyncEventRevision(
  revision: revision,
  deviceId: deviceId,
  updatedAt: '2026-12-29T09:00:00.000Z',
);

SyncEnvelope _env({
  required String deviceId,
  int baseRevision = 1,
  int revision = 2,
  bool fullSnapshot = false,
  List<Map<String, dynamic>> events = const [],
  List<String> deleted = const [],
  List<SyncPendingOperation> ops = const [],
  List<SyncConflict> conflicts = const [],
  Map<String, SyncEventRevision> eventRevisions = const {},
  List<SyncTombstone> tombstones = const [],
  String transferId = 't',
}) {
  return SyncEnvelope(
    schemaVersion: 2,
    sourcePlatform: 'wearos',
    deviceId: deviceId,
    baseRevision: baseRevision,
    revision: revision,
    generatedAt: '2026-12-29T09:00:00.000Z',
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
  group('per-event revision sync', () {
    test(
      'three devices editing the same revision: one wins, others conflict',
      () {
        final local = <Map<String, dynamic>>[_event('shared', 'A 设备')];
        final localRevisions = <String, int>{'shared': 4};
        final fromB = _env(
          deviceId: 'phone-b',
          baseRevision: 4,
          revision: 5,
          events: [_event('shared', 'B 设备')],
          eventRevisions: {'shared': _rev(4, 'phone-b')},
          transferId: 'b',
        );
        final resultB = CrossDeviceSyncEngine.apply(
          envelope: fromB,
          localEvents: local,
          localRevision: 4,
          localEventRevisions: localRevisions,
        );
        expect(resultB.status, SyncApplyStatus.conflictPending);
        expect(resultB.events.single['title'], 'A 设备');
        expect(resultB.conflicts.single.remoteRevision, 4);
        final fromC = _env(
          deviceId: 'phone-c',
          baseRevision: 4,
          revision: 5,
          events: [_event('shared', 'C 设备')],
          eventRevisions: {'shared': _rev(4, 'phone-c')},
          transferId: 'c',
        );
        final resultC = CrossDeviceSyncEngine.apply(
          envelope: fromC,
          localEvents: local,
          localRevision: 4,
          localEventRevisions: localRevisions,
        );
        expect(resultC.status, SyncApplyStatus.conflictPending);
        expect(resultC.events.single['title'], 'A 设备');
        expect(resultC.conflicts.single.conflictId, contains('shared'));
      },
    );

    test(
      'editing different events stays independent of global baseRevision',
      () {
        final local = <Map<String, dynamic>>[
          _event('e1', '本地较新'),
          _event('e2', '待同步'),
        ];
        final envelope = _env(
          deviceId: 'phone',
          baseRevision: 5,
          revision: 6,
          events: [_event('e2', '远端更新')],
          eventRevisions: {'e1': _rev(5, 'local'), 'e2': _rev(2, 'phone')},
        );
        final result = CrossDeviceSyncEngine.apply(
          envelope: envelope,
          localEvents: local,
          localRevision: 5,
          localEventRevisions: {'e1': 5, 'e2': 1},
        );
        expect(result.status, SyncApplyStatus.synced);
        expect(
          result.events.firstWhere((event) => event['id'] == 'e1')['title'],
          '本地较新',
        );
        expect(
          result.events.firstWhere((event) => event['id'] == 'e2')['title'],
          '远端更新',
        );
        expect(result.eventRevisions['e2']!.revision, 2);
      },
    );

    test(
      'offline delete vs newer online edit is a conflict, never data loss',
      () {
        final local = <Map<String, dynamic>>[_event('shared', '在线编辑')];
        final envelope = _env(
          deviceId: 'phone',
          baseRevision: 5,
          revision: 6,
          tombstones: [
            SyncTombstone(
              eventId: 'shared',
              revision: 4,
              deviceId: 'phone',
              deletedAt: '2026-12-29T09:00:00.000Z',
            ),
          ],
        );
        final result = CrossDeviceSyncEngine.apply(
          envelope: envelope,
          localEvents: local,
          localRevision: 5,
          localEventRevisions: {'shared': 5},
        );
        expect(result.status, SyncApplyStatus.conflictPending);
        expect(result.events.single['title'], '在线编辑');
        expect(result.tombstones, isEmpty);
        expect(result.conflicts.single.remoteRevision, 4);
      },
    );

    test('delete with newer tombstone removes event and retains tombstone', () {
      final local = <Map<String, dynamic>>[_event('old', '将被删除')];
      final envelope = _env(
        deviceId: 'phone',
        baseRevision: 1,
        revision: 2,
        deleted: ['old'],
      );
      final result = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: local,
        localRevision: 1,
        localEventRevisions: {'old': 1},
      );
      expect(result.status, SyncApplyStatus.synced);
      expect(result.events, isEmpty);
      expect(result.tombstones.single.eventId, 'old');
      expect(result.tombstones.single.revision, 2);
    });

    test('long offline device cannot resurrect tombstoned event', () {
      final envelope = _env(
        deviceId: 'offline-watch',
        baseRevision: 0,
        revision: 7,
        fullSnapshot: true,
        events: [_event('stale', '旧手表缓存')],
        tombstones: [
          SyncTombstone(
            eventId: 'stale',
            revision: 6,
            deviceId: 'phone',
            deletedAt: '2026-12-29T09:00:00.000Z',
          ),
        ],
      );
      final result = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: const [],
        localRevision: 0,
        localEventRevisions: {'stale': 2},
      );
      expect(result.status, SyncApplyStatus.synced);
      expect(result.events, isEmpty);
      expect(result.tombstones.single.eventId, 'stale');
    });

    test('stale full snapshot never deletes a newer local edit', () {
      final local = <Map<String, dynamic>>[
        _event('mine', '离线新编辑'),
        _event('gone', '旧事件'),
      ];
      final envelope = _env(
        deviceId: 'phone',
        baseRevision: 0,
        revision: 3,
        fullSnapshot: true,
        events: [_event('other', '手机事件')],
      );
      final result = CrossDeviceSyncEngine.apply(
        envelope: envelope,
        localEvents: local,
        localRevision: 3,
        localEventRevisions: {'mine': 5, 'gone': 1},
      );
      expect(result.status, SyncApplyStatus.conflictPending);
      expect(
        result.events.map((event) => event['id']),
        containsAll(<String>['mine', 'gone']),
      );
      expect(result.conflicts.single.eventId, 'mine');
    });

    test('duplicate opId in one envelope is applied once', () {
      final event = _event('e', '一次');
      final op = SyncPendingOperation(
        opId: 'same-op',
        type: 'upsert',
        eventId: 'e',
        baseRevision: 1,
        event: event,
        createdAt: '2026-12-29T09:00:00.000Z',
      );
      final result = CrossDeviceSyncEngine.apply(
        envelope: _env(deviceId: 'phone', revision: 2, ops: [op, op]),
        localEvents: const [],
        localRevision: 1,
      );
      expect(result.status, SyncApplyStatus.synced);
      expect(result.appliedOperations, 1);
      expect(result.events, hasLength(1));
    });

    test('retry policy backs off exponentially and ack is idempotent', () {
      const policy = SyncRetryPolicy(
        baseDelay: Duration(seconds: 1),
        maxDelay: Duration(seconds: 5),
        maxAttempts: 4,
      );
      expect(policy.canRetry(0), isTrue);
      expect(policy.canRetry(4), isFalse);
      expect(policy.delayForAttempt(0), const Duration(seconds: 1));
      expect(policy.delayForAttempt(2), const Duration(seconds: 4));
      expect(policy.delayForAttempt(9), const Duration(seconds: 5));
      final queue = OfflineSyncQueue();
      queue.enqueue(
        SyncPendingOperation(
          opId: 'op-a',
          type: 'upsert',
          eventId: 'e1',
          baseRevision: 3,
          event: _event('e1', '一'),
          createdAt: '2026-12-29T09:00:00.000Z',
        ),
      );
      queue.enqueue(
        SyncPendingOperation(
          opId: 'op-b',
          type: 'delete',
          eventId: 'e2',
          baseRevision: 3,
          createdAt: '2026-12-29T09:00:01.000Z',
        ),
      );
      expect(queue.acknowledgeOperations(['op-a']), 1);
      expect(queue.acknowledgeOperations(['op-a']), 0);
      expect(queue.operationsForEvent('e1'), isEmpty);
      expect(queue.operationsForEvent('e2'), hasLength(1));
    });
  });
}
