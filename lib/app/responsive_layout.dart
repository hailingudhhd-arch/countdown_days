import 'dart:math' as math;

import 'package:countdown_days/app/wide_slab_layout.dart';
import 'package:flutter/material.dart';

/// Width breakpoints shared by every responsive surface in the app.
///
/// The layout class is always derived from the **available window width**, not
/// from a device model or platform check. A narrow desktop window therefore
/// receives the same single-column mobile presentation as a phone.
class AppBreakpoints {
  const AppBreakpoints._();

  /// Below this width the app uses the phone single-column presentation.
  static const double compactTabletMinWidth = 600;

  /// From here on the home screen can show navigation + list + details.
  static const double tabletMinWidth = 840;

  /// Desktop three-column density and wider content canvas.
  static const double desktopMinWidth = 1200;

  /// Above this width the event list can use a compact two-column grid.
  static const double eventGridMinWidth = 1360;

  // Height and usable-space guards. Width alone is not allowed to force a
  // dense layout onto a short window (for example a landscape phone).
  static const double minimumWindowHeightForMultiPaneHome = 560;
  static const double minimumContentHeightForMultiPaneHome = 460;
  static const double minimumWindowHeightForSplitCalendar = 480;
  static const double minimumContentHeightForSplitCalendar = 360;
  static const double minimumWindowHeightForEventGrid = 620;
  static const double minimumContentHeightForEventGrid = 480;
  static const double minimumWindowHeightForEditorSidePanel = 492;
  static const double minimumContentHeightForEditorSidePanel = 420;
  static const double minimumAvailableHeightForExtendedRail = 520;

  /// Vertical chrome estimates used only to evaluate usable content space.
  static const double homeHeaderHeight = 72;
  static const double mobileNavigationBarHeight = 80;

  /// A software keyboard occupying at least this much height is considered open.
  static const double keyboardVisibilityThreshold = 80;
}

enum AppLayoutClass { mobile, compactTablet, tablet, desktop }

extension AppLayoutClassLabels on AppLayoutClass {
  String get label => switch (this) {
    AppLayoutClass.mobile => '手机单栏',
    AppLayoutClass.compactTablet => '紧凑平板双栏',
    AppLayoutClass.tablet => '平板多栏',
    AppLayoutClass.desktop => '桌面布局',
  };
}

/// Immutable snapshot of the window constraints used to choose a layout.
///
/// All responsive widgets accept this value instead of re-implementing
/// breakpoints with ad-hoc `MediaQuery.size.width < ...` checks.
class ResponsiveLayout {
  const ResponsiveLayout({
    required this.width,
    required this.height,
    required this.layoutClass,
    this.textScale = 1,
    this.padding = EdgeInsets.zero,
    this.viewInsets = EdgeInsets.zero,
    this.foldPanelLimit,
    this.wideSlab,
  }) : assert(foldPanelLimit == null || foldPanelLimit >= 1);

  factory ResponsiveLayout.fromConstraints(
    BoxConstraints constraints, {
    TextScaler textScaler = TextScaler.noScaling,
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
    WideSlabLayout? wideSlab,
  }) {
    final resolvedWideSlab =
        wideSlab ??
        WideSlabLayout.detect(
          windowSize:
              constraints.hasBoundedWidth && constraints.hasBoundedHeight
              ? Size(constraints.maxWidth, constraints.maxHeight)
              : MediaQueryData.fromView(
                  WidgetsBinding.instance.platformDispatcher.views.first,
                ).size,
          padding: padding,
          viewInsets: viewInsets,
        );
    return ResponsiveLayout.fromWidth(
      constraints.hasBoundedWidth
          ? constraints.maxWidth
          : MediaQueryData.fromView(
              WidgetsBinding.instance.platformDispatcher.views.first,
            ).size.width,
      height: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
      textScale: textScaler.scale(14) / 14,
      padding: padding,
      viewInsets: viewInsets,
      wideSlab: resolvedWideSlab,
    );
  }

