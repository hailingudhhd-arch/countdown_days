import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_exchange.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('countdown-legacy-upgrade-');
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('旧版本安装升级到当前版本后完整保留事件、设置、背景、音频资源和旧备份', () async {
    final workspace = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days',
    );
    final coversDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}covers',
    )..createSync(recursive: true);
    final soundsDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}sounds',
    )..createSync(recursive: true);
    final backgroundsDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}backgrounds',
    )..createSync(recursive: true);
    final backupsDirectory = Directory(
      '${workspace.path}${Platform.pathSeparator}backups',
    )..createSync(recursive: true);

    final coverBytes = <int>[
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      1,
      2,
      3,
    ];
    final audioBytes = <int>[0x49, 0x44, 0x33, 0x04, 0x00, 5, 6, 7];
    final backgroundBytes = <int>[
      0x89,
      0x50,
      0x4E,
      0x47,
      0x0D,
      0x0A,
      0x1A,
      0x0A,
      8,
      9,
    ];
    final coverPath =
        '${coversDirectory.path}${Platform.pathSeparator}legacy-upgrade.png';
    final soundPath =
        '${soundsDirectory.path}${Platform.pathSeparator}legacy-upgrade.mp3';
    final backgroundPath =
        '${backgroundsDirectory.path}${Platform.pathSeparator}'
        'custom-background.png';
    await File(coverPath).writeAsBytes(coverBytes);
    await File(soundPath).writeAsBytes(audioBytes);
    await File(backgroundPath).writeAsBytes(backgroundBytes);

    final legacyEvent = CountdownEvent(
      id: 'legacy-upgrade',
      title: '升级前事件',
      targetAt: DateTime.utc(2027, 5, 1, 8),
      createdAt: DateTime.utc(2026, 12, 1, 9),
      allDay: false,
      repeatRule: RepeatRule.none,
      emoji: '🎯',
      colorValue: 0xFF6750A4,
      isPinned: true,
      note: '旧版本备注',
      coverImagePath: coverPath,
      soundPath: soundPath,
      soundName: '旧版提示.mp3',
    );
    final primaryFile = File(
      '${workspace.path}${Platform.pathSeparator}countdowns.v1.json',
    );
    final legacyStoreBytes = utf8.encode(
      jsonEncode(<String, Object>{
        'schemaVersion': 1,
        'events': <Object>[legacyEvent.toJson()],
      }),
    );
    await primaryFile.writeAsBytes(legacyStoreBytes);

    final legacySettingsFile = File(
      '${workspace.path}${Platform.pathSeparator}glass-settings.v1.json',
    );
    final legacySettings = <String, Object?>{
      'schemaVersion': 1,
      'transparency': 0.62,
      'backgroundPath': backgroundPath,
      'musicVisualizerEnabled': true,
      'lensShaderEnabled': false,
      'highPerformanceGpuEnabled': true,
      'lensIntensity': 0.55,
      'visualTheme': 'ocean',
      'cardToneMode': 'clear',
      'cardDensity': 'compact',
      'buttonBounceEnabled': false,
    };
    await legacySettingsFile.writeAsString(jsonEncode(legacySettings));

    final legacyBackupFile = File(
      '${backupsDirectory.path}${Platform.pathSeparator}legacy-v1.cdbak',
    );
    final legacyBackupBytes = _legacyBackup(_event('legacy-backup', '旧版备份事件'));
    await legacyBackupFile.writeAsBytes(legacyBackupBytes);

    // --- Simulate launching the new version on the old installation ---
    final repository = JsonFileCountdownRepository(
      directoryProvider: () async => root,
      clock: () => DateTime.utc(2026, 12, 30, 10),
    );
    final settingsStore = JsonFileGlassSettingsStore(
      directoryProvider: () async => root,
    );
    final backgroundStore = FileAppBackgroundStore(
      directoryProvider: () async => root,
    );
    final coverStore = FileCoverImageStore(directoryProvider: () async => root);
    final audioStore = FileAudioFileStore(directoryProvider: () async => root);
    final backupService = FullBackupService(
      directoryProvider: () async => root,
      coverImageStore: coverStore,
      audioFileStore: audioStore,
      clock: () => DateTime.utc(2026, 12, 30, 10),
    );

    final events = await repository.load();
    expect(events, isNotNull);
    expect(events, hasLength(1));
    final restoredEvent = events!.single;
    expect(restoredEvent.id, legacyEvent.id);
    expect(restoredEvent.title, legacyEvent.title);
    expect(restoredEvent.targetAt, legacyEvent.targetAt);
    expect(restoredEvent.isPinned, isTrue);
    expect(restoredEvent.note, legacyEvent.note);
    expect(restoredEvent.soundName, '旧版提示.mp3');
    expect(await File(restoredEvent.coverImagePath!).readAsBytes(), coverBytes);
    expect(await File(restoredEvent.soundPath!).readAsBytes(), audioBytes);

    expect(await settingsStore.loadTransparency(), closeTo(0.62, 0.0001));
    expect(await settingsStore.loadBackgroundPath(), backgroundPath);
    expect(await settingsStore.loadMusicVisualizerEnabled(), isTrue);
    expect(await settingsStore.loadLensShaderEnabled(), isFalse);
    expect(await settingsStore.loadHighPerformanceGpuEnabled(), isTrue);
    expect(await settingsStore.loadLensIntensity(), closeTo(0.55, 0.0001));
    expect(await settingsStore.loadVisualTheme(), GlassVisualTheme.ocean);
    expect(await settingsStore.loadCardToneMode(), CardToneMode.clear);
    expect(await settingsStore.loadCardDensity(), GlassCardDensity.compact);
    expect(await settingsStore.loadButtonBounceEnabled(), isFalse);
    expect(await backgroundStore.recover(backgroundPath), backgroundPath);
    expect(await File(backgroundPath).readAsBytes(), backgroundBytes);

    // Editing a setting upgrades the file to schemaVersion 2 without
    // discarding the other fields from the legacy schema.
    await settingsStore.saveTransparency(0.73);
    final upgradedSettings = jsonDecode(
      await legacySettingsFile.readAsString(),
    ) as Map<String, dynamic>;
    expect(upgradedSettings['schemaVersion'], 2);
    expect(upgradedSettings['backgroundPath'], backgroundPath);
    expect(upgradedSettings['visualTheme'], 'ocean');
    expect(upgradedSettings['lensShaderEnabled'], isFalse);
    expect(upgradedSettings['highPerformanceGpuEnabled'], isTrue);
    expect(upgradedSettings['transparency'], closeTo(0.73, 0.0001));

    // Re-saving events upgrades the store to schemaVersion 2 and keeps the
    // legacy schemaVersion 1 payload as the repository's .bak file.
    await repository.save(events);
    final upgradedStore =
        jsonDecode(await primaryFile.readAsString()) as Map<String, dynamic>;
    expect(upgradedStore['schemaVersion'], 2);
    expect(await File('${primaryFile.path}.bak').exists(), isTrue);
    final reloaded = (await repository.load())!;
    expect(reloaded.single.id, 'legacy-upgrade');
    expect(
      await File(reloaded.single.coverImagePath!).readAsBytes(),
      coverBytes,
    );
    expect(await File(reloaded.single.soundPath!).readAsBytes(), audioBytes);

    // The legacy backup file remains byte-for-byte intact and readable.
    expect(await legacyBackupFile.readAsBytes(), legacyBackupBytes);
    final legacyInspection = backupService.inspectBackup(
      await legacyBackupFile.readAsBytes(),
      existing: reloaded,
    );
    expect(legacyInspection.preview.isLegacy, isTrue);
    expect(legacyInspection.manifest.eventCount, 1);

    // Exporting after the upgrade produces a current v2 archive containing
    // the event, audio, cover, background and migrated settings.
    final exported = await backupService.exportBackup(reloaded);
    expect(exported.manifest.formatVersion, fullBackupFormatVersion);
    expect(exported.manifest.eventCount, 1);
    expect(exported.manifest.coverCount, 1);
    expect(exported.manifest.audioCount, 1);
    expect(
      exported.manifest.resourceFiles
          .where((entry) => entry.role == 'background')
          .length,
      1,
    );
    expect(
      exported.manifest.dataFiles.map((entry) => entry.role).toSet(),
      <String>{'events', 'pet', 'settings'},
    );

    final cleanRoot = await Directory.systemTemp.createTemp(
      'countdown-legacy-upgrade-target-',
    );
    addTearDown(() async {
      if (await cleanRoot.exists()) {
        await cleanRoot.delete(recursive: true);
      }
    });
    final targetRepository = JsonFileCountdownRepository(
      directoryProvider: () async => cleanRoot,
    );
    final targetSettingsStore = JsonFileGlassSettingsStore(
      directoryProvider: () async => cleanRoot,
    );
    final targetBackupService = FullBackupService(
      directoryProvider: () async => cleanRoot,
      coverImageStore: FileCoverImageStore(
        directoryProvider: () async => cleanRoot,
      ),
      audioFileStore: FileAudioFileStore(
        directoryProvider: () async => cleanRoot,
      ),
      clock: () => DateTime.utc(2026, 12, 30, 10),
    );
    final imported = await targetBackupService.importArchive(
      repository: targetRepository,
      bytes: exported.bytes,
      existing: const <CountdownEvent>[],
      mode: CountdownImportMode.replace,
    );
    expect(imported.importedCount, 1);
    final targetEvents = (await targetRepository.load())!;
    final targetEvent = targetEvents.single;
    expect(targetEvent.id, 'legacy-upgrade');
    expect(targetEvent.title, '升级前事件');
    expect(await File(targetEvent.coverImagePath!).readAsBytes(), coverBytes);
    expect(await File(targetEvent.soundPath!).readAsBytes(), audioBytes);
    final targetBackgroundPath = await targetSettingsStore.loadBackgroundPath();
    expect(targetBackgroundPath, isNotNull);
    expect(await File(targetBackgroundPath!).readAsBytes(), backgroundBytes);
    expect(await targetSettingsStore.loadTransparency(), closeTo(0.73, 0.0001));
    expect(await targetSettingsStore.loadVisualTheme(), GlassVisualTheme.ocean);
    expect(await targetSettingsStore.loadLensShaderEnabled(), isFalse);
  });
}

