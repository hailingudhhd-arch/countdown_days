import 'dart:io';

import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('saves, reloads, and clamps liquid glass transparency', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-glass-settings-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = JsonFileGlassSettingsStore(
      directoryProvider: () async => temporaryDirectory,
    );

    expect(await store.loadTransparency(), isNull);
    expect(await store.loadLensShaderEnabled(), isTrue);
    expect(await store.loadHighPerformanceGpuEnabled(), isFalse);
    expect(await store.loadLensIntensity(), 1);
    expect(await store.loadVisualTheme(), GlassVisualTheme.aurora);
    expect(await store.loadCardToneMode(), CardToneMode.vivid);
    expect(await store.loadCardDensity(), GlassCardDensity.comfortable);
    expect(await store.loadButtonBounceEnabled(), isTrue);
    expect(await store.loadBackgroundPresetId(), isNull);

    await store.saveTransparency(0.4375);
    expect(await store.loadTransparency(), closeTo(0.4375, 0.0001));

    await store.saveTransparency(2);
    expect(await store.loadTransparency(), 1);

    await store.saveTransparency(-1);
    expect(await store.loadTransparency(), 0);

    await store.saveBackgroundPath(r'C:\photos\lake.png');
    await store.saveMusicVisualizerEnabled(false);
    await store.saveLensShaderEnabled(false);
    await store.saveHighPerformanceGpuEnabled(true);
    await store.saveLensIntensity(0.42);
    await store.saveVisualTheme(GlassVisualTheme.ocean);
    await store.saveCardToneMode(CardToneMode.clear);
    await store.saveCardDensity(GlassCardDensity.compact);
    await store.saveButtonBounceEnabled(false);
    await store.saveBackgroundPresetId('aurora_waves');
    expect(await store.loadBackgroundPath(), r'C:\photos\lake.png');
    expect(await store.loadMusicVisualizerEnabled(), isFalse);
    expect(await store.loadLensShaderEnabled(), isFalse);
    expect(await store.loadHighPerformanceGpuEnabled(), isTrue);
    expect(await store.loadLensIntensity(), closeTo(0.42, 0.0001));
    expect(await store.loadVisualTheme(), GlassVisualTheme.ocean);
    expect(await store.loadCardToneMode(), CardToneMode.clear);
    expect(await store.loadCardDensity(), GlassCardDensity.compact);
    expect(await store.loadButtonBounceEnabled(), isFalse);
    expect(await store.loadBackgroundPresetId(), 'aurora_waves');
    // Saving one preference must retain the other settings in the same
    // small preferences document.
    expect(await store.loadTransparency(), 0);

    await store.saveBackgroundPath(null);
    expect(await store.loadBackgroundPath(), isNull);
    expect(await store.loadBackgroundPresetId(), 'aurora_waves');
    await store.saveBackgroundPresetId('  ');
    expect(await store.loadBackgroundPresetId(), isNull);
    expect(await store.loadLensShaderEnabled(), isFalse);
    expect(await store.loadHighPerformanceGpuEnabled(), isTrue);
    expect(await store.loadLensIntensity(), closeTo(0.42, 0.0001));
    expect(await store.loadVisualTheme(), GlassVisualTheme.ocean);
    expect(await store.loadCardToneMode(), CardToneMode.clear);
    expect(await store.loadCardDensity(), GlassCardDensity.compact);
    expect(await store.loadButtonBounceEnabled(), isFalse);
  });

  test(
    'memory settings default lens shader on and persist overrides',
    () async {
      final store = MemoryGlassSettingsStore();

      expect(await store.loadLensShaderEnabled(), isTrue);
      expect(await store.loadHighPerformanceGpuEnabled(), isFalse);
      expect(await store.loadLensIntensity(), 1);
      expect(await store.loadVisualTheme(), GlassVisualTheme.aurora);
      expect(await store.loadCardToneMode(), CardToneMode.vivid);
      expect(await store.loadCardDensity(), GlassCardDensity.comfortable);
      expect(await store.loadButtonBounceEnabled(), isTrue);
      expect(await store.loadBackgroundPresetId(), isNull);

      await store.saveLensShaderEnabled(false);
      await store.saveHighPerformanceGpuEnabled(true);
      await store.saveLensIntensity(0.28);
      await store.saveVisualTheme(GlassVisualTheme.sunset);
      await store.saveCardToneMode(CardToneMode.clear);
      await store.saveCardDensity(GlassCardDensity.compact);
      await store.saveButtonBounceEnabled(false);
      await store.saveBackgroundPresetId('glacier_lake');
      expect(await store.loadLensShaderEnabled(), isFalse);
      expect(await store.loadHighPerformanceGpuEnabled(), isTrue);
      expect(await store.loadLensIntensity(), closeTo(0.28, 0.0001));
      expect(await store.loadVisualTheme(), GlassVisualTheme.sunset);
      expect(await store.loadCardToneMode(), CardToneMode.clear);
      expect(await store.loadCardDensity(), GlassCardDensity.compact);
      expect(await store.loadButtonBounceEnabled(), isFalse);
      expect(await store.loadBackgroundPresetId(), 'glacier_lake');

      final initiallyDisabled = MemoryGlassSettingsStore(
        initialLensShaderEnabled: false,
        initialHighPerformanceGpuEnabled: true,
        initialVisualTheme: GlassVisualTheme.mint,
        initialCardToneMode: CardToneMode.clear,
        initialCardDensity: GlassCardDensity.compact,
        initialButtonBounceEnabled: false,
        initialBackgroundPresetId: 'cloud_tower',
      );
      expect(await initiallyDisabled.loadLensShaderEnabled(), isFalse);
      expect(await initiallyDisabled.loadHighPerformanceGpuEnabled(), isTrue);
      expect(await initiallyDisabled.loadVisualTheme(), GlassVisualTheme.mint);
      expect(await initiallyDisabled.loadCardToneMode(), CardToneMode.clear);
      expect(
        await initiallyDisabled.loadCardDensity(),
        GlassCardDensity.compact,
      );
      expect(await initiallyDisabled.loadButtonBounceEnabled(), isFalse);
      expect(await initiallyDisabled.loadBackgroundPresetId(), 'cloud_tower');
      await initiallyDisabled.saveLensIntensity(2);
      expect(await initiallyDisabled.loadLensIntensity(), 1);
    },
  );

  test('recovers glass settings from backup and keeps previous value on write failure', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-glass-recovery-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final store = JsonFileGlassSettingsStore(
      directoryProvider: () async => temporaryDirectory,
    );
    final settingsFile = File(
      '${temporaryDirectory.path}${Platform.pathSeparator}countdown_days'
      '${Platform.pathSeparator}glass-settings.v1.json',
    );

    await store.saveTransparency(0.4);
    await store.saveTransparency(0.8);
    await settingsFile.writeAsString('{broken-json');

    final reloaded = JsonFileGlassSettingsStore(
      directoryProvider: () async => temporaryDirectory,
    );
    expect(await reloaded.loadTransparency(), closeTo(0.4, 0.0001));

    // A corrupt primary is preserved separately while saving, and the valid
    // backup is not overwritten with corrupt bytes.
    await reloaded.saveTransparency(0.9);
    expect(await reloaded.loadTransparency(), closeTo(0.9, 0.0001));
    expect(await File('${settingsFile.path}.corrupt').exists(), isTrue);
    expect(
      await File('${settingsFile.path}.bak').readAsString(),
      contains('0.4'),
    );

    // Force the temporary write to fail; the committed primary must survive.
    await Directory('${settingsFile.path}.tmp').create();
    await expectLater(
      () => reloaded.saveTransparency(0.1),
      throwsA(isA<FileSystemException>()),
    );
    final afterFailure = JsonFileGlassSettingsStore(
      directoryProvider: () async => temporaryDirectory,
    );
    expect(await afterFailure.loadTransparency(), closeTo(0.9, 0.0001));
  });

  test('legacy settings without a renderer choice migrate to low-memory default', () async {
    final temporaryDirectory = await Directory.systemTemp.createTemp(
      'countdown-glass-legacy-settings-',
    );
    addTearDown(() async {
      if (await temporaryDirectory.exists()) {
        await temporaryDirectory.delete(recursive: true);
      }
    });
    final settingsDirectory = Directory(
      '${temporaryDirectory.path}${Platform.pathSeparator}countdown_days',
    );
    await settingsDirectory.create(recursive: true);
    await File(
      '${settingsDirectory.path}${Platform.pathSeparator}glass-settings.v1.json',
    ).writeAsString('{"schemaVersion":2,"lensShaderEnabled":true}');

    final store = JsonFileGlassSettingsStore(
      directoryProvider: () async => temporaryDirectory,
    );
    expect(await store.loadHighPerformanceGpuEnabled(), isFalse);

    // An explicit opt-out remains authoritative across subsequent loads.
    await store.saveHighPerformanceGpuEnabled(false);
    expect(await store.loadHighPerformanceGpuEnabled(), isFalse);
  });
}