  factory ResponsiveLayout.fromWidth(
    double width, {
    double height = 0,
    double textScale = 1,
    EdgeInsets padding = EdgeInsets.zero,
    EdgeInsets viewInsets = EdgeInsets.zero,
    WideSlabLayout? wideSlab,
  }) {
    final safeWidth = width.isFinite && width > 0 ? width : 0.0;
    final layoutClass = switch (safeWidth) {
      < AppBreakpoints.compactTabletMinWidth => AppLayoutClass.mobile,
      < AppBreakpoints.tabletMinWidth => AppLayoutClass.compactTablet,
      < AppBreakpoints.desktopMinWidth => AppLayoutClass.tablet,
      _ => AppLayoutClass.desktop,
    };
    return ResponsiveLayout(
      width: safeWidth,
      height: height.isFinite && height > 0 ? height : 0,
      layoutClass: layoutClass,
      textScale: textScale,
      padding: padding,
      viewInsets: viewInsets,
      wideSlab:
          wideSlab ??
          WideSlabLayout.detect(
            windowSize: Size(
              safeWidth,
              height.isFinite && height > 0 ? height : 0,
            ),
            padding: padding,
            viewInsets: viewInsets,
          ),
    );
  }

  factory ResponsiveLayout.fromMediaQuery(MediaQueryData data) {
    return ResponsiveLayout.fromWidth(
      data.size.width,
      height: data.size.height,
      textScale: data.textScaler.scale(14) / 14,
      padding: data.padding,
      viewInsets: data.viewInsets,
      wideSlab: WideSlabLayout.detect(
        windowSize: data.size,
        devicePixelRatio: data.devicePixelRatio,
        padding: data.padding,
        viewInsets: data.viewInsets,
      ),
    );
  }

  final double width;
  final double height;
  final AppLayoutClass layoutClass;
  final double textScale;
  final EdgeInsets padding;

  /// System UI insets occupied by the software keyboard.
  final EdgeInsets viewInsets;

  /// Optional ceiling supplied by [FoldableLayoutPlan] for physical panels.
  /// `null` means an ordinary unbounded multi-pane canvas.
  final int? foldPanelLimit;

  /// Geometry-derived wide slab metrics. `null` only for hand-built legacy
  /// layouts that predate the unified capability layer.
  final WideSlabLayout? wideSlab;

  /// Returns a copy constrained by the current foldable panel count. Ordinary
  /// devices keep `null` and therefore never enter this path.
  ResponsiveLayout withFoldPanelLimit(int? limit) {
    if (limit == null || limit == foldPanelLimit) {
      return this;
    }
    return ResponsiveLayout(
      width: width,
      height: height,
      layoutClass: layoutClass,
      textScale: textScale,
      padding: padding,
      viewInsets: viewInsets,
      foldPanelLimit: limit < 1 ? 1 : limit,
      wideSlab: wideSlab,
    );
  }

  bool get isWideSlab => wideSlab?.isWideSlab ?? false;
  bool get isMobile => layoutClass == AppLayoutClass.mobile;
  bool get isCompactTablet => layoutClass == AppLayoutClass.compactTablet;
  bool get isTablet => layoutClass == AppLayoutClass.tablet;
  bool get isDesktop => layoutClass == AppLayoutClass.desktop;

  /// True for every tablet/desktop class, including a phone in landscape once
  /// its real width crosses the 600dp breakpoint.
  bool get usesTabletPresentation => !isMobile;
  bool get usesBottomNavigation => isMobile;
  bool get usesNavigationRail => usesTabletPresentation;

  bool get hasKnownHeight => height.isFinite && height > 0;

  /// Height left after safe areas and the software keyboard have taken space.
  double get availableHeight {
    if (!hasKnownHeight) {
      return 0;
    }
    return math.max(
      0,
      height - padding.vertical - math.max(0, viewInsets.bottom),
    );
  }

  /// Usable height for the primary content below the home header and, on
  /// phones, the bottom navigation bar. This is a planning estimate; widgets
  /// that need exact pixels still use [LayoutBuilder].
  double get availableContentHeight {
    if (!hasKnownHeight) {
      return 0;
    }
    final navigation = usesBottomNavigation
        ? AppBreakpoints.mobileNavigationBarHeight
        : 0.0;
    return math.max(
      0,
      availableHeight - AppBreakpoints.homeHeaderHeight - navigation.toDouble(),
    );
  }

