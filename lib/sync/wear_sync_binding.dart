import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/sync/cross_device_sync.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class _WearOpRecord {
  const _WearOpRecord({required this.revision, required this.op});

  final int revision;
  final SyncPendingOperation op;
}

/// Bridges the phone's [CountdownController] to the Android Wear Data Layer
/// channel (`countdown_days/wear_sync`). It only runs on Android; every other
/// platform gets a no-op binding so existing five-platform builds are
/// unaffected.
class WearSyncBinding {
  WearSyncBinding._(this._controller, this._channel);

  static const MethodChannel _defaultChannel = MethodChannel(
    'countdown_days/wear_sync',
  );

  final CountdownController _controller;
  final MethodChannel _channel;
  final List<_WearOpRecord> _opLog = <_WearOpRecord>[];
  final String _deviceId =
      'android-${DateTime.now().microsecondsSinceEpoch.toRadixString(16)}';

  Map<String, Map<String, dynamic>> _lastEvents =
      <String, Map<String, dynamic>>{};
  int _revision = 0;
  bool _started = false;
  int _requestCount = 0;
  int _conflictCount = 0;
  int _lastRequestedBaseRevision = 0;

  static WearSyncBinding attach(
    CountdownController controller, {
    MethodChannel channel = _defaultChannel,
  }) {
    final binding = WearSyncBinding._(controller, channel);
    binding._start();
    return binding;
  }

  void _start() {
    _channel.setMethodCallHandler(_handleMethodCall);
    _controller.addListener(_onControllerChanged);
    _started = true;
    _captureInitialEvents();
  }

  Future<void> dispose() async {
    if (!_started) return;
    _started = false;
    _controller.removeListener(_onControllerChanged);
    _channel.setMethodCallHandler(null);
  }

  void _captureInitialEvents() {
    if (_controller.isLoading) return;
    _syncFromController();
  }

  void _onControllerChanged() {
    _syncFromController();
  }

  void _syncFromController() {
    if (_controller.isLoading) return;
    // A failed load/reload clears the controller's in-memory events while
    // keeping storage untouched in read-only recovery mode. Diffing that
    // transient empty list against _lastEvents would publish delete ops for
    // every countdown and wipe them from the wrist. Wait for a successful
    // load before publishing any snapshot.
    if (_controller.hasReadError) return;
    final next = <String, Map<String, dynamic>>{};
    for (final event in _controller.events) {
      final map = Map<String, dynamic>.from(event.toJson());
      next[event.id] = map;
    }
    final nextKeys = next.keys.toSet();
    final previousKeys = _lastEvents.keys.toSet();
    final changedOps = <SyncPendingOperation>[];
    for (final key in nextKeys) {
      final encoded = canonicalSyncJson(next[key]!);
      final previous = _lastEvents[key];
      if (previous == null || canonicalSyncJson(previous) != encoded) {
        changedOps.add(
          SyncPendingOperation(
            opId: 'op-${_revision + 1}-upsert-$key',
            type: 'upsert',
            eventId: key,
            baseRevision: _revision,
            createdAt: DateTime.now().toUtc().toIso8601String(),
            event: next[key],
          ),
        );
      }
    }
    for (final key in previousKeys.difference(nextKeys)) {
      changedOps.add(
        SyncPendingOperation(
          opId: 'op-${_revision + 1}-delete-$key',
          type: 'delete',
          eventId: key,
          baseRevision: _revision,
          createdAt: DateTime.now().toUtc().toIso8601String(),
        ),
      );
    }
    if (changedOps.isEmpty) return;
    _revision += 1;
    for (final op in changedOps) {
      _opLog.add(_WearOpRecord(revision: _revision, op: op));
    }
    if (_opLog.length > 400) {
      _opLog.removeRange(0, _opLog.length - 400);
    }
    _lastEvents = next;
  }

  Future<Object?> _handleMethodCall(MethodCall call) async {
    if (call.method != 'buildWearEnvelope') return null;
    final args = Map<String, Object?>.from(call.arguments as Map? ?? const {});
    final requestId = args['requestId'] as String? ?? '';
    final requestedBase = (args['baseRevision'] as num?)?.toInt() ?? 0;
    return buildEnvelopeJson(
      requestId: requestId,
      requestedBaseRevision: requestedBase,
    );
  }

  /// Compact debug/profile state for the engineering diagnostics page.
  Map<String, dynamic> diagnosticsSnapshot() => <String, dynamic>{
    'available': true,
    'started': _started,
    'deviceId': _deviceId,
    'revision': _revision,
    'opLogCount': _opLog.length,
    'trackedEventCount': _lastEvents.length,
    'requestCount': _requestCount,
    'conflictCount': _conflictCount,
    'lastRequestedBaseRevision': _lastRequestedBaseRevision,
  };

  /// Builds a contract-v2 envelope for a wrist request. Exposed for tests.
  @visibleForTesting
  String buildEnvelopeJson({
    required String requestId,
    required int requestedBaseRevision,
    DateTime? now,
  }) {
    final requestedBase = requestedBaseRevision < 0 ? 0 : requestedBaseRevision;
    _requestCount += 1;
    _lastRequestedBaseRevision = requestedBase;
    // The envelope contract requires revision >= baseRevision. If the wrist
    // claims a future revision, answer with our current revision; its engine
    // then reports REVISION_MISMATCH without overwriting local data.
    final base = requestedBase > _revision ? _revision : requestedBase;
    final pendingOps = <SyncPendingOperation>[];
    final conflictEvents = <Map<String, dynamic>>[];
    final deletedIds = <String>[];
    var conflictCase = false;

    if (requestedBase > _revision) {
      conflictCase = true;
    } else if (base == _revision) {
      // Wrist is up to date: an empty envelope keeps both revisions equal.
    } else {
      final historyComplete = _opLog.isEmpty
          ? false
          : _opLog.first.revision <= base + 1 &&
                _revision - base <=
                    _opLog.where((r) => r.revision > base).length;
      if (!historyComplete) {
        conflictCase = true;
        final recent = _controller.events.take(50);
        for (final event in recent) {
          conflictEvents.add(Map<String, dynamic>.from(event.toJson()));
        }
      } else {
        for (final record in _opLog) {
          if (record.revision <= base) continue;
          pendingOps.add(record.op);
          if (record.op.type == 'delete') {
            deletedIds.add(record.op.eventId);
          } else if (_lastEvents[record.op.eventId] case final event?) {
            conflictEvents.add(event);
          }
        }
      }
    }

    // Deduplicate events by id while keeping deterministic order.
    final uniqueEvents = <String, Map<String, dynamic>>{};
    for (final event in conflictEvents) {
      uniqueEvents[event['id'] as String] = event;
    }

    final envelope = SyncEnvelope(
      schemaVersion: 2,
      sourcePlatform: 'android',
      deviceId: _deviceId,
      baseRevision: base,
      revision: _revision,
      generatedAt: (now ?? DateTime.now()).toUtc().toIso8601String(),
      fullSnapshot: false,
      events: uniqueEvents.values.toList(growable: false),
      deletedEventIds: deletedIds.toSet().toList(growable: false),
      pendingOps: pendingOps,
      conflicts: const <SyncConflict>[],
      resources: const <SyncResource>[],
      transferId: requestId.isEmpty ? 'wear-request-$_revision' : requestId,
      chunkIndex: 0,
      chunkCount: 1,
    );
    if (conflictCase) {
      _conflictCount += 1;
    }
    assert(!conflictCase || pendingOps.isEmpty);
    return jsonEncode(envelope.toJson());
  }
}
