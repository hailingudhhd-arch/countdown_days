import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:countdown_days/platform/platform_io.dart';

abstract interface class GlassSettingsStore {
  Future<double?> loadTransparency();

  Future<void> saveTransparency(double transparency);

  Future<String?> loadBackgroundPath();

  Future<void> saveBackgroundPath(String? path);

  Future<String?> loadBackgroundPresetId();

  Future<void> saveBackgroundPresetId(String? presetId);

  Future<bool?> loadMusicVisualizerEnabled();

  Future<void> saveMusicVisualizerEnabled(bool enabled);

  Future<bool> loadLensShaderEnabled();

  Future<void> saveLensShaderEnabled(bool enabled);

  Future<bool> loadHighPerformanceGpuEnabled();

  Future<void> saveHighPerformanceGpuEnabled(bool enabled);

  Future<double> loadLensIntensity();

  Future<void> saveLensIntensity(double intensity);

  Future<GlassVisualTheme> loadVisualTheme();

  Future<void> saveVisualTheme(GlassVisualTheme theme);

  Future<CardToneMode> loadCardToneMode();

  Future<void> saveCardToneMode(CardToneMode mode);

  Future<GlassCardDensity> loadCardDensity();

  Future<void> saveCardDensity(GlassCardDensity density);

  Future<bool> loadButtonBounceEnabled();

  Future<void> saveButtonBounceEnabled(bool enabled);

  Future<bool> loadOnboardingCompleted();

  Future<void> saveOnboardingCompleted(bool completed);
}

class JsonFileGlassSettingsStore implements GlassSettingsStore {
  JsonFileGlassSettingsStore({Future<Directory> Function()? directoryProvider})
    : _directoryProvider =
          directoryProvider ?? getCountdownApplicationSupportDirectory;

  static const _fileName = 'glass-settings.v1.json';
  static const _maximumSchemaVersion = 2;
  static const _unsupportedSchemaVersionPrefix =
      'Unsupported glass settings schema version';

  final Future<Directory> Function() _directoryProvider;
  Future<void> _writeQueue = Future<void>.value();

  @override
  Future<double?> loadTransparency() async {
    final settings = await _readSettings();
    final rawValue = settings['transparency'];
    if (rawValue is! num || !rawValue.isFinite) {
      return null;
    }
    return rawValue.toDouble().clamp(0.0, 1.0).toDouble();
  }

  @override
  Future<void> saveTransparency(double transparency) {
    return _update(<String, Object>{
      'transparency': transparency.clamp(0.0, 1.0).toDouble(),
    });
  }

  @override
  Future<String?> loadBackgroundPath() async {
    final rawValue = (await _readSettings())['backgroundPath'];
    if (rawValue is! String || rawValue.trim().isEmpty) {
      return null;
    }
    return rawValue;
  }

  @override
  Future<void> saveBackgroundPath(String? path) {
    return _update(<String, Object?>{
      'backgroundPath': path?.trim().isEmpty ?? true ? null : path!.trim(),
    });
  }

  @override
  Future<String?> loadBackgroundPresetId() async {
    final rawValue = (await _readSettings())['backgroundPresetId'];
    if (rawValue is! String || rawValue.trim().isEmpty) {
      return null;
    }
    return rawValue.trim();
  }

  @override
  Future<void> saveBackgroundPresetId(String? presetId) {
    return _update(<String, Object?>{
      'backgroundPresetId': presetId?.trim().isEmpty ?? true
          ? null
          : presetId!.trim(),
    });
  }

  @override
  Future<bool?> loadMusicVisualizerEnabled() async {
    final rawValue = (await _readSettings())['musicVisualizerEnabled'];
    return rawValue is bool ? rawValue : null;
  }

  @override
  Future<void> saveMusicVisualizerEnabled(bool enabled) {
    return _update(<String, Object>{'musicVisualizerEnabled': enabled});
  }

