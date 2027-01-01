import 'dart:async';

import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/app_theme.dart';
import 'package:countdown_days/app/background_catalog.dart';
import 'package:countdown_days/app/device_capability_snapshot.dart';
import 'package:countdown_days/app/first_run_onboarding.dart';
import 'package:countdown_days/app/foldable_capability.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/app/memory_safe_image.dart';
import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:countdown_days/app/windows_background_bridge.dart';
import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/audio_file_store.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/data/cover_image_store.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:countdown_days/features/countdowns/data/full_backup.dart';
import 'package:countdown_days/features/countdowns/data/storage_directory.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_home_screen.dart';
import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/platform/android_countdown_alarm_bridge.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:countdown_days/sync/wear_sync_binding.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

class App extends StatefulWidget {
  const App({
    this.now,
    this.clock,
    this.repository,
    this.coverImageStore,
    this.backgroundStore,
    this.audioFileStore,
    this.fullBackupService,
    this.dataHealthChecker,
    this.dataHealthRepairService,
    this.glassSettingsStore,
    this.launchAtStartupService,
    this.petRepository,
    this.coverPicker = pickCountdownCover,
    this.soundPicker = pickCountdownSound,
    this.audioPlayerFactory = createCountdownAudioPlayer,
    this.lensShaderSupportedOverride,
    super.key,
  });

  final DateTime? now;
  final DateTime Function()? clock;
  final CountdownRepository? repository;
  final CoverImageStore? coverImageStore;
  final AppBackgroundStore? backgroundStore;
  final AudioFileStore? audioFileStore;
  final FullBackupService? fullBackupService;
  final DataHealthChecker? dataHealthChecker;
  final DataHealthRepairService? dataHealthRepairService;
  final GlassSettingsStore? glassSettingsStore;
  final LaunchAtStartupService? launchAtStartupService;
  final PetRepository? petRepository;
  final CountdownCoverPicker coverPicker;
  final CountdownSoundPicker soundPicker;
  final CountdownAudioPlayerFactory audioPlayerFactory;
  final bool? lensShaderSupportedOverride;

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  static const _defaultGlassTransparency = 0.35;