  bool get keyboardVisible =>
      viewInsets.bottom >= AppBreakpoints.keyboardVisibilityThreshold;

  bool _meetsSpace({
    required double minWindowHeight,
    required double minContentHeight,
    required double availableHeightThreshold,
  }) {
    if (!hasKnownHeight) {
      // Width-only construction (unit tests, previews) is unconstrained by
      // height rather than falsely collapsing to a compact layout.
      return true;
    }
    return height >= minWindowHeight &&
        availableContentHeight >= minContentHeight &&
        availableHeight >= availableHeightThreshold;
  }

  bool get _hasMultiPaneHomeSpace => _meetsSpace(
    minWindowHeight: AppBreakpoints.minimumWindowHeightForMultiPaneHome,
    minContentHeight: AppBreakpoints.minimumContentHeightForMultiPaneHome,
    availableHeightThreshold:
        AppBreakpoints.minimumContentHeightForMultiPaneHome,
  );

  bool get _hasSplitCalendarSpace => _meetsSpace(
    minWindowHeight: AppBreakpoints.minimumWindowHeightForSplitCalendar,
    minContentHeight: AppBreakpoints.minimumContentHeightForSplitCalendar,
    availableHeightThreshold:
        AppBreakpoints.minimumContentHeightForSplitCalendar,
  );

  bool get _hasEventGridSpace => _meetsSpace(
    minWindowHeight: AppBreakpoints.minimumWindowHeightForEventGrid,
    minContentHeight: AppBreakpoints.minimumContentHeightForEventGrid,
    availableHeightThreshold: AppBreakpoints.minimumContentHeightForEventGrid,
  );

  bool get _hasEditorSidePanelSpace => _meetsSpace(
    minWindowHeight: AppBreakpoints.minimumWindowHeightForEditorSidePanel,
    minContentHeight: AppBreakpoints.minimumContentHeightForEditorSidePanel,
    availableHeightThreshold:
        AppBreakpoints.minimumContentHeightForEditorSidePanel,
  );

  /// True when the window is too short for a dense multi-pane workspace even
  /// though its width would otherwise qualify.
  bool get isHeightConstrained => hasKnownHeight && !_hasMultiPaneHomeSpace;

  /// Compact tablets keep navigation + content as the two primary columns;
  /// wider tablets add the persistent event-detail pane as a third column.
  /// Short landscape windows collapse to one content column regardless of
  /// width so controls never share a cramped vertical budget.
  int get homeColumnCount {
    if (isWideSlab && showPersistentDetailPane) {
      return 3;
    }
    if (!_hasMultiPaneHomeSpace) {
      return 1;
    }
    final base = switch (layoutClass) {
      AppLayoutClass.mobile => 1,
      AppLayoutClass.compactTablet => 2,
      AppLayoutClass.tablet || AppLayoutClass.desktop => 3,
    };
    final limit = foldPanelLimit;
    return limit == null ? base : math.min(base, math.max(1, limit));
  }

  /// Content width left after the navigation rail, safe padding and any
  /// keyboard inset. Used by the wide slab strategy to choose readable
  /// columns without dividing the raw window width.
  double get _contentWidthForColumns {
    final navigation = usesNavigationRail ? railMinWidth : 0.0;
    final available =
        wideSlab?.availableWidth ?? math.max(0, width - padding.horizontal);
    return math.max(0, available - navigation);
  }

  bool get _hasWideSlabGridSpace =>
      isWideSlab &&
      hasKnownHeight &&
      availableHeight >= WideSlabLayout.minGridHeight &&
      availableContentHeight >= 300 &&
      _contentWidthForColumns >=
          WideSlabLayout.minCardWidth * 2 + WideSlabLayout.gridGap;