  @override
  Future<bool> loadLensShaderEnabled() async {
    final rawValue = (await _readSettings())['lensShaderEnabled'];
    return rawValue is bool ? rawValue : true;
  }

  @override
  Future<void> saveLensShaderEnabled(bool enabled) {
    return _update(<String, Object>{'lensShaderEnabled': enabled});
  }

  @override
  Future<bool> loadHighPerformanceGpuEnabled() async {
    final rawValue = (await _readSettings())['highPerformanceGpuEnabled'];
    // Low-memory rendering is the first-run default. An explicit persisted
    // value always wins, so the heavy GPU path remains the user's choice.
    return rawValue is bool ? rawValue : false;
  }

  @override
  Future<void> saveHighPerformanceGpuEnabled(bool enabled) {
    return _update(<String, Object>{'highPerformanceGpuEnabled': enabled});
  }

  @override
  Future<double> loadLensIntensity() async {
    final rawValue = (await _readSettings())['lensIntensity'];
    if (rawValue is! num || !rawValue.isFinite) {
      return 1;
    }
    return rawValue.toDouble().clamp(0.0, 1.0).toDouble();
  }

  @override
  Future<void> saveLensIntensity(double intensity) {
    return _update(<String, Object>{
      'lensIntensity': intensity.clamp(0.0, 1.0).toDouble(),
    });
  }

  @override
  Future<GlassVisualTheme> loadVisualTheme() async {
    final settings = await _readSettings();
    return GlassVisualTheme.fromName(settings['visualTheme']);
  }

  @override
  Future<void> saveVisualTheme(GlassVisualTheme theme) {
    return _update(<String, Object>{'visualTheme': theme.name});
  }

  @override
  Future<CardToneMode> loadCardToneMode() async {
    final settings = await _readSettings();
    return CardToneMode.fromName(settings['cardToneMode']);
  }

  @override
  Future<void> saveCardToneMode(CardToneMode mode) {
    return _update(<String, Object>{'cardToneMode': mode.name});
  }

  @override
  Future<GlassCardDensity> loadCardDensity() async {
    final settings = await _readSettings();
    return GlassCardDensity.fromName(settings['cardDensity']);
  }

  @override
  Future<void> saveCardDensity(GlassCardDensity density) {
    return _update(<String, Object>{'cardDensity': density.name});
  }

  @override
  Future<bool> loadButtonBounceEnabled() async {
    final rawValue = (await _readSettings())['buttonBounceEnabled'];
    return rawValue is bool ? rawValue : true;
  }

  @override
  Future<void> saveButtonBounceEnabled(bool enabled) {
    return _update(<String, Object>{'buttonBounceEnabled': enabled});
  }

  @override
  Future<bool> loadOnboardingCompleted() async {
    final rawValue = (await _readSettings())['onboardingCompleted'];
    return rawValue is bool ? rawValue : false;
  }

  @override
  Future<void> saveOnboardingCompleted(bool completed) {
    return _update(<String, Object>{'onboardingCompleted': completed});
  }

  Future<Map<String, dynamic>> _readSettings() async {
    await _writeQueue;
    return _readSettingsFile();
  }

  Future<void> _update(Map<String, Object?> updates) {
    final operation = _writeQueue.then((_) async {
      final file = await _file(createDirectory: true);
      await _ensureNoFutureSchemaVersion(file);
      final existing = await _readSettingsFile();
      existing.addAll(updates);
      await _writeSettingsFile(
        file,
        jsonEncode(<String, Object?>{...existing, 'schemaVersion': 2}),
      );
    });
    _writeQueue = operation.catchError((Object _) {});
    return operation;
  }

  Future<Map<String, dynamic>> _readSettingsFile() async {
    final file = await _file();
    final primary = await _tryReadSettingsFile(file);
    if (primary != null) {
      return primary;
    }
    final backup = await _tryReadSettingsFile(File('${file.path}.bak'));
    return backup ?? <String, dynamic>{};
  }

