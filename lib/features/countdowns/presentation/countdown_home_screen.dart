import 'dart:async';
import 'dart:math' as math;

import 'package:countdown_days/app/adaptive_display_engine.dart';
import 'package:countdown_days/app/app_error_feedback.dart';
import 'package:countdown_days/app/background_catalog.dart';
import 'package:countdown_days/app/device_capability_snapshot.dart';
import 'package:countdown_days/app/foldable_capability.dart';
import 'package:countdown_days/app/glass_motion.dart';
import 'package:countdown_days/app/interaction_effects.dart';
import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/launch_at_startup_service.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/app/liquid_glass_controls.dart';
import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/app/memory_safe_image.dart';
import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:countdown_days/app/performance_diagnostics_page.dart';
import 'package:countdown_days/app/platform_file_image.dart';
import 'package:countdown_days/app/responsive_layout.dart';
import 'package:countdown_days/features/countdowns/application/countdown_controller.dart';
import 'package:countdown_days/features/countdowns/data/data_health_check.dart';
import 'package:countdown_days/features/countdowns/data/data_health_repair.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_tick_index.dart';
import 'package:countdown_days/features/countdowns/domain/event_paging.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_calendar.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_data_health_dialog.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_data_transfer_dialogs.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_overview_sheet.dart';
import 'package:countdown_days/features/countdowns/presentation/media_file_checks.dart';
import 'package:countdown_days/features/countdowns/presentation/music_waveform.dart';
import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/presentation/pet_companion_sheet.dart';
import 'package:countdown_days/features/pet/presentation/pet_desktop_overlay.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class CountdownHomeScreen extends StatefulWidget {
  const CountdownHomeScreen({
    required this.controller,
    this.dataHealthChecker,
    this.dataHealthRepairService,
    required this.glassTransparency,
    required this.onGlassTransparencyChanged,
    required this.onGlassTransparencyChangeStart,
    required this.onGlassTransparencyChangeEnd,
    required this.backgroundPath,
    required this.backgroundPresetId,
    required this.onPickBackground,
    required this.onResetBackground,
    required this.onSelectBackgroundPreset,
    required this.musicVisualizerEnabled,
    required this.onMusicVisualizerChanged,
    required this.lensShaderEnabled,
    required this.onLensShaderEnabledChanged,
    required this.highPerformanceGpuEnabled,
    this.actualHighPerformanceGpuEnabled,
    required this.highPerformanceGpuRestartRequired,
    required this.onHighPerformanceGpuEnabledChanged,
    required this.lensIntensity,
    required this.onLensIntensityChanged,
    required this.onLensIntensityChangeStart,
    required this.onLensIntensityChangeEnd,
    required this.onLensShaderMemoryPressure,
    required this.visualTheme,
    required this.onVisualThemeChanged,
    required this.cardToneMode,
    required this.onCardToneModeChanged,
    required this.cardDensity,
    required this.onCardDensityChanged,
    required this.buttonBounceEnabled,
    required this.onButtonBounceEnabledChanged,
    required this.launchAtStartupService,
    required this.petController,
    required this.audioSession,
    this.coverPicker = pickCountdownCover,
    this.soundPicker = pickCountdownSound,
    this.audioPlayerFactory = createCountdownAudioPlayer,
    super.key,
  });

  final CountdownController controller;
  final DataHealthChecker? dataHealthChecker;
  final DataHealthRepairService? dataHealthRepairService;
  final double glassTransparency;
  final ValueChanged<double> onGlassTransparencyChanged;
  final VoidCallback onGlassTransparencyChangeStart;
  final ValueChanged<double> onGlassTransparencyChangeEnd;
  final String? backgroundPath;
  final String? backgroundPresetId;
  final Future<String?> Function() onPickBackground;
  final Future<bool> Function() onResetBackground;
  final Future<bool> Function(String? presetId) onSelectBackgroundPreset;
  final bool musicVisualizerEnabled;
  final ValueChanged<bool> onMusicVisualizerChanged;
  final bool lensShaderEnabled;
  final ValueChanged<bool> onLensShaderEnabledChanged;
  final bool highPerformanceGpuEnabled;
  final bool? actualHighPerformanceGpuEnabled;
  final bool highPerformanceGpuRestartRequired;
  final ValueChanged<bool> onHighPerformanceGpuEnabledChanged;
  final double lensIntensity;
  final ValueChanged<double> onLensIntensityChanged;
  final VoidCallback onLensIntensityChangeStart;
  final ValueChanged<double> onLensIntensityChangeEnd;
  final VoidCallback onLensShaderMemoryPressure;
  final GlassVisualTheme visualTheme;
  final ValueChanged<GlassVisualTheme> onVisualThemeChanged;
  final CardToneMode cardToneMode;
  final ValueChanged<CardToneMode> onCardToneModeChanged;
  final GlassCardDensity cardDensity;
  final ValueChanged<GlassCardDensity> onCardDensityChanged;
  final bool buttonBounceEnabled;
  final ValueChanged<bool> onButtonBounceEnabledChanged;
  final LaunchAtStartupService launchAtStartupService;
  final PetController petController;
  final GlobalCountdownAudioSession audioSession;
  final CountdownCoverPicker coverPicker;
  final CountdownSoundPicker soundPicker;
  final CountdownAudioPlayerFactory audioPlayerFactory;

  @override
  State<CountdownHomeScreen> createState() => _CountdownHomeScreenState();
}

