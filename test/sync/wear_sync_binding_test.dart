import 'dart:convert';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/sync/cross_device_sync.dart';
import 'package:countdown_days/sync/wear_sync_binding.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _MemoryRepository implements CountdownRepository {
  _MemoryRepository(this.events);

  List<CountdownEvent> events;
  bool failLoad = false;

  @override
  Future<List<CountdownEvent>?> load() async {
    if (failLoad) {
      throw StateError('simulated storage read failure');
    }
    return List<CountdownEvent>.of(events);
  }

  @override
  Future<void> save(List<CountdownEvent> next) async {
    events = List<CountdownEvent>.of(next);
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) async => null;
}

CountdownEvent _event(String id, String title) => CountdownEvent(
  id: id,
  title: title,
  targetAt: DateTime(2027, 1, 1, 9),
  createdAt: DateTime(2026, 12, 1),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'binding emits incremental upsert/delete envelopes for wrist base',
    () async {
      final repository = _MemoryRepository(<CountdownEvent>[
        _event('one', '手机事件'),
      ]);
      final controller = CountdownController(repository: repository);
      await controller.initialize();
      final channel = const MethodChannel('test_wear_sync_binding');
      final binding = WearSyncBinding.attach(controller, channel: channel);
      addTearDown(() async {
        await binding.dispose();
        controller.dispose();
      });

      // Initial load is revision 1: base 0 receives one upsert carrying the event.
      final initial = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-1',
              requestedBaseRevision: 0,
            ),
          ),
        ),
      );
      expect(initial.baseRevision, 0);
      expect(initial.revision, 1);
      expect(initial.sourcePlatform, 'android');
      expect(initial.pendingOps.single.type, 'upsert');
      expect(initial.pendingOps.single.event?['title'], '手机事件');
      expect(initial.events.single['id'], 'one');

      // Same base after apply: nothing to send.
      final upToDate = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-2',
              requestedBaseRevision: 1,
            ),
          ),
        ),
      );
      expect(upToDate.revision, 1);
      expect(upToDate.pendingOps, isEmpty);
      expect(upToDate.events, isEmpty);

      // Add an event -> revision 2; watch still at base 1 gets only the delta.
      await controller.add(
        title: '手表新增',
        targetAt: DateTime(2027, 2, 1),
        allDay: true,
        repeatRule: RepeatRule.none,
        emoji: '⌚',
        colorValue: 1,
      );
      final secondId = controller.events
          .firstWhere((e) => e.title == '手表新增')
          .id;
      final delta = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-3',
              requestedBaseRevision: 1,
            ),
          ),
        ),
      );
      expect(delta.baseRevision, 1);
      expect(delta.revision, 2);
      expect(delta.pendingOps.single.eventId, secondId);
      expect(delta.pendingOps.single.event?['title'], '手表新增');
      expect(delta.events.single['id'], secondId);

      // Delete the first event -> revision 3; base 1 receives delete + upsert.
      await controller.delete('one');
      final deletion = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-4',
              requestedBaseRevision: 1,
            ),
          ),
        ),
      );
      expect(deletion.revision, 3);
      expect(deletion.deletedEventIds, contains('one'));
      expect(
        deletion.pendingOps.map((op) => op.type),
        containsAll(<String>['upsert', 'delete']),
      );

      // A future wrist revision cannot produce an invalid base > revision body.
      final future = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-5',
              requestedBaseRevision: 99,
            ),
          ),
        ),
      );
      expect(future.baseRevision, 3);
      expect(future.revision, 3);
      expect(future.pendingOps, isEmpty);

      final diagnostics = binding.diagnosticsSnapshot();
      expect(diagnostics['available'], isTrue);
      expect(diagnostics['started'], isTrue);
      expect(diagnostics['revision'], 3);
      expect(diagnostics['requestCount'], 5);
      expect(diagnostics['conflictCount'], greaterThanOrEqualTo(1));
      expect(diagnostics['lastRequestedBaseRevision'], 99);
      expect(diagnostics['opLogCount'], greaterThan(0));
    },
  );
  test(
    'read-error reload does not publish deletion ops to the wrist',
    () async {
      final repository = _MemoryRepository(<CountdownEvent>[
        _event('one', '手机事件'),
      ]);
      final controller = CountdownController(repository: repository);
      await controller.initialize();
      final channel = const MethodChannel('test_wear_sync_read_error');
      final binding = WearSyncBinding.attach(controller, channel: channel);
      addTearDown(() async {
        await binding.dispose();
        controller.dispose();
      });

      final initial = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-ok',
              requestedBaseRevision: 0,
            ),
          ),
        ),
      );
      expect(initial.revision, 1);
      expect(initial.events.single['id'], 'one');

      repository.failLoad = true;
      await controller.reloadAfterRepair();
      expect(controller.hasReadError, isTrue);
      expect(controller.events, isEmpty);

      // A read error must keep the wrist at the last good snapshot: no
      // revision bump, no delete op, and no deletedEventIds.
      final duringErrorForSyncedWrist = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-error-synced',
              requestedBaseRevision: 1,
            ),
          ),
        ),
      );
      expect(duringErrorForSyncedWrist.revision, 1);
      expect(duringErrorForSyncedWrist.pendingOps, isEmpty);
      expect(duringErrorForSyncedWrist.deletedEventIds, isEmpty);

      final duringErrorForFreshWrist = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-error-fresh',
              requestedBaseRevision: 0,
            ),
          ),
        ),
      );
      expect(duringErrorForFreshWrist.revision, 1);
      expect(duringErrorForFreshWrist.pendingOps.single.type, 'upsert');
      expect(duringErrorForFreshWrist.deletedEventIds, isEmpty);

      repository.failLoad = false;
      repository.events = <CountdownEvent>[
        _event('one', '手机事件'),
        _event('two', '恢复后事件'),
      ];
      await controller.reloadAfterRepair();
      expect(controller.hasReadError, isFalse);
      final afterRecovery = SyncEnvelope.fromJson(
        Map<String, dynamic>.from(
          decodeJson(
            binding.buildEnvelopeJson(
              requestId: 'req-recovered',
              requestedBaseRevision: 1,
            ),
          ),
        ),
      );
      expect(afterRecovery.revision, 2);
      expect(afterRecovery.pendingOps.single.type, 'upsert');
      expect(afterRecovery.pendingOps.single.event?['id'], 'two');
      expect(afterRecovery.deletedEventIds, isEmpty);
    },
  );
}

Map<String, dynamic> decodeJson(String raw) =>
    Map<String, dynamic>.from(jsonDecode(raw) as Map);
