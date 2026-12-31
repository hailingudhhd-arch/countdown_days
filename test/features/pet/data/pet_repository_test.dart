import 'dart:convert';
import 'dart:io';

import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('countdown-pet-test-');
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  JsonFilePetRepository newRepository() {
    return JsonFilePetRepository(directoryProvider: () async => root);
  }

  File primaryFile() => File(
    '${root.path}${Platform.pathSeparator}countdown_days'
    '${Platform.pathSeparator}pet-companion.v1.json',
  );

  File backupFile() => File('${primaryFile().path}.bak');

  File temporaryFile() => File('${primaryFile().path}.tmp');

  test('persists and reloads the pet companion', () async {
    final repository = newRepository();
    final companion = PetCompanion.starter(DateTime(2026, 8, 21))
        .caredFor(PetAction.feed, DateTime(2026, 8, 21, 9));

    expect(await repository.load(), isNull);
    await repository.save(companion);

    final restored = await newRepository().load();
    expect(restored, isNotNull);
    expect(restored!.name, companion.name);
    expect(restored.level, companion.level);
    expect(restored.energy, companion.energy);
    expect(restored.lastAction, PetAction.feed);
    expect(await temporaryFile().exists(), isFalse);
  });

  test(
    'blocked temporary path keeps the previous pet and the directory',
    () async {
      final repository = newRepository();
      final previous = PetCompanion.starter(DateTime(2026, 8, 21))
          .copyWith(name: '旧宠物', coins: 80);
      final latest = previous.copyWith(name: '未提交宠物', coins: 999);
      await repository.save(previous);
      final blocker = Directory(temporaryFile().path);
      await blocker.create();

      await expectLater(
        repository.save(latest),
        throwsA(isA<FileSystemException>()),
      );

      expect(await blocker.exists(), isTrue);
      final recovered = await repository.load();
      expect(recovered!.name, '旧宠物');
      expect(recovered.coins, 80);
    },
  );

  test('keeps a backup and recovers it when primary json is corrupt', () async {
    final repository = newRepository();
    final first = PetCompanion.starter(DateTime(2026, 8, 21))
        .copyWith(name: '第一版', coins: 120);
    final second = first.copyWith(name: '第二版', coins: 240);

    await repository.save(first);
    await repository.save(second);
    expect(await backupFile().exists(), isTrue);
    expect(jsonDecode(await backupFile().readAsString())['name'], '第一版');

    const corruptPayload = '{broken json';
    await primaryFile().writeAsString(corruptPayload, flush: true);

    final recovered = await newRepository().load();
    expect(recovered, isNotNull);
    expect(recovered!.name, '第一版');
    expect(recovered.coins, 120);
    expect(
      await primaryFile().readAsString(),
      corruptPayload,
      reason: 'loading recovery must not erase the damaged original bytes',
    );

    final third = first.copyWith(name: '恢复后的第三版', coins: 360);
    await repository.save(third);
    final reloaded = await newRepository().load();
    expect(reloaded!.name, '恢复后的第三版');
    expect(reloaded.coins, 360);
    expect(
      await File('${primaryFile().path}.corrupt').readAsString(),
      corruptPayload,
      reason: 'saving recovered data must archive the damaged original',
    );
    expect(jsonDecode(await backupFile().readAsString())['name'], '第一版');
  });

  test(
    'preserves corrupt backup and promotes valid temporary on crash recovery',
    () async {
      final repository = newRepository();
      final saved = PetCompanion.starter(DateTime(2026, 8, 21))
          .copyWith(name: '落盘宠物', coins: 80);
      final pending = saved.copyWith(name: '临时宠物', coins: 240);
      await repository.save(saved);
      final primary = primaryFile();
      const corruptPayload = '{broken primary';
      await primary.writeAsString(corruptPayload, flush: true);
      await temporaryFile().writeAsString(jsonEncode(pending.toJson()));

      final recovered = await repository.load();

      expect(recovered, isNotNull);
      expect(recovered!.name, '临时宠物');
      expect(recovered.coins, 240);
      expect(
        await File('${primary.path}.corrupt').readAsString(),
        corruptPayload,
      );

      const corruptBackup = '{broken backup';
      await backupFile().writeAsString(corruptBackup, flush: true);
      final next = pending.copyWith(name: '下一版本', coins: 300);
      await repository.save(next);

      expect(
        await File('${backupFile().path}.corrupt').readAsString(),
        corruptBackup,
      );
      final reloaded = await newRepository().load();
      expect(reloaded!.name, '下一版本');
      expect(reloaded.coins, 300);
    },
  );

  test(
    'failed temporary write keeps the valid pet primary and backup intact',
    () async {
      final repository = newRepository();
      final first = PetCompanion.starter(DateTime(2026, 8, 21))
          .copyWith(name: '备份宠物', coins: 120);
      final second = first.copyWith(name: '当前宠物', coins: 240);
      final pending = first.copyWith(name: '未提交宠物', coins: 999);
      await repository.save(first);
      await repository.save(second);
      final primaryBefore = await primaryFile().readAsString();
      final backupBefore = await backupFile().readAsString();
      final blocker = Directory(temporaryFile().path);
      await blocker.create();

      await expectLater(
        repository.save(pending),
        throwsA(isA<FileSystemException>()),
      );

      expect(await primaryFile().readAsString(), primaryBefore);
      expect(await backupFile().readAsString(), backupBefore);
      expect(await blocker.exists(), isTrue);
      final loaded = await newRepository().load();
      expect(loaded!.name, '当前宠物');
      expect(loaded.coins, 240);
    },
  );

  test('recovers a valid temporary file after an abrupt exit', () async {
    final repository = newRepository();
    final primary = PetCompanion.starter(DateTime(2026, 8, 21))
        .copyWith(name: '落盘版本', coins: 50);
    final pending = primary.copyWith(name: '崩溃前临时版本', coins: 321);
    await repository.save(primary);
    await primaryFile().parent.create(recursive: true);
    await temporaryFile().writeAsString(jsonEncode(pending.toJson()));

    final recovered = await newRepository().load();

    expect(recovered, isNotNull);
    expect(recovered!.name, '崩溃前临时版本');
    expect(recovered.coins, 321);
    expect(await temporaryFile().exists(), isFalse);
    expect(await primaryFile().exists(), isTrue);
    expect(jsonDecode(await backupFile().readAsString())['name'], '落盘版本');
  });

  test('accepts legacy versions and rejects unknown schema versions', () async {
    final repository = newRepository();
    final companion = PetCompanion.starter(DateTime(2026, 8, 21));
    await primaryFile().parent.create(recursive: true);

    final schemaV1 = companion.toJson()..['schemaVersion'] = 1;
    await primaryFile().writeAsString(jsonEncode(schemaV1));
    expect((await repository.load())!.name, companion.name);

    final legacyWithoutVersion = companion.toJson()..remove('schemaVersion');
    await primaryFile().writeAsString(jsonEncode(legacyWithoutVersion));
    expect((await repository.load())!.name, companion.name);

    final futureVersion = companion.toJson()..['schemaVersion'] = 99;
    await primaryFile().writeAsString(jsonEncode(futureVersion));
    await expectLater(repository.load(), throwsA(isA<FormatException>()));
  });

  test(
    'future pet schema fails closed and is not overwritten by save',
    () async {
      final repository = newRepository();
      final first = PetCompanion.starter(DateTime(2026, 8, 21))
          .copyWith(name: '第一版', coins: 10);
      final second = first.copyWith(name: '第二版', coins: 20);
      final third = first.copyWith(name: '第三版', coins: 30);
      await repository.save(first);
      await repository.save(second);
      final primary = primaryFile();
      final backup = backupFile();
      final futurePayload = jsonEncode(<String, Object?>{
        ...second.toJson(),
        'schemaVersion': 99,
        'futurePetField': true,
      });
      await primary.writeAsString(futurePayload, flush: true);
      final backupBefore = await backup.readAsString();

      await expectLater(
        repository.load(),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('Unsupported pet companion schema version: 99'),
          ),
        ),
      );
      expect(await primary.readAsString(), futurePayload);
      expect(await backup.readAsString(), backupBefore);

      await expectLater(repository.save(third), throwsFormatException);
      expect(await primary.readAsString(), futurePayload);
      expect(await backup.readAsString(), backupBefore);
      expect(await File('${primary.path}.corrupt').exists(), isFalse);
      expect(await temporaryFile().exists(), isFalse);
    },
  );

  test('future pet schema in backup or temporary blocks save intact', () async {
    final repository = newRepository();
    final first = PetCompanion.starter(DateTime(2026, 8, 21))
        .copyWith(name: '第一版', coins: 10);
    final second = first.copyWith(name: '第二版', coins: 20);
    final third = first.copyWith(name: '第三版', coins: 30);
    await repository.save(first);
    await repository.save(second);
    final primary = primaryFile();
    final backup = backupFile();
    final futurePayload = jsonEncode(<String, Object?>{
      ...second.toJson(),
      'schemaVersion': 99,
    });
    final primaryBefore = await primary.readAsString();

    await backup.writeAsString(futurePayload, flush: true);
    expect((await repository.load())!.name, '第二版');
    await expectLater(repository.save(third), throwsFormatException);
    expect(await primary.readAsString(), primaryBefore);
    expect(await backup.readAsString(), futurePayload);

    await backup.delete();
    await repository.save(second);
    final backupAfter = await backup.readAsString();
    await temporaryFile().writeAsString(futurePayload, flush: true);
    await expectLater(repository.save(third), throwsFormatException);
    expect(await primary.readAsString(), primaryBefore);
    expect(await backup.readAsString(), backupAfter);
    expect(await temporaryFile().readAsString(), futurePayload);
    expect((await repository.load())!.name, '第二版');
  });

  test(
    'serializes concurrent loads and saves without corrupting state',
    () async {
      final repository = newRepository();
      final companion = PetCompanion.starter(DateTime(2026, 8, 21))
          .copyWith(coins: 10);

      final results = await Future.wait<Object?>([
        for (var index = 0; index < 5; index++) ...[
          repository.save(companion.copyWith(coins: index * 10)),
          repository.load(),
        ],
      ]);
      expect(results.whereType<PetCompanion>(), isNotEmpty);
      final restored = await newRepository().load();
      expect(restored, isNotNull);
      expect(restored!.coins, 40);
      expect(await temporaryFile().exists(), isFalse);
    },
  );
}