class _CountdownHomeScreenState extends State<CountdownHomeScreen>
    with WidgetsBindingObserver {
  static const _estimatedCountdownCardExtent = 264.0;
  static const _largeListTopResetThreshold = 2000;

  final _RestoringScrollController _listScrollController =
      _RestoringScrollController();
  final _calendarScrollController = ScrollController();
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  Timer? _refreshTimer;
  late ValueNotifier<DateTime> _nowTicker;
  late DateTime _lastStructuralMinute;
  late DateTime _lastCompletionCheckAt;
  final Set<String> _playedCompletionOccurrences = <String>{};
  final Set<String> _queuedCompletionRewardIds = <String>{};
  final Set<String> _inFlightCompletionRewardIds = <String>{};
  bool _completionRewardSyncScheduled = false;
  final ValueNotifier<int> _heroLensIndex = ValueNotifier<int>(0);
  int _listRenderLimit = EventPager.initialPageSize;
  List<CountdownEvent>? _tickEvents;
  CountdownTickIndex? _tickIndex;
  bool _glassSettingsOpen = false;
  bool _petCompanionOpen = false;
  bool _isOpeningEditor = false;
  bool _isDeleteFlowActive = false;
  bool _detailSheetOpen = false;
  final ValueNotifier<String?> _selectedEventId = ValueNotifier<String?>(null);
  List<CountdownEvent>? _filteredCacheSource;
  _CountdownFilter? _filteredCacheFilter;
  String? _filteredCacheQuery;
  List<CountdownEvent> _filteredCacheResult = const <CountdownEvent>[];
  List<CountdownEvent>? _sortedCacheSource;
  _CountdownSort? _sortedCacheSort;
  List<CountdownEvent> _sortedCacheResult = const <CountdownEvent>[];
  List<CountdownEvent>? _countsCacheSource;
  Map<_CountdownFilter, int> _countsCacheResult =
      const <_CountdownFilter, int>{};
  final Set<String> _busyEventActionIds = <String>{};
  late final ValueNotifier<String> _searchQueryNotifier;
  String get _searchQuery => _searchQueryNotifier.value;
  _CountdownFilter _filter = _CountdownFilter.all;
  _CountdownView _view = _CountdownView.list;
  _CountdownSort _sort = _CountdownSort.smart;
  late DateTime _calendarMonth;
  DateTime? _selectedCalendarDay;
  ModalRoute<dynamic>? _route;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    HardwareKeyboard.instance.addHandler(_handleHardwareKey);
    _listScrollController.addListener(_trackHeroLens);
    _nowTicker = ValueNotifier<DateTime>(widget.controller.now);
    _searchQueryNotifier = ValueNotifier<String>('');
    _calendarMonth = DateTime(_nowTicker.value.year, _nowTicker.value.month);
    _lastStructuralMinute = _minuteOf(_nowTicker.value);
    _lastCompletionCheckAt = _nowTicker.value;
    widget.controller.addListener(_scheduleRefresh);
    widget.petController.addListener(_onPetControllerChanged);
    widget.audioSession.addListener(_onAudioSessionChanged);
    _scheduleRefresh();
    _scheduleStartupHealthCheck();
  }

  void _scheduleStartupHealthCheck() {
    final checker = widget.dataHealthChecker;
    if (checker == null) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      unawaited(_runStartupHealthCheck(checker));
    });
  }

  Future<void> _runStartupHealthCheck(DataHealthChecker checker) async {
    DataHealthReport report;
    try {
      await widget.controller.initialize();
      if (!mounted) {
        return;
      }
      report = await checker.check(
        events: widget.controller.events,
        hasReadError: widget.controller.hasReadError,
        readErrorMessage: widget.controller.errorMessage,
      );
    } on Object {
      if (!mounted) {
        return;
      }
      _showHealthCheckUnavailableSnackBar();
      return;
    }
    if (!mounted || report.isHealthy) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('数据健康检查发现 ${report.issues.length} 项提示，未自动修改任何文件'),
          duration: const Duration(seconds: 8),
          action: SnackBarAction(
            label: '查看',
            onPressed: () {
              if (mounted) {
                unawaited(
                  showCountdownDataHealthReport(
                    context,
                    report,
                    repairService: widget.dataHealthRepairService,
                    onRepairCompleted: _recheckAfterRepair,
                  ),
                );
              }
            },
          ),
        ),
      );
  }

  Future<DataHealthReport?> _recheckAfterRepair(
    DataHealthRepairResult result,
  ) async {
    final checker = widget.dataHealthChecker;
    if (checker == null) {
      return result.postRepairReport;
    }
    return recheckCountdownDataHealthAfterRepair(
      controller: widget.controller,
      checker: checker,
    );
  }

  void _showHealthCheckUnavailableSnackBar() {
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('数据健康检查未能完成，可在设置中重试'),
          duration: Duration(seconds: 6),
        ),
      );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void didUpdateWidget(CountdownHomeScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_scheduleRefresh);
      widget.controller.addListener(_scheduleRefresh);
      _nowTicker.value = widget.controller.now;
      _lastStructuralMinute = _minuteOf(_nowTicker.value);
      _lastCompletionCheckAt = _nowTicker.value;
      _scheduleRefresh();
    }
    if (oldWidget.audioSession != widget.audioSession) {
      oldWidget.audioSession.removeListener(_onAudioSessionChanged);
      widget.audioSession.addListener(_onAudioSessionChanged);
    }
    if (oldWidget.petController != widget.petController) {
      oldWidget.petController.removeListener(_onPetControllerChanged);
      widget.petController.addListener(_onPetControllerChanged);
      _onPetControllerChanged();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkForCountdownCompletionSounds(widget.controller.now);
      widget.controller.refreshTime();
      _scheduleRefresh();
    } else if (Platform.isAndroid &&
        (state == AppLifecycleState.inactive ||
            state == AppLifecycleState.hidden ||
            state == AppLifecycleState.paused)) {
      // Android's native AlarmManager owns deadline delivery while the app is
      // backgrounded. Stop the one-second UI ticker until the next resume.
      _refreshTimer?.cancel();
    } else if (state == AppLifecycleState.detached) {
      // Keep the lightweight timer alive for hidden/inactive desktop windows:
      // the tray process must still cross the target boundary and play the
      // selected completion sound. Flutter may suspend mobile frames itself;
      // on resume the real clock is checked again above.
      _refreshTimer?.cancel();
    }
  }

  @override
  void didHaveMemoryPressure() {
    releaseCachedImagesUnderMemoryPressure();
    widget.onLensShaderMemoryPressure();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _listScrollController
      ..removeListener(_trackHeroLens)
      ..dispose();
    _calendarScrollController.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    widget.controller.removeListener(_scheduleRefresh);
    widget.petController.removeListener(_onPetControllerChanged);
    widget.audioSession.removeListener(_onAudioSessionChanged);
    HardwareKeyboard.instance.removeHandler(_handleHardwareKey);
    WidgetsBinding.instance.removeObserver(this);
    _nowTicker.dispose();
    _searchQueryNotifier.dispose();
    _heroLensIndex.dispose();
    _selectedEventId.dispose();
    super.dispose();
  }

  static const _adaptiveDestinations = <AdaptiveDestination>[
    AdaptiveDestination(
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
      label: '首页',
      iconKey: ValueKey('adaptive-nav-home'),
    ),
    AdaptiveDestination(
      icon: Icons.calendar_view_month_outlined,
      selectedIcon: Icons.calendar_view_month_rounded,
      label: '日历',
      iconKey: ValueKey('toggle-countdown-view'),
    ),
    AdaptiveDestination(
      icon: Icons.pets_outlined,
      selectedIcon: Icons.pets_rounded,
      label: '宠物',
      iconKey: ValueKey('pet-companion'),
    ),
    AdaptiveDestination(
      icon: Icons.blur_on_outlined,
      selectedIcon: Icons.blur_on_rounded,
      label: '设置',
      iconKey: ValueKey('liquid-glass-settings'),
    ),
  ];

  void _handleAdaptiveDestination(int index) {
    switch (index) {
      case 0:
        _showCountdownView(_CountdownView.list);
      case 1:
        _showCountdownView(_CountdownView.calendar);
      case 2:
        unawaited(_showPetCompanion());
      case 3:
        unawaited(_showGlassSettings());
    }
  }

  Widget _buildOverviewAction() {
    return JellyButton(
      child: LiquidGlassCapsule(
        child: IconButton(
          key: const ValueKey('countdown-overview'),
          tooltip: '数据概览',
          onPressed: _showOverview,
          icon: const Icon(Icons.insights_rounded),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    PerformanceDiagnosticsCenter.instance.recordWidgetRebuild(
      'CountdownHomeScreen',
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final media = MediaQuery.of(context);
        final windowSize =
            constraints.hasBoundedWidth && constraints.hasBoundedHeight
            ? Size(constraints.maxWidth, constraints.maxHeight)
            : media.size;
        final capabilitySnapshot = DeviceCapabilitySnapshotScope.maybeOf(
          context,
        );
        final plan = capabilitySnapshot != null
            ? AdaptiveDisplayEngine.resolveFromSnapshot(capabilitySnapshot)
            : AdaptiveDisplayEngine.resolve(
                windowSize: windowSize,
                devicePixelRatio: media.devicePixelRatio,
                textScale: media.textScaler.scale(14) / 14,
                padding: media.padding,
                viewInsets: media.viewInsets,
                foldSnapshot: FoldableCapabilityScope.maybeOf(context),
              );
        PerformanceDiagnosticsCenter.instance.recordLayoutObservation(
          capability: plan.snapshot.toDiagnosticJson(),
          layout: plan.toDiagnosticJson(),
        );
        final layout = plan.layout;
        return AdaptiveScaffold(
          layout: layout,
          body: _buildAdaptiveBody(context, layout, plan),
          destinations: _adaptiveDestinations,
          selectedIndex: _view == _CountdownView.calendar ? 1 : 0,
          onDestinationSelected: _handleAdaptiveDestination,
          floatingActionButton: _buildCreateAction(),
          floatingActionButtonLocation: layout.usesBottomNavigation
              ? FloatingActionButtonLocation.centerFloat
              : FloatingActionButtonLocation.endFloat,
        );
      },
    );
  }

  CountdownEvent? _eventById(List<CountdownEvent> events, String id) {
    for (final event in events) {
      if (event.id == id) {
        return event;
      }
    }
    return null;
  }

  /// Builds the responsive shell without subscribing the whole page to event
  /// mutations. Navigation, the create action, the pet widget and each pane
  /// keep their element identity while only the data-dependent subtrees listen
  /// to [CountdownController].
  Widget _buildAdaptiveBody(
    BuildContext context,
    ResponsiveLayout layout,
    AdaptiveDisplayPlan plan,
  ) {
    final compactHeader = layout.isMobile
        ? layout.width < 360
        : layout.width < 340;
    final canShowPersistentDetail =
        plan.showDetailPane || layout.showPersistentDetailPane;
    final showPersistentDetail =
        canShowPersistentDetail && _view == _CountdownView.list;
    final showTimelinePane =
        plan.showTimelinePane && _view == _CountdownView.list;
    final detailWidth = plan.showDetailPane && plan.detailPaneWidth > 0
        ? plan.detailPaneWidth
        : layout.detailPaneWidth;
    final paneGap = plan.paneGap;
    final header = AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => _HomeHeader(
        visualTheme: widget.visualTheme,
        compact: compactHeader,
        eventCount: widget.controller.events.length,
        actions: [_buildOverviewAction()],
      ),
    );
    final petWidget = _petCompanionOpen
        ? null
        : Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              0,
              16,
              showPersistentDetail ? 0 : 4,
            ),
            child: _PetHomeWidget(
              controller: widget.petController,
              onOpen: _showPetCompanion,
            ),
          );
    final mainColumn = Column(
      children: [
        header,
        if (!showPersistentDetail && petWidget != null) petWidget,
        Expanded(
          child: AnimatedBuilder(
            animation: widget.controller,
            builder: (context, _) {
              final isLoading = widget.controller.isLoading;
              final events = widget.controller.events;
              // Search input rebuilds only the data toolbar and list, never
              // the navigation rail, header, pet widget or detail pane.
              return ValueListenableBuilder<String>(
                valueListenable: _searchQueryNotifier,
                builder: (context, _, _) {
                  final filteredEvents = isLoading
                      ? const <CountdownEvent>[]
                      : _filteredEvents(events);
                  return _buildMainContent(
                    context,
                    layout,
                    isLoading: isLoading,
                    events: events,
                    filteredEvents: filteredEvents,
                    persistentDetails: canShowPersistentDetail,
                    onOpenEvent: (event) => _showEventDetails(
                      event,
                      persistent: canShowPersistentDetail,
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );

    // Keep [mainColumn] in the same Row/Expanded slot whether the detail
    // pane is visible or not. Otherwise opening the calendar removes the Row
    // and returning to the list reparents the whole column, forcing the
    // header, toolbar, pet widget and 50k viewport to rebuild from scratch.
    final Widget content;
    if (canShowPersistentDetail || showTimelinePane) {
      content = Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: mainColumn),
          if (showPersistentDetail) ...[
            if (paneGap > 0)
              SizedBox(width: paneGap)
            else
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: Theme.of(context).colorScheme.outlineVariant
                    .withValues(alpha: 0.28),
              ),
            SizedBox(
              width: detailWidth,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (petWidget != null) ...[
                      petWidget,
                      const SizedBox(height: 12),
                    ],
                    Expanded(
                      child: AnimatedBuilder(
                        animation: Listenable.merge([
                          widget.controller,
                          _selectedEventId,
                        ]),
                        builder: (context, _) {
                          final events = widget.controller.events;
                          final selectedId = _selectedEventId.value;
                          final selectedEvent = selectedId == null
                              ? null
                              : _eventById(events, selectedId);
                          return _buildPersistentDetailPane(
                            context,
                            layout,
                            events: events,
                            selectedEvent: selectedEvent,
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
          if (showTimelinePane) ...[
            if (paneGap > 0)
              SizedBox(width: paneGap)
            else
              const SizedBox(width: 8),
            SizedBox(
              width: plan.timelinePaneWidth,
              child: _buildTimelinePane(
                context,
                layout,
                filteredEvents: _filteredEvents(widget.controller.events),
              ),
            ),
          ],
        ],
      );
    } else {
      content = mainColumn;
    }

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: layout.contentMaxWidth),
        child: content,
      ),
    );
  }

  Widget _buildMainContent(
    BuildContext context,
    ResponsiveLayout layout, {
    required bool isLoading,
    required List<CountdownEvent> events,
    required List<CountdownEvent> filteredEvents,
    bool persistentDetails = false,
    ValueChanged<CountdownEvent>? onOpenEvent,
  }) {
    if (isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    return Column(
      children: [
        if (events.isNotEmpty)
          _CountdownToolbar(
            searchController: _searchController,
            searchFocusNode: _searchFocusNode,
            query: _searchQuery,
            selectedFilter: _filter,
            counts: _filterCounts(events),
            sort: _sort,
            onQueryChanged: _onSearchChanged,
            onClearQuery: _clearSearch,
            onFilterChanged: _selectFilter,
            onSortChanged: _selectSort,
          ),
        if (layout.isWideSlab && events.isNotEmpty)
          _WideSlabOverviewStrip(
            events: filteredEvents,
            now: widget.controller.now,
            onOpenEvent: onOpenEvent,
          ),
        if (widget.controller.errorMessage case final message?)
          _ErrorNotice(
            message: message,
            onDismiss: widget.controller.hasReadError
                ? null
                : widget.controller.clearError,
            onRetry: widget.controller.hasReadError
                ? widget.controller.retryLoad
                : null,
          ),
        Expanded(
          child: events.isEmpty
              ? _EmptyState(
                  visualTheme: widget.visualTheme,
                  onCreate: widget.controller.canMutate ? _create : null,
                )
              : _view == _CountdownView.calendar
              ? _buildCalendarView(context, layout, filteredEvents)
              : _buildListView(
                  context,
                  filteredEvents,
                  columns: layout.useEventGrid ? layout.eventGridColumns : 1,
                  gridExtent: layout.eventGridExtent,
                  gridSpacing: layout.eventGridSpacing,
                  horizontalPadding: layout.isWideSlab
                      ? layout.wideSlab!.pageHorizontalPadding
                      : 16,
                  persistentDetails: persistentDetails,
                ),
        ),
      ],
    );
  }

  Widget _buildPersistentDetailPane(
    BuildContext context,
    ResponsiveLayout layout, {
    required List<CountdownEvent> events,
    required CountdownEvent? selectedEvent,
  }) {
    return Padding(
      padding: EdgeInsets.only(bottom: layout.floatingActionButtonBottomInset),
      child: KeyedSubtree(
        key: const ValueKey('countdown-detail-pane'),
        child: _CountdownDetailCard(
          key: ValueKey(
            selectedEvent == null
                ? 'countdown-detail-empty'
                : 'countdown-detail-${selectedEvent.id}',
          ),
          event: selectedEvent,
          nowListenable: _nowTicker,
          events: events,
          summaryCounts: _filterCounts(events),
          onEdit: selectedEvent == null ? null : () => _edit(selectedEvent),
          onDuplicate: selectedEvent == null
              ? null
              : () => _duplicate(selectedEvent),
          onCopySummary: selectedEvent == null
              ? null
              : () => _copySummary(selectedEvent),
          onTogglePinned: selectedEvent == null
              ? null
              : () => _togglePinned(selectedEvent),
          onDelete: selectedEvent == null
              ? null
              : () => _confirmDelete(selectedEvent),
        ),
      ),
    );
  }

  Widget _buildTimelinePane(
    BuildContext context,
    ResponsiveLayout layout, {
    required List<CountdownEvent> filteredEvents,
  }) {
    final theme = Theme.of(context);
    final sorted = _sortEvents(filteredEvents);
    final visible = sorted.take(24).toList(growable: false);
    return KeyedSubtree(
      key: const ValueKey('countdown-timeline-pane'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 14, 12, 8),
            child: Row(
              children: [
                Icon(
                  Icons.timeline_rounded,
                  size: 20,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '时间线',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Text(
                      '暂无事件',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : ListView.builder(
                    key: const ValueKey('countdown-timeline-list'),
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 96),
                    itemCount: visible.length,
                    itemBuilder: (context, index) {
                      final event = visible[index];
                      final status = event.statusAt(widget.controller.now);
                      return Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              _selectedEventId.value = event.id;
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Text(
                                    event.emoji,
                                    style: const TextStyle(fontSize: 20),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          event.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          _formatTarget(
                                            status.target,
                                            event.allDay,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  void _showEventDetails(CountdownEvent event, {required bool persistent}) {
    if (persistent) {
      _selectedEventId.value = event.id;
      return;
    }
    unawaited(_openEventDetailSheet(event));
  }

  Future<void> _openEventDetailSheet(CountdownEvent event) async {
    if (_detailSheetOpen || !mounted) {
      return;
    }
    _detailSheetOpen = true;
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: true,
        enableDrag: true,
        barrierColor: Colors.black.withValues(alpha: 0.2),
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 600),
        builder: (sheetContext) {
          void closeThen(VoidCallback action) {
            Navigator.of(sheetContext).pop();
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                action();
              }
            });
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.62,
            minChildSize: 0.4,
            maxChildSize: 0.92,
            builder: (context, scrollController) => Padding(
              padding: const EdgeInsets.all(12),
              child: LiquidGlassSurface(
                key: const ValueKey('event-detail-sheet'),
                borderRadius: BorderRadius.circular(30),
                elevation: 1.05,
                isolateBackdropGroup: true,
                child: _CountdownDetailCard(
                  event: event,
                  nowListenable: _nowTicker,
                  events: widget.controller.events,
                  scrollController: scrollController,
                  onEdit: () => closeThen(() => _edit(event)),
                  onDuplicate: () => closeThen(() => _duplicate(event)),
                  onCopySummary: () => closeThen(() => _copySummary(event)),
                  onTogglePinned: () => closeThen(() => _togglePinned(event)),
                  onDelete: () => closeThen(() => _confirmDelete(event)),
                ),
              ),
            ),
          );
        },
      );
    } finally {
      _detailSheetOpen = false;
    }
  }

  Widget _buildCreateAction() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        if (widget.musicVisualizerEnabled && widget.audioSession.isPlaying)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _buildGlobalMusicWaveform(context),
          ),
        MagneticPointer(
          maxTranslation: 5,
          maxPressTranslation: 4,
          child: TapBurst(
            color: widget.visualTheme.seedColor,
            enabled: widget.controller.canMutate,
            maxReach: 30,
            particleCount: 11,
            child: JellyButton(
              pressedScale: 0.94,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(999),
                  gradient: widget.visualTheme.gradient,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.42),
                    width: 0.9,
                  ),
                  boxShadow: <BoxShadow>[
                    BoxShadow(
                      color: widget.visualTheme.seedColor.withValues(
                        alpha: 0.38,
                      ),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.16),
                      blurRadius: 5,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: FloatingActionButton.extended(
                  key: const ValueKey('create-countdown'),
                  heroTag: 'create-countdown',
                  elevation: 0,
                  highlightElevation: 0,
                  disabledElevation: 0,
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.white,
                  onPressed: widget.controller.canMutate ? _create : null,
                  icon: const Icon(Icons.add_rounded),
                  label: const Text(
                    '新建倒数日',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.2,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGlobalMusicWaveform(BuildContext context) {
    final theme = Theme.of(context);
    final width = math.min(320.0, MediaQuery.sizeOf(context).width - 40);
    return Semantics(
      label: '正在播放声音效果，音乐律动条',
      child: SizedBox(
        key: const ValueKey('home-global-music-waveform'),
        width: width,
        child: LiquidGlassSurface(
          borderRadius: BorderRadius.circular(24),
          enableLensShader: true,
          enableSharedLens: true,
          // The waveform floats over the countdown list, so it owns a nested
          // backdrop group instead of sharing the list's non-overlapping key.
          isolateBackdropGroup: true,
          interactive: false,
          elevation: 0.72,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 6, 8),
            child: Row(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      size: 19,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ExcludeSemantics(
                        child: Text(
                          '正在播放',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.primary,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.6,
                            height: 1.0,
                          ),
                        ),
                      ),
                      const SizedBox(height: 5),
                      MusicWaveform(
                        key: const ValueKey('home-global-music-waveform-bars'),
                        seed: (widget.audioSession.currentPath ?? '').hashCode,
                        color: theme.colorScheme.primary,
                        isPlaying: true,
                        progress: widget.audioSession.progress,
                        progressListenable:
                            widget.audioSession.progressListenable,
                        height: 26,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                JellyButton(
                  child: LiquidGlassCapsule(
                    radius: 18,
                    child: IconButton(
                      key: const ValueKey('home-global-music-stop'),
                      tooltip: '停止声音效果',
                      onPressed: () => unawaited(widget.audioSession.stop()),
                      icon: const Icon(Icons.stop_rounded),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showOverview() async {
    if (_glassSettingsOpen) {
      return;
    }
    final events = widget.controller.events;
    final now = widget.controller.now;
    setState(() => _glassSettingsOpen = true);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: true,
        enableDrag: true,
        barrierColor: Colors.black.withValues(alpha: 0.18),
        backgroundColor: Colors.transparent,
        constraints: const BoxConstraints(maxWidth: 780),
        builder: (sheetContext) => Padding(
          padding: const EdgeInsets.all(12),
          child: LiquidGlassSurface(
            key: const ValueKey('countdown-overview-sheet'),
            borderRadius: BorderRadius.circular(30),
            enableLensShader: true,
            enableSharedLens: true,
            isolateBackdropGroup: true,
            interactive: false,
            elevation: 1.15,
            child: Material(
              color: Colors.transparent,
              child: CountdownOverviewSheet(
                events: events,
                now: now,
                onClose: () => Navigator.of(sheetContext).maybePop(),
              ),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _glassSettingsOpen = false);
      }
    }
  }

  Future<void> _showGlassSettings() async {
    if (_glassSettingsOpen) {
      return;
    }
    // Transfer the single real-lens budget from the list to the large settings
    // sheet. This is the closest counterpart to the reference's notification
    // glass while keeping only one off-screen shader layer alive.
    setState(() => _glassSettingsOpen = true);
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    try {
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        isDismissible: true,
        enableDrag: true,
        barrierColor: Colors.black.withValues(alpha: 0.18),
        backgroundColor: Colors.transparent,
        builder: (sheetContext) => Padding(
          padding: const EdgeInsets.all(12),
          child: LiquidGlassSurface(
            borderRadius: BorderRadius.circular(30),
            enableLensShader: true,
            enableSharedLens: true,
            isolateBackdropGroup: true,
            interactive: false,
            elevation: 1.15,
            child: Material(
              color: Colors.transparent,
              child: _GlassSettingsSheet(
                key: const ValueKey('glass-settings-sheet'),
                controller: widget.controller,
                dataHealthChecker: widget.dataHealthChecker,
                dataHealthRepairService: widget.dataHealthRepairService,
                initialTransparency: widget.glassTransparency,
                onChanged: widget.onGlassTransparencyChanged,
                onChangeStart: widget.onGlassTransparencyChangeStart,
                onChangeEnd: widget.onGlassTransparencyChangeEnd,
                backgroundPath: widget.backgroundPath,
                backgroundPresetId: widget.backgroundPresetId,
                onPickBackground: widget.onPickBackground,
                onResetBackground: widget.onResetBackground,
                onSelectBackgroundPreset: widget.onSelectBackgroundPreset,
                musicVisualizerEnabled: widget.musicVisualizerEnabled,
                onMusicVisualizerChanged: widget.onMusicVisualizerChanged,
                lensShaderEnabled: widget.lensShaderEnabled,
                onLensShaderEnabledChanged: widget.onLensShaderEnabledChanged,
                highPerformanceGpuEnabled: widget.highPerformanceGpuEnabled,
                actualHighPerformanceGpuEnabled:
                    widget.actualHighPerformanceGpuEnabled,
                highPerformanceGpuRestartRequired:
                    widget.highPerformanceGpuRestartRequired,
                onHighPerformanceGpuEnabledChanged:
                    widget.onHighPerformanceGpuEnabledChanged,
                initialLensIntensity: widget.lensIntensity,
                onLensIntensityChanged: widget.onLensIntensityChanged,
                onLensIntensityChangeStart: widget.onLensIntensityChangeStart,
                onLensIntensityChangeEnd: widget.onLensIntensityChangeEnd,
                visualTheme: widget.visualTheme,
                onVisualThemeChanged: widget.onVisualThemeChanged,
                cardToneMode: widget.cardToneMode,
                onCardToneModeChanged: widget.onCardToneModeChanged,
                cardDensity: widget.cardDensity,
                onCardDensityChanged: widget.onCardDensityChanged,
                buttonBounceEnabled: widget.buttonBounceEnabled,
                onButtonBounceEnabledChanged:
                    widget.onButtonBounceEnabledChanged,
                launchAtStartupService: widget.launchAtStartupService,
                onClose: () => Navigator.of(sheetContext).maybePop(),
              ),
            ),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _glassSettingsOpen = false);
      }
    }
  }

  void _trackHeroLens() {
    if (!_listScrollController.hasClients || !mounted) {
      return;
    }
    final count = widget.controller.events.length;
    if (count == 0) {
      return;
    }
    final nextIndex =
        (_listScrollController.offset / _estimatedCountdownCardExtent)
            .floor()
            .clamp(0, count - 1)
            .toInt();
    if (nextIndex != _heroLensIndex.value) {
      _heroLensIndex.value = nextIndex;
    }
  }

  Future<void> _showPetCompanion() async {
    if (_petCompanionOpen) {
      return;
    }
    setState(() => _petCompanionOpen = true);
    try {
      if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
        await showGeneralDialog<void>(
          context: context,
          barrierDismissible: true,
          barrierLabel: '关闭电子宠物',
          barrierColor: Colors.transparent,
          transitionDuration: const Duration(milliseconds: 180),
          pageBuilder: (context, _, _) => PetDesktopOverlay(
            controller: widget.petController,
            onClose: () => Navigator.of(context).maybePop(),
          ),
          transitionBuilder: (context, animation, _, child) => FadeTransition(
            opacity: CurvedAnimation(parent: animation, curve: Curves.easeOut),
            child: child,
          ),
        );
        return;
      }
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        barrierColor: Colors.black.withValues(alpha: 0.18),
        backgroundColor: Colors.transparent,
        builder: (context) => Padding(
          padding: const EdgeInsets.all(12),
          child: LiquidGlassSurface(
            borderRadius: BorderRadius.circular(30),
            child: PetCompanionSheet(controller: widget.petController),
          ),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _petCompanionOpen = false);
      } else {
        _petCompanionOpen = false;
      }
    }
  }

  CountdownTickIndex _tickIndexFor(List<CountdownEvent> events) {
    final cached = _tickIndex;
    if (cached != null && cached.canReuseFor(events)) {
      return cached;
    }
    final next = CountdownTickIndex(events);
    _tickIndex = next;
    return next;
  }

  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    if (!mounted || widget.controller.isLoading) {
      return;
    }
    final current = widget.controller.now;
    if (_nowTicker.value != current) {
      _nowTicker.value = current;
    }
    // A second tick already computed the ordered snapshot; reuse it instead
    // of sorting the list a second time for the same frame.
    final events = _tickEvents ?? widget.controller.events;
    _tickEvents = null;
    final tickIndex = _tickIndexFor(events);
    _queueCompletionRewards(events, tickIndex);
    final needsSecondUpdates = tickIndex.hasTimedEvents;
    _refreshTimer = Timer(
      needsSecondUpdates
          ? const Duration(seconds: 1)
          : const Duration(minutes: 1),
      _refreshDisplayedTime,
    );
  }

  void _refreshDisplayedTime() {
    if (!mounted) {
      return;
    }
    final current = widget.controller.now;
    final events = widget.controller.events;
    _tickEvents = events;
    _checkForCountdownCompletionSounds(current, events, _tickIndexFor(events));
    final minute = _minuteOf(current);
    if (minute != _lastStructuralMinute) {
      _lastStructuralMinute = minute;
      _tickEvents = null;
      widget.controller.refreshTime();
      return;
    }
    _scheduleRefresh();
  }

  DateTime _minuteOf(DateTime value) {
    return DateTime(
      value.year,
      value.month,
      value.day,
      value.hour,
      value.minute,
    );
  }

  /// Plays an event's chosen sound once when its current occurrence is
  /// crossed. The marker is in-memory on purpose: opening the app after an
  /// old event has elapsed must not replay stale alerts, while a running
  /// desktop/tray session still catches every live countdown completion.
  void _checkForCountdownCompletionSounds(
    DateTime now, [
    List<CountdownEvent>? events,
    CountdownTickIndex? tickIndex,
  ]) {
    final previous = _lastCompletionCheckAt;
    _lastCompletionCheckAt = now;
    if (now.isBefore(previous)) {
      // A manual system-clock rollback starts a new observation window rather
      // than making an already-fired occurrence play a second time.
      return;
    }

    final soundEvents =
        tickIndex?.soundEvents ??
        (events == null ? widget.controller.events : null);
    final candidates = soundEvents ?? events!;
    for (final event in candidates) {
      final path = event.soundPath;
      if (path == null) {
        continue;
      }
      final boundary = _completionBoundaryFor(event, previous);
      if (!boundary.isAfter(previous) || boundary.isAfter(now)) {
        continue;
      }
      final occurrenceId = '${event.id}@${boundary.toIso8601String()}';
      if (!_playedCompletionOccurrences.add(occurrenceId)) {
        continue;
      }
      unawaited(_playCompletionSound(event, path));
    }
  }

  DateTime _completionBoundaryFor(CountdownEvent event, DateTime reference) {
    final occurrence = event.effectiveTargetAt(reference);
    if (!event.allDay) {
      return occurrence;
    }
    // Match CountdownEvent's calendar-date semantics for all-day events.
    // A legacy/imported UTC flag must not shift the boundary by the local
    // UTC offset (which would play the sound hours early or late).
    return DateTime(occurrence.year, occurrence.month, occurrence.day);
  }

  Future<void> _playCompletionSound(CountdownEvent event, String path) async {
    try {
      // Completion is not a toggle. Using play avoids an arriving countdown
      // accidentally stopping its own sound if the user tapped the card just
      // before the timer crossed zero.
      await widget.audioSession.play(sourceId: event.id, path: path);
    } on Object catch (error) {
      debugPrint('Countdown completion sound failed for ${event.id}: $error');
      // Automatic effects should never interrupt countdown rendering, but a
      // visible diagnostic is useful when a user moved or deleted the file.
      if (mounted) {
        _showAudioFailureSnackBar(
          error is AudioPlaybackException
              ? error.userMessage
              : '到期声音播放失败，请重新导入声音文件',
          event: event,
        );
      }
    }
  }

  bool _handleHardwareKey(KeyEvent event) {
    if (event is! KeyDownEvent || !mounted) {
      return false;
    }
    if (_route != null && !_route!.isCurrent) {
      return false;
    }
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isControlPressed) {
      if (event.logicalKey == LogicalKeyboardKey.keyF) {
        _focusSearch();
        return true;
      }
      if (event.logicalKey == LogicalKeyboardKey.keyN &&
          widget.controller.canMutate) {
        unawaited(_create());
        return true;
      }
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        (_searchFocusNode.hasFocus || _searchQuery.isNotEmpty)) {
      _handleEscape();
      return true;
    }
    return false;
  }

  void _focusSearch() {
    if (!mounted || widget.controller.events.isEmpty) {
      return;
    }
    _searchFocusNode.requestFocus();
    final length = _searchController.text.length;
    _searchController.selection = TextSelection(
      baseOffset: 0,
      extentOffset: length,
    );
  }

  void _handleEscape() {
    if (_searchQuery.isEmpty && !_searchFocusNode.hasFocus) {
      return;
    }
    _searchFocusNode.unfocus();
    _clearSearch();
  }

  void _onSearchChanged(String value) {
    if (value == _searchQuery) {
      return;
    }
    _searchQueryNotifier.value = value;
    _heroLensIndex.value = 0;
    _listRenderLimit = EventPager.initialPageSize;
    _scrollListToTop();
  }

  void _clearSearch() {
    if (_searchQuery.isEmpty) {
      return;
    }
    _searchController.clear();
    _searchQueryNotifier.value = '';
    _heroLensIndex.value = 0;
    _listRenderLimit = EventPager.initialPageSize;
    _scrollListToTop();
  }

  void _selectFilter(_CountdownFilter filter) {
    if (_filter == filter) {
      return;
    }
    setState(() {
      _filter = filter;
      _heroLensIndex.value = 0;
      _listRenderLimit = EventPager.initialPageSize;
    });
    _scrollListToTop();
  }

  void _resetListFilters() {
    if (_searchQuery.isEmpty && _filter == _CountdownFilter.all) {
      return;
    }
    _searchController.clear();
    _searchFocusNode.unfocus();
    _searchQueryNotifier.value = '';
    setState(() {
      _filter = _CountdownFilter.all;
      _heroLensIndex.value = 0;
      _listRenderLimit = EventPager.initialPageSize;
    });
    _scrollListToTop();
  }

  ScrollController get _activeScrollController =>
      _view == _CountdownView.calendar
      ? _calendarScrollController
      : _listScrollController;

  void _scrollListToTop() {
    final controller = _activeScrollController;
    if (controller.hasClients) {
      controller.jumpTo(0);
    }
  }

  List<CountdownEvent> _filteredEvents(List<CountdownEvent> events) {
    if (identical(events, _filteredCacheSource) &&
        _filter == _filteredCacheFilter &&
        _searchQuery == _filteredCacheQuery) {
      return _filteredCacheResult;
    }
    final query = _searchQuery.trim().toLowerCase();
    final tokens = query.isEmpty
        ? const <String>[]
        : query
              .split(RegExp(r'\s+'))
              .where((token) => token.isNotEmpty)
              .toList(growable: false);
    final List<CountdownEvent> result;
    if (_filter == _CountdownFilter.all && tokens.isEmpty) {
      // controller.events is already in smart order; an unfiltered view must
      // not scan or copy 50k events on every notification.
      result = events;
    } else {
      final now = widget.controller.now;
      result = events
          .where((event) {
            CountdownStatus? status;
            if (_filter != _CountdownFilter.all) {
              status = event.statusAt(now);
              final matchesFilter = switch (_filter) {
                _CountdownFilter.all => true,
                _CountdownFilter.upcoming => !status.isPast,
                _CountdownFilter.today => status.isToday,
                _CountdownFilter.past => status.isPast,
                _CountdownFilter.pinned => event.isPinned,
              };
              if (!matchesFilter) {
                return false;
              }
            }
            if (tokens.isEmpty) {
              return true;
            }
            // Most searches match the title; avoid formatting dates or
            // evaluating status for every event on that fast path.
            final title = event.title.toLowerCase();
            if (tokens.every(title.contains)) {
              return true;
            }
            status ??= event.statusAt(now);
            final repeatLabel = event.repeatRule == RepeatRule.none
                ? ''
                : repeatRuleLabel(event.repeatRule);
            final haystack = <String>[
              event.title,
              event.note,
              event.emoji,
              _formatTarget(status.target, event.allDay),
              repeatLabel,
              ...event.milestones.map((milestone) => milestone.label),
            ].join('\n').toLowerCase();
            return tokens.every(haystack.contains);
          })
          .toList(growable: false);
    }
    _filteredCacheSource = events;
    _filteredCacheFilter = _filter;
    _filteredCacheQuery = _searchQuery;
    _filteredCacheResult = result;
    return result;
  }

  List<CountdownEvent> _sortEvents(List<CountdownEvent> events) {
    if (_sort == _CountdownSort.smart) {
      return events;
    }
    if (identical(events, _sortedCacheSource) && _sort == _sortedCacheSort) {
      return _sortedCacheResult;
    }
    final now = widget.controller.now;
    final List<CountdownEvent> sorted;
    switch (_sort) {
      case _CountdownSort.smart:
        return events;
      case _CountdownSort.nearest:
        // Decorate once: statusAt can roll a repeating occurrence and should
        // not be recomputed inside O(n log n) comparisons.
        final decorated =
            <({CountdownEvent event, CountdownStatus status})>[
              for (final event in events)
                (event: event, status: event.statusAt(now)),
            ]..sort((left, right) {
              if (left.status.isPast != right.status.isPast) {
                return left.status.isPast ? 1 : -1;
              }
              final targetOrder = left.status.isPast
                  ? right.status.target.compareTo(left.status.target)
                  : left.status.target.compareTo(right.status.target);
              if (targetOrder != 0) {
                return targetOrder;
              }
              return left.event.title.compareTo(right.event.title);
            });
        sorted = <CountdownEvent>[for (final item in decorated) item.event];
      case _CountdownSort.title:
        final decorated =
            <({CountdownEvent event, String title})>[
              for (final event in events)
                (event: event, title: event.title.toLowerCase()),
            ]..sort((left, right) {
              final titleOrder = left.title.compareTo(right.title);
              if (titleOrder != 0) {
                return titleOrder;
              }
              return left.event
                  .statusAt(now)
                  .target
                  .compareTo(right.event.statusAt(now).target);
            });
        sorted = <CountdownEvent>[for (final item in decorated) item.event];
      case _CountdownSort.newest:
        sorted = List<CountdownEvent>.of(events)
          ..sort((left, right) {
            final createdOrder = right.createdAt.compareTo(left.createdAt);
            return createdOrder != 0
                ? createdOrder
                : left.title.compareTo(right.title);
          });
      case _CountdownSort.color:
        sorted = List<CountdownEvent>.of(events)
          ..sort((left, right) {
            final colorOrder = left.colorValue.compareTo(right.colorValue);
            return colorOrder != 0
                ? colorOrder
                : left.title.compareTo(right.title);
          });
    }
    _sortedCacheSource = events;
    _sortedCacheSort = _sort;
    _sortedCacheResult = sorted;
    return sorted;
  }

  void _selectSort(_CountdownSort sort) {
    if (_sort == sort) {
      return;
    }
    setState(() {
      _sort = sort;
      _heroLensIndex.value = 0;
    });
    _scrollListToTop();
  }

  void _showCountdownView(_CountdownView next) {
    if (_view == next) {
      return;
    }
    // Keep each tab's independent scroll position. The list controller
    // remembers its last offset across remounts (resize or returning from
    // the calendar). For very large lists, remounting at a deep pixel offset
    // makes Flutter's variable-height SliverList build every leading card
    // once before reaching the target viewport; in that case return to the
    // top instead so switching stays bounded (measured ≈196 ms at 50k).
    if (_view == _CountdownView.list &&
        next == _CountdownView.calendar &&
        widget.controller.events.length >= _largeListTopResetThreshold) {
      _listScrollController.resetOnNextAttach();
    }
    setState(() => _view = next);
  }

  void _shiftCalendarMonth(int delta) {
    setState(() {
      _calendarMonth = DateTime(
        _calendarMonth.year,
        _calendarMonth.month + delta,
      );
      _selectedCalendarDay = null;
      _heroLensIndex.value = 0;
    });
    _scrollListToTop();
  }

  void _selectCalendarDay(DateTime day) {
    final normalized = DateTime(day.year, day.month, day.day);
    setState(() {
      if (_selectedCalendarDay != null &&
          _sameCalendarDay(_selectedCalendarDay!, normalized)) {
        _selectedCalendarDay = null;
      } else {
        _selectedCalendarDay = normalized;
      }
      _heroLensIndex.value = 0;
    });
    _scrollListToTop();
  }

  void _clearSelectedCalendarDay() {
    if (_selectedCalendarDay == null) {
      return;
    }
    setState(() {
      _selectedCalendarDay = null;
      _heroLensIndex.value = 0;
    });
    _scrollListToTop();
  }

  void _goToCalendarToday() {
    final now = widget.controller.now;
    setState(() {
      _calendarMonth = DateTime(now.year, now.month);
      _selectedCalendarDay = DateTime(now.year, now.month, now.day);
      _heroLensIndex.value = 0;
    });
    _scrollListToTop();
  }

  Widget _buildListView(
    BuildContext context,
    List<CountdownEvent> filteredEvents, {
    int columns = 1,
    double gridExtent = 336,
    double gridSpacing = 14,
    double horizontalPadding = 16,
    bool persistentDetails = false,
  }) {
    final visibleEvents = _sortEvents(filteredEvents);
    if (visibleEvents.isEmpty) {
      return _FilteredEmptyState(
        query: _searchQuery,
        filter: _filter,
        onReset: _resetListFilters,
      );
    }
    return _buildEventList(
      visibleEvents,
      key: const ValueKey('countdown-list'),
      columns: columns,
      gridExtent: gridExtent,
      gridSpacing: gridSpacing,
      horizontalPadding: horizontalPadding,
      persistentDetails: persistentDetails,
    );
  }

  Widget _buildEventList(
    List<CountdownEvent> events, {
    Key? key,
    Key? storageKey,
    ScrollController? controller,
    int columns = 1,
    double gridExtent = 336,
    double gridSpacing = 14,
    double horizontalPadding = 16,
    bool persistentDetails = false,
  }) {
    final densityGap = widget.cardDensity == GlassCardDensity.compact
        ? 10.0
        : 14.0;
    final scrollStorageKey =
        storageKey ?? const ValueKey<String>('countdown-event-scroll');
    final scrollController = controller ?? _listScrollController;
    final page = EventPager.slice(events, limit: _listRenderLimit);
    final visibleEvents = page.items;
    final hasMore = page.hasMore;
    final Widget scrollable;
    if (columns > 1) {
      scrollable = GridView.builder(
        key: scrollStorageKey,
        controller: scrollController,
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          6,
          horizontalPadding,
          124,
        ),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: columns,
          mainAxisSpacing: columns > 1 ? gridSpacing : densityGap,
          crossAxisSpacing: gridSpacing,
          mainAxisExtent: gridExtent,
        ),
        itemCount: visibleEvents.length + (hasMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= visibleEvents.length) {
            return _buildLoadMoreTile(page.totalCount, visibleEvents.length);
          }
          return _buildCountdownCard(
            visibleEvents[index],
            index,
            persistentDetails: persistentDetails,
          );
        },
      );
    } else {
      scrollable = ListView.separated(
        key: scrollStorageKey,
        controller: scrollController,
        padding: EdgeInsets.fromLTRB(
          horizontalPadding,
          6,
          horizontalPadding,
          124,
        ),
        itemBuilder: (context, index) {
          if (index >= visibleEvents.length) {
            return _buildLoadMoreTile(page.totalCount, visibleEvents.length);
          }
          return _buildCountdownCard(
            visibleEvents[index],
            index,
            persistentDetails: persistentDetails,
          );
        },
        itemCount: visibleEvents.length + (hasMore ? 1 : 0),
        separatorBuilder: (_, _) => SizedBox(height: densityGap),
      );
    }
    return KeyedSubtree(key: key, child: scrollable);
  }

  void _loadMoreEvents() {
    final total = _sortEvents(_filteredEvents(widget.controller.events)).length;
    setState(() {
      _listRenderLimit = EventPager.nextLimit(
        _listRenderLimit,
        totalCount: total,
      );
    });
  }

  Widget _buildLoadMoreTile(int totalCount, int visibleCount) {
    return Center(
      key: const ValueKey('countdown-load-more'),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: TextButton.icon(
          onPressed: _loadMoreEvents,
          icon: const Icon(Icons.expand_more_rounded),
          label: Text('再加载 $visibleCount / $totalCount'),
        ),
      ),
    );
  }

  Widget _buildCountdownCard(
    CountdownEvent event,
    int index, {
    bool persistentDetails = false,
  }) {
    return MouseRegion(
      key: ValueKey('countdown-hover-${event.id}'),
      // 只在进入另一张卡片时切换预算，移动鼠标不重建列表。
      onEnter: (_) {
        if (_heroLensIndex.value != index) {
          _heroLensIndex.value = index;
        }
      },
      child: StaggeredReveal(
        key: ValueKey('countdown-reveal-${event.id}'),
        index: index,
        child: SwipeActions(
          key: ValueKey('countdown-swipe-${event.id}'),
          leftActions: <SwipeAction>[
            SwipeAction(
              id: '${event.id}-duplicate',
              label: '复制',
              icon: Icons.copy_all_rounded,
              color: Color(event.colorValue),
              onPressed: () => _duplicate(event),
            ),
          ],
          rightActions: <SwipeAction>[
            SwipeAction(
              id: '${event.id}-pin',
              label: event.isPinned ? '取消置顶' : '置顶',
              icon: event.isPinned ? Icons.push_pin_outlined : Icons.push_pin,
              color: Theme.of(context).colorScheme.primary,
              onPressed: () => _togglePinned(event),
            ),
            SwipeAction(
              id: '${event.id}-delete',
              label: '删除',
              icon: Icons.delete_outline_rounded,
              color: const Color(0xFFC8423E),
              onPressed: () => _confirmDelete(event),
            ),
          ],
          child: ValueListenableBuilder<int>(
            valueListenable: _heroLensIndex,
            builder: (context, heroLensIndex, _) => PointerTilt(
              glowColor: event.coverImagePath != null
                  ? Colors.white
                  : Color(event.colorValue),
              child: CountdownCard(
                event: event,
                now: widget.controller.now,
                nowListenable: _nowTicker,
                // Exactly one visible card owns the runtime lens. As the user scrolls,
                // the budget follows the leading card instead of disappearing on every
                // card after index zero.
                enableLensShader:
                    !_glassSettingsOpen &&
                    !widget.audioSession.isPlaying &&
                    index == heroLensIndex,
                cardToneMode: widget.cardToneMode,
                compact: widget.cardDensity == GlassCardDensity.compact,
                onDelete: () => _confirmDelete(event),
                onEdit: () => _edit(event),
                onDuplicate: () => _duplicate(event),
                onCopySummary: () => _copySummary(event),
                onTogglePinned: () => _togglePinned(event),
                onShowDetails: () =>
                    _showEventDetails(event, persistent: persistentDetails),
                onPlaySound: event.soundPath == null
                    ? null
                    : () => _playSound(event),
                isSoundPlaying: widget.audioSession.isPlayingFor(event.id),
                audioProgress: widget.audioSession.progress,
                audioProgressListenable: widget.audioSession.progressListenable,
                showMusicVisualizer: widget.musicVisualizerEnabled,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarView(
    BuildContext context,
    ResponsiveLayout layout,
    List<CountdownEvent> filteredEvents,
  ) {
    final month = _calendarMonth;
    final year = month.year;
    final monthNumber = month.month;
    final daysInMonth = DateTime(year, monthNumber + 1, 0).day;
    final eventsByDay = <int, List<CountdownEvent>>{};
    final firstOccurrenceByEvent = <String, DateTime>{};
    final monthEvents = <CountdownEvent>[];

    final monthStart = DateTime(year, monthNumber, 1);
    for (final event in filteredEvents) {
      DateTime? firstOccurrence;
      void addIfOccurs(int day) {
        final occurrence = event.occurrenceOn(DateTime(year, monthNumber, day));
        if (occurrence == null) {
          return;
        }
        (eventsByDay[day] ??= <CountdownEvent>[]).add(event);
        firstOccurrence ??= occurrence;
      }

      // Check only candidate dates for each repeat rule instead of asking
      // every event about all 28-31 days. At 50k events that removes roughly
      // 1.5 million temporary DateTime allocations and wasted comparisons on
      // every calendar rebuild while keeping occurrenceOn as the source of
      // truth for month-end clamping and past-date filtering.
      switch (event.repeatRule) {
        case RepeatRule.none:
          if (event.targetAt.year == year &&
              event.targetAt.month == monthNumber) {
            addIfOccurs(event.targetAt.day);
          }
        case RepeatRule.weekly:
          final firstDay =
              1 + (event.targetAt.weekday - monthStart.weekday + 7) % 7;
          for (var day = firstDay; day <= daysInMonth; day += 7) {
            addIfOccurs(day);
          }
        case RepeatRule.monthly:
          addIfOccurs(event.targetAt.day.clamp(1, daysInMonth));
        case RepeatRule.yearly:
          if (event.targetAt.month == monthNumber) {
            addIfOccurs(event.targetAt.day.clamp(1, daysInMonth));
          }
      }
      final first = firstOccurrence;
      if (first != null) {
        firstOccurrenceByEvent[event.id] = first;
        monthEvents.add(event);
      }
    }

    final selectedDay = _selectedCalendarDay;
    final List<CountdownEvent> displayEvents;
    if (selectedDay != null) {
      displayEvents = _sortEvents(
        eventsByDay[selectedDay.day] ?? const <CountdownEvent>[],
      );
    } else if (_sort == _CountdownSort.smart) {
      displayEvents = List<CountdownEvent>.of(monthEvents)
        ..sort((left, right) {
          final occurrenceOrder = firstOccurrenceByEvent[left.id]!.compareTo(
            firstOccurrenceByEvent[right.id]!,
          );
          return occurrenceOrder != 0
              ? occurrenceOrder
              : left.title.compareTo(right.title);
        });
    } else {
      displayEvents = _sortEvents(monthEvents);
    }

    final now = widget.controller.now;
    final hasActiveFilters =
        _searchQuery.trim().isNotEmpty || _filter != _CountdownFilter.all;

    final calendarCard = Padding(
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
      child: CountdownCalendarCard(
        month: month,
        eventsByDay: eventsByDay,
        today: now,
        selectedDay: selectedDay,
        onSelectDay: _selectCalendarDay,
        onPreviousMonth: () => _shiftCalendarMonth(-1),
        onNextMonth: () => _shiftCalendarMonth(1),
        onToday: _goToCalendarToday,
      ),
    );
    final summary = Padding(
      padding: const EdgeInsets.fromLTRB(18, 0, 16, 6),
      child: _buildCalendarSummaryRow(
        selectedDay,
        eventsByDay,
        hasActiveFilters,
      ),
    );
    final emptyPane = hasActiveFilters
        ? _FilteredEmptyState(
            query: _searchQuery,
            filter: _filter,
            onReset: _resetListFilters,
          )
        : _CalendarEmptyArea(
            key: selectedDay == null
                ? const ValueKey('calendar-month-empty')
                : const ValueKey('calendar-day-empty'),
            title: selectedDay == null ? '这个月还没有安排倒数日' : '这一天没有倒数日',
            message: selectedDay == null
                ? '点击日历上的任意日期，就可以在那一天新建倒数日。'
                : '${selectedDay.month}月${selectedDay.day}日 ${countdownWeekdayLabel(selectedDay)} 还没有安排，点上方「在这天新建」试试。',
          );
    final eventsPane = displayEvents.isNotEmpty
        ? _buildEventList(
            displayEvents,
            key: const ValueKey('countdown-calendar-list'),
            storageKey: const PageStorageKey<String>(
              'countdown-calendar-list-scroll',
            ),
            controller: _calendarScrollController,
            persistentDetails: layout.showPersistentDetailPane,
          )
        : emptyPane;

    if (!layout.splitCalendarLayout) {
      if (layout.isHeightConstrained) {
        // A landscape phone can be 844dp wide yet only ~300dp of usable
        // content tall. Stacking a fixed-height month card above a nested list
        // overflows that budget, so the whole calendar becomes one scroll
        // surface instead of competing viewports.
        final densityGap = widget.cardDensity == GlassCardDensity.compact
            ? 10.0
            : 14.0;
        return SingleChildScrollView(
          key: const PageStorageKey<String>('countdown-calendar-list-scroll'),
          controller: _calendarScrollController,
          padding: const EdgeInsets.only(bottom: 124),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              calendarCard,
              summary,
              if (displayEvents.isNotEmpty)
                KeyedSubtree(
                  key: const ValueKey('countdown-calendar-list'),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                    child: Column(
                      children: [
                        for (
                          var index = 0;
                          index < displayEvents.length;
                          index++
                        ) ...[
                          if (index > 0) SizedBox(height: densityGap),
                          _buildCountdownCard(
                            displayEvents[index],
                            index,
                            persistentDetails: false,
                          ),
                        ],
                      ],
                    ),
                  ),
                )
              else
                SizedBox(height: 180, child: emptyPane),
            ],
          ),
        );
      }
      return Column(
        children: [
          calendarCard,
          summary,
          Expanded(child: eventsPane),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final calendarWidth = (constraints.maxWidth * 0.54)
            .clamp(300.0, 460.0)
            .toDouble();
        return Row(
          key: const ValueKey('calendar-split-layout'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: calendarWidth,
              child: SingleChildScrollView(
                key: const PageStorageKey<String>('calendar-month-pane-scroll'),
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [calendarCard, summary],
                ),
              ),
            ),
            VerticalDivider(
              width: 1,
              thickness: 1,
              color: Theme.of(context).colorScheme.outlineVariant
                  .withValues(alpha: 0.28),
            ),
            Expanded(
              child: KeyedSubtree(
                key: const ValueKey('calendar-events-pane'),
                child: eventsPane,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCalendarSummaryRow(
    DateTime? selectedDay,
    Map<int, List<CountdownEvent>> eventsByDay,
    bool hasActiveFilters,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final month = _calendarMonth;
    if (selectedDay != null) {
      final count = eventsByDay[selectedDay.day]?.length ?? 0;
      final compactButtonStyle = TextButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      );
      return Row(
        children: [
          Expanded(
            child: Text(
              '${selectedDay.month}月${selectedDay.day}日 ${countdownWeekdayLabel(selectedDay)} · $count 个倒数日',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 6),
          JellyButton(
            pressedScale: 0.94,
            child: LiquidGlassCapsule(
              elevation: 0.12,
              child: TextButton(
                key: const ValueKey('calendar-clear-day'),
                onPressed: _clearSelectedCalendarDay,
                style: compactButtonStyle.copyWith(
                  foregroundColor: WidgetStatePropertyAll<Color>(
                    colors.onSurface,
                  ),
                ),
                child: const Text('全月'),
              ),
            ),
          ),
          const SizedBox(width: 6),
          JellyButton(
            pressedScale: 0.94,
            child: LiquidGlassCapsule(
              tintColor: colors.primary.withValues(alpha: 0.2),
              elevation: 0.18,
              child: TextButton(
                key: const ValueKey('calendar-create-on-day'),
                onPressed: widget.controller.canMutate
                    ? () => unawaited(_create(presetDate: selectedDay))
                    : null,
                style: compactButtonStyle.copyWith(
                  foregroundColor: WidgetStatePropertyAll<Color>(
                    colors.onSurface,
                  ),
                ),
                child: const Text('在这天新建'),
              ),
            ),
          ),
        ],
      );
    }

    final arrangedDays = eventsByDay.length;
    return Row(
      children: [
        Expanded(
          child: Text(
            arrangedDays == 0
                ? '${month.month}月暂时还没有安排'
                : '${month.month}月有 $arrangedDays 个日期安排了倒数日 · 点击日期查看当天安排',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        if (hasActiveFilters) ...[
          const SizedBox(width: 6),
          TextButton(
            key: const ValueKey('calendar-clear-filters'),
            onPressed: _resetListFilters,
            style: TextButton.styleFrom(
              foregroundColor: colors.primary,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('清除筛选'),
          ),
        ],
      ],
    );
  }

  Map<_CountdownFilter, int> _filterCounts(List<CountdownEvent> events) {
    if (identical(events, _countsCacheSource)) {
      return _countsCacheResult;
    }
    final now = widget.controller.now;
    var upcoming = 0;
    var today = 0;
    var past = 0;
    var pinned = 0;
    for (final event in events) {
      final status = event.statusAt(now);
      if (status.isPast) {
        past += 1;
      } else {
        upcoming += 1;
      }
      if (status.isToday) {
        today += 1;
      }
      if (event.isPinned) {
        pinned += 1;
      }
    }
    final counts = <_CountdownFilter, int>{
      _CountdownFilter.all: events.length,
      _CountdownFilter.upcoming: upcoming,
      _CountdownFilter.today: today,
      _CountdownFilter.past: past,
      _CountdownFilter.pinned: pinned,
    };
    _countsCacheSource = events;
    _countsCacheResult = counts;
    return counts;
  }

  Future<void> _duplicate(CountdownEvent event) async {
    if (!_busyEventActionIds.add(event.id)) {
      return;
    }
    try {
      await _runMutation(
        () => widget.controller.duplicate(event.id),
        successMessage: '已创建副本',
      );
      if (mounted) {
        _resetListFilters();
      }
    } finally {
      _busyEventActionIds.remove(event.id);
    }
  }

  Future<CountdownEditorResult?> _openCountdownEditor({
    CountdownEvent? event,
    DateTime? presetDate,
  }) {
    final media = MediaQuery.of(context);
    final layout = AdaptiveDisplayEngine.resolve(
      windowSize: media.size,
      devicePixelRatio: media.devicePixelRatio,
      textScale: media.textScaler.scale(14) / 14,
      padding: media.padding,
      viewInsets: media.viewInsets,
      displayFeatures: media.displayFeatures,
      foldSnapshot: FoldableCapabilityScope.maybeCapabilityOf(
        context,
        listen: false,
      )?.snapshot,
      capabilitySnapshot: DeviceCapabilitySnapshotScope.maybeOf(
        context,
        listen: false,
      ),
    ).layout;
    final editor = CountdownEditorScreen(
      event: event,
      initialDate: widget.controller.now,
      presetDate: presetDate,
      coverPicker: widget.coverPicker,
      soundPicker: widget.soundPicker,
      audioPlayerFactory: widget.audioPlayerFactory,
      audioSession: widget.audioSession,
      musicVisualizerEnabled: widget.musicVisualizerEnabled,
    );
    if (!layout.usesEditorSidePanel) {
      return Navigator.of(context).push<CountdownEditorResult>(
        MaterialPageRoute<CountdownEditorResult>(builder: (_) => editor),
      );
    }
    final panelWidth = layout.editorPanelWidth;
    return Navigator.of(context).push<CountdownEditorResult>(
      PageRouteBuilder<CountdownEditorResult>(
        opaque: true,
        transitionDuration: const Duration(milliseconds: 220),
        reverseTransitionDuration: const Duration(milliseconds: 180),
        pageBuilder: (routeContext, _, _) => Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Color(0x38000000)),
            SafeArea(
              child: Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
                  child: SizedBox(
                    width: panelWidth,
                    child: Material(
                      key: const ValueKey('countdown-editor-side-panel'),
                      elevation: 18,
                      shadowColor: Colors.black54,
                      borderRadius: BorderRadius.circular(28),
                      clipBehavior: Clip.antiAlias,
                      color: Theme.of(routeContext).colorScheme.surface,
                      child: editor,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        transitionsBuilder: (_, animation, _, child) => SlideTransition(
          position: Tween<Offset>(begin: const Offset(1, 0), end: Offset.zero)
              .animate(
                CurvedAnimation(
                  parent: animation,
                  curve: Curves.easeOutCubic,
                  reverseCurve: Curves.easeInCubic,
                ),
              ),
          child: child,
        ),
      ),
    );
  }

  Future<void> _create({DateTime? presetDate}) async {
    if (_isOpeningEditor || !mounted) {
      return;
    }
    _isOpeningEditor = true;
    CountdownEditorResult? result;
    try {
      result = await _openCountdownEditor(presetDate: presetDate);
    } finally {
      // Only the route itself owns the open-editor lock. Persistence is
      // serialized by the controller, so a slow save must not swallow a tap
      // that opens another editor right after this route closes.
      _isOpeningEditor = false;
    }
    if (result == null || !mounted) {
      return;
    }
    final editorResult = result;

    var created = false;
    await _runMutation(() async {
      await widget.controller.add(
        title: editorResult.title,
        targetAt: editorResult.targetAt,
        allDay: editorResult.allDay,
        repeatRule: editorResult.repeatRule,
        emoji: editorResult.emoji,
        colorValue: editorResult.colorValue,
        note: editorResult.note,
        startAt: editorResult.startAt,
        milestones: editorResult.milestones,
        coverBytes: editorResult.coverBytes,
        coverExtension: editorResult.coverExtension,
        soundBytes: editorResult.soundBytes,
        soundExtension: editorResult.soundExtension,
        soundName: editorResult.soundName,
      );
      created = true;
    }, successMessage: '倒数日已创建');
    if (created) {
      // Pet rewards are best-effort and must never turn a saved countdown into
      // a creation failure. Reward failures are contained independently.
      unawaited(_awardCreatedCountdownReward());
    }
    if (mounted) {
      _resetListFilters();
    }
  }

  Future<void> _awardCreatedCountdownReward() async {
    try {
      await widget.petController.rewardForCountdownCreated();
    } on Object {
      // The countdown itself was saved; pet storage issues are reported in the
      // pet surfaces without mislabeling the countdown operation as failed.
    }
  }

  void _onPetControllerChanged() {
    if (!mounted) {
      return;
    }
    _queueCompletionRewards(widget.controller.events);
  }

  void _queueCompletionRewards(
    List<CountdownEvent> events, [
    CountdownTickIndex? tickIndex,
  ]) {
    if (_completionRewardSyncScheduled ||
        !mounted ||
        !widget.petController.canWrite) {
      return;
    }
    final now = widget.controller.now;
    // The steady-state per-second tick has no queued or in-flight rewards;
    // skip building a 50k-ID set before the cheap completed-event scan.
    if (_queuedCompletionRewardIds.isNotEmpty ||
        _inFlightCompletionRewardIds.isNotEmpty) {
      final eventIds = events.map((event) => event.id).toSet();
      // Keep IDs that are already inside an in-flight pet transaction even if
      // their event was deleted meanwhile; the ledger records the committed
      // reward independently from the event's current existence.
      _queuedCompletionRewardIds.removeWhere(
        (id) =>
            !eventIds.contains(id) &&
            !_inFlightCompletionRewardIds.contains(id),
      );
      if (_queuedCompletionRewardIds.isEmpty &&
          _inFlightCompletionRewardIds.isEmpty) {
        return;
      }
    }
    final excludedIds =
        _queuedCompletionRewardIds.isEmpty &&
            _inFlightCompletionRewardIds.isEmpty
        ? const <String>{}
        : <String>{
            ..._queuedCompletionRewardIds,
            ..._inFlightCompletionRewardIds,
          };
    final hasEligibleReward = (tickIndex ?? _tickIndexFor(events))
        .hasUnprocessedCompleted(
          now: now,
          completedIds: widget.petController.companion.completedCountdownIds,
          excludedIds: excludedIds,
        );
    if (!hasEligibleReward) {
      return;
    }
    _completionRewardSyncScheduled = true;
    // Never mutate pet state from build: defer to a microtask after the frame
    // finishes, then settle all newly completed events in ONE pet transaction.
    Future<void>.microtask(() {
      _completionRewardSyncScheduled = false;
      if (!mounted) {
        return;
      }
      _processCompletedCountdownRewards(widget.controller.events);
    });
  }

  void _processCompletedCountdownRewards(List<CountdownEvent> events) {
    if (!mounted || !widget.petController.canWrite) {
      return;
    }
    final now = widget.controller.now;
    final completedIds = widget.petController.companion.completedCountdownIds
        .toSet();
    final batchIds = <String>[];
    final titlesById = <String, String>{};
    for (final event in events) {
      if (!event.isCompletedAt(now) || completedIds.contains(event.id)) {
        continue;
      }
      // Keep each ID queued at most once while the batch save is in flight.
      if (_inFlightCompletionRewardIds.contains(event.id) ||
          !_queuedCompletionRewardIds.add(event.id)) {
        continue;
      }
      batchIds.add(event.id);
      titlesById[event.id] = event.title;
    }
    if (batchIds.isEmpty) {
      return;
    }
    unawaited(_commitCompletionRewardBatch(batchIds, titlesById));
  }

  Future<void> _commitCompletionRewardBatch(
    List<String> eventIds,
    Map<String, String> titlesById,
  ) async {
    _inFlightCompletionRewardIds.addAll(eventIds);
    try {
      final result = await widget.petController.rewardForCountdownCompletions(
        eventIds,
      );
      _queuedCompletionRewardIds.removeAll(eventIds);
      _inFlightCompletionRewardIds.removeAll(eventIds);
      if (!mounted) {
        return;
      }
      _showCompletionRewardSummary(result, titlesById);
    } on Object {
      // No pet state or ledger entry was committed. Releasing the IDs lets the
      // next scheduled refresh retry the same batch without partial rewards.
      _queuedCompletionRewardIds.removeAll(eventIds);
      _inFlightCompletionRewardIds.removeAll(eventIds);
    }
  }

  void _showCompletionRewardSummary(
    PetCompletionRewardResult result,
    Map<String, String> titlesById,
  ) {
    if (!mounted || !result.awardedAny) {
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) {
      return;
    }
    final String message;
    if (result.awardedEventIds.length == 1) {
      final eventId = result.awardedEventIds.single;
      final title = titlesById[eventId]?.trim() ?? '';
      message = title.isEmpty
          ? '完成奖励已发放，获得 ${result.coinsAwarded} 积分。'
          : '「$title」完成奖励已发放，获得 ${result.coinsAwarded} 积分。';
    } else {
      message =
          '已发放 ${result.awardedEventIds.length} 条倒数日完成奖励，'
          '共获得 ${result.coinsAwarded} 积分。';
    }
    // One merged, best-effort notification after persistence; reward success
    // never depends on whether this UI message can be displayed.
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _copySummary(CountdownEvent event) async {
    final status = event.statusAt(widget.controller.now);
    final title = event.title.trim().isEmpty ? '未命名倒数日' : event.title.trim();
    final String body;
    if (status.prefix == '就是今天' || status.prefix == '就是现在') {
      body = status.prefix;
    } else if (event.allDay) {
      body = '${status.prefix} ${status.value} ${status.unit}';
    } else {
      body = '${status.prefix} ${_formatClockStatus(status)}';
    }
    final summary = '$title：$body';
    await Clipboard.setData(ClipboardData(text: summary));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('已复制摘要：$summary')));
  }

  Future<void> _edit(CountdownEvent event) async {
    if (_isOpeningEditor || !mounted) {
      return;
    }
    _isOpeningEditor = true;
    final editEpoch = widget.controller.dataEpoch;
    CountdownEditorResult? result;
    try {
      result = await _openCountdownEditor(event: event);
    } finally {
      _isOpeningEditor = false;
    }
    if (result == null || !mounted) {
      return;
    }
    final editorResult = result;

    await _runMutation(
      () => widget.controller.update(
        event.copyWith(
          title: editorResult.title,
          targetAt: editorResult.targetAt,
          allDay: editorResult.allDay,
          repeatRule: editorResult.repeatRule,
          emoji: editorResult.emoji,
          colorValue: editorResult.colorValue,
          note: editorResult.note,
          startAt: editorResult.startAt,
          milestones: editorResult.milestones,
        ),
        coverBytes: editorResult.coverBytes,
        coverExtension: editorResult.coverExtension,
        removeCover: editorResult.removeCover,
        soundBytes: editorResult.soundBytes,
        soundExtension: editorResult.soundExtension,
        soundName: editorResult.soundName,
        removeSound: editorResult.removeSound,
        expectedDataEpoch: editEpoch,
      ),
      successMessage: '倒数日已更新',
    );
  }

  Future<void> _confirmDelete(CountdownEvent event) async {
    if (_isDeleteFlowActive || !mounted) {
      return;
    }
    _isDeleteFlowActive = true;
    try {
      var responded = false;
      final confirmed = await showDialog<bool>(
        context: context,
        barrierColor: Colors.black.withValues(alpha: 0.16),
        builder: (context) => Dialog(
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: LiquidGlassSurface(
            borderRadius: BorderRadius.circular(28),
            child: Padding(
              padding: const EdgeInsets.all(22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '删除倒数日？',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 12),
                  Text('“${event.title}”删除后可在底部提示条中撤销一次。'),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      JellyButton(
                        child: LiquidGlassCapsule(
                          child: TextButton(
                            onPressed: () {
                              if (responded) {
                                return;
                              }
                              responded = true;
                              Navigator.pop(context, false);
                            },
                            child: const Text('取消'),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      JellyButton(
                        glowColor: Theme.of(context).colorScheme.error,
                        child: LiquidGlassCapsule(
                          tintColor: Theme.of(context).colorScheme.error,
                          child: FilledButton(
                            onPressed: () {
                              if (responded) {
                                return;
                              }
                              responded = true;
                              Navigator.pop(context, true);
                            },
                            child: const Text('删除'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      if (confirmed != true || !mounted) {
        return;
      }
      final deleted = await _runMutation(
        () => widget.controller.deleteWithUndo(event.id),
        successMessage: '已删除「${event.title}」',
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: '撤销',
          onPressed: () => unawaited(_undoDelete()),
        ),
        onSnackBarClosed: (reason) {
          if (reason != SnackBarClosedReason.action) {
            widget.controller.discardDeletionUndo();
          }
        },
      );
      if (deleted && mounted && _selectedEventId.value == event.id) {
        _selectedEventId.value = null;
      }
    } finally {
      _isDeleteFlowActive = false;
    }
  }

  Future<void> _undoDelete() async {
    if (!mounted) {
      return;
    }
    await _runMutation(() async {
      final restored = await widget.controller.undoDelete();
      if (!restored) {
        throw const CountdownDataChangedException('数据已更新，无法撤销这次删除。');
      }
    }, successMessage: '已恢复删除的倒数日');
  }

  Future<void> _togglePinned(CountdownEvent event) async {
    if (!_busyEventActionIds.add(event.id)) {
      return;
    }
    try {
      await _runMutation(
        () => widget.controller.togglePinned(event.id),
        successMessage: event.isPinned ? '已取消置顶' : '已置顶',
      );
    } finally {
      _busyEventActionIds.remove(event.id);
    }
  }

  Future<void> _playSound(CountdownEvent event) async {
    final path = event.soundPath;
    if (path == null) {
      return;
    }
    try {
      await widget.audioSession.toggle(sourceId: event.id, path: path);
    } on Object catch (error) {
      if (mounted) {
        _showAudioFailureSnackBar(
          error is AudioPlaybackException ? error.userMessage : '播放失败，请稍后重试',
          event: event,
        );
      }
    }
  }

  void _showAudioFailureSnackBar(String message, {CountdownEvent? event}) {
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 6),
          action: event == null
              ? null
              : SnackBarAction(
                  label: '重新导入',
                  onPressed: () => unawaited(_edit(event)),
                ),
        ),
      );
  }

  void _onAudioSessionChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<bool> _runMutation(
    Future<void> Function() mutation, {
    required String successMessage,
    Duration duration = const Duration(seconds: 4),
    SnackBarAction? action,
    ValueChanged<SnackBarClosedReason>? onSnackBarClosed,
  }) async {
    try {
      await mutation();
      if (mounted) {
        final messenger = ScaffoldMessenger.of(context);
        messenger.hideCurrentSnackBar();
        final controller = messenger.showSnackBar(
          SnackBar(
            content: Text(successMessage),
            duration: duration,
            action: action,
          ),
        );
        if (onSnackBarClosed != null) {
          unawaited(controller.closed.then(onSnackBarClosed));
        }
      }
      return true;
    } on CountdownDataChangedException catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(error.message),
              duration: const Duration(seconds: 6),
            ),
          );
      }
      return false;
    } on Object catch (error) {
      final feedback = AppErrorFeedback.fromError(error);
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(feedback.message),
              action: feedback.retryable
                  ? SnackBarAction(
                      label: '重试',
                      onPressed: () => unawaited(
                        _runMutation(
                          mutation,
                          successMessage: successMessage,
                          duration: duration,
                          action: action,
                          onSnackBarClosed: onSnackBarClosed,
                        ),
                      ),
                    )
                  : null,
            ),
          );
      }
      return false;
    }
  }
}

class _HomeHeader extends StatelessWidget {
  const _HomeHeader({
    required this.visualTheme,
    required this.compact,
    required this.eventCount,
    required this.actions,
  });

  final GlassVisualTheme visualTheme;
  final bool compact;
  final int eventCount;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final subtitle = compact
        ? (eventCount == 0 ? '记录每一个期待' : '$eventCount 个期待在计时')
        : (eventCount == 0 ? '把值得期待的日子，放在手边' : '$eventCount 个期待，正在悄悄靠近');
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 14, 8),
      child: Row(
        key: const ValueKey('top-glass-control-group'),
        children: [
          GlassBrandBadge(
            size: 42,
            gradient: visualTheme.gradient,
            glowColor: visualTheme.seedColor,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '倒数日',
                    style: TextStyle(
                      color: colors.onSurface,
                      fontSize: compact ? 21 : 23,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                      height: 1.12,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: colors.onSurfaceVariant.withValues(alpha: 0.82),
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.05,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          ...actions,
        ],
      ),
    );
  }
}

/// Compact, independent home widget for the pet companion.
///
/// It deliberately stays separate from countdown cards and the search toolbar
/// so it never competes with the primary event information. Tapping it opens
/// the existing companion sheet/overlay; all reward and persistence logic lives
/// in [PetController].
class _PetHomeWidget extends StatelessWidget {
  const _PetHomeWidget({required this.controller, required this.onOpen});

  final PetController controller;
  final Future<void> Function() onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final pet = controller.companion;
        final loading = controller.isLoading;
        return LiquidGlassSurface(
          key: const ValueKey('home-pet-widget'),
          borderRadius: BorderRadius.circular(22),
          elevation: 0.4,
          interactive: true,
          child: InkWell(
            key: const ValueKey('home-pet-widget-open'),
            borderRadius: BorderRadius.circular(22),
            onTap: loading ? null : () => unawaited(onOpen()),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
              child: Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary.withValues(alpha: 0.14),
                    ),
                    child: SizedBox.square(
                      dimension: 38,
                      child: Icon(
                        Icons.pets_rounded,
                        size: 20,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loading ? '宠物伙伴' : '${pet.name} · Lv.${pet.level}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          loading
                              ? '正在醒来…'
                              : '${pet.coins} 金币 · 快乐 ${pet.happiness} · 精力 ${pet.energy}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Read-only detail presentation shared by the tablet detail column and the
/// phone draggable sheet. It renders the same event snapshot and dispatches
/// every mutation back to the single home State.
class _WideSlabOverviewStrip extends StatelessWidget {
  const _WideSlabOverviewStrip({
    required this.events,
    required this.now,
    this.onOpenEvent,
  });

  final List<CountdownEvent> events;
  final DateTime now;
  final ValueChanged<CountdownEvent>? onOpenEvent;

  @override
  Widget build(BuildContext context) {
    final sample = events.length > 500 ? events.take(500) : events;
    var todayCount = 0;
    for (final event in sample) {
      if (event.statusAt(now).isToday) {
        todayCount += 1;
      }
    }
    CountdownEvent? nearest;
    for (final event in events.take(200)) {
      if (!event.statusAt(now).isPast) {
        nearest = event;
        break;
      }
    }
    CountdownMilestone? nextMilestone;
    String? milestoneEventTitle;
    for (final event in events.take(1000)) {
      for (final milestone in event.milestones) {
        if (milestone.targetAt.isAfter(now)) {
          final current = nextMilestone;
          if (current == null ||
              milestone.targetAt.isBefore(current.targetAt)) {
            nextMilestone = milestone;
            milestoneEventTitle = event.title;
          }
        }
      }
    }
    final nearestEvent = nearest;
    return KeyedSubtree(
      key: const ValueKey('wide-slab-overview-strip'),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
        child: Row(
          children: [
            Expanded(
              child: _WideSlabMetric(
                label: '今日',
                value: '$todayCount 条',
                icon: Icons.wb_sunny_outlined,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _WideSlabMetric(
                label: '最近事件',
                value: nearestEvent?.title ?? '暂无',
                icon: Icons.upcoming_rounded,
                onTap: nearestEvent == null || onOpenEvent == null
                    ? null
                    : () => onOpenEvent!(nearestEvent),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _WideSlabMetric(
                label: '重要里程碑',
                value: nextMilestone == null
                    ? '暂无'
                    : '${nextMilestone.label}${milestoneEventTitle == null ? '' : ' · $milestoneEventTitle'}',
                icon: Icons.flag_outlined,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _WideSlabMetric extends StatelessWidget {
  const _WideSlabMetric({
    required this.label,
    required this.value,
    required this.icon,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final content = Container(
      constraints: const BoxConstraints(minHeight: 60),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.56,
        ),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (onTap == null) {
      return content;
    }
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: content,
      ),
    );
  }
}

class _CountdownDetailCard extends StatelessWidget {
  const _CountdownDetailCard({
    required this.event,
    required this.nowListenable,
    required this.events,
    this.summaryCounts,
    this.onEdit,
    this.onDuplicate,
    this.onCopySummary,
    this.onTogglePinned,
    this.onDelete,
    this.scrollController,
    super.key,
  });

  final CountdownEvent? event;
  final ValueListenable<DateTime> nowListenable;
  final List<CountdownEvent> events;

  /// Cached home filter counts. When present the empty detail pane reuses them
  /// instead of scanning every event on each adaptive-pane rebuild.
  final Map<_CountdownFilter, int>? summaryCounts;
  final VoidCallback? onEdit;
  final VoidCallback? onDuplicate;
  final VoidCallback? onCopySummary;
  final VoidCallback? onTogglePinned;
  final VoidCallback? onDelete;
  final ScrollController? scrollController;

  @override
  Widget build(BuildContext context) {
    final selected = event;
    if (selected == null) {
      return _buildEmptyState(context);
    }
    return ValueListenableBuilder<DateTime>(
      valueListenable: nowListenable,
      builder: (context, now, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final color = Color(selected.colorValue);
        final status = selected.statusAt(now);
        final countdownLine = selected.allDay
            ? '${status.prefix} ${status.value} ${status.unit}'
            : '${status.prefix} ${_formatClockStatus(status)}';
        return LiquidGlassSurface(
          key: const ValueKey('countdown-detail-surface'),
          borderRadius: BorderRadius.circular(26),
          elevation: 0.62,
          interactive: false,
          child: SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _EventEmojiBadge(
                      emoji: selected.emoji,
                      color: color,
                      size: 46,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            selected.title.trim().isEmpty
                                ? '未命名倒数日'
                                : selected.title.trim(),
                            key: ValueKey(
                              'countdown-detail-title-${selected.id}',
                            ),
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: colors.onSurface,
                              fontWeight: FontWeight.w800,
                              height: 1.18,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '目标 ${_formatTarget(status.target, selected.allDay)}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 7,
                  runSpacing: 7,
                  children: [
                    _DetailPill(
                      icon: Icons.hourglass_bottom_rounded,
                      label: countdownLine,
                      color: colors.primary,
                      key: ValueKey('countdown-detail-status-${selected.id}'),
                    ),
                    if (selected.isPinned)
                      const _DetailPill(
                        icon: Icons.push_pin_rounded,
                        label: '已置顶',
                        color: Color(0xFF8B5000),
                      ),
                    if (selected.repeatRule != RepeatRule.none)
                      _DetailPill(
                        icon: Icons.repeat_rounded,
                        label: repeatRuleLabel(selected.repeatRule),
                        color: colors.primary,
                      ),
                  ],
                ),
                if (selected.note.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    '备注',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    selected.note.trim(),
                    key: ValueKey('countdown-detail-note-${selected.id}'),
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurface,
                      height: 1.5,
                    ),
                  ),
                ],
                if (selected.milestones.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    '里程碑',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 5),
                  for (final milestone in selected.milestones.take(4))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Row(
                        children: [
                          Icon(Icons.flag_outlined, size: 15, color: color),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              '${milestone.label} · ${_formatTarget(milestone.targetAt, true)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
                const SizedBox(height: 16),
                Divider(
                  height: 1,
                  color: colors.outlineVariant.withValues(alpha: 0.35),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (onEdit != null)
                      _DetailActionButton(
                        key: ValueKey('detail-edit-${selected.id}'),
                        icon: Icons.edit_outlined,
                        label: '编辑',
                        onPressed: onEdit!,
                      ),
                    if (onDuplicate != null)
                      _DetailActionButton(
                        key: ValueKey('detail-duplicate-${selected.id}'),
                        icon: Icons.copy_all_rounded,
                        label: '复制',
                        onPressed: onDuplicate!,
                      ),
                    if (onTogglePinned != null)
                      _DetailActionButton(
                        key: ValueKey('detail-pin-${selected.id}'),
                        icon: selected.isPinned
                            ? Icons.push_pin_outlined
                            : Icons.push_pin_rounded,
                        label: selected.isPinned ? '取消置顶' : '置顶',
                        onPressed: onTogglePinned!,
                      ),
                    if (onCopySummary != null)
                      _DetailActionButton(
                        key: ValueKey('detail-copy-${selected.id}'),
                        icon: Icons.content_copy_rounded,
                        label: '复制摘要',
                        onPressed: onCopySummary!,
                      ),
                    if (onDelete != null)
                      _DetailActionButton(
                        key: ValueKey('detail-delete-${selected.id}'),
                        icon: Icons.delete_outline_rounded,
                        label: '删除',
                        foreground: colors.error,
                        onPressed: onDelete!,
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmptyState(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cached = summaryCounts;
    final int today;
    final int upcoming;
    final int pinned;
    if (cached != null) {
      today = cached[_CountdownFilter.today] ?? 0;
      upcoming = cached[_CountdownFilter.upcoming] ?? 0;
      pinned = cached[_CountdownFilter.pinned] ?? 0;
    } else {
      final now = nowListenable.value;
      var todayCount = 0;
      var upcomingCount = 0;
      var pinnedCount = 0;
      for (final item in events) {
        final status = item.statusAt(now);
        if (status.isToday) {
          todayCount += 1;
        }
        if (!status.isPast) {
          upcomingCount += 1;
        }
        if (item.isPinned) {
          pinnedCount += 1;
        }
      }
      today = todayCount;
      upcoming = upcomingCount;
      pinned = pinnedCount;
    }
    return LiquidGlassSurface(
      borderRadius: BorderRadius.circular(26),
      elevation: 0.46,
      interactive: false,
      child: SingleChildScrollView(
        controller: scrollController,
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primary.withValues(alpha: 0.12),
              ),
              child: SizedBox.square(
                dimension: 46,
                child: Icon(
                  Icons.article_outlined,
                  color: colors.primary,
                  size: 23,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              '选择一个倒数日',
              style: theme.textTheme.titleMedium?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              '点击倒数日卡片上的详情按钮，在这里查看目标日期、备注和里程碑。',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.45,
              ),
            ),
            const SizedBox(height: 18),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _DetailPill(
                  icon: Icons.today_rounded,
                  label: '今天 $today',
                  color: colors.primary,
                ),
                _DetailPill(
                  icon: Icons.upcoming_rounded,
                  label: '进行中 $upcoming',
                  color: const Color(0xFF006C4C),
                ),
                _DetailPill(
                  icon: Icons.push_pin_rounded,
                  label: '置顶 $pinned',
                  color: const Color(0xFF8B5000),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailPill extends StatelessWidget {
  const _DetailPill({
    required this.icon,
    required this.label,
    required this.color,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurface,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailActionButton extends StatelessWidget {
  const _DetailActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.foreground,
    super.key,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final Color? foreground;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final color = foreground ?? colors.onSurface;
    return JellyButton(
      child: LiquidGlassCapsule(
        elevation: 0.14,
        tintColor: foreground == null
            ? null
            : colors.error.withValues(alpha: 0.2),
        child: TextButton.icon(
          onPressed: onPressed,
          style: TextButton.styleFrom(
            foregroundColor: color,
            minimumSize: const Size(0, 38),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: Icon(icon, size: 17),
          label: Text(label),
        ),
      ),
    );
  }
}

enum _CountdownFilter { all, upcoming, today, past, pinned }

extension on _CountdownFilter {
  String get label => switch (this) {
    _CountdownFilter.all => '全部',
    _CountdownFilter.upcoming => '进行中',
    _CountdownFilter.today => '今天',
    _CountdownFilter.past => '已过去',
    _CountdownFilter.pinned => '置顶',
  };
}

/// Remembers the last pixel offset across Scrollable remounts (responsive
/// relayout, returning from calendar) without relying on PageStorage. A large
/// list can request one-shot reset-to-top to avoid SliverList's top-first
/// layout when restoring a deep offset.
class _RestoringScrollController extends ScrollController {
  double _rememberedOffset = 0;
  bool _discardNextDetach = false;
  final Map<ScrollPosition, VoidCallback> _offsetListeners =
      <ScrollPosition, VoidCallback>{};

  void resetOnNextAttach() {
    _rememberedOffset = 0;
    _discardNextDetach = true;
  }

  @override
  void attach(ScrollPosition position) {
    super.attach(position);
    void remember() {
      if (!_discardNextDetach && position.hasPixels) {
        _rememberedOffset = position.pixels;
      }
    }

    _offsetListeners[position] = remember;
    position.addListener(remember);
  }

  @override
  void detach(ScrollPosition position) {
    final listener = _offsetListeners.remove(position);
    if (listener != null) {
      position.removeListener(listener);
    }
    if (_discardNextDetach) {
      _discardNextDetach = false;
      _rememberedOffset = 0;
    } else if (position.hasPixels) {
      _rememberedOffset = position.pixels;
    }
    super.detach(position);
  }

  @override
  ScrollPosition createScrollPosition(
    ScrollPhysics physics,
    ScrollContext context,
    ScrollPosition? oldPosition,
  ) {
    return ScrollPositionWithSingleContext(
      physics: physics,
      context: context,
      initialPixels: oldPosition?.hasPixels ?? false
          ? oldPosition!.pixels
          : _rememberedOffset,
      keepScrollOffset: keepScrollOffset,
      oldPosition: oldPosition,
      debugLabel: debugLabel,
    );
  }
}

enum _CountdownView { list, calendar }

enum _CountdownSort { smart, nearest, title, newest, color }

extension on _CountdownSort {
  String get label => switch (this) {
    _CountdownSort.smart => '智能排序',
    _CountdownSort.nearest => '最近到期',
    _CountdownSort.title => '按名称',
    _CountdownSort.newest => '最近创建',
    _CountdownSort.color => '按颜色',
  };

  String get shortLabel => switch (this) {
    _CountdownSort.smart => '智能',
    _CountdownSort.nearest => '到期',
    _CountdownSort.title => '名称',
    _CountdownSort.newest => '最新',
    _CountdownSort.color => '颜色',
  };

  IconData get icon => switch (this) {
    _CountdownSort.smart => Icons.auto_awesome_rounded,
    _CountdownSort.nearest => Icons.schedule_rounded,
    _CountdownSort.title => Icons.sort_by_alpha_rounded,
    _CountdownSort.newest => Icons.fiber_new_rounded,
    _CountdownSort.color => Icons.palette_outlined,
  };
}

class _CountdownSortButton extends StatelessWidget {
  const _CountdownSortButton({required this.sort, required this.onChanged});

  final _CountdownSort sort;
  final ValueChanged<_CountdownSort> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return JellyButton(
      pressedScale: 0.94,
      child: LiquidGlassCapsule(
        elevation: 0.16,
        child: PopupMenuButton<_CountdownSort>(
          key: const ValueKey('countdown-sort-button'),
          tooltip: '排序方式：${sort.label}',
          padding: EdgeInsets.zero,
          onSelected: onChanged,
          itemBuilder: (context) => [
            for (final option in _CountdownSort.values)
              PopupMenuItem<_CountdownSort>(
                key: ValueKey('countdown-sort-${option.name}'),
                value: option,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: JellyButton(
                  child: LiquidGlassCapsule(
                    elevation: 0.1,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Icon(option.icon, size: 18),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Text(
                              option.label,
                              style: TextStyle(
                                fontWeight: option == sort
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          if (option == sort)
                            Icon(
                              Icons.check_rounded,
                              size: 17,
                              color: colors.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.swap_vert_rounded,
                  size: 17,
                  color: colors.onSurface,
                ),
                const SizedBox(width: 4),
                Text(
                  sort.shortLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.onSurface,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 1),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 17,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountdownToolbar extends StatelessWidget {
  const _CountdownToolbar({
    required this.searchController,
    required this.searchFocusNode,
    required this.query,
    required this.selectedFilter,
    required this.counts,
    required this.sort,
    required this.onQueryChanged,
    required this.onClearQuery,
    required this.onFilterChanged,
    required this.onSortChanged,
  });

  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final String query;
  final _CountdownFilter selectedFilter;
  final Map<_CountdownFilter, int> counts;
  final _CountdownSort sort;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClearQuery;
  final ValueChanged<_CountdownFilter> onFilterChanged;
  final ValueChanged<_CountdownSort> onSortChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final search = LiquidGlassCapsule(
      radius: 20,
      elevation: 0.38,
      child: SizedBox(
        height: 44,
        child: TextField(
          key: const ValueKey('countdown-search'),
          controller: searchController,
          focusNode: searchFocusNode,
          onChanged: onQueryChanged,
          textInputAction: TextInputAction.search,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurface,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
          decoration: InputDecoration(
            hintText: '搜索名称、备注或日期',
            hintStyle: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant.withValues(alpha: 0.7),
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
            prefixIcon: Icon(
              Icons.search_rounded,
              size: 20,
              color: colors.onSurfaceVariant.withValues(alpha: 0.86),
            ),
            prefixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 40,
            ),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    key: const ValueKey('clear-countdown-search'),
                    tooltip: '清空搜索',
                    padding: EdgeInsets.zero,
                    visualDensity: VisualDensity.compact,
                    iconSize: 18,
                    onPressed: onClearQuery,
                    icon: Icon(
                      Icons.close_rounded,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
            suffixIconConstraints: const BoxConstraints(
              minWidth: 38,
              minHeight: 40,
            ),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 11),
            isDense: true,
          ),
        ),
      ),
    );

    final filters = SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final filter in _CountdownFilter.values) ...[
            _FilterPill(
              filter: filter,
              count: counts[filter] ?? 0,
              selected: filter == selectedFilter,
              onTap: () => onFilterChanged(filter),
            ),
            if (filter != _CountdownFilter.values.last)
              const SizedBox(width: 7),
          ],
        ],
      ),
    );

    final sortButton = _CountdownSortButton(
      sort: sort,
      onChanged: onSortChanged,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth >= 620) {
            return Row(
              children: [
                SizedBox(width: 226, child: search),
                const SizedBox(width: 10),
                Expanded(child: filters),
                const SizedBox(width: 8),
                sortButton,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: search),
                  const SizedBox(width: 8),
                  sortButton,
                ],
              ),
              const SizedBox(height: 8),
              filters,
            ],
          );
        },
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.filter,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final _CountdownFilter filter;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = selected ? colors.onSurface : colors.onSurfaceVariant;
    return JellyButton(
      pressedScale: 0.94,
      child: LiquidGlassCapsule(
        tintColor: selected ? colors.primary.withValues(alpha: 0.24) : null,
        elevation: selected ? 0.48 : 0.12,
        child: InkWell(
          key: ValueKey('countdown-filter-${filter.name}'),
          borderRadius: BorderRadius.circular(999),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (selected) ...[
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary,
                    ),
                    child: const SizedBox.square(dimension: 6),
                  ),
                  const SizedBox(width: 6),
                ],
                Text(
                  filter.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: foreground,
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    height: 1.1,
                  ),
                ),
                const SizedBox(width: 5),
                Text(
                  '$count',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: foreground.withValues(alpha: 0.72),
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilteredEmptyState extends StatelessWidget {
  const _FilteredEmptyState({
    required this.query,
    required this.filter,
    required this.onReset,
  });

  final String query;
  final _CountdownFilter filter;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final trimmedQuery = query.trim();
    final queryRunes = trimmedQuery.runes;
    final displayQuery = queryRunes.length > 24
        ? '${String.fromCharCodes(queryRunes.take(24))}…'
        : trimmedQuery;
    final String message;
    if (displayQuery.isNotEmpty && filter != _CountdownFilter.all) {
      message = '没有找到同时符合「$displayQuery」和「${filter.label}」的倒数日。';
    } else if (displayQuery.isNotEmpty) {
      message = '没有找到包含「$displayQuery」的倒数日，换个关键词试试。';
    } else {
      message = '「${filter.label}」里暂时没有倒数日。';
    }
    return ListView(
      key: const ValueKey('countdown-filter-empty'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 124),
      children: [
        LiquidGlassSurface(
          borderRadius: BorderRadius.circular(28),
          elevation: 0.62,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 26),
            child: Column(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.primary.withValues(alpha: 0.14),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.22),
                    ),
                  ),
                  child: SizedBox.square(
                    dimension: 56,
                    child: Icon(
                      Icons.manage_search_rounded,
                      color: colors.primary,
                      size: 30,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  '没有匹配的倒数日',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 16),
                JellyButton(
                  child: LiquidGlassCapsule(
                    tintColor: colors.primary.withValues(alpha: 0.2),
                    child: TextButton(
                      key: const ValueKey('clear-countdown-filters'),
                      onPressed: onReset,
                      style: TextButton.styleFrom(
                        foregroundColor: colors.onSurface,
                        textStyle: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      child: const Text('清除搜索与筛选'),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _CalendarEmptyArea extends StatelessWidget {
  const _CalendarEmptyArea({
    required this.title,
    required this.message,
    super.key,
  });

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 124),
      children: [
        LiquidGlassSurface(
          borderRadius: BorderRadius.circular(24),
          elevation: 0.46,
          interactive: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 20),
            child: Column(
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: colors.primary.withValues(alpha: 0.13),
                  ),
                  child: SizedBox.square(
                    dimension: 46,
                    child: Icon(
                      Icons.event_note_rounded,
                      color: colors.primary,
                      size: 24,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class CountdownCard extends StatelessWidget {
  const CountdownCard({
    required this.event,
    required this.now,
    required this.nowListenable,
    this.enableLensShader = true,
    this.cardToneMode = CardToneMode.vivid,
    this.compact = false,
    required this.onEdit,
    this.onDuplicate,
    this.onCopySummary,
    required this.onDelete,
    required this.onTogglePinned,
    this.onShowDetails,
    required this.onPlaySound,
    required this.isSoundPlaying,
    this.audioProgress = 0,
    this.audioProgressListenable,
    required this.showMusicVisualizer,
    super.key,
  });

  final CountdownEvent event;
  final DateTime now;
  final ValueListenable<DateTime> nowListenable;
  final bool enableLensShader;
  final CardToneMode cardToneMode;
  final bool compact;
  final VoidCallback onEdit;
  final VoidCallback? onDuplicate;
  final VoidCallback? onCopySummary;
  final VoidCallback onDelete;
  final VoidCallback onTogglePinned;
  final VoidCallback? onShowDetails;
  final VoidCallback? onPlaySound;
  final bool isSoundPlaying;
  final double audioProgress;
  final ValueListenable<double>? audioProgressListenable;
  final bool showMusicVisualizer;

  @override
  Widget build(BuildContext context) {
    PerformanceDiagnosticsCenter.instance.recordWidgetRebuild('CountdownCard');
    final theme = Theme.of(context);
    final color = Color(event.colorValue);
    final status = event.statusAt(now);
    final hasCover = event.coverImagePath != null;
    final glassOpacity = LiquidGlassScope.opacityOf(context);
    final lensMix = LiquidGlassScope.lensMixOf(context);
    final heroLensActive =
        enableLensShader && LiquidGlassScope.shouldRunLensShaderOf(context);
    final coverGlassColor = Color.lerp(theme.colorScheme.surface, color, 0.14)!;
    // Cover artwork is an opaque image, so the global glass layer behind the
    // page cannot affect it. Once the glass is sufficiently solid, switch the
    // cover text to the normal surface foreground for readable contrast.
    final solidCoverGlass = hasCover && glassOpacity >= 0.84;
    final foreground = hasCover && !solidCoverGlass
        ? Colors.white
        : theme.colorScheme.onSurface;
    final mutedForeground = hasCover
        ? (solidCoverGlass
              ? theme.colorScheme.onSurfaceVariant
              : Colors.white.withValues(alpha: 0.86))
        : theme.colorScheme.onSurfaceVariant;
    final accent = hasCover && !solidCoverGlass ? Colors.white : color;
    // Large numerals use a slightly deepened ink so they stay crisp on the
    // clear glass body instead of washing out into the pastel backdrop.
    final valueInk = hasCover && !solidCoverGlass
        ? Colors.white
        : GlassDesign.accentInk(color, theme.colorScheme);
    final toneStrength = cardToneMode == CardToneMode.vivid ? 1.0 : 0.34;
    final coverTintOpacity = (0.018 + (0.982 * math.pow(glassOpacity, 4)))
        .clamp(0.018, 1.0)
        .toDouble();
    // A covered hero card needs a small material body too; otherwise an
    // opaque photo hides the convex image lens beneath a plastic-looking
    // colour wash. This remains below 10% at the clear endpoint.
    final heroCoverTintOpacity = heroLensActive
        ? math.max(coverTintOpacity, 0.055 + (0.04 * lensMix)).toDouble()
        : coverTintOpacity;
    return LiquidGlassSurface(
      key: ValueKey('countdown-liquid-glass-${event.id}'),
      borderRadius: GlassDesign.cardRadius,
      enableBlur: !hasCover,
      enableLensShader: enableLensShader && !hasCover,
      // Keep one expensive viewport-backed lens in the scrolling list. Other
      // cards retain the paint-only Fresnel layer without duplicating the
      // full background projection.
      enableSharedLens: enableLensShader && !hasCover,
      enableHoverLens: enableLensShader,
      interactive: true,
      elevation: compact ? 0.74 : 0.94,
      child: Stack(
        key: ValueKey('countdown-${event.id}'),
        children: [
          if (!hasCover)
            Positioned.fill(
              child: _DefaultCoverBackdrop(
                key: ValueKey('countdown-default-cover-${event.id}'),
                color: color,
                opacity: math.pow(glassOpacity, 0.55).toDouble() * toneStrength,
              ),
            ),
          if (event.coverImagePath case final path?)
            Positioned.fill(
              child: _CustomCoverGlassImage(
                path: path,
                fallbackColor: color,
                enableLensShader: enableLensShader,
              ),
            ),
          if (hasCover)
            const Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: <Color>[Color(0x08000000), Color(0x48000000)],
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: ColoredBox(
              key: ValueKey(
                hasCover
                    ? 'countdown-cover-glass-${event.id}'
                    : 'countdown-default-glass-${event.id}',
              ),
              color: coverGlassColor.withValues(
                alpha: hasCover
                    ? heroCoverTintOpacity
                    : coverTintOpacity * 0.16 * toneStrength,
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: GlassDesign.cardRadius,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Colors.white.withValues(alpha: hasCover ? 0.14 : 0.26),
                      Colors.white.withValues(alpha: 0.0),
                    ],
                    stops: const <double>[0, 0.46],
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: compact
                ? const EdgeInsets.fromLTRB(14, 12, 14, 14)
                : const EdgeInsets.fromLTRB(15, 15, 15, 17),
            child: DefaultTextStyle.merge(
              style: TextStyle(color: foreground),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final wideHeader = constraints.maxWidth >= 430;
                      final actions = _buildActions(
                        context,
                        foreground: foreground,
                        accent: accent,
                      );
                      final titleColumn = Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          JellyButton(
                            pressedScale: 0.97,
                            child: InkWell(
                              onTap: onEdit,
                              borderRadius: BorderRadius.circular(12),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        event.title,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.titleMedium
                                            ?.copyWith(
                                              color: foreground,
                                              fontSize: compact ? 15.5 : 16.5,
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: -0.15,
                                              height: 1.2,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 2),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      size: 19,
                                      color: mutedForeground,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 5),
                          _buildMeta(
                            theme,
                            status,
                            foreground,
                            mutedForeground,
                          ),
                        ],
                      );
                      final badge = _EventEmojiBadge(
                        emoji: event.emoji,
                        color: color,
                        size: compact ? 42 : 46,
                      );
                      if (wideHeader) {
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            badge,
                            const SizedBox(width: 12),
                            Expanded(child: titleColumn),
                            const SizedBox(width: 8),
                            actions,
                          ],
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              badge,
                              const SizedBox(width: 10),
                              Expanded(child: titleColumn),
                            ],
                          ),
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: actions,
                          ),
                        ],
                      );
                    },
                  ),
                  if (onPlaySound != null && showMusicVisualizer) ...[
                    SizedBox(height: compact ? 9 : 12),
                    MusicWaveform(
                      key: ValueKey('countdown-music-waveform-${event.id}'),
                      seed: event.id.hashCode,
                      color: hasCover ? Colors.white : accent,
                      isPlaying: isSoundPlaying,
                      progress: audioProgress,
                      progressListenable: audioProgressListenable,
                      height: compact ? 28 : 34,
                    ),
                  ],
                  SizedBox(height: compact ? 9 : 12),
                  _CountdownValue(
                    event: event,
                    nowListenable: nowListenable,
                    color: valueInk,
                  ),
                  if (event.progressAt(now) != null) ...[
                    SizedBox(height: compact ? 8 : 10),
                    ValueListenableBuilder<DateTime>(
                      valueListenable: nowListenable,
                      builder: (context, tickNow, _) {
                        final progress = event.progressAt(tickNow);
                        if (progress == null) {
                          return const SizedBox.shrink();
                        }
                        return _CountdownProgress(
                          key: ValueKey('countdown-progress-${event.id}'),
                          progress: progress,
                          foreground: foreground,
                          mutedForeground: mutedForeground,
                          accent: accent,
                          overCover: hasCover && !solidCoverGlass,
                        );
                      },
                    ),
                  ],
                  if (event.repeatRule == RepeatRule.none &&
                      event.milestones.isNotEmpty) ...[
                    SizedBox(height: compact ? 8 : 10),
                    _CountdownMilestoneStrip(
                      key: ValueKey('countdown-milestones-${event.id}'),
                      event: event,
                      nowListenable: nowListenable,
                      foreground: foreground,
                      mutedForeground: mutedForeground,
                      accent: accent,
                      overCover: hasCover && !solidCoverGlass,
                    ),
                  ],
                  if (event.note.trim().isNotEmpty) ...[
                    SizedBox(height: compact ? 8 : 10),
                    _CountdownNote(
                      key: ValueKey('countdown-note-${event.id}'),
                      note: event.note.trim(),
                      foreground: foreground,
                      mutedForeground: mutedForeground,
                      overCover: hasCover && !solidCoverGlass,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeta(
    ThemeData theme,
    CountdownStatus status,
    Color foreground,
    Color mutedForeground,
  ) {
    final target = _formatTarget(status.target, event.allDay);
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DecoratedBox(
          decoration: GlassDesign.softPill(foreground: foreground),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.event_outlined, color: mutedForeground, size: 14),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(
                    target,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: mutedForeground,
                      fontWeight: FontWeight.w600,
                      height: 1.1,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (event.repeatRule != RepeatRule.none)
          DecoratedBox(
            decoration: GlassDesign.softPill(
              foreground: foreground,
              tint: foreground,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
              child: Text(
                repeatRuleLabel(event.repeatRule),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: mutedForeground,
                  fontWeight: FontWeight.w600,
                  height: 1.1,
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildActions(
    BuildContext context, {
    required Color foreground,
    required Color accent,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (event.isPinned) ...[
          LiquidGlassCapsule(
            elevation: 0.12,
            child: Semantics(
              key: ValueKey('countdown-pinned-${event.id}'),
              label: '已置顶',
              child: ExcludeSemantics(
                child: SizedBox.square(
                  dimension: 40,
                  child: Icon(Icons.push_pin, size: 18, color: accent),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (onPlaySound != null) ...[
          JellyButton(
            glowColor: accent,
            child: LiquidGlassCapsule(
              elevation: 0.18,
              child: IconButton(
                key: ValueKey('countdown-play-sound-${event.id}'),
                tooltip: isSoundPlaying ? '停止声音效果' : '播放声音效果',
                onPressed: onPlaySound,
                icon: Icon(
                  isSoundPlaying
                      ? Icons.stop_circle_outlined
                      : Icons.volume_up_outlined,
                  color: accent,
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
        ],
        if (onShowDetails != null) ...[
          IconButton(
            key: ValueKey('countdown-details-${event.id}'),
            tooltip: '查看详情',
            onPressed: onShowDetails,
            style: IconButton.styleFrom(
              foregroundColor: foreground,
              backgroundColor: foreground.withValues(alpha: 0.09),
            ),
            icon: Icon(Icons.article_outlined, color: foreground),
          ),
          const SizedBox(width: 6),
        ],
        JellyButton(
          child: LiquidGlassCapsule(
            elevation: 0.18,
            child: PopupMenuButton<_EventAction>(
              key: ValueKey('countdown-more-actions-${event.id}'),
              tooltip: '更多操作',
              icon: Icon(Icons.more_horiz, color: foreground),
              onSelected: (action) {
                switch (action) {
                  case _EventAction.edit:
                    onEdit();
                  case _EventAction.duplicate:
                    onDuplicate?.call();
                  case _EventAction.copySummary:
                    onCopySummary?.call();
                  case _EventAction.pin:
                    onTogglePinned();
                  case _EventAction.delete:
                    onDelete();
                }
              },
              itemBuilder: (context) => [
                _glassMenuItem(
                  value: _EventAction.edit,
                  icon: Icons.edit_outlined,
                  label: '编辑',
                ),
                if (onDuplicate != null)
                  _glassMenuItem(
                    value: _EventAction.duplicate,
                    icon: Icons.copy_all_rounded,
                    label: '复制一份',
                  ),
                if (onCopySummary != null)
                  _glassMenuItem(
                    value: _EventAction.copySummary,
                    icon: Icons.content_copy_rounded,
                    label: '复制摘要',
                  ),
                _glassMenuItem(
                  value: _EventAction.pin,
                  icon: event.isPinned
                      ? Icons.push_pin_outlined
                      : Icons.push_pin,
                  label: event.isPinned ? '取消置顶' : '置顶',
                ),
                _glassMenuItem(
                  value: _EventAction.delete,
                  icon: Icons.delete_outline,
                  label: '删除',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  PopupMenuItem<_EventAction> _glassMenuItem({
    required _EventAction value,
    required IconData icon,
    required String label,
  }) {
    return PopupMenuItem<_EventAction>(
      value: value,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      child: JellyButton(
        child: LiquidGlassCapsule(
          elevation: 0.1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Icon(icon, size: 20),
                const SizedBox(width: 10),
                Text(label),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountdownMilestoneStrip extends StatelessWidget {
  const _CountdownMilestoneStrip({
    required this.event,
    required this.nowListenable,
    required this.foreground,
    required this.mutedForeground,
    required this.accent,
    required this.overCover,
    super.key,
  });

  final CountdownEvent event;
  final ValueListenable<DateTime> nowListenable;
  final Color foreground;
  final Color mutedForeground;
  final Color accent;
  final bool overCover;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<DateTime>(
      valueListenable: nowListenable,
      builder: (context, tickNow, _) {
        final total = event.milestones.length;
        final next = event.nextMilestoneAt(tickNow);
        final completed = event
            .completedMilestoneCountAt(tickNow)
            .clamp(0, total);
        final String trailing;
        if (next == null) {
          trailing = '已达成';
        } else {
          final remaining = CountdownEvent.daysUntilMilestone(next, tickNow);
          trailing = remaining <= 0 ? '今天' : '还有 $remaining 天';
        }
        return Semantics(
          label: next == null
              ? '里程碑已全部达成，已完成 $completed/$total'
              : '下一里程碑 ${next.label}，已完成 $completed/$total，$trailing',
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: foreground.withValues(alpha: overCover ? 0.15 : 0.065),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: accent.withValues(alpha: overCover ? 0.28 : 0.16),
                width: 0.8,
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    next == null
                        ? Icons.flag_circle_rounded
                        : Icons.flag_rounded,
                    size: 16,
                    color: accent,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          next == null ? '里程碑已全部达成' : '下一里程碑 · ${next.label}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: foreground,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          next == null
                              ? '已完成 $completed/$total'
                              : '${next.targetAt.month}月${next.targetAt.day}日 · 已完成 $completed/$total',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: mutedForeground,
                            fontSize: 10.5,
                            fontWeight: FontWeight.w500,
                            height: 1.15,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    trailing,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: accent,
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _CountdownNote extends StatelessWidget {
  const _CountdownNote({
    required this.note,
    required this.foreground,
    required this.mutedForeground,
    required this.overCover,
    super.key,
  });

  final String note;
  final Color foreground;
  final Color mutedForeground;
  final bool overCover;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: foreground.withValues(alpha: overCover ? 0.15 : 0.065),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: foreground.withValues(alpha: overCover ? 0.18 : 0.09),
          width: 0.8,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(
                Icons.sticky_note_2_outlined,
                size: 15,
                color: mutedForeground,
              ),
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                note,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: mutedForeground,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CountdownProgress extends StatelessWidget {
  const _CountdownProgress({
    required this.progress,
    required this.foreground,
    required this.mutedForeground,
    required this.accent,
    required this.overCover,
    super.key,
  });

  final double progress;
  final Color foreground;
  final Color mutedForeground;
  final Color accent;
  final bool overCover;

  @override
  Widget build(BuildContext context) {
    final percent = (progress * 100).round().clamp(0, 100);
    final theme = Theme.of(context);
    return Tooltip(
      message: '时间进度 $percent%',
      child: Semantics(
        label: '时间进度 $percent%',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.timelapse_rounded, size: 14, color: mutedForeground),
                const SizedBox(width: 5),
                Text(
                  '时间进度',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: mutedForeground,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    height: 1.1,
                  ),
                ),
                const Spacer(),
                Text(
                  '$percent%',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    fontFeatures: const <FontFeature>[
                      FontFeature.tabularFigures(),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(999),
              child: SizedBox(
                height: 5.5,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: foreground.withValues(
                          alpha: overCover ? 0.24 : 0.11,
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FractionallySizedBox(
                        widthFactor: progress.clamp(0.0, 1.0),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(999),
                            gradient: LinearGradient(
                              colors: <Color>[
                                accent.withValues(alpha: 0.7),
                                accent,
                              ],
                            ),
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EventEmojiBadge extends StatelessWidget {
  const _EventEmojiBadge({
    required this.emoji,
    required this.color,
    required this.size,
  });

  final String emoji;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(size * 0.34),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color.lerp(color, Colors.white, 0.64)!,
            Color.lerp(color, Colors.white, 0.22)!,
          ],
        ),
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.58),
          width: 0.8,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: color.withValues(alpha: 0.22),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: SizedBox.square(
        dimension: size,
        child: Center(
          child: Text(
            emoji,
            style: TextStyle(fontSize: size * 0.48, height: 1.0),
          ),
        ),
      ),
    );
  }
}

/// Applies the glass sample only inside the rounded cover card. Keeping the
/// BackdropFilter clipped to this local layer avoids the full-window black
/// surface issue seen on a few Windows GPU drivers while allowing an opaque
/// custom image to participate in the same blur/opacity control as the rest
/// of the app.
class _CustomCoverGlassImage extends StatelessWidget {
  const _CustomCoverGlassImage({
    required this.path,
    required this.fallbackColor,
    required this.enableLensShader,
  });

  final String path;
  final Color fallbackColor;
  final bool enableLensShader;

  @override
  Widget build(BuildContext context) {
    final status = checkCoverFileStatusCached(path);
    final image = status != CoverFileStatus.ok
        ? _MissingCoverPlaceholder(
            color: fallbackColor,
            label: status == CoverFileStatus.unreadable ? '封面文件损坏' : '封面文件已丢失',
          )
        : Image(
            image: memorySafeImageProvider(
              platformFileImage(path),
              maxWidth: memorySafeCoverWidth,
              maxHeight: memorySafeCoverHeight,
            ),
            fit: BoxFit.cover,
            excludeFromSemantics: true,
            errorBuilder: (_, _, _) =>
                _MissingCoverPlaceholder(color: fallbackColor, label: '封面无法读取'),
          );
    return LiquidGlassImageLens(
      key: ValueKey('countdown-cover-lens-$path'),
      radius: 28,
      enableLensShader: enableLensShader,
      child: image,
    );
  }
}

class _MissingCoverPlaceholder extends StatelessWidget {
  const _MissingCoverPlaceholder({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: color.withValues(alpha: 0.72),
      child: Align(
        alignment: Alignment.bottomRight,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.42),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.broken_image_outlined,
                    size: 14,
                    color: Colors.white,
                  ),
                  SizedBox(width: 4),
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DefaultCoverBackdrop extends StatelessWidget {
  const _DefaultCoverBackdrop({
    required this.color,
    required this.opacity,
    super.key,
  });

  final Color color;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The decorative cover is painted ABOVE the refracted backdrop. Keeping
    // its old 8–18% wash at 100% transparency hid the actual glass optics.
    // Fade only this decoration; event colors and custom cover paths remain.
    final decorationOpacity = opacity;
    final base = Color.lerp(
      scheme.surface,
      color,
      0.24,
    )!.withValues(alpha: 0.12 * decorationOpacity);
    final primary = Color.lerp(
      scheme.primaryContainer,
      color,
      0.42,
    )!.withValues(alpha: 0.18 * decorationOpacity);
    final tertiary = Color.lerp(
      scheme.tertiaryContainer,
      color,
      0.34,
    )!.withValues(alpha: 0.13 * decorationOpacity);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [base, primary, tertiary],
        ),
      ),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Positioned(
            top: -46,
            right: -30,
            child: _DefaultCoverOrb(
              color: color,
              size: 172,
              opacity: decorationOpacity,
            ),
          ),
          Positioned(
            bottom: -86,
            left: -54,
            child: _DefaultCoverOrb(
              color: scheme.tertiary,
              size: 228,
              opacity: decorationOpacity,
            ),
          ),
          Positioned(
            bottom: -36,
            right: -42,
            child: _DefaultCoverOrb(
              color: scheme.primary,
              size: 156,
              opacity: decorationOpacity * 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

class _DefaultCoverOrb extends StatelessWidget {
  const _DefaultCoverOrb({
    required this.color,
    required this.size,
    required this.opacity,
  });

  final Color color;
  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [
              color.withValues(alpha: 0.30 * opacity),
              color.withValues(alpha: 0),
            ],
          ),
        ),
      ),
    );
  }
}

class _CountdownValue extends StatefulWidget {
  const _CountdownValue({
    required this.event,
    required this.nowListenable,
    required this.color,
  });

  final CountdownEvent event;
  final ValueListenable<DateTime> nowListenable;
  final Color color;

  @override
  State<_CountdownValue> createState() => _CountdownValueState();
}

class _CountdownValueState extends State<_CountdownValue> {
  late DateTime _now;
  late String _signature;

  @override
  void initState() {
    super.initState();
    _now = widget.nowListenable.value;
    _signature = _signatureAt(_now);
    widget.nowListenable.addListener(_handleTick);
  }

  @override
  void didUpdateWidget(_CountdownValue oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.nowListenable != widget.nowListenable) {
      oldWidget.nowListenable.removeListener(_handleTick);
      widget.nowListenable.addListener(_handleTick);
    }
    if (oldWidget.nowListenable != widget.nowListenable ||
        oldWidget.event != widget.event) {
      _now = widget.nowListenable.value;
      _signature = _signatureAt(_now);
    }
  }

  @override
  void dispose() {
    widget.nowListenable.removeListener(_handleTick);
    super.dispose();
  }

  /// The second tick fires for every visible card. All-day cards only change
  /// once a day, so compare the rendered signature and skip rebuilding (and
  /// re-laying out) their countdown text while the label is unchanged.
  String _signatureAt(DateTime now) {
    final status = widget.event.statusAt(now);
    if (widget.event.allDay && status.isToday) {
      return 'today|${status.prefix}';
    }
    if (!widget.event.allDay) {
      final isNow = status.target.isAtSameMomentAs(now);
      return 'clock|${status.prefix}|$isNow|'
          '${isNow ? status.prefix : _formatClockStatus(status)}';
    }
    return 'day|${status.prefix}|${status.value}|${status.unit}';
  }

  void _handleTick() {
    final next = widget.nowListenable.value;
    final nextSignature = _signatureAt(next);
    if (nextSignature == _signature) {
      _now = next;
      return;
    }
    setState(() {
      _now = next;
      _signature = nextSignature;
    });
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: _buildValue(
        context,
        status: widget.event.statusAt(_now),
        now: _now,
      ),
    );
  }

  Widget _buildValue(
    BuildContext context, {
    required CountdownStatus status,
    required DateTime now,
  }) {
    final theme = Theme.of(context);
    final event = widget.event;
    final color = widget.color;
    if (event.allDay && status.isToday) {
      return SmoothCountdownText(
        status.prefix,
        key: ValueKey('status-${event.id}'),
        style: theme.textTheme.headlineMedium?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      );
    }
    if (!event.allDay) {
      final isNow = status.target.isAtSameMomentAs(now);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 5),
            child: Text(isNow ? '' : status.prefix),
          ),
          if (!isNow) const SizedBox(width: 8),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: SmoothCountdownText(
                isNow ? status.prefix : _formatClockStatus(status),
                key: ValueKey('status-${event.id}'),
                style: theme.textTheme.headlineLarge?.copyWith(
                  color: color,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  fontFeatures: const <FontFeature>[
                    FontFeature.tabularFigures(),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(status.prefix),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SmoothCountdownText(
              '${status.value}',
              key: ValueKey('status-${event.id}'),
              style: theme.textTheme.displayMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                height: 1,
                fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(status.unit),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({
    required this.onCreate,
    this.visualTheme = GlassVisualTheme.aurora,
  });

  final VoidCallback? onCreate;
  final GlassVisualTheme visualTheme;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: LiquidGlassSurface(
            borderRadius: GlassDesign.cardRadius,
            interactive: false,
            elevation: 0.82,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(26, 30, 26, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  GlassBrandBadge(
                    size: 66,
                    icon: Icons.hourglass_empty_rounded,
                    gradient: visualTheme.gradient,
                    glowColor: visualTheme.seedColor,
                  ),
                  const SizedBox(height: 20),
                  Text(
                    '还没有倒数日',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '记录生日、旅行、纪念日，重要时刻一眼就能看到。',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.5,
                    ),
                  ),
                  const SizedBox(height: 22),
                  JellyButton(
                    pressedScale: 0.94,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(999),
                        gradient: visualTheme.gradient,
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.42),
                          width: 0.8,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: visualTheme.seedColor.withValues(
                              alpha: 0.32,
                            ),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: FilledButton.icon(
                        onPressed: onCreate,
                        style: FilledButton.styleFrom(
                          backgroundColor: Colors.transparent,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 20,
                            vertical: 14,
                          ),
                        ),
                        icon: const Icon(Icons.add_rounded),
                        label: const Text(
                          '创建第一个倒数日',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ErrorNotice extends StatelessWidget {
  const _ErrorNotice({
    required this.message,
    required this.onDismiss,
    required this.onRetry,
  });

  final String message;
  final VoidCallback? onDismiss;
  final Future<void> Function()? onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return LiquidGlassSurface(
      borderRadius: BorderRadius.circular(24),
      tintColor: colors.error,
      interactive: false,
      elevation: 0.3,
      child: ListTile(
        leading: Icon(Icons.error_outline, color: colors.onErrorContainer),
        title: Text(message, style: TextStyle(color: colors.onErrorContainer)),
        trailing: onRetry != null
            ? JellyButton(
                child: LiquidGlassCapsule(
                  child: TextButton(
                    onPressed: onRetry,
                    child: const Text('重新读取'),
                  ),
                ),
              )
            : JellyButton(
                child: LiquidGlassCapsule(
                  child: IconButton(
                    onPressed: onDismiss,
                    tooltip: '关闭',
                    icon: const Icon(Icons.close),
                  ),
                ),
              ),
      ),
    );
  }
}

class _GlassSettingsSheet extends StatefulWidget {
  const _GlassSettingsSheet({
    required this.controller,
    this.dataHealthChecker,
    this.dataHealthRepairService,
    required this.initialTransparency,
    required this.onChanged,
    required this.onChangeStart,
    required this.onChangeEnd,
    required this.backgroundPath,
    required this.backgroundPresetId,
    required this.onPickBackground,
    required this.onResetBackground,
    required this.onSelectBackgroundPreset,
    required this.musicVisualizerEnabled,
    required this.onMusicVisualizerChanged,
    required this.lensShaderEnabled,
    required this.onLensShaderEnabledChanged,
    required this.highPerformanceGpuEnabled,
    this.actualHighPerformanceGpuEnabled,
    required this.highPerformanceGpuRestartRequired,
    required this.onHighPerformanceGpuEnabledChanged,
    required this.initialLensIntensity,
    required this.onLensIntensityChanged,
    required this.onLensIntensityChangeStart,
    required this.onLensIntensityChangeEnd,
    required this.visualTheme,
    required this.onVisualThemeChanged,
    required this.cardToneMode,
    required this.onCardToneModeChanged,
    required this.cardDensity,
    required this.onCardDensityChanged,
    required this.buttonBounceEnabled,
    required this.onButtonBounceEnabledChanged,
    required this.launchAtStartupService,
    required this.onClose,
    super.key,
  });

  final CountdownController controller;
  final DataHealthChecker? dataHealthChecker;
  final DataHealthRepairService? dataHealthRepairService;
  final double initialTransparency;
  final ValueChanged<double> onChanged;
  final VoidCallback onChangeStart;
  final ValueChanged<double> onChangeEnd;
  final String? backgroundPath;
  final String? backgroundPresetId;
  final Future<String?> Function() onPickBackground;
  final Future<bool> Function() onResetBackground;
  final Future<bool> Function(String? presetId) onSelectBackgroundPreset;
  final bool musicVisualizerEnabled;
  final ValueChanged<bool> onMusicVisualizerChanged;
  final bool lensShaderEnabled;
  final ValueChanged<bool> onLensShaderEnabledChanged;
  final bool highPerformanceGpuEnabled;
  final bool? actualHighPerformanceGpuEnabled;
  final bool highPerformanceGpuRestartRequired;
  final ValueChanged<bool> onHighPerformanceGpuEnabledChanged;
  final double initialLensIntensity;
  final ValueChanged<double> onLensIntensityChanged;
  final VoidCallback onLensIntensityChangeStart;
  final ValueChanged<double> onLensIntensityChangeEnd;
  final GlassVisualTheme visualTheme;
  final ValueChanged<GlassVisualTheme> onVisualThemeChanged;
  final CardToneMode cardToneMode;
  final ValueChanged<CardToneMode> onCardToneModeChanged;
  final GlassCardDensity cardDensity;
  final ValueChanged<GlassCardDensity> onCardDensityChanged;
  final bool buttonBounceEnabled;
  final ValueChanged<bool> onButtonBounceEnabledChanged;
  final LaunchAtStartupService launchAtStartupService;
  final VoidCallback onClose;

  @override
  State<_GlassSettingsSheet> createState() => _GlassSettingsSheetState();
}

class _GlassSettingsSheetState extends State<_GlassSettingsSheet> {
  late double _transparency;
  late bool _musicVisualizerEnabled;
  late bool _lensShaderEnabled;
  late bool _highPerformanceGpuEnabled;
  late bool _highPerformanceGpuEnabledAtLaunch;
  late bool _highPerformanceGpuRestartRequired;
  late double _lensIntensity;
  late GlassVisualTheme _visualTheme;
  late CardToneMode _cardToneMode;
  late GlassCardDensity _cardDensity;
  late bool _buttonBounceEnabled;
  String? _backgroundPath;
  String? _backgroundPresetId;
  bool _isPickingBackground = false;
  bool _isLaunchAtStartupEnabled = false;
  bool _isLoadingLaunchAtStartup = false;
  bool _isSavingLaunchAtStartup = false;
  bool _isDataTransferBusy = false;

  @override
  void initState() {
    super.initState();
    _transparency = widget.initialTransparency.clamp(0.0, 1.0).toDouble();
    _backgroundPath = widget.backgroundPath;
    _backgroundPresetId = widget.backgroundPresetId;
    _musicVisualizerEnabled = widget.musicVisualizerEnabled;
    _lensShaderEnabled = widget.lensShaderEnabled;
    _highPerformanceGpuEnabled = widget.highPerformanceGpuEnabled;
    _highPerformanceGpuEnabledAtLaunch =
        widget.highPerformanceGpuRestartRequired
        ? !widget.highPerformanceGpuEnabled
        : widget.highPerformanceGpuEnabled;
    _highPerformanceGpuRestartRequired =
        widget.highPerformanceGpuRestartRequired;
    _lensIntensity = widget.initialLensIntensity.clamp(0.0, 1.0).toDouble();
    _visualTheme = widget.visualTheme;
    _cardToneMode = widget.cardToneMode;
    _cardDensity = widget.cardDensity;
    _buttonBounceEnabled = widget.buttonBounceEnabled;
    if (widget.launchAtStartupService.isSupported) {
      _loadLaunchAtStartup();
    }
  }

  Future<void> _loadLaunchAtStartup() async {
    setState(() => _isLoadingLaunchAtStartup = true);
    try {
      final isEnabled = await widget.launchAtStartupService.isEnabled();
      if (mounted) {
        setState(() => _isLaunchAtStartupEnabled = isEnabled);
      }
    } on Object {
      // Keep the setting disabled if the Windows startup entry cannot be read.
    } finally {
      if (mounted) {
        setState(() => _isLoadingLaunchAtStartup = false);
      }
    }
  }

  Future<void> _runImportFlow() async {
    if (_isDataTransferBusy) {
      return;
    }
    setState(() => _isDataTransferBusy = true);
    try {
      await showCountdownImportFlow(context, widget.controller);
    } finally {
      if (mounted) {
        setState(() => _isDataTransferBusy = false);
      }
    }
  }

  Future<void> _runExportFlow() async {
    if (_isDataTransferBusy) {
      return;
    }
    setState(() => _isDataTransferBusy = true);
    try {
      await showCountdownExportFlow(context, widget.controller);
    } finally {
      if (mounted) {
        setState(() => _isDataTransferBusy = false);
      }
    }
  }

  Future<void> _runFullBackupImportFlow() async {
    if (_isDataTransferBusy) {
      return;
    }
    setState(() => _isDataTransferBusy = true);
    try {
      await showCountdownFullBackupImportFlow(context, widget.controller);
    } finally {
      if (mounted) {
        setState(() => _isDataTransferBusy = false);
      }
    }
  }

  Future<void> _runFullBackupExportFlow() async {
    if (_isDataTransferBusy) {
      return;
    }
    setState(() => _isDataTransferBusy = true);
    try {
      await showCountdownFullBackupExportFlow(context, widget.controller);
    } finally {
      if (mounted) {
        setState(() => _isDataTransferBusy = false);
      }
    }
  }

  Future<void> _runOrphanResourceCleanupFlow() async {
    if (_isDataTransferBusy) {
      return;
    }
    setState(() => _isDataTransferBusy = true);
    try {
      await showCountdownOrphanResourceCleanupFlow(context, widget.controller);
    } finally {
      if (mounted) {
        setState(() => _isDataTransferBusy = false);
      }
    }
  }

  void _openPerformanceDiagnostics() {
    if (!PerformanceDiagnosticsCenter.instance.isEnabled) {
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => const PerformanceDiagnosticsPage(),
      ),
    );
  }

  Future<void> _runDataHealthCheck() async {
    if (_isDataTransferBusy) {
      return;
    }
    final checker = widget.dataHealthChecker;
    if (checker == null) {
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('当前运行模式未启用本地数据健康检查')));
      return;
    }
    setState(() => _isDataTransferBusy = true);
    try {
      final report = await checker.check(
        events: widget.controller.events,
        hasReadError: widget.controller.hasReadError,
        readErrorMessage: widget.controller.errorMessage,
      );
      if (!mounted) {
        return;
      }
      await showCountdownDataHealthReport(
        context,
        report,
        repairService: widget.dataHealthRepairService,
        onRepairCompleted: _recheckAfterRepair,
      );
    } on Object catch (error) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text('数据健康检查失败：$error')));
      }
    } finally {
      if (mounted) {
        setState(() => _isDataTransferBusy = false);
      }
    }
  }

  Future<DataHealthReport?> _recheckAfterRepair(
    DataHealthRepairResult result,
  ) async {
    final checker = widget.dataHealthChecker;
    if (checker == null) {
      return result.postRepairReport;
    }
    return recheckCountdownDataHealthAfterRepair(
      controller: widget.controller,
      checker: checker,
    );
  }

  Future<void> _setLaunchAtStartup(bool enabled) async {
    if (_isLoadingLaunchAtStartup || _isSavingLaunchAtStartup) {
      return;
    }
    setState(() => _isSavingLaunchAtStartup = true);
    try {
      await widget.launchAtStartupService.setEnabled(enabled);
      if (mounted) {
        setState(() => _isLaunchAtStartupEnabled = enabled);
      }
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(content: Text('开机自启动设置失败，请重试')));
      }
    } finally {
      if (mounted) {
        setState(() => _isSavingLaunchAtStartup = false);
      }
    }
  }

  Future<void> _pickBackground() async {
    if (_isPickingBackground) {
      return;
    }
    setState(() => _isPickingBackground = true);
    try {
      final path = await widget.onPickBackground();
      if (mounted) {
        setState(() {
          _backgroundPath = path;
          if (path != null) {
            _backgroundPresetId = null;
          }
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingBackground = false);
      }
    }
  }

  Future<void> _resetBackground() async {
    if (_isPickingBackground) {
      return;
    }
    setState(() => _isPickingBackground = true);
    try {
      final succeeded = await widget.onResetBackground();
      if (mounted && succeeded) {
        setState(() {
          _backgroundPath = null;
          _backgroundPresetId = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isPickingBackground = false);
      }
    }
  }

  String get _backgroundSummary {
    if (_backgroundPath != null) {
      return '已使用自定义照片背景';
    }
    final preset = countdownBackgroundPresetById(_backgroundPresetId);
    if (preset != null) {
      return '当前为「${preset.label}」· ${preset.sourceLabel}';
    }
    return '当前为默认照片背景，也可以上传自己的照片';
  }

  Future<void> _selectBackgroundPreset(String? presetId) async {
    if (_isPickingBackground) {
      return;
    }
    final preset = countdownBackgroundPresetById(presetId);
    final succeeded = await widget.onSelectBackgroundPreset(preset?.id);
    if (!mounted || !succeeded) {
      return;
    }
    setState(() {
      _backgroundPath = null;
      _backgroundPresetId = preset?.id;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final percent = (_transparency * 100).round();
    final fallbackReason = LiquidGlassScope.forcedFallbackReasonOf(context);
    final shaderSupported = fallbackReason == null;
    final fallbackReasonText = fallbackReason == null
        ? null
        : LiquidGlassScope.fallbackReasonDescription(fallbackReason);
    final rendererChoiceDisablesHeavy =
        Platform.isWindows &&
        !_highPerformanceGpuEnabled &&
        !_highPerformanceGpuRestartRequired;
    final visualLensActive =
        _lensShaderEnabled && _transparency > 0 && _lensIntensity > 0;
    final description = switch (percent) {
      0 => '纯色玻璃',
      100 => 'iOS26 Beta1 极致透明',
      _ when visualLensActive => '透镜液态玻璃',
      _ => '液态玻璃',
    };
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(24, 18, 24, 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.64,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.blur_on_rounded, color: theme.colorScheme.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'iOS26 Beta1 液态玻璃',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  JellyButton(
                    child: LiquidGlassCapsule(
                      child: IconButton(
                        key: const ValueKey('close-glass-settings'),
                        tooltip: '关闭液态玻璃设置',
                        onPressed: widget.onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                '$percent% · $description',
                key: const ValueKey('glass-transparency-value'),
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '无刻度连续调节：纯色玻璃 → 液态玻璃 → Beta1 极致透明。',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              _JellyTransparencySlider(
                key: const ValueKey('glass-transparency-jelly'),
                child: LiquidGlassCapsule(
                  radius: 28,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: LiquidGlassSlider(
                      key: const ValueKey('glass-transparency-slider'),
                      min: 0,
                      max: 1,
                      value: _transparency,
                      semanticFormatterCallback: (value) =>
                          '${(value * 100).round()}% 透明度',
                      onChangeStart: (_) => widget.onChangeStart(),
                      onChanged: (value) {
                        setState(() => _transparency = value);
                        widget.onChanged(value);
                      },
                      onChangeEnd: (value) {
                        // A rapid gesture can deliver its final endpoint only
                        // through onChangeEnd. Keep the sheet's local value in
                        // sync with the persisted parent value in that case.
                        setState(() => _transparency = value);
                        widget.onChangeEnd(value);
                      },
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [Text('0% 纯色玻璃'), Spacer(), Text('100% 极致透明')],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '透镜折射强度 · ${(_lensIntensity * 100).round()}%',
                key: const ValueKey('lens-intensity-value'),
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                '独立控制背景放大与圆角折射；0% 保留玻璃材质但不执行透镜效果。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              _JellyTransparencySlider(
                key: const ValueKey('lens-intensity-jelly'),
                child: LiquidGlassCapsule(
                  radius: 28,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: LiquidGlassSlider(
                      key: const ValueKey('lens-intensity-slider'),
                      min: 0,
                      max: 1,
                      value: _lensIntensity,
                      semanticFormatterCallback: (value) =>
                          '${(value * 100).round()}% 透镜折射强度',
                      onChangeStart: (_) => widget.onLensIntensityChangeStart(),
                      onChanged: (value) {
                        setState(() => _lensIntensity = value);
                        widget.onLensIntensityChanged(value);
                      },
                      onChangeEnd: (value) {
                        // Mirror the final value locally for the same reason;
                        // otherwise the lens label can lag behind persistence.
                        setState(() => _lensIntensity = value);
                        widget.onLensIntensityChangeEnd(value);
                      },
                    ),
                  ),
                ),
              ),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Row(
                  children: [Text('0% 无透镜'), Spacer(), Text('100% 完整透镜')],
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.palette_outlined,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '界面风格',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '4 套液态玻璃主题、卡片色调与排版密度，点一下立即切换。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 430 ? 2 : 1;
                  final tileWidth =
                      (constraints.maxWidth - (columns - 1) * 8) / columns;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final option in GlassVisualTheme.values)
                        SizedBox(
                          width: tileWidth,
                          child: _ThemePresetTile(
                            key: ValueKey('visual-theme-${option.name}'),
                            visualTheme: option,
                            selected: _visualTheme == option,
                            onTap: () {
                              setState(() => _visualTheme = option);
                              widget.onVisualThemeChanged(option);
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Text(
                '卡片色调',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final mode in CardToneMode.values)
                    _AppearanceOptionPill(
                      key: ValueKey('card-tone-${mode.name}'),
                      label: mode.label,
                      caption: mode.caption,
                      accent: _visualTheme.seedColor,
                      selected: _cardToneMode == mode,
                      onTap: () {
                        setState(() => _cardToneMode = mode);
                        widget.onCardToneModeChanged(mode);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                '卡片密度',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final density in GlassCardDensity.values)
                    _AppearanceOptionPill(
                      key: ValueKey('card-density-${density.name}'),
                      label: density.label,
                      caption: density.caption,
                      accent: _visualTheme.seedColor,
                      selected: _cardDensity == density,
                      onTap: () {
                        setState(() => _cardDensity = density);
                        widget.onCardDensityChanged(density);
                      },
                    ),
                ],
              ),
              const SizedBox(height: 10),
              JellyButton(
                child: LiquidGlassCapsule(
                  radius: 26,
                  child: LiquidGlassSwitchTile(
                    key: const ValueKey('button-bounce-switch'),
                    secondary: const Icon(Icons.touch_app_rounded),
                    title: const Text('按钮回弹与动态交互'),
                    subtitle: const Text(
                      '按下收缩、磁吸跟随、粒子、卡片倾斜、滑动操作和入场动效；关闭后全部保持静止。',
                    ),
                    value: _buttonBounceEnabled,
                    onChanged: (enabled) {
                      setState(() => _buttonBounceEnabled = enabled);
                      widget.onButtonBounceEnabledChanged(enabled);
                    },
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (Platform.isWindows) ...[
                JellyButton(
                  child: LiquidGlassCapsule(
                    radius: 26,
                    child: LiquidGlassSwitchTile(
                      key: const ValueKey('high-performance-gpu-switch'),
                      secondary: const Icon(Icons.developer_board_rounded),
                      title: const Text('Windows 高性能 GPU 后端'),
                      subtitle: Text(
                        _highPerformanceGpuRestartRequired
                            ? _highPerformanceGpuEnabled
                                  ? '你已选择开启；完全退出并重新启动后，将启用重型 ShaderFilter 并重新检测设备能力。'
                                  : '你已选择关闭；本次仍使用当前后端，完全退出并重新启动后切换到低内存模式。'
                            : _highPerformanceGpuEnabled
                            ? widget.actualHighPerformanceGpuEnabled == false
                                  ? '用户选择：开启；设备使用兼容 GPU 后端，完整折射效果保留。'
                                  : shaderSupported
                                  ? '用户选择：开启；当前高性能后端运行中。此模式可能显著增加 GPU 与内存占用。'
                                  : '用户选择：开启；本次启动未通过实际能力检测，已强制使用兼容兜底。'
                            : '用户选择：关闭；当前使用低内存后端。开启后需完全退出并重启才会加载重型 GPU 后端。',
                      ),
                      value: _highPerformanceGpuEnabled,
                      onChanged: (enabled) {
                        setState(() {
                          _highPerformanceGpuEnabled = enabled;
                          _highPerformanceGpuRestartRequired =
                              enabled != _highPerformanceGpuEnabledAtLaunch;
                        });
                        widget.onHighPerformanceGpuEnabledChanged(enabled);
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              JellyButton(
                child: LiquidGlassCapsule(
                  radius: 26,
                  child: LiquidGlassSwitchTile(
                    key: const ValueKey('lens-shader-switch'),
                    secondary: Icon(
                      rendererChoiceDisablesHeavy
                          ? Icons.tune_rounded
                          : shaderSupported
                          ? Icons.lens_blur_rounded
                          : Icons.warning_amber_rounded,
                    ),
                    title: const Text('液态玻璃折射'),
                    subtitle: Text(
                      !_lensShaderEnabled
                          ? '用户选择：关闭；保留基础材质，停止背景折射与色散。'
                          : !shaderSupported
                          ? '用户选择：开启；实际状态：已强制降级。原因：$fallbackReasonText。偏好已保留，设备能力恢复后会自动重试。'
                          : _lensIntensity <= 0
                          ? '已开启，当前折射强度为 0%；拖动强度滑块可实时预览。'
                          : '已开启：卡片、按钮、开关与滑块共用真实背景折射。',
                    ),
                    value: _lensShaderEnabled,
                    onChanged: (enabled) {
                      setState(() => _lensShaderEnabled = enabled);
                      widget.onLensShaderEnabledChanged(enabled);
                    },
                  ),
                ),
              ),
              if (widget.launchAtStartupService.isSupported) ...[
                const SizedBox(height: 10),
                JellyButton(
                  child: LiquidGlassCapsule(
                    radius: 26,
                    child: LiquidGlassSwitchTile(
                      key: const ValueKey('launch-at-startup-switch'),
                      title: const Text('开机自启动'),
                      subtitle: Text(
                        _isLoadingLaunchAtStartup
                            ? '正在读取设置…'
                            : '登录 Windows 后自动启动倒数日。',
                      ),
                      value: _isLaunchAtStartupEnabled,
                      onChanged:
                          _isLoadingLaunchAtStartup || _isSavingLaunchAtStartup
                          ? null
                          : _setLaunchAtStartup,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.wallpaper_rounded,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '背景图库',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '内置 ${countdownBackgroundPresets.length} 张来自高星 GitHub 开源仓库的壁纸'
                '（MIT / CC0），点一下立即切换；也可以继续上传自己的照片。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 520
                      ? 4
                      : constraints.maxWidth >= 360
                      ? 3
                      : 2;
                  final tileWidth =
                      (constraints.maxWidth - (columns - 1) * 10) / columns;
                  return Wrap(
                    key: const ValueKey('background-preset-gallery'),
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      SizedBox(
                        width: tileWidth,
                        child: _BackgroundPresetCard(
                          key: const ValueKey('background-preset-default'),
                          label: '默认照片',
                          image: memorySafeImageProvider(
                            const AssetImage(
                              'assets/images/default_background.png',
                            ),
                            maxWidth: 256,
                            maxHeight: 160,
                          ),
                          sourceLabel: '内置',
                          selected:
                              _backgroundPath == null &&
                              _backgroundPresetId == null,
                          onTap: _isPickingBackground
                              ? null
                              : () => unawaited(_selectBackgroundPreset(null)),
                        ),
                      ),
                      for (final preset in countdownBackgroundPresets)
                        SizedBox(
                          width: tileWidth,
                          child: _BackgroundPresetCard(
                            key: ValueKey('background-preset-${preset.id}'),
                            label: preset.label,
                            image: memorySafeImageProvider(
                              AssetImage(preset.assetPath),
                              maxWidth: 256,
                              maxHeight: 160,
                            ),
                            sourceLabel: preset.sourceLabel,
                            selected:
                                _backgroundPath == null &&
                                _backgroundPresetId == preset.id,
                            onTap: _isPickingBackground
                                ? null
                                : () => unawaited(
                                    _selectBackgroundPreset(preset.id),
                                  ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              LiquidGlassCapsule(
                radius: 26,
                child: ListTile(
                  leading: _BackgroundThumbnail(
                    path: _backgroundPath,
                    preset: _backgroundPath == null
                        ? countdownBackgroundPresetById(_backgroundPresetId)
                        : null,
                  ),
                  title: const Text('自定义背景'),
                  subtitle: Text(_backgroundSummary),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  JellyButton(
                    child: LiquidGlassCapsule(
                      tintColor: theme.colorScheme.primary,
                      child: TextButton.icon(
                        key: const ValueKey('custom-background-picker'),
                        onPressed: _isPickingBackground
                            ? null
                            : _pickBackground,
                        icon: _isPickingBackground
                            ? const SizedBox.square(
                                dimension: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.add_photo_alternate_outlined),
                        label: const Text('选择照片'),
                      ),
                    ),
                  ),
                  if (_backgroundPath != null)
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton.icon(
                          key: const ValueKey('reset-custom-background'),
                          onPressed: _isPickingBackground
                              ? null
                              : _resetBackground,
                          icon: const Icon(Icons.restart_alt_rounded),
                          label: const Text('恢复默认'),
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Icon(
                    Icons.swap_horizontal_circle_outlined,
                    size: 20,
                    color: theme.colorScheme.primary,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '数据迁移与备份',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '导出全部或按分类、目标日期筛选的事件为 JSON；导入会先校验 schemaVersion 与 SHA-256 摘要，'
                '预览确认后才写入，并在导入前自动备份。兼容旧版 schemaVersion 1 文件。\n'
                '完整备份（.cdbak）会额外打包封面和音频，并分别计算 SHA-256；导入采用暂存与事务日志，'
                '失败自动回滚，不破坏原有数据。\n'
                '数据健康检查为只读：核对事件文件、备份、临时/暂存文件和资源引用，不会自动修复或删除任何文件。\n'
                '“扫描无用资源”只做预览，确认后才删除没有被任何事件引用的封面或音频。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  JellyButton(
                    child: LiquidGlassCapsule(
                      tintColor: theme.colorScheme.primary,
                      child: TextButton.icon(
                        key: const ValueKey('open-export-dialog-button'),
                        onPressed: _isDataTransferBusy ? null : _runExportFlow,
                        icon: const Icon(Icons.file_download_outlined),
                        label: const Text('导出 JSON 数据'),
                      ),
                    ),
                  ),
                  JellyButton(
                    child: LiquidGlassCapsule(
                      child: TextButton.icon(
                        key: const ValueKey('open-import-dialog-button'),
                        onPressed: _isDataTransferBusy ? null : _runImportFlow,
                        icon: const Icon(Icons.file_upload_outlined),
                        label: const Text('导入 JSON 数据'),
                      ),
                    ),
                  ),
                  if (widget.dataHealthChecker != null)
                    JellyButton(
                      child: LiquidGlassCapsule(
                        tintColor: theme.colorScheme.tertiary,
                        child: TextButton.icon(
                          key: const ValueKey('data-health-check-button'),
                          onPressed: _isDataTransferBusy
                              ? null
                              : _runDataHealthCheck,
                          icon: const Icon(Icons.health_and_safety_outlined),
                          label: const Text('检查数据健康'),
                        ),
                      ),
                    ),
                  if (widget.controller.supportsFullBackup) ...[
                    JellyButton(
                      child: LiquidGlassCapsule(
                        tintColor: theme.colorScheme.primary,
                        child: TextButton.icon(
                          key: const ValueKey('export-full-backup-button'),
                          onPressed: _isDataTransferBusy
                              ? null
                              : _runFullBackupExportFlow,
                          icon: const Icon(Icons.inventory_2_outlined),
                          label: const Text('导出完整备份 (.cdbak)'),
                        ),
                      ),
                    ),
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton.icon(
                          key: const ValueKey('import-full-backup-button'),
                          onPressed: _isDataTransferBusy
                              ? null
                              : _runFullBackupImportFlow,
                          icon: const Icon(Icons.settings_backup_restore),
                          label: const Text('导入完整备份 (.cdbak)'),
                        ),
                      ),
                    ),
                    JellyButton(
                      child: LiquidGlassCapsule(
                        child: TextButton.icon(
                          key: const ValueKey('scan-orphan-resources-button'),
                          onPressed: _isDataTransferBusy
                              ? null
                              : _runOrphanResourceCleanupFlow,
                          icon: const Icon(Icons.cleaning_services_outlined),
                          label: const Text('扫描无用资源'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (PerformanceDiagnosticsCenter.instance.isEnabled) ...[
                const SizedBox(height: 10),
                JellyButton(
                  child: LiquidGlassCapsule(
                    tintColor: theme.colorScheme.secondary,
                    child: TextButton.icon(
                      key: const ValueKey('open-performance-diagnostics'),
                      onPressed: _openPerformanceDiagnostics,
                      icon: const Icon(Icons.monitor_heart_outlined),
                      label: const Text('打开工程诊断中心'),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              JellyButton(
                child: LiquidGlassCapsule(
                  radius: 26,
                  child: LiquidGlassSwitchTile(
                    key: const ValueKey('music-visualizer-switch'),
                    secondary: const Icon(Icons.graphic_eq_rounded),
                    title: const Text('音乐律动条'),
                    subtitle: const Text('播放声音效果时显示随节奏起伏的音乐条。'),
                    value: _musicVisualizerEnabled,
                    onChanged: (enabled) {
                      setState(() => _musicVisualizerEnabled = enabled);
                      widget.onMusicVisualizerChanged(enabled);
                    },
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ThemePresetTile extends StatelessWidget {
  const _ThemePresetTile({
    required this.visualTheme,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final GlassVisualTheme visualTheme;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '界面主题：${visualTheme.label}，${visualTheme.caption}',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              color: selected
                  ? visualTheme.seedColor.withValues(alpha: 0.16)
                  : Colors.white.withValues(alpha: 0.24),
              border: Border.all(
                color: selected
                    ? visualTheme.seedColor.withValues(alpha: 0.86)
                    : colors.outlineVariant.withValues(alpha: 0.38),
                width: selected ? 1.4 : 0.8,
              ),
              boxShadow: selected
                  ? [
                      BoxShadow(
                        color: visualTheme.seedColor.withValues(alpha: 0.20),
                        blurRadius: 14,
                        offset: const Offset(0, 5),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9),
                    gradient: visualTheme.gradient,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.55),
                      width: 0.8,
                    ),
                  ),
                  child: selected
                      ? const Icon(
                          Icons.check_rounded,
                          size: 16,
                          color: Colors.white,
                        )
                      : null,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        visualTheme.label,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        visualTheme.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 11,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AppearanceOptionPill extends StatelessWidget {
  const _AppearanceOptionPill({
    required this.label,
    required this.caption,
    required this.accent,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final String caption;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label：$caption',
      child: JellyButton(
        pressedScale: 0.95,
        child: LiquidGlassCapsule(
          radius: 18,
          elevation: selected ? 0.3 : 0.1,
          tintColor: selected ? accent : null,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (selected) ...[
                    Icon(Icons.check_rounded, size: 16, color: accent),
                    const SizedBox(width: 5),
                  ],
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        label,
                        style: TextStyle(
                          color: colors.onSurface,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        caption,
                        style: TextStyle(
                          color: colors.onSurfaceVariant,
                          fontSize: 10.5,
                          height: 1.15,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _JellyTransparencySlider extends StatefulWidget {
  const _JellyTransparencySlider({required this.child, super.key});

  final Widget child;

  @override
  State<_JellyTransparencySlider> createState() =>
      _JellyTransparencySliderState();
}

class _JellyTransparencySliderState extends State<_JellyTransparencySlider> {
  bool _isHovering = false;
  bool _isDragging = false;

  void _setHovering(bool value) {
    if (mounted && _isHovering != value) {
      setState(() => _isHovering = value);
    }
  }

  void _setDragging(bool value) {
    if (mounted && _isDragging != value) {
      setState(() => _isDragging = value);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Keep the track's X coordinates fixed under the pointer while dragging.
    // Scaling the whole Slider by 7.5% moved its 0/100 endpoints during a
    // gesture, so a rapid drag could stop short of the requested value.
    final stretch = _isDragging ? 1.0 : (_isHovering ? 1.025 : 1.0);
    final squash = _isDragging ? 0.91 : (_isHovering ? 0.985 : 1.0);
    final reduceMotion =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    return MouseRegion(
      onEnter: (_) => _setHovering(true),
      onExit: (_) => _setHovering(false),
      child: Listener(
        onPointerDown: (_) => _setDragging(true),
        onPointerUp: (_) => _setDragging(false),
        onPointerCancel: (_) => _setDragging(false),
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : _isDragging
              ? const Duration(milliseconds: 90)
              : const Duration(milliseconds: 360),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(999),
            boxShadow: _isDragging
                ? [
                    BoxShadow(
                      color: Theme.of(context).colorScheme.primary
                          .withValues(alpha: 0.14),
                      blurRadius: 24,
                      spreadRadius: 2,
                    ),
                  ]
                : const [],
          ),
          child: TweenAnimationBuilder<Offset>(
            tween: Tween<Offset>(end: Offset(stretch, squash)),
            duration: reduceMotion
                ? Duration.zero
                : (_isDragging
                      ? const Duration(milliseconds: 100)
                      : const Duration(milliseconds: 520)),
            curve: _isDragging ? Curves.easeOutCubic : Curves.elasticOut,
            builder: (context, scale, child) => Transform.scale(
              scaleX: scale.dx,
              scaleY: scale.dy,
              // Jelly visuals must not move the Slider's gesture geometry.
              // The pointer stays mapped to the same continuous value even
              // while the material compresses and springs back.
              transformHitTests: false,
              child: child,
            ),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}

class _BackgroundPresetCard extends StatelessWidget {
  const _BackgroundPresetCard({
    required this.label,
    required this.image,
    required this.sourceLabel,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final String label;
  final ImageProvider<Object> image;
  final String sourceLabel;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      enabled: onTap != null,
      label: '背景：$label，来源 $sourceLabel',
      child: JellyButton(
        pressedScale: 0.94,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  height: 84,
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: selected
                          ? colors.primary
                          : Colors.white.withValues(alpha: 0.45),
                      width: selected ? 2 : 1,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(
                          alpha: selected ? 0.26 : 0.14,
                        ),
                        blurRadius: selected ? 16 : 10,
                        offset: const Offset(0, 5),
                      ),
                    ],
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image(
                        image: image,
                        fit: BoxFit.cover,
                        filterQuality: FilterQuality.medium,
                        gaplessPlayback: true,
                        excludeFromSemantics: true,
                        errorBuilder: (_, _, _) => DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                colors.primaryContainer,
                                colors.tertiaryContainer,
                              ],
                            ),
                          ),
                          child: Icon(
                            Icons.image_outlined,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.transparent, Color(0x33000000)],
                          ),
                        ),
                      ),
                      if (selected)
                        Positioned(
                          top: 6,
                          right: 6,
                          child: Container(
                            width: 24,
                            height: 24,
                            decoration: BoxDecoration(
                              color: colors.primary,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.8),
                                width: 1.2,
                              ),
                            ),
                            child: Icon(
                              Icons.check_rounded,
                              size: 15,
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurface,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    height: 1.15,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  sourceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.onSurfaceVariant,
                    fontSize: 10.5,
                    height: 1.15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BackgroundThumbnail extends StatelessWidget {
  const _BackgroundThumbnail({this.path, this.preset});

  final String? path;
  final CountdownBackgroundPreset? preset;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final ImageProvider<Object> preview;
    if (path != null) {
      preview = memorySafeImageProvider(
        platformFileImage(path!),
        maxWidth: 128,
        maxHeight: 128,
      );
    } else if (preset != null) {
      preview = memorySafeImageProvider(
        AssetImage(preset!.assetPath),
        maxWidth: 128,
        maxHeight: 128,
      );
    } else {
      preview = memorySafeImageProvider(
        const AssetImage('assets/images/default_background.png'),
        maxWidth: 128,
        maxHeight: 128,
      );
    }
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: 48,
        height: 48,
        child: Image(
          image: preview,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          errorBuilder: (_, _, _) => DecoratedBox(
            decoration: BoxDecoration(color: colors.secondaryContainer),
            child: Icon(
              Icons.image_not_supported_outlined,
              color: colors.onSecondaryContainer,
            ),
          ),
        ),
      ),
    );
  }
}

enum _EventAction { edit, duplicate, copySummary, pin, delete }

String _formatClockStatus(CountdownStatus status) {
  final hour = status.hours.toString().padLeft(2, '0');
  final minute = status.minutes.toString().padLeft(2, '0');
  final second = status.seconds.toString().padLeft(2, '0');
  final clock = '$hour:$minute:$second';
  return status.days == 0 ? clock : '${status.days}天 $clock';
}

bool _sameCalendarDay(DateTime left, DateTime right) {
  return left.year == right.year &&
      left.month == right.month &&
      left.day == right.day;
}

String _formatTarget(DateTime date, bool allDay) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  final datePart = '${date.year}-$month-$day';
  if (allDay) {
    return datePart;
  }
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  final second = date.second.toString().padLeft(2, '0');
  return '$datePart $hour:$minute:$second';
}