  Future<Map<String, dynamic>?> _tryReadSettingsFile(File file) async {
    try {
      if (!await file.exists()) {
        return null;
      }
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        return null;
      }
      final schemaVersion = decoded['schemaVersion'];
      if (schemaVersion != null &&
          (schemaVersion is! int ||
              schemaVersion < 1 ||
              schemaVersion > _maximumSchemaVersion)) {
        return null;
      }
      return Map<String, dynamic>.from(decoded);
    } on FormatException {
      return null;
    } on FileSystemException {
      return null;
    }
  }

  Future<void> _writeSettingsFile(File file, String payload) async {
    final temporary = File('${file.path}.tmp');
    final backup = File('${file.path}.bak');
    try {
      await deleteTemporaryArtifactQuietly(temporary);
      await temporary.writeAsString(payload, flush: true);
      if (await temporary.readAsString() != payload) {
        throw const FileSystemException('玻璃设置临时文件回读校验失败。');
      }
      if (await file.exists()) {
        if (await _tryReadSettingsFile(file) != null) {
          if (await backup.exists()) {
            await backup.delete();
          }
          await file.copy(backup.path);
        } else {
          // Preserve a damaged primary with the same unique suffix policy as
          // event/pet storage instead of overwriting an earlier archive.
          if (!await preserveDamagedRegularFile(file)) {
            throw const FileSystemException('损坏的玻璃设置文件无法归档。');
          }
        }
      }
      try {
        await temporary.rename(file.path);
      } on FileSystemException {
        // Windows cannot rename over an existing file. The `.bak` copy above
        // keeps the previous valid document recoverable if this step fails.
        if (await file.exists()) {
          await file.delete();
        }
        try {
          await temporary.rename(file.path);
        } on Object {
          try {
            if (!await file.exists() && await backup.exists()) {
              await backup.copy(file.path);
            }
          } on Object {
            // Preserve the original rename failure; the backup remains
            // readable on the next load even if copying it back fails too.
          }
          rethrow;
        }
      }
      final persisted = await file.readAsString();
      if (persisted != payload) {
        throw const FileSystemException('玻璃设置写入回读校验失败。');
      }
    } on Object {
      await deleteTemporaryArtifactQuietly(temporary);
      rethrow;
    }
  }

  Future<int?> _futureSchemaVersionIn(File file) async {
    try {
      final type = await FileSystemEntity.type(file.path, followLinks: false);
      if (type != FileSystemEntityType.file) {
        return null;
      }
      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final version = decoded['schemaVersion'];
        if (version is int && version > _maximumSchemaVersion) {
          return version;
        }
      }
    } on Object {
      // Malformed files follow the existing corruption-preservation paths.
    }
    return null;
  }

  Future<void> _ensureNoFutureSchemaVersion(File file) async {
    for (final candidate in <File>[
      file,
      File('${file.path}.bak'),
      File('${file.path}.tmp'),
    ]) {
      final version = await _futureSchemaVersionIn(candidate);
      if (version != null) {
        throw FormatException('$_unsupportedSchemaVersionPrefix: $version');
      }
    }
  }

  Future<File> _file({bool createDirectory = false}) async {
    final root = await _directoryProvider();
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}countdown_days',
    );
    if (createDirectory) {
      await directory.create(recursive: true);
    }
    return File('${directory.path}${Platform.pathSeparator}$_fileName');
  }
}

