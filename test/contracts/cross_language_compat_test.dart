import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/sync/cross_device_sync.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _load(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

String _sha256(Object? value) =>
    sha256.convert(utf8.encode(canonicalSyncJson(value))).toString();

String _utcIso(DateTime instant) {
  final utc = instant.toUtc();
  final ms = utc.millisecond.toString().padLeft(3, '0');
  String two(int v) => v.toString().padLeft(2, '0');
  return '${utc.year.toString().padLeft(4, '0')}-${two(utc.month)}-'
      '${two(utc.day)}T${two(utc.hour)}:${two(utc.minute)}:'
      '${two(utc.second)}.${ms}Z';
}

void main() {
  test('compat vectors: canonical JSON and SHA-256 match Python/JS', () {
    final doc = _load('shared_contracts/fixtures/compat/vectors.json');
    final vectors = doc['vectors'] as List<dynamic>;
    expect(vectors, isNotEmpty);
    for (final raw in vectors) {
      final vector = raw as Map<String, dynamic>;
      final file = vector['file'] as String;
      final payload = _load('shared_contracts/fixtures/compat/$file');
      expect(canonicalSyncJson(payload), vector['canonical'], reason: file);
      expect(_sha256(payload), vector['sha256'], reason: file);
      expect(
        canonicalSyncJson(jsonDecode(canonicalSyncJson(payload))),
        vector['canonical'],
        reason: '$file round-trip',
      );
    }
  });

  test('compat vectors: date semantics match Python/JS', () {
    final doc = _load('shared_contracts/fixtures/compat/vectors.json');
    final dates = doc['dateSemantics'] as List<dynamic>;
    for (final raw in dates) {
      final vector = raw as Map<String, dynamic>;
      final input = vector['input'] as String;
      final instant = DateTime.parse(input);
      expect(instant.millisecondsSinceEpoch, vector['epochMs'], reason: input);
      expect(_utcIso(instant), vector['utcIso'], reason: input);
      expect(input.substring(0, 10), vector['dateKey'], reason: input);
      final milestones = vector['milestones'] as List<dynamic>? ?? const [];
      final expectedOffsets = vector['milestoneOffsets'] as List<dynamic>;
      for (final rawMilestone in milestones) {
        final milestone = rawMilestone as Map<String, dynamic>;
        final target = DateTime.parse(milestone['targetAt'] as String);
        final offset =
            target.millisecondsSinceEpoch - instant.millisecondsSinceEpoch;
        final expected = expectedOffsets.firstWhere(
          (entry) =>
              (entry as Map<String, dynamic>)['label'] == milestone['label'],
        ) as Map<String, dynamic>;
        expect(
          offset,
          expected['offsetMs'],
          reason: milestone['label'] as String,
        );
      }
    }
  });

  test('compat vectors: sync fixture payload digest matches envelope', () {
    final raw = _load(
      'shared_contracts/fixtures/valid/sync-envelope-incremental.json',
    );
    final envelope = SyncEnvelope.fromJson(raw);
    expect(envelope.payloadSha256, raw['payloadSha256']);
    expect(envelope.computePayloadSha256(), raw['payloadSha256']);
  });
}
