import 'dart:io';

import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('persists and reloads the pet companion', () async {
    final root = await Directory.systemTemp.createTemp('countdown-pet-test-');
    addTearDown(() async {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });
    final repository = JsonFilePetRepository(
      directoryProvider: () async => root,
    );
    final companion = PetCompanion.starter(DateTime(2026, 8, 21))
        .caredFor(PetAction.feed, DateTime(2026, 8, 21, 9));

    expect(await repository.load(), isNull);
    await repository.save(companion);

    final restored = await JsonFilePetRepository(
      directoryProvider: () async => root,
    ).load();
    expect(restored, isNotNull);
    expect(restored!.name, companion.name);
    expect(restored.level, companion.level);
    expect(restored.energy, companion.energy);
    expect(restored.lastAction, PetAction.feed);
  });
}