class MemoryGlassSettingsStore implements GlassSettingsStore {
  MemoryGlassSettingsStore({
    double? initialTransparency,
    String? initialBackgroundPath,
    String? initialBackgroundPresetId,
    bool? initialMusicVisualizerEnabled,
    bool initialLensShaderEnabled = true,
    bool initialHighPerformanceGpuEnabled = false,
    double initialLensIntensity = 1,
    GlassVisualTheme initialVisualTheme = GlassVisualTheme.aurora,
    CardToneMode initialCardToneMode = CardToneMode.vivid,
    GlassCardDensity initialCardDensity = GlassCardDensity.comfortable,
    bool initialButtonBounceEnabled = true,
    bool initialOnboardingCompleted = true,
  }) : _transparency = initialTransparency,
       _backgroundPath = initialBackgroundPath,
       _backgroundPresetId = initialBackgroundPresetId,
       _musicVisualizerEnabled = initialMusicVisualizerEnabled,
       _lensShaderEnabled = initialLensShaderEnabled,
       _highPerformanceGpuEnabled = initialHighPerformanceGpuEnabled,
       _lensIntensity = initialLensIntensity.clamp(0.0, 1.0).toDouble(),
       _visualTheme = initialVisualTheme,
       _cardToneMode = initialCardToneMode,
       _cardDensity = initialCardDensity,
       _buttonBounceEnabled = initialButtonBounceEnabled,
       _onboardingCompleted = initialOnboardingCompleted;

  double? _transparency;
  String? _backgroundPath;
  String? _backgroundPresetId;
  bool? _musicVisualizerEnabled;
  bool _lensShaderEnabled;
  bool _highPerformanceGpuEnabled;
  double _lensIntensity;
  GlassVisualTheme _visualTheme;
  CardToneMode _cardToneMode;
  GlassCardDensity _cardDensity;
  bool _buttonBounceEnabled;
  bool _onboardingCompleted;

  @override
  Future<double?> loadTransparency() async => _transparency;

  @override
  Future<void> saveTransparency(double transparency) async {
    _transparency = transparency.clamp(0.0, 1.0).toDouble();
  }

  @override
  Future<String?> loadBackgroundPath() async => _backgroundPath;

  @override
  Future<void> saveBackgroundPath(String? path) async {
    _backgroundPath = path;
  }

  @override
  Future<String?> loadBackgroundPresetId() async => _backgroundPresetId;

  @override
  Future<void> saveBackgroundPresetId(String? presetId) async {
    _backgroundPresetId = presetId;
  }

  @override
  Future<bool?> loadMusicVisualizerEnabled() async => _musicVisualizerEnabled;

  @override
  Future<void> saveMusicVisualizerEnabled(bool enabled) async {
    _musicVisualizerEnabled = enabled;
  }

  @override
  Future<bool> loadLensShaderEnabled() async => _lensShaderEnabled;

  @override
  Future<void> saveLensShaderEnabled(bool enabled) async {
    _lensShaderEnabled = enabled;
  }

  @override
  Future<bool> loadHighPerformanceGpuEnabled() async =>
      _highPerformanceGpuEnabled;

  @override
  Future<void> saveHighPerformanceGpuEnabled(bool enabled) async {
    _highPerformanceGpuEnabled = enabled;
  }

  @override
  Future<double> loadLensIntensity() async => _lensIntensity;

  @override
  Future<void> saveLensIntensity(double intensity) async {
    _lensIntensity = intensity.clamp(0.0, 1.0).toDouble();
  }

  @override
  Future<GlassVisualTheme> loadVisualTheme() async => _visualTheme;

  @override
  Future<void> saveVisualTheme(GlassVisualTheme theme) async {
    _visualTheme = theme;
  }

  @override
  Future<CardToneMode> loadCardToneMode() async => _cardToneMode;

  @override
  Future<void> saveCardToneMode(CardToneMode mode) async {
    _cardToneMode = mode;
  }

  @override
  Future<GlassCardDensity> loadCardDensity() async => _cardDensity;

  @override
  Future<void> saveCardDensity(GlassCardDensity density) async {
    _cardDensity = density;
  }

  @override
  Future<bool> loadButtonBounceEnabled() async => _buttonBounceEnabled;

  @override
  Future<void> saveButtonBounceEnabled(bool enabled) async {
    _buttonBounceEnabled = enabled;
  }

  @override
  Future<bool> loadOnboardingCompleted() async => _onboardingCompleted;

  @override
  Future<void> saveOnboardingCompleted(bool completed) async {
    _onboardingCompleted = completed;
  }
}