  /// Calendar pairs the full month with the event list once there is enough
  /// width and height. Phones and short landscape windows stack them.
  int get calendarColumnCount {
    if (isWideSlab) {
      if (!hasKnownHeight ||
          availableContentHeight < 320 ||
          _contentWidthForColumns < 520) {
        return 1;
      }
      final limit = foldPanelLimit;
      return limit == null ? 2 : math.min(2, math.max(1, limit));
    }
    if (isMobile || !_hasSplitCalendarSpace) {
      return 1;
    }
    final limit = foldPanelLimit;
    return limit == null ? 2 : math.min(2, math.max(1, limit));
  }

  bool get splitCalendarLayout => calendarColumnCount > 1;
  bool get showPersistentDetailPane {
    if (isWideSlab) {
      return !keyboardVisible &&
          width >= 840 &&
          hasKnownHeight &&
          availableHeight >=
              AppBreakpoints.minimumWindowHeightForMultiPaneHome &&
          availableContentHeight >= 360 &&
          (foldPanelLimit == null || foldPanelLimit! >= 2);
    }
    return width >= AppBreakpoints.tabletMinWidth && homeColumnCount >= 3;
  }

  /// Event cards stay single-column on phones and tablets; a desktop window
  /// with enough room for two readable cards switches to a compact grid.
  int get eventGridColumns {
    if (isWideSlab) {
      if (!_hasWideSlabGridSpace) {
        return 1;
      }
      final columns = wideSlab!.gridColumnsFor(
        availableWidth: _contentWidthForColumns,
        availableHeight: availableContentHeight,
      );
      final limit = foldPanelLimit;
      return limit == null ? columns : math.min(columns, math.max(1, limit));
    }
    if (width < AppBreakpoints.eventGridMinWidth || !_hasEventGridSpace) {
      return 1;
    }
    final limit = foldPanelLimit;
    return limit == null ? 2 : math.min(2, math.max(1, limit));
  }

  bool get useEventGrid => eventGridColumns > 1;

  /// Width reserved for the persistent detail column on wide tablets/desktops.
  double get detailPaneWidth {
    if (width >= 1500) {
      return 400;
    }
    if (width >= AppBreakpoints.desktopMinWidth) {
      return 360;
    }
    return 320;
  }

  /// Wide rail with permanent labels on desktop; compact rail elsewhere.
  bool get extendedNavigationRail =>
      isDesktop &&
      width >= 1400 &&
      (!hasKnownHeight ||
          availableHeight >=
              AppBreakpoints.minimumAvailableHeightForExtendedRail);

  double get railMinWidth => isDesktop ? 88 : 76;
  double get railExtendedWidth => 184;

  /// The list + detail canvases share this upper bound on ultrawide windows.
  double get contentMaxWidth => isWideSlab ? wideSlab!.contentMaxWidth : 1720;

  /// Width of the tablet editor side panel. It never drops below 420dp so the
  /// existing editor form keeps a comfortable reading width, and caps at 560dp
  /// to preserve context from the home panes.
  double get editorPanelWidth => (width * 0.46).clamp(420.0, 560.0).toDouble();

  /// The side panel only opens when there is enough usable height left after
  /// safe areas and the keyboard; short landscape windows fall back to the
  /// standalone editor page.
  bool get usesEditorSidePanel =>
      usesTabletPresentation &&
      (foldPanelLimit == null || foldPanelLimit! >= 2) &&
      _hasEditorSidePanelSpace;

  /// Minimum card extent used only by the lazy multi-column grid.
  double get eventGridExtent => isWideSlab ? wideSlab!.gridExtent : 336;

  double get eventGridSpacing => isWideSlab ? wideSlab!.gridSpacing : 14;

  /// Height budget that keeps dense panels from hugging the create button.
  double get floatingActionButtonBottomInset => 104;

  EdgeInsets get safePadding => padding;
}

