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
    'failed temporary write cleans the leftover and keeps the previous pet',
    () async {
      final repository = newRepository();
      final previous = PetCompanion.starter(DateTime(2026, 8, 21))
          .copyWith(name: '旧宠物', coins: 80);
      final latest = previous.copyWith(name: '未提交宠物', coins: 999);
      await repository.save(previous);
      await Link(temporaryFile().path).create('/dev/full');

      await expectLater(
        repository.save(latest),
        throwsA(isA<FileSystemException>()),
      );

      expect(await temporaryFile().exists(), isFalse);
      final recovered = await repository.load();
      expect(recovered!.name, '旧宠物');
      expect(recovered.coins, 80);
    },
    skip: !Platform.isLinux || !File('/dev/full').existsSync(),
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

    await primaryFile().writeAsString('{broken json', flush: true);

    final recovered = await newRepository().load();
    expect(recovered, isNotNull);
    expect(recovered!.name, '第一版');
    expect(recovered.coins, 120);

    final third = first.copyWith(name: '恢复后的第三版', coins: 360);
    await repository.save(third);
    final reloaded = await newRepository().load();
    expect(reloaded!.name, '恢复后的第三版');
    expect(reloaded.coins, 360);
  });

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
