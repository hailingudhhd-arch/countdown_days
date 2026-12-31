import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/countdown_store_codec.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('countdown-storage-p0-2-');
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  File primaryFile() => File(
    '${root.path}${Platform.pathSeparator}countdown_days'
    '${Platform.pathSeparator}countdowns.v1.json',
  );

  JsonFileCountdownRepository newRepository({
    Future<void> Function(File temporary)? afterTemporaryWritten,
    Future<void> Function(File primary)? afterPrimaryReplaced,
  }) {
    return JsonFileCountdownRepository(
      directoryProvider: () async => root,
      afterTemporaryWritten: afterTemporaryWritten,
      afterPrimaryReplaced: afterPrimaryReplaced,
    );
  }

  String envelopeWithEvents(
    List<Object?> rawEvents, {
    Map<String, Object?>? envelopeExtras,
    Map<String, Object?>? integrityExtras,
  }) {
    final integrity = <String, Object?>{
      'algorithm': CountdownStoreCodec.checksumAlgorithm,
      'digest': CountdownStoreCodec.digestFor(rawEvents),
      ...?integrityExtras,
    };
    return jsonEncode(<String, Object?>{
      'schemaVersion': 2,
      'integrity': integrity,
      'events': rawEvents,
      ...?envelopeExtras,
    });
  }

  test(
    'codec rejects unknown store, integrity, event and milestone fields',
    () {
      final eventJson = event('a', '事件').toJson();

      expect(
        () => CountdownStoreCodec.decode(
          envelopeWithEvents(
            <Object?>[eventJson],
            envelopeExtras: <String, Object?>{'futureTopLevel': true},
          ),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'Countdown store contains unknown field: futureTopLevel',
          ),
        ),
      );

      expect(
        () => CountdownStoreCodec.decode(
          envelopeWithEvents(
            <Object?>[eventJson],
            integrityExtras: <String, Object?>{'futureIntegrity': 1},
          ),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'Countdown store integrity contains unknown field: futureIntegrity',
          ),
        ),
      );

      final eventWithExtra = <String, Object?>{
        ...eventJson,
        'futureEventField': 'x',
      };
      expect(
        () => CountdownStoreCodec.decode(
          envelopeWithEvents(<Object?>[eventWithExtra]),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'Countdown event contains unknown field: futureEventField',
          ),
        ),
      );

      final eventWithMilestoneExtra = <String, Object?>{
        ...eventJson,
        'milestones': <Object?>[
          <String, Object?>{
            'label': '节点',
            'targetAt': '2027-01-01T00:00:00.000',
            'futureMilestoneField': true,
          },
        ],
      };
      expect(
        () => CountdownStoreCodec.decode(
          envelopeWithEvents(<Object?>[eventWithMilestoneExtra]),
        ),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'Countdown milestone contains unknown field: futureMilestoneField',
          ),
        ),
      );

      // A legacy v1 file is subject to the same strict event contract.
      final legacy = jsonEncode(<String, Object?>{
        'schemaVersion': 1,
        'events': <Object?>[eventWithExtra],
      });
      expect(
        () => CountdownStoreCodec.decode(legacy),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            'Countdown event contains unknown field: futureEventField',
          ),
        ),
      );
    },
  );

  test('import preview reports unknown fields instead of dropping them', () {
    final eventJson = event('a', '事件').toJson();
    final topLevel = CountdownExchange.inspect(
      envelopeWithEvents(
        <Object?>[eventJson],
        envelopeExtras: <String, Object?>{'futureTopLevel': true},
      ),
      existing: const <CountdownEvent>[],
    );
    expect(topLevel.events, isEmpty);
    expect(topLevel.errors, hasLength(1));
    expect(topLevel.errors.single.message, contains('未知字段：futureTopLevel'));

    final unknownEvent = CountdownExchange.inspect(
      envelopeWithEvents(<Object?>[
        <String, Object?>{...eventJson, 'futureEventField': 'x'},
      ]),
      existing: const <CountdownEvent>[],
    );
    expect(unknownEvent.events, isEmpty);
    expect(unknownEvent.errors, hasLength(1));
    expect(
      unknownEvent.errors.single.message,
      contains('未知字段：futureEventField'),
    );
  });

  test(
    'future-schema primary fails closed and is never overwritten by save',
    () async {
      final repository = newRepository();
      final first = <CountdownEvent>[event('first', '第一版')];
      final second = <CountdownEvent>[event('second', '第二版')];
      final third = <CountdownEvent>[event('third', '第三版')];
      await repository.save(first);
      await repository.save(second);

      final primary = primaryFile();
      final backup = File('${primary.path}.bak');
      final futurePayload = jsonEncode(<String, Object?>{
        'schemaVersion': 99,
        'events': <Object?>[event('future', '未来版本').toJson()],
      });
      await primary.writeAsString(futurePayload, flush: true);
      final backupBefore = await backup.readAsString();

      await expectLater(
        repository.load(),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('Unsupported countdown schema version: 99'),
          ),
        ),
      );
      expect(await primary.readAsString(), futurePayload);
      expect(await backup.readAsString(), backupBefore);

      await expectLater(repository.save(third), throwsFormatException);
      expect(await primary.readAsString(), futurePayload);
      expect(await backup.readAsString(), backupBefore);
      expect(await File('${primary.path}.corrupt').exists(), isFalse);
      expect(await File('${primary.path}.tmp').exists(), isFalse);
    },
  );

  test(
    'future-schema backup or temporary file blocks save and stays intact',
    () async {
      final repository = newRepository();
      final first = <CountdownEvent>[event('first', '第一版')];
      final second = <CountdownEvent>[event('second', '第二版')];
      final third = <CountdownEvent>[event('third', '第三版')];
      await repository.save(first);
      await repository.save(second);
      final primary = primaryFile();
      final backup = File('${primary.path}.bak');
      final futurePayload = jsonEncode(<String, Object?>{
        'schemaVersion': 99,
        'events': <Object?>[],
      });

      final primaryBefore = await primary.readAsString();
      await backup.writeAsString(futurePayload, flush: true);
      expect((await repository.load())!.single.id, 'second');

      await expectLater(repository.save(third), throwsFormatException);
      expect(await primary.readAsString(), primaryBefore);
      expect(await backup.readAsString(), futurePayload);
      expect(await File('${primary.path}.corrupt').exists(), isFalse);
      expect(await File('${primary.path}.tmp').exists(), isFalse);

      await backup.delete();
      await repository.save(second);
      final temporary = File('${primary.path}.tmp');
      await temporary.writeAsString(futurePayload, flush: true);
      final backupAfter = await File('${primary.path}.bak').readAsString();

      await expectLater(repository.save(third), throwsFormatException);
      expect(await primary.readAsString(), primaryBefore);
      expect(await File('${primary.path}.bak').readAsString(), backupAfter);
      expect(await temporary.readAsString(), futurePayload);
      expect((await repository.load())!.single.id, 'second');
    },
  );

  test(
    'future-schema primary is not replaced by a valid pending temporary file',
    () async {
      final repository = newRepository();
      final first = <CountdownEvent>[event('first', '第一版')];
      final second = <CountdownEvent>[event('second', '第二版')];
      final pending = <CountdownEvent>[event('pending', '待提升')];
      await repository.save(first);
      await repository.save(second);
      final primary = primaryFile();
      final backup = File('${primary.path}.bak');
      final temporary = File('${primary.path}.tmp');
      final futurePayload = jsonEncode(<String, Object?>{
        'schemaVersion': 99,
        'events': <Object?>[],
      });
      await primary.writeAsString(futurePayload, flush: true);
      final backupBefore = await backup.readAsString();
      final temporaryPayload = CountdownStoreCodec.encode(pending);
      await temporary.writeAsString(temporaryPayload, flush: true);

      await expectLater(repository.load(), throwsFormatException);
      expect(await primary.readAsString(), futurePayload);
      expect(await backup.readAsString(), backupBefore);
      expect(await temporary.readAsString(), temporaryPayload);
      expect(await File('${primary.path}.corrupt').exists(), isFalse);

      await expectLater(
        repository.save(<CountdownEvent>[event('third', '第三版')]),
        throwsFormatException,
      );
      expect(await primary.readAsString(), futurePayload);
      expect(await backup.readAsString(), backupBefore);
      expect(await temporary.readAsString(), temporaryPayload);
    },
  );

  test(
    'temporary read-back failure keeps primary and backup untouched',
    () async {
      final setup = newRepository();
      final first = <CountdownEvent>[event('first', '第一版')];
      final second = <CountdownEvent>[event('second', '第二版')];
      final third = <CountdownEvent>[event('third', '第三版')];
      await setup.save(first);
      await setup.save(second);
      final primary = primaryFile();
      final backup = File('${primary.path}.bak');
      final primaryBefore = await primary.readAsString();
      final backupBefore = await backup.readAsString();

      final hooked = newRepository(
        afterTemporaryWritten: (temporary) async {
          await temporary.writeAsString('{corrupted temp', flush: true);
        },
      );
      await expectLater(
        hooked.save(third),
        throwsA(
          isA<FileSystemException>().having(
            (error) => error.message,
            'message',
            'Countdown store temporary write verification failed.',
          ),
        ),
      );

      expect(await primary.readAsString(), primaryBefore);
      expect(await backup.readAsString(), backupBefore);
      expect(await File('${primary.path}.tmp').exists(), isFalse);
      expect(await File('${primary.path}.corrupt').exists(), isFalse);
      expect((await setup.load())!.single.id, 'second');
    },
  );

  test('persisted read-back failure archives corrupt bytes and restores previous version', () async {
    final setup = newRepository();
    final first = <CountdownEvent>[event('first', '第一版')];
    final second = <CountdownEvent>[event('second', '第二版')];
    final third = <CountdownEvent>[event('third', '第三版')];
    await setup.save(first);
    await setup.save(second);
    final primary = primaryFile();
    final backup = File('${primary.path}.bak');
    const corrupted = '{corrupted after replace';
    var injected = false;
    final hooked = newRepository(
      afterPrimaryReplaced: (replaced) async {
        if (!injected) {
          injected = true;
          await replaced.writeAsString(corrupted, flush: true);
        }
      },
    );

    await expectLater(
      hooked.save(third),
      throwsA(
        isA<FileSystemException>().having(
          (error) => error.message,
          'message',
          'Countdown store persisted write verification failed.',
        ),
      ),
    );

    final recovered = await setup.load();
    expect(recovered!.single.id, 'second');
    final backupPayload = await backup.readAsString();
    expect(
      CountdownStoreCodec.decode(backupPayload).events.single.id,
      'second',
    );
    expect(await File('${primary.path}.corrupt').readAsString(), corrupted);
    expect(await File('${primary.path}.tmp').exists(), isFalse);
  });
}

CountdownEvent event(String id, String title) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime(2027, 1, 1),
    createdAt: DateTime(2026, 1, 1),
  );
}
