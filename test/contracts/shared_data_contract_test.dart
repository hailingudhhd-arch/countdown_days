import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _readJson(String relativePath) {
  final file = File(relativePath);
  expect(file.existsSync(), isTrue, reason: 'missing $relativePath');
  return jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
}

void main() {
  group('shared cross-platform data contract', () {
    late Map<String, dynamic> contract;
    late Map<String, dynamic> eventSchema;
    late Map<String, dynamic> storeSchema;
    late Map<String, dynamic> manifestSchema;

    setUpAll(() {
      contract = _readJson('shared_contracts/contracts/platform-contract.json');
      eventSchema = _readJson(
        'shared_contracts/schemas/countdown-event.schema.json',
      );
      storeSchema = _readJson(
        'shared_contracts/schemas/countdown-store.schema.json',
      );
      manifestSchema = _readJson(
        'shared_contracts/schemas/full-backup-manifest.schema.json',
      );
    });

    test('contract constants match the Flutter implementation', () {
      final storage = contract['storage'] as Map<String, dynamic>;
      expect(
        storage['schemaVersion'],
        CountdownStoreCodec.currentSchemaVersion,
      );
      expect(
        storage['legacySchemaVersion'],
        CountdownStoreCodec.legacySchemaVersion,
      );
      expect(
        storage['integrityAlgorithm'],
        CountdownStoreCodec.checksumAlgorithm,
      );

      final eventContract = contract['event'] as Map<String, dynamic>;
      final rules = (eventContract['repeatRules'] as List<dynamic>)
          .cast<String>();
      expect(rules, RepeatRule.values.map((rule) => rule.name).toList());
      expect(
        eventSchema['required'],
        eventContract['requiredFields'],
        reason: 'event schema required list must match platform contract',
      );
      expect(
        (eventSchema['properties']
            as Map<String, dynamic>)['repeatRule']['enum'],
        rules,
      );
      final minimal = CountdownEvent(
        id: 'id',
        title: 'title',
        targetAt: DateTime(2027),
        createdAt: DateTime(2026),
      ).toJson();
      expect(minimal.keys.toList(), eventContract['requiredFields']);
      final complete = CountdownEvent(
        id: 'id',
        title: 'title',
        targetAt: DateTime(2027),
        createdAt: DateTime(2026),
        note: 'note',
        startAt: DateTime(2026),
        coverImagePath: 'cover.jpg',
        soundPath: 'sound.mp3',
        soundName: 'sound',
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: 'm', targetAt: DateTime(2026, 12)),
        ],
      ).toJson();
      expect(
        complete.keys.toSet().difference(minimal.keys.toSet()).toList()..sort(),
        (eventContract['optionalFields'] as List<dynamic>).cast<String>()
          ..sort(),
      );

      final backup = contract['backup'] as Map<String, dynamic>;
      expect(backup['format'], fullBackupFormat);
      expect(backup['formatVersion'], fullBackupFormatVersion);
      expect(backup['legacyFormatVersion'], legacyFullBackupFormatVersion);
      expect(backup['extension'], fullBackupFileExtension);
      expect(backup['maximumSnapshotAttempts'], maximumSnapshotAttempts);
      final limits = backup['limits'] as Map<String, dynamic>;
      expect(limits['archiveBytes'], maximumFullBackupArchiveBytes);
      expect(limits['uncompressedBytes'], maximumFullBackupUncompressedBytes);
      expect(limits['entries'], maximumFullBackupEntries);
      expect(limits['jsonBytes'], maximumFullBackupJsonBytes);
      expect(limits['coverBytes'], maximumFullBackupCoverBytes);
      expect(limits['audioBytes'], maximumFullBackupAudioBytes);
      expect(limits['backgroundBytes'], maximumFullBackupBackgroundBytes);
      final requiredFiles = (backup['requiredFiles'] as List<dynamic>)
          .cast<String>();
      expect(
        requiredFiles,
        containsAll(<String>[
          'manifest.json',
          'countdowns.json',
          fullBackupPetFileName,
          fullBackupSettingsFileName,
        ]),
      );

      expect(manifestSchema['properties']['format']['const'], fullBackupFormat);
      expect(
        (manifestSchema['properties']['formatVersion'] as Map)['enum'],
        <int>[legacyFullBackupFormatVersion, fullBackupFormatVersion],
      );
      expect((storeSchema['properties'] as Map)['schemaVersion']['enum'], <int>[
        CountdownStoreCodec.legacySchemaVersion,
        CountdownStoreCodec.currentSchemaVersion,
      ]);
    });

    test('valid schema v2 fixture decodes and digest round-trips', () {
      final fixture = _readJson(
        'shared_contracts/fixtures/valid/countdown-store-v2.json',
      );
      final source = jsonEncode(fixture);
      final decoded = CountdownStoreCodec.decode(source);
      expect(decoded.schemaVersion, 2);
      expect(decoded.integrityVerified, isTrue);
      expect(decoded.events, hasLength(2));
      expect(decoded.events.first.title, '新年倒计时');
      expect(decoded.events.first.repeatRule, RepeatRule.yearly);
      expect(decoded.events.first.milestones.single.label, '排练');
      expect(decoded.events[1].allDay, isFalse);
      expect(decoded.events[1].targetAt, DateTime(2027, 3, 15, 14, 30));

      final reencoded = CountdownStoreCodec.encode(decoded.events);
      final roundTrip = CountdownStoreCodec.decode(reencoded);
      expect(roundTrip.integrityVerified, isTrue);
      expect(
        CountdownStoreCodec.digestFor(
          decoded.events.map((event) => event.toJson()).toList(),
        ),
        fixture['integrity']['digest'],
      );
      expect(roundTrip.events.first.id, decoded.events.first.id);
    });

    test('valid legacy schema v1 fixture still imports and upgrades', () {
      final fixture = _readJson(
        'shared_contracts/fixtures/valid/countdown-store-v1.json',
      );
      final decoded = CountdownStoreCodec.decode(jsonEncode(fixture));
      expect(decoded.schemaVersion, 1);
      expect(decoded.integrityVerified, isFalse);
      expect(decoded.events.single.title, '旧版记录');

      final upgraded = CountdownStoreCodec.decode(
        CountdownStoreCodec.encode(decoded.events),
      );
      expect(upgraded.schemaVersion, 2);
      expect(upgraded.integrityVerified, isTrue);
      expect(upgraded.events.single.id, 'legacy-1');
    });

    test('invalid fixture digests and legacy integrity are rejected', () {
      final badDigest = _readJson(
        'shared_contracts/fixtures/invalid/store-bad-digest.json',
      );
      expect(
        () => CountdownStoreCodec.decode(jsonEncode(badDigest)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            CountdownStoreCodec.integrityFailedMessage,
          ),
        ),
      );

      final legacyWithIntegrity = _readJson(
        'shared_contracts/fixtures/invalid/store-v1-with-integrity.json',
      );
      expect(
        () => CountdownStoreCodec.decode(jsonEncode(legacyWithIntegrity)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            CountdownStoreCodec.legacyIntegrityNotAllowedMessage,
          ),
        ),
      );

      final badRepeat = _readJson(
        'shared_contracts/fixtures/invalid/event-bad-repeat.json',
      );
      expect(
        () => CountdownEvent.fromJson(badRepeat),
        throwsA(isA<FormatException>()),
      );
    });

    test('date-time import rules keep timed instants and all-day dates', () {
      final timed = _readJson(
        'shared_contracts/fixtures/valid/countdown-event-timed-offset.json',
      );
      final importedTimed = CountdownEvent.fromImportedJson(timed);
      expect(
        importedTimed.targetAt,
        DateTime.parse(timed['targetAt'] as String).toLocal(),
      );
      expect(importedTimed.createdAt.isUtc, isFalse);

      final allDay = _readJson(
        'shared_contracts/fixtures/valid/countdown-event-allday-utc.json',
      );
      final importedAllDay = CountdownEvent.fromImportedJson(allDay);
      expect(importedAllDay.allDay, isTrue);
      expect(importedAllDay.targetAt.year, 2027);
      expect(importedAllDay.targetAt.month, 1);
      expect(importedAllDay.targetAt.day, 1);
      expect(importedAllDay.targetAt.hour, 0);
      expect(importedAllDay.targetAt.minute, 0);
      expect(importedAllDay.targetAt.isUtc, isFalse);
    });

    test('backup manifest fixture matches the v2 required structure', () {
      final manifest = _readJson(
        'shared_contracts/fixtures/valid/full-backup-manifest.json',
      );
      expect(manifest['format'], fullBackupFormat);
      expect(manifest['formatVersion'], fullBackupFormatVersion);
      final dataFiles = (manifest['dataFiles'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final paths = dataFiles.map((entry) => entry['path']).toSet();
      expect(paths, <String>{
        'countdowns.json',
        fullBackupPetFileName,
        fullBackupSettingsFileName,
      });
      for (final entry in dataFiles) {
        expect(entry['required'], isTrue);
        expect(
          RegExp(r'^[0-9a-f]{64}$').hasMatch(entry['sha256'] as String),
          isTrue,
        );
      }
      final resourceFiles = (manifest['resourceFiles'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      expect(
        resourceFiles.where((entry) => entry['role'] == 'cover').length,
        manifest['coverCount'],
      );
      expect(
        resourceFiles.where((entry) => entry['role'] == 'audio').length,
        manifest['audioCount'],
      );
      final references = (manifest['references'] as List<dynamic>)
          .cast<Map<String, dynamic>>();
      final allowedTypes =
          (contract['backup']['referenceTypes'] as List<dynamic>)
              .cast<String>();
      expect(references, isNotEmpty);
      expect(
        references
            .map((reference) => reference['type'])
            .toSet()
            .difference(allowedTypes.toSet()),
        isEmpty,
      );
    });
  });
}