  final GlobalKey<ScaffoldMessengerState> _scaffoldMessengerKey =
      GlobalKey<ScaffoldMessengerState>();
  late final CountdownController _controller;
  WearSyncBinding? _wearSyncBinding;
  late final DataHealthChecker? _dataHealthChecker;
  late final DataHealthRepairService? _dataHealthRepairService;
  late final GlassSettingsStore _glassSettingsStore;
  late final AppBackgroundStore _backgroundStore;
  late final LaunchAtStartupService _launchAtStartupService;
  late final PetController _petController;
  late final GlobalCountdownAudioSession _audioSession;
  final AndroidCountdownAlarmBridge _androidAlarmBridge =
      const AndroidCountdownAlarmBridge();
  double _glassTransparency = _defaultGlassTransparency;
  String? _backgroundPath;
  String? _backgroundPresetId;
  bool _musicVisualizerEnabled = true;
  bool _lensShaderEnabled = true;
  // The native Windows runner follows the same low-memory first-run default.
  // Users can explicitly opt into the heavy GPU renderer and restart.
  bool _highPerformanceGpuEnabled = false;
  bool _highPerformanceGpuEnabledAtLaunch = false;
  bool _highPerformanceGpuRestartRequired = false;
  double _lensIntensity = 1;
  GlassVisualTheme _visualTheme = GlassVisualTheme.aurora;
  CardToneMode _cardToneMode = CardToneMode.vivid;
  GlassCardDensity _cardDensity = GlassCardDensity.comfortable;
  bool _buttonBounceEnabled = true;
  bool _showOnboarding = false;
  bool _lensCompatibilityWarningShown = false;
  bool _lensMemoryWarningShown = false;
  Timer? _androidAlarmSyncTimer;
  String? _androidAlarmFingerprint;
  bool _androidAlarmSyncInFlight = false;
  bool _androidAlarmSyncPending = false;
  Future<void> _backgroundOperationQueue = Future<void>.value();
  bool _androidNotificationPermissionRequested = false;
  bool _androidExactAlarmWarningShown = false;
  WindowsDwmState? _windowsDwmState;
  bool _windowsDwmWarningShown = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final fixedNow = widget.now;
    final clock = widget.clock ?? (fixedNow == null ? null : () => fixedNow);
    _dataHealthChecker =
        widget.dataHealthChecker ??
        (widget.repository == null
            ? DataHealthCheckService(
                directoryProvider: getCountdownApplicationSupportDirectory,
                clock: clock,
              )
            : null);
    _dataHealthRepairService =
        widget.dataHealthRepairService ??
        (widget.repository == null
            ? DataHealthRepairService(
                directoryProvider: getCountdownApplicationSupportDirectory,
                clock: clock,
              )
            : null);
    _glassSettingsStore =
        widget.glassSettingsStore ??
        (widget.repository == null
            ? JsonFileGlassSettingsStore()
            : MemoryGlassSettingsStore());
    _launchAtStartupService =
        widget.launchAtStartupService ?? SystemLaunchAtStartupService();
    _backgroundStore =
        widget.backgroundStore ??
        (widget.repository == null
            ? FileAppBackgroundStore()
            : MemoryAppBackgroundStore());
    _petController = PetController(
      repository:
          widget.petRepository ??
          (widget.repository == null
              ? JsonFilePetRepository()
              : MemoryPetRepository()),
      clock: clock,
    );
    final coverStore = widget.coverImageStore ?? FileCoverImageStore();
    final audioStore = widget.audioFileStore ?? FileAudioFileStore();
    final repository = widget.repository ?? JsonFileCountdownRepository();
    final fullBackupService =
        widget.fullBackupService ??
        (widget.repository == null
            ? FullBackupService(
                directoryProvider: getCountdownApplicationSupportDirectory,
                coverImageStore: coverStore,
                audioFileStore: audioStore,
                clock: clock,
                onModuleRestoreStart: _petController.beginExclusiveRestore,
                onModuleRestoreEnd: _petController.resumeAfterRestore,
              )
            : null);
    _controller = CountdownController(
      repository: repository,
      coverImageStore: coverStore,
      audioFileStore: audioStore,
      fullBackupService: fullBackupService,
      dataHealthRepairService: _dataHealthRepairService,
      onFullBackupRestored: _handleFullBackupModulesRestored,
      clock: clock,
    );
    _audioSession = GlobalCountdownAudioSession(
      playerFactory: widget.audioPlayerFactory,
      onPlaybackError: _showAudioPlaybackError,
    );
    PerformanceDiagnosticsCenter.instance.audioStatsProvider = () =>
        _audioSession.diagnosticsSnapshot;
    PerformanceDiagnosticsCenter.instance.attach();
    if (Platform.isAndroid && widget.repository == null) {
      _controller.addListener(_queueAndroidAlarmSync);
      _wearSyncBinding = WearSyncBinding.attach(_controller);
    }
    PerformanceDiagnosticsCenter.instance.syncDiagnosticsProvider = () =>
        _wearSyncBinding?.diagnosticsSnapshot() ??
        const <String, dynamic>{
          'available': false,
          'reason': '当前平台未启用 Wear 同步桥',
        };
    LiquidGlassScope.runtimeCapabilityChanges.addListener(
      _handleLensRuntimeCapabilityChange,
    );
    WindowsBackgroundBridge.initialize(
      onWindowHidden: _prepareForBackground,
      onRenderStateChanged: _loadWindowsDwmState,
    );
    if (Platform.isWindows && widget.repository == null) {
      unawaited(_loadWindowsDwmState());
    }
    unawaited(_initializeApplicationData());
  }

  Future<void> _initializeApplicationData() async {
    // Interrupted full-restore recovery runs inside controller initialization;
    // wait for it before pet/settings modules read their files so they never
    // load a half-restored or about-to-be-rolled-back snapshot.
    await _controller.initialize();
    if (!mounted) {
      return;
    }
    await Future.wait<void>(<Future<void>>[
      _initializeCountdowns(),
      _petController.initialize(),
      _loadGlassPreferences(),
    ]);
  }

  Future<void> _handleFullBackupModulesRestored(
    FullBackupImportOutcome outcome,
  ) async {
    if (!mounted || widget.repository != null) {
      return;
    }
    if (outcome.restoredSettings || outcome.restoredBackground) {
      await _loadGlassPreferences();
      final restoredBackground = _backgroundPath;
      if (restoredBackground != null) {
        // A restored background can overwrite an existing managed path with
        // different bytes; evict any decoded copy left from before restore.
        await evictBackgroundImageCache(restoredBackground);
      }
    }
  }

  @override
  void dispose() {
    PerformanceDiagnosticsCenter.instance.detach();
    PerformanceDiagnosticsCenter.instance.syncDiagnosticsProvider = null;
    _androidAlarmSyncTimer?.cancel();
    if (Platform.isAndroid && widget.repository == null) {
      _controller.removeListener(_queueAndroidAlarmSync);
      final wearSyncBinding = _wearSyncBinding;
      _wearSyncBinding = null;
      if (wearSyncBinding != null) {
        unawaited(wearSyncBinding.dispose());
      }
    }
    WidgetsBinding.instance.removeObserver(this);
    LiquidGlassScope.runtimeCapabilityChanges.removeListener(
      _handleLensRuntimeCapabilityChange,
    );
    _controller.dispose();
    _petController.dispose();
    _audioSession.dispose();
    super.dispose();
  }

  Future<void> _initializeCountdowns() async {
    await _controller.initialize();
    if (!mounted || !Platform.isAndroid || widget.repository != null) {
      return;
    }
    await _synchronizeAndroidAlarms(force: true);
  }

  /// Ask for notification permission only after the first-run guide has
  /// explained why Android needs it. Missing/corrupt settings keep the guide
  /// visible and therefore deliberately postpone this prompt.
  Future<void> _requestAndroidNotificationPermissionIfNeeded() async {
    if (!mounted ||
        !Platform.isAndroid ||
        widget.repository != null ||
        _androidNotificationPermissionRequested) {
      return;
    }
    _androidNotificationPermissionRequested = true;
    try {
      await _androidAlarmBridge.requestNotificationPermission();
      await _synchronizeAndroidAlarms(force: true);
    } on PlatformException catch (error) {
      debugPrint('Android notification permission request failed: $error');
    }
  }

  void _queueAndroidAlarmSync() {
    if (!Platform.isAndroid || widget.repository != null) {
      return;
    }
    _androidAlarmSyncTimer?.cancel();
    _androidAlarmSyncTimer = Timer(
      const Duration(milliseconds: 180),
      () => unawaited(_synchronizeAndroidAlarms()),
    );
  }

  String _androidAlarmStateFingerprint() {
    return _controller.events
        .map((event) {
          return <Object?>[
            event.id,
            event.title,
            event.emoji,
            event.targetAt.microsecondsSinceEpoch,
            event.allDay,
            event.repeatRule.name,
            event.soundPath,
            event.soundName,
          ].join('\u001f');
        })
        .join('\u001e');
  }

  Future<void> _synchronizeAndroidAlarms({bool force = false}) async {
    if (!mounted ||
        !Platform.isAndroid ||
        widget.repository != null ||
        _controller.isLoading ||
        _controller.hasReadError) {
      return;
    }
    final fingerprint = _androidAlarmStateFingerprint();
    if (!force && fingerprint == _androidAlarmFingerprint) {
      return;
    }
    if (_androidAlarmSyncInFlight) {
      _androidAlarmSyncPending = true;
      return;
    }
    _androidAlarmSyncInFlight = true;
    try {
      final result = await _androidAlarmBridge.synchronize(_controller.events);
      _androidAlarmFingerprint = fingerprint;
      if (!result.exactAlarmAllowed) {
        _showAndroidExactAlarmWarning();
      }
    } on PlatformException catch (error) {
      debugPrint('Android alarm synchronization failed: $error');
    } finally {
      _androidAlarmSyncInFlight = false;
      if (_androidAlarmSyncPending) {
        _androidAlarmSyncPending = false;
        unawaited(_synchronizeAndroidAlarms(force: true));
      }
    }
  }

  void _showAudioPlaybackError(AudioPlaybackException error) {
    if (!mounted) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final messenger = _scaffoldMessengerKey.currentState;
      if (messenger == null) {
        return;
      }
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.userMessage),
            duration: const Duration(seconds: 5),
          ),
        );
    });
  }

  void _showAndroidExactAlarmWarning() {
    if (!mounted || _androidExactAlarmWarningShown) {
      return;
    }
    _androidExactAlarmWarningShown = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _scaffoldMessengerKey.currentState?.showSnackBar(
        SnackBar(
          content: const Text('系统尚未允许精确闹钟，提醒可能会延迟'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: '去授权',
            onPressed: () =>
                unawaited(_androidAlarmBridge.openExactAlarmSettings()),
          ),
        ),
      );
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (!Platform.isAndroid || widget.repository != null) {
      return;
    }
    if (state == AppLifecycleState.resumed) {
      unawaited(_synchronizeAndroidAlarms(force: true));
      return;
    }
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.paused) {
      releaseCachedImagesUnderMemoryPressure();
      unawaited(_audioSession.stop());
    }
  }

  Future<void> _prepareForBackground() async {
    // The timers and persisted countdown state stay alive in the tray; sound
    // previews and decoded photos do not need to keep a background working set.
    releaseCachedImagesUnderMemoryPressure();
    await _audioSession.stop();
  }

  void _handleLensShaderMemoryRisk() {
    releaseCachedImagesUnderMemoryPressure();
    if (!mounted || !_lensShaderEnabled) {
      return;
    }
    // Memory pressure is not proof of missing GPU capability. Keep the user's
    // rendering choice active and offer an explicit opt-out instead.
    _showLensMemoryWarning();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: _scaffoldMessengerKey,
      home: Stack(
        children: <Widget>[
          CountdownHomeScreen(
            controller: _controller,
            dataHealthChecker: _dataHealthChecker,
            dataHealthRepairService: _dataHealthRepairService,
            coverPicker: widget.coverPicker,
            soundPicker: widget.soundPicker,
            audioPlayerFactory: widget.audioPlayerFactory,
            audioSession: _audioSession,
            glassTransparency: _glassTransparency,
            onGlassTransparencyChanged: _changeGlassTransparency,
            onGlassTransparencyChangeStart: _beginGlassTransparencyChange,
            onGlassTransparencyChangeEnd: _persistGlassTransparency,
            backgroundPath: _backgroundPath,
            backgroundPresetId: _backgroundPresetId,
            onPickBackground: _pickBackground,
            onResetBackground: _resetBackground,
            onSelectBackgroundPreset: _selectBackgroundPreset,
            musicVisualizerEnabled: _musicVisualizerEnabled,
            onMusicVisualizerChanged: _changeMusicVisualizerEnabled,
            lensShaderEnabled: _lensShaderEnabled,
            onLensShaderEnabledChanged: _changeLensShaderEnabled,
            highPerformanceGpuEnabled: _highPerformanceGpuEnabled,
            actualHighPerformanceGpuEnabled: _windowsDwmState?.impellerActive,
            highPerformanceGpuRestartRequired:
                _highPerformanceGpuRestartRequired,
            onHighPerformanceGpuEnabledChanged:
                _changeHighPerformanceGpuEnabled,
            lensIntensity: _lensIntensity,
            onLensIntensityChanged: _changeLensIntensity,
            onLensIntensityChangeStart: _beginGlassTransparencyChange,
            onLensIntensityChangeEnd: _persistLensIntensity,
            onLensShaderMemoryPressure: _handleLensShaderMemoryRisk,
            visualTheme: _visualTheme,
            onVisualThemeChanged: _changeVisualTheme,
            cardToneMode: _cardToneMode,
            onCardToneModeChanged: _changeCardToneMode,
            cardDensity: _cardDensity,
            onCardDensityChanged: _changeCardDensity,
            buttonBounceEnabled: _buttonBounceEnabled,
            onButtonBounceEnabledChanged: _changeButtonBounceEnabled,
            launchAtStartupService: _launchAtStartupService,
            petController: _petController,
          ),
          if (_showOnboarding)
            Positioned.fill(
              // The guide covers the home controls visually, but its Column
              // only paints/hit-tests its own area. Block semantics of the
              // sibling screen underneath so screen readers cannot focus
              // hidden home controls while the modal guide is open.
              child: BlockSemantics(
                child: FirstRunOnboarding(onCompleted: _completeOnboarding),
              ),
            ),
        ],
      ),
      locale: const Locale('zh', 'CN'),
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: const <Locale>[Locale('zh', 'CN'), Locale('en')],
      theme: glassAppThemeFor(_visualTheme),
      title: '倒数日',
      builder: (context, child) {
        final nativeDwmActive = _windowsDwmState?.nativeBackdropActive ?? false;
        final activePreset = _backgroundPath == null
            ? countdownBackgroundPresetById(_backgroundPresetId)
            : null;
        final content = LiquidGlassBackdrop(
          transparency: _glassTransparency,
          lensShaderEnabled: _lensShaderEnabled,
          lensIntensity: _lensIntensity,
          lensShaderSupportedOverride: widget.lensShaderSupportedOverride,
          backgroundPath: _backgroundPath,
          backgroundAssetPath: activePreset?.assetPath,
          nativeDwmBackdropEnabled: nativeDwmActive,
          forceReducedEffects:
              MediaQuery.maybeOf(context)?.disableAnimations ??
              const bool.fromEnvironment('COUNTDOWN_LOW_END_GLASS'),
          child: child ?? const SizedBox.shrink(),
        );
        // The Win32 runner keeps the real Windows caption and system buttons;
        // Flutter owns only the client area below that native title bar.
        return GlassMotionScope(
          buttonBounceEnabled: _buttonBounceEnabled,
          child: DeviceCapabilityHost(
            child: FoldableCapabilityHost(child: content),
          ),
        );
      },
    );
  }

  Future<void> _loadWindowsDwmState() async {
    final state = await WindowsBackgroundBridge.loadDwmState();
    if (!mounted || state == null) {
      return;
    }
    setState(() => _windowsDwmState = state);
    if (!state.nativeBackdropActive && !_windowsDwmWarningShown) {
      _windowsDwmWarningShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final messenger = _scaffoldMessengerKey.currentState;
        if (!mounted || messenger == null) {
          return;
        }
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                '系统 DWM 全客户区透明路径不可用，已保留照片背景。'
                '建议 Windows 11 Build 26100 或更高版本。'
                ' (${state.failureSummary})',
              ),
              duration: const Duration(seconds: 8),
            ),
          );
      });
    }
  }

  Future<String?> _resolveBackgroundPath(String? storedPath) async {
    final path = storedPath?.trim();
    if (path == null || path.isEmpty) {
      return null;
    }
    try {
      final recovered = await _backgroundStore.recover(path);
      if (recovered != null) {
        return recovered;
      }
    } on Object {
      // A temporary read/rename error should not erase the preference: keep the
      // path so the image fallback renders and a later launch can retry.
      return path;
    }
    try {
      await _glassSettingsStore.saveBackgroundPath(null);
    } on Object {
      // The missing image already fell back to the default; clearing the stale
      // preference is best-effort.
    }
    return null;
  }

  Future<void> _loadGlassPreferences() async {
    try {
      final values = await Future.wait<Object?>(<Future<Object?>>[
        _glassSettingsStore.loadTransparency(),
        _glassSettingsStore.loadBackgroundPath(),
        _glassSettingsStore.loadMusicVisualizerEnabled(),
        _glassSettingsStore.loadLensShaderEnabled(),
        _glassSettingsStore.loadLensIntensity(),
        _glassSettingsStore.loadHighPerformanceGpuEnabled(),
        _glassSettingsStore.loadVisualTheme(),
        _glassSettingsStore.loadCardToneMode(),
        _glassSettingsStore.loadCardDensity(),
        _glassSettingsStore.loadButtonBounceEnabled(),
        _glassSettingsStore.loadBackgroundPresetId(),
        _glassSettingsStore.loadOnboardingCompleted(),
      ]);
      final backgroundPath = await _resolveBackgroundPath(values[1] as String?);
      if (mounted) {
        final transparency = values[0] as double?;
        final visualizerEnabled = values[2] as bool?;
        final lensShaderEnabled = values[3] as bool;
        final lensIntensity = values[4] as double;
        final highPerformanceGpuEnabled = values[5] as bool;
        final visualTheme = values[6] as GlassVisualTheme;
        final cardToneMode = values[7] as CardToneMode;
        final cardDensity = values[8] as GlassCardDensity;
        final buttonBounceEnabled = values[9] as bool;
        final backgroundPresetId = values[10] as String?;
        final onboardingCompleted = values[11] as bool;
        setState(() {
          if (transparency != null) {
            _glassTransparency = transparency.clamp(0.0, 1.0).toDouble();
          }
          _backgroundPath = backgroundPath;
          _backgroundPresetId = countdownBackgroundPresetById(
            backgroundPresetId,
          )?.id;
          _musicVisualizerEnabled = visualizerEnabled ?? true;
          _lensShaderEnabled = lensShaderEnabled;
          _lensIntensity = lensIntensity.clamp(0.0, 1.0).toDouble();
          _visualTheme = visualTheme;
          _cardToneMode = cardToneMode;
          _cardDensity = cardDensity;
          _buttonBounceEnabled = buttonBounceEnabled;
          _highPerformanceGpuEnabled = highPerformanceGpuEnabled;
          _highPerformanceGpuEnabledAtLaunch = highPerformanceGpuEnabled;
          _highPerformanceGpuRestartRequired = false;
          _showOnboarding = !onboardingCompleted;
        });
        if (onboardingCompleted) {
          unawaited(_requestAndroidNotificationPermissionIfNeeded());
        }
        if (lensShaderEnabled && _lensShaderFallbackReason != null) {
          _showLensCompatibilityWarning();
        }
      }
    } on Object {
      // Keep the default appearance if a settings file cannot be read.
      if (_lensShaderEnabled && _lensShaderFallbackReason != null) {
        _showLensCompatibilityWarning();
      }
    }
  }

  Future<void> _completeOnboarding() async {
    if (mounted && _showOnboarding) {
      setState(() => _showOnboarding = false);
    }
    try {
      await _glassSettingsStore.saveOnboardingCompleted(true);
    } on Object {
      // Completing the guide must still close it; next launch can retry.
    }
    unawaited(_requestAndroidNotificationPermissionIfNeeded());
  }

  void _changeGlassTransparency(double value) {
    final normalized = value.clamp(0.0, 1.0).toDouble();
    if (_glassTransparency == normalized) {
      return;
    }
    setState(() => _glassTransparency = normalized);
  }

  void _beginGlassTransparencyChange() {
    // The slider is itself a user control. Dragging it must not silently pause
    // the heavy GPU path; each intermediate value is rendered as selected.
  }

  void _persistGlassTransparency(double value) {
    final normalized = value.clamp(0.0, 1.0).toDouble();
    if (_glassTransparency != normalized) {
      setState(() => _glassTransparency = normalized);
    }
    unawaited(_saveGlassTransparency(value));
  }

  Future<void> _saveGlassTransparency(double value) async {
    try {
      await _glassSettingsStore.saveTransparency(value);
    } on Object {
      // A visual preference failing to save must not interrupt countdowns.
    }
  }

  void _changeLensIntensity(double value) {
    final normalized = value.clamp(0.0, 1.0).toDouble();
    if (_lensIntensity != normalized) {
      setState(() => _lensIntensity = normalized);
    }
  }

  void _persistLensIntensity(double value) {
    final normalized = value.clamp(0.0, 1.0).toDouble();
    if (_lensIntensity != normalized) {
      setState(() => _lensIntensity = normalized);
    }
    unawaited(_saveLensIntensity(normalized));
  }

  Future<void> _saveLensIntensity(double value) async {
    try {
      await _glassSettingsStore.saveLensIntensity(value);
    } on Object {
      // A failed visual preference write must not alter the current lens.
    }
  }

  void _changeVisualTheme(GlassVisualTheme theme) {
    if (_visualTheme == theme) {
      return;
    }
    setState(() => _visualTheme = theme);
    unawaited(_saveVisualTheme(theme));
  }

  Future<void> _saveVisualTheme(GlassVisualTheme theme) async {
    try {
      await _glassSettingsStore.saveVisualTheme(theme);
    } on Object {
      // A failed appearance write must not interrupt countdowns.
    }
  }

  void _changeCardToneMode(CardToneMode mode) {
    if (_cardToneMode == mode) {
      return;
    }
    setState(() => _cardToneMode = mode);
    unawaited(_saveCardToneMode(mode));
  }

  Future<void> _saveCardToneMode(CardToneMode mode) async {
    try {
      await _glassSettingsStore.saveCardToneMode(mode);
    } on Object {
      // Keep the live appearance even if persistence is unavailable.
    }
  }

  void _changeCardDensity(GlassCardDensity density) {
    if (_cardDensity == density) {
      return;
    }
    setState(() => _cardDensity = density);
    unawaited(_saveCardDensity(density));
  }

  Future<void> _saveCardDensity(GlassCardDensity density) async {
    try {
      await _glassSettingsStore.saveCardDensity(density);
    } on Object {
      // Keep the live appearance even if persistence is unavailable.
    }
  }

  void _changeButtonBounceEnabled(bool enabled) {
    if (_buttonBounceEnabled == enabled) {
      return;
    }
    setState(() => _buttonBounceEnabled = enabled);
    unawaited(_saveButtonBounceEnabled(enabled));
  }

  Future<void> _saveButtonBounceEnabled(bool enabled) async {
    try {
      await _glassSettingsStore.saveButtonBounceEnabled(enabled);
    } on Object {
      // A failed preference write must not interrupt interactions.
    }
  }

  Future<T> _enqueueBackgroundOperation<T>(Future<T> Function() operation) {
    final result = _backgroundOperationQueue.then((_) => operation());
    _backgroundOperationQueue = result.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return result;
  }

  Future<String?> _pickBackground() =>
      _enqueueBackgroundOperation(_pickBackgroundNow);

  Future<String?> _pickBackgroundNow() async {
    final previousPath = _backgroundPath;
    List<int>? previousBytes;
    if (previousPath != null) {
      try {
        previousBytes = await _backgroundStore.read(previousPath);
      } on Object {
        // A missing or unreadable previous image cannot be restored; still
        // keep the settings/file pair consistent if the replacement fails.
      }
    }
    String? savedPath;
    var settingsSaved = false;
    try {
      final selection = await widget.coverPicker();
      if (selection == null) {
        return _backgroundPath;
      }
      final path = await _backgroundStore.save(
        bytes: selection.bytes,
        extension: selection.extension,
      );
      savedPath = path;
      // Same-extension replacements reuse the managed path; drop decoded
      // FileImage entries before notifying the backdrop to rebuild.
      await evictBackgroundImageCache(path);
      await _glassSettingsStore.saveBackgroundPath(path);
      settingsSaved = true;
      try {
        await _glassSettingsStore.saveBackgroundPresetId(null);
      } on Object {
        // The photo path already takes visual priority; keep the selection.
      }
      if (mounted) {
        setState(() {
          _backgroundPath = path;
          _backgroundPresetId = null;
        });
      }
      return path;
    } on Object {
      if (savedPath != null && !settingsSaved) {
        await _restoreBackgroundAfterFailedPick(
          previousPath: previousPath,
          previousBytes: previousBytes,
          savedPath: savedPath,
        );
      }
      return _backgroundPath;
    }
  }

  /// Restores the managed image and decoded-image cache after
  /// `saveBackgroundPath` fails, because the picker already replaced or
  /// deleted the previous managed file before settings were persisted.
  Future<void> _restoreBackgroundAfterFailedPick({
    required String? previousPath,
    required List<int>? previousBytes,
    required String savedPath,
  }) async {
    if (previousPath != null && previousBytes != null) {
      try {
        final dot = previousPath.lastIndexOf('.');
        final extension = dot < 0 ? '' : previousPath.substring(dot + 1);
        await _backgroundStore.save(bytes: previousBytes, extension: extension);
      } on Object {
        // Keep the original failure; the next launch can still fall back.
      }
    } else {
      try {
        await _backgroundStore.delete(savedPath);
      } on Object {
        // Best-effort cleanup of the unpersisted replacement.
      }
    }
    try {
      await evictBackgroundImageCache(savedPath);
      if (previousPath != null) {
        await evictBackgroundImageCache(previousPath);
      }
    } on Object {
      // Cache eviction is best-effort; the next pressure trim also clears it.
    }
  }

  Future<bool> _resetBackground() =>
      _enqueueBackgroundOperation(_resetBackgroundNow);

  Future<bool> _resetBackgroundNow() async {
    final previousPath = _backgroundPath;
    try {
      // Persist before changing the live appearance: if either preference
      // cannot be written, keep showing the previous background so the UI and
      // what will be loaded after a restart stay consistent.
      await _glassSettingsStore.saveBackgroundPresetId(null);
      await _glassSettingsStore.saveBackgroundPath(null);
    } on Object {
      return false;
    }
    if (previousPath != null) {
      try {
        await _backgroundStore.delete(previousPath);
      } on Object {
        // Settings already point at the default appearance; a stale private
        // background file is harmless and can be cleaned up later.
      }
      await evictBackgroundImageCache(previousPath);
    }
    if (mounted) {
      setState(() {
        _backgroundPath = null;
        _backgroundPresetId = null;
      });
    }
    return true;
  }

  Future<bool> _selectBackgroundPreset(String? presetId) =>
      _enqueueBackgroundOperation(() => _selectBackgroundPresetNow(presetId));

  Future<bool> _selectBackgroundPresetNow(String? presetId) async {
    final previousPath = _backgroundPath;
    final selectedId = countdownBackgroundPresetById(presetId)?.id;
    try {
      // The photo path takes precedence on startup, so clear it only after
      // the preset preference was persisted. On failure leave the live photo
      // untouched instead of showing a preset that would disappear on restart.
      await _glassSettingsStore.saveBackgroundPresetId(selectedId);
      await _glassSettingsStore.saveBackgroundPath(null);
    } on Object {
      return false;
    }
    if (previousPath != null) {
      try {
        await _backgroundStore.delete(previousPath);
      } on Object {
        // Preferences already committed; stale private files are non-fatal.
      }
      await evictBackgroundImageCache(previousPath);
    }
    if (mounted) {
      setState(() {
        _backgroundPath = null;
        _backgroundPresetId = selectedId;
      });
    }
    return true;
  }

  void _changeMusicVisualizerEnabled(bool enabled) {
    if (_musicVisualizerEnabled == enabled) {
      return;
    }
    setState(() => _musicVisualizerEnabled = enabled);
    unawaited(_saveMusicVisualizerEnabled(enabled));
  }

  Future<void> _saveMusicVisualizerEnabled(bool enabled) async {
    try {
      await _glassSettingsStore.saveMusicVisualizerEnabled(enabled);
    } on Object {
      // A failed preference write should never interrupt sound playback.
    }
  }

  void _changeLensShaderEnabled(bool enabled) {
    if (enabled) {
      LiquidGlassScope.allowRuntimeShaderRetryForSession();
    }
    final needsCompatibilityWarning =
        enabled && _lensShaderFallbackReason != null;
    if (_lensShaderEnabled == enabled) {
      if (needsCompatibilityWarning) {
        _showLensCompatibilityWarning(force: true);
      }
      return;
    }
    setState(() => _lensShaderEnabled = enabled);
    unawaited(_saveLensShaderEnabled(enabled));
    if (needsCompatibilityWarning) {
      _showLensCompatibilityWarning(force: true);
    }
  }

  void _changeHighPerformanceGpuEnabled(bool enabled) {
    if (_highPerformanceGpuEnabled == enabled) {
      return;
    }
    setState(() {
      _highPerformanceGpuEnabled = enabled;
      _highPerformanceGpuRestartRequired =
          enabled != _highPerformanceGpuEnabledAtLaunch;
    });
    unawaited(_saveHighPerformanceGpuEnabled(enabled));
  }

  LensShaderFallbackReason? get _lensShaderFallbackReason {
    if (Platform.isWindows &&
        (!_highPerformanceGpuEnabled || _highPerformanceGpuRestartRequired)) {
      return null;
    }
    final backendSupported =
        widget.lensShaderSupportedOverride ??
        LiquidGlassScope.runtimeShaderReportedSupported;
    if (!backendSupported) {
      return LensShaderFallbackReason.backendUnsupported;
    }
    return LiquidGlassScope.runtimeShaderFailureReason;
  }

  void _handleLensRuntimeCapabilityChange() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      setState(() {});
      if (_lensShaderFallbackReason == null && _lensCompatibilityWarningShown) {
        // A Canvas paint can establish support even on a Skia backend that
        // rejects ImageFilter.shader. Remove only our obsolete warning.
        _scaffoldMessengerKey.currentState?.hideCurrentMaterialBanner();
        _lensCompatibilityWarningShown = false;
      } else if (_lensShaderEnabled && _lensShaderFallbackReason != null) {
        _showLensCompatibilityWarning(force: true);
      }
    });
  }

  void _showLensCompatibilityWarning({bool force = false}) {
    if (!mounted || (!force && _lensCompatibilityWarningShown)) {
      return;
    }
    final reason = _lensShaderFallbackReason;
    if (reason == null) {
      return;
    }
    _lensCompatibilityWarningShown = true;
    final reasonText = LiquidGlassScope.fallbackReasonDescription(reason);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final messenger = _scaffoldMessengerKey.currentState;
      if (messenger == null) {
        return;
      }
      messenger
        ..hideCurrentMaterialBanner()
        ..showMaterialBanner(
          MaterialBanner(
            key: const ValueKey('lens-compatibility-warning'),
            leading: const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFF7A4D00),
            ),
            backgroundColor: const Color(0xFFFFE8B2),
            content: Text(
              '$reasonText。只有在这类明确的能力失败下才会强制降级；你的“开启”偏好仍会保留，轻量透镜继续随滑块生效。',
              style: const TextStyle(color: Color(0xFF4D3100)),
            ),
            actions: [
              TextButton(
                key: const ValueKey('dismiss-lens-compatibility-warning'),
                onPressed: messenger.hideCurrentMaterialBanner,
                child: const Text('知道了'),
              ),
            ],
          ),
        );
    });
  }

  void _showLensMemoryWarning() {
    if (_lensMemoryWarningShown) {
      return;
    }
    _lensMemoryWarningShown = true;
    void present(ScaffoldMessengerState messenger) {
      messenger
        ..hideCurrentMaterialBanner()
        ..showMaterialBanner(
          MaterialBanner(
            key: const ValueKey('lens-memory-warning'),
            leading: const Icon(Icons.memory_rounded, color: Color(0xFF7A1F1F)),
            backgroundColor: const Color(0xFFFFDAD6),
            content: const Text(
              '检测到内存压力，但这不代表 GPU 不兼容，因此重型透镜仍保持开启。是否关闭由你决定。',
              style: TextStyle(color: Color(0xFF5F1414)),
            ),
            actions: [
              TextButton(
                key: const ValueKey('continue-lens-after-memory-warning'),
                onPressed: messenger.hideCurrentMaterialBanner,
                child: const Text('继续使用'),
              ),
              TextButton(
                key: const ValueKey('disable-lens-after-memory-warning'),
                onPressed: () {
                  messenger.hideCurrentMaterialBanner();
                  if (!mounted) {
                    return;
                  }
                  _changeLensShaderEnabled(false);
                  if (Platform.isWindows) {
                    _changeHighPerformanceGpuEnabled(false);
                  }
                },
                child: Text(Platform.isWindows ? '关闭并在重启后降内存' : '关闭重型 GPU'),
              ),
            ],
          ),
        );
    }

    final messenger = _scaffoldMessengerKey.currentState;
    if (messenger != null) {
      present(messenger);
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final deferredMessenger = _scaffoldMessengerKey.currentState;
      if (deferredMessenger != null) {
        present(deferredMessenger);
      }
    });
  }

  Future<void> _saveLensShaderEnabled(bool enabled) async {
    try {
      await _glassSettingsStore.saveLensShaderEnabled(enabled);
    } on Object {
      // The low-cost fallback remains available if persistence fails.
    }
  }

  Future<void> _saveHighPerformanceGpuEnabled(bool enabled) async {
    try {
      await _glassSettingsStore.saveHighPerformanceGpuEnabled(enabled);
    } on Object {
      // A renderer preference write failure keeps the current process intact.
    }
  }
}
