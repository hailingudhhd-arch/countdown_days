import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/background_catalog.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('bundled background catalog is complete and licensed', () async {
    expect(countdownBackgroundPresets.length, greaterThanOrEqualTo(12));
    final ids = <String>{};
    final assets = <String>{};
    for (final preset in countdownBackgroundPresets) {
      expect(ids.add(preset.id), isTrue, reason: 'duplicate id ${preset.id}');
      expect(assets.add(preset.assetPath), isTrue);
      expect(
        File(preset.assetPath).existsSync(),
        isTrue,
        reason: '${preset.assetPath} is missing',
      );
      expect(preset.repositoryUrl, startsWith('https://github.com/'));
      expect(<String>['MIT', 'CC0'], contains(preset.license));
      expect(preset.label.trim(), isNotEmpty);
      expect(preset.originalPath.trim(), isNotEmpty);
      final data = await rootBundle.load(preset.assetPath);
      expect(data.lengthInBytes, greaterThan(10 * 1024));
    }
    expect(countdownBackgroundPresetById('aurora_waves')?.label, '极光波谷');
    expect(countdownBackgroundPresetById('not-a-preset'), isNull);
    expect(countdownBackgroundPresetById(null), isNull);
    expect(File('assets/licenses/BACKGROUNDS-NOTICES.md').existsSync(), isTrue);
    final bundledFiles = Directory('assets/images/backgrounds')
        .listSync()
        .whereType<File>()
        .map((file) => file.path.replaceAll('\\', '/'))
        .toSet();
    expect(bundledFiles, assets);
  });

  testWidgets(
    'switches presets, restores default, and keeps custom upload working',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final settingsStore = MemoryGlassSettingsStore();
      final backgroundStore = MemoryAppBackgroundStore();

      await tester.pumpWidget(
        App(
          now: DateTime(2026, 12, 26),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: settingsStore,
          backgroundStore: backgroundStore,
          coverPicker: () async => CoverImageSelection(
            bytes: Uint8List.fromList(<int>[137, 80, 78, 71]),
            extension: 'png',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();

      final preset = find.byKey(
        const ValueKey('background-preset-aurora_waves'),
      );
      await tester.ensureVisible(preset);
      await tester.pumpAndSettle();
      await tester.tap(preset);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPresetId(), 'aurora_waves');
      expect(await settingsStore.loadBackgroundPath(), isNull);
      expect(find.text('当前为「极光波谷」· D3Ext · MIT'), findsOneWidget);

      final picker = find.byKey(const ValueKey('custom-background-picker'));
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPath(), isNotNull);
      expect(await settingsStore.loadBackgroundPresetId(), isNull);
      expect(backgroundStore.images, isNotEmpty);

      await tester.ensureVisible(preset);
      await tester.pumpAndSettle();
      await tester.tap(preset);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPath(), isNull);
      expect(await settingsStore.loadBackgroundPresetId(), 'aurora_waves');
      expect(backgroundStore.images, isEmpty);

      final defaultCard = find.byKey(
        const ValueKey('background-preset-default'),
      );
      await tester.ensureVisible(defaultCard);
      await tester.pumpAndSettle();
      await tester.tap(defaultCard);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPresetId(), isNull);
      expect(find.text('当前为默认照片背景，也可以上传自己的照片'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('restores a saved background preset on launch', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final settingsStore = MemoryGlassSettingsStore(
      initialBackgroundPresetId: 'planet_rings',
    );

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 26),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settingsStore,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    expect(find.text('当前为「星环旅途」· Dracula Theme · MIT'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'failed settings write keeps the previous custom background image',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final settingsStore = _FailNextBackgroundPathSaveSettings();
      final backgroundStore = MemoryAppBackgroundStore();
      final firstBytes = Uint8List.fromList(<int>[137, 80, 78, 71]);
      var selection = CoverImageSelection(bytes: firstBytes, extension: 'png');

      await tester.pumpWidget(
        App(
          now: DateTime(2026, 12, 26),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: settingsStore,
          backgroundStore: backgroundStore,
          coverPicker: () async => selection,
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();

      final picker = find.byKey(const ValueKey('custom-background-picker'));
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();

      final previousPath = await settingsStore.loadBackgroundPath();
      expect(previousPath, isNotNull);
      expect(backgroundStore.images[previousPath!], firstBytes);

      settingsStore.failNextBackgroundPathSave = true;
      selection = CoverImageSelection(
        bytes: Uint8List.fromList(<int>[255, 216, 255, 224]),
        extension: 'jpg',
      );
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPath(), previousPath);
      expect(backgroundStore.images.keys, <String>[previousPath]);
      expect(backgroundStore.images[previousPath], firstBytes);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'failed settings write on the first custom background leaves no orphan image',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(900, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final settingsStore = _FailNextBackgroundPathSaveSettings(
        initialBackgroundPresetId: 'aurora_waves',
      );
      final backgroundStore = MemoryAppBackgroundStore();
      settingsStore.failNextBackgroundPathSave = true;

      await tester.pumpWidget(
        App(
          now: DateTime(2026, 12, 26),
          repository: MemoryCountdownRepository(initialEvents: const []),
          glassSettingsStore: settingsStore,
          backgroundStore: backgroundStore,
          coverPicker: () async => CoverImageSelection(
            bytes: Uint8List.fromList(<int>[137, 80, 78, 71]),
            extension: 'png',
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();

      final picker = find.byKey(const ValueKey('custom-background-picker'));
      await tester.ensureVisible(picker);
      await tester.pumpAndSettle();
      await tester.tap(picker);
      await tester.pumpAndSettle();

      expect(await settingsStore.loadBackgroundPath(), isNull);
      expect(await settingsStore.loadBackgroundPresetId(), 'aurora_waves');
      expect(backgroundStore.images, isEmpty);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _FailNextBackgroundPathSaveSettings extends MemoryGlassSettingsStore {
  _FailNextBackgroundPathSaveSettings({super.initialBackgroundPresetId});

  bool failNextBackgroundPathSave = false;

  @override
  Future<void> saveBackgroundPath(String? path) {
    if (failNextBackgroundPathSave) {
      failNextBackgroundPathSave = false;
      return Future<void>.error(
        StateError('injected background settings write failure'),
      );
    }
    return super.saveBackgroundPath(path);
  }
}