CountdownEvent _event(String id, String title) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: DateTime.utc(2027, 5, 1, 8),
    createdAt: DateTime.utc(2026, 12, 1, 9),
    allDay: false,
    repeatRule: RepeatRule.none,
    emoji: '🎯',
    colorValue: 0xFF6750A4,
    isPinned: false,
    note: '旧版备份',
  );
}

Uint8List _legacyBackup(CountdownEvent event) {
  final countdowns = jsonEncode(<String, Object>{
    'schemaVersion': 1,
    'events': <Object>[event.toJson()],
  });
  final archive = Archive()
    ..add(
      ArchiveFile.bytes(
        'manifest.json',
        utf8.encode(
          jsonEncode(<String, Object>{
            'format': fullBackupFormat,
            'formatVersion': legacyFullBackupFormatVersion,
            'appName': fullBackupAppName,
            'createdAt': '2026-12-27T02:00:00.000Z',
            'eventCount': 1,
            'coverCount': 0,
            'audioCount': 0,
          }),
        ),
      ),
    )
    ..add(ArchiveFile.bytes('countdowns.json', utf8.encode(countdowns)))
    ..add(
      ArchiveFile.bytes(
        'checksums.json',
        utf8.encode(
          jsonEncode(<String, Object>{
            'algorithm': 'sha256',
            'eventData': <String, Object>{
              'path': 'countdowns.json',
              'digest': sha256.convert(utf8.encode(countdowns)).toString(),
            },
            'covers': <Object>[],
            'audio': <Object>[],
          }),
        ),
      ),
    );
  return ZipEncoder().encodeBytes(archive);
}