/// One destination shown in either the mobile bottom bar or the tablet rail.
class AdaptiveDestination {
  const AdaptiveDestination({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.iconKey,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final Key? iconKey;
}

/// Shared responsive page shell.
///
/// On phones it renders a Material [NavigationBar] at the bottom; from 600dp
/// it replaces that bar with a [NavigationRail] beside the content. The body
/// widget is supplied once by the caller, so mobile and tablet presentations
/// share all state and business logic instead of duplicating pages.
class AdaptiveScaffold extends StatelessWidget {
  const AdaptiveScaffold({
    required this.layout,
    required this.body,
    required this.destinations,
    required this.selectedIndex,
    required this.onDestinationSelected,
    this.floatingActionButton,
    this.floatingActionButtonLocation,
    super.key,
  }) : assert(destinations.length >= 2);

  final ResponsiveLayout layout;
  final Widget body;
  final List<AdaptiveDestination> destinations;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Widget? floatingActionButton;
  final FloatingActionButtonLocation? floatingActionButtonLocation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final fab = floatingActionButton;
    if (layout.usesBottomNavigation) {
      return Scaffold(
        key: const ValueKey('adaptive-scaffold-mobile'),
        backgroundColor: Colors.transparent,
        body: SafeArea(bottom: false, child: body),
        floatingActionButton: fab,
        floatingActionButtonLocation:
            floatingActionButtonLocation ??
            FloatingActionButtonLocation.centerFloat,
        bottomNavigationBar: MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.35,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: colors.surface.withValues(alpha: 0.88),
              border: Border(
                top: BorderSide(
                  color: colors.outlineVariant.withValues(alpha: 0.35),
                ),
              ),
            ),
            child: NavigationBar(
              key: const ValueKey('mobile-bottom-navigation'),
              selectedIndex: selectedIndex.clamp(0, destinations.length - 1),
              onDestinationSelected: onDestinationSelected,
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              backgroundColor: Colors.transparent,
              elevation: 0,
              destinations: [
                for (final destination in destinations)
                  NavigationDestination(
                    icon: Icon(destination.icon, key: destination.iconKey),
                    selectedIcon: Icon(
                      destination.selectedIcon,
                      key: destination.iconKey,
                    ),
                    label: destination.label,
                    tooltip: destination.label,
                  ),
              ],
            ),
          ),
        ),
      );
    }

    final rail = NavigationRailTheme(
      data: NavigationRailThemeData(
        backgroundColor: Colors.transparent,
        indicatorColor: theme.colorScheme.primary.withValues(alpha: 0.16),
        selectedIconTheme: IconThemeData(
          color: theme.colorScheme.primary,
          size: 23,
        ),
        unselectedIconTheme: IconThemeData(
          color: theme.colorScheme.onSurfaceVariant,
          size: 22,
        ),
        selectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurface,
          fontWeight: FontWeight.w800,
        ),
        unselectedLabelTextStyle: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surface.withValues(alpha: 0.62),
          border: Border(
            right: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.32),
            ),
          ),
        ),
        child: NavigationRail(
          key: const ValueKey('tablet-navigation-rail'),
          selectedIndex: selectedIndex.clamp(0, destinations.length - 1),
          onDestinationSelected: onDestinationSelected,
          extended: layout.extendedNavigationRail,
          minWidth: layout.railMinWidth,
          minExtendedWidth: layout.railExtendedWidth,
          groupAlignment: -0.86,
          labelType: layout.extendedNavigationRail
              ? NavigationRailLabelType.none
              : layout.height > 0 && layout.height < 430
              ? NavigationRailLabelType.selected
              : NavigationRailLabelType.all,
          destinations: [
            for (final destination in destinations)
              NavigationRailDestination(
                icon: Icon(destination.icon, key: destination.iconKey),
                selectedIcon: Icon(
                  destination.selectedIcon,
                  key: destination.iconKey,
                ),
                label: Text(destination.label),
              ),
          ],
        ),
      ),
    );

    return Scaffold(
      key: const ValueKey('adaptive-scaffold-tablet'),
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Row(
          children: [
            rail,
            Expanded(child: body),
          ],
        ),
      ),
      floatingActionButton: fab,
      floatingActionButtonLocation:
          floatingActionButtonLocation ?? FloatingActionButtonLocation.endFloat,
    );
  }
}
