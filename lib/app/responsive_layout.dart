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
  });

  factory ResponsiveLayout.fromConstraints(
    BoxConstraints constraints, {
    TextScaler textScaler = TextScaler.noScaling,
    EdgeInsets padding = EdgeInsets.zero,
  }) {
    return ResponsiveLayout.fromWidth(
      constraints.hasBoundedWidth
          ? constraints.maxWidth
          : MediaQueryData.fromView(
              WidgetsBinding.instance.platformDispatcher.views.first,
            ).size.width,
      height: constraints.hasBoundedHeight ? constraints.maxHeight : 0,
      textScale: textScaler.scale(14) / 14,
      padding: padding,
    );
  }

  factory ResponsiveLayout.fromWidth(
    double width, {
    double height = 0,
    double textScale = 1,
    EdgeInsets padding = EdgeInsets.zero,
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
    );
  }

  factory ResponsiveLayout.fromMediaQuery(MediaQueryData data) {
    return ResponsiveLayout.fromWidth(
      data.size.width,
      height: data.size.height,
      textScale: data.textScaler.scale(14) / 14,
      padding: data.padding,
    );
  }

  final double width;
  final double height;
  final AppLayoutClass layoutClass;
  final double textScale;
  final EdgeInsets padding;

  bool get isMobile => layoutClass == AppLayoutClass.mobile;
  bool get isCompactTablet => layoutClass == AppLayoutClass.compactTablet;
  bool get isTablet => layoutClass == AppLayoutClass.tablet;
  bool get isDesktop => layoutClass == AppLayoutClass.desktop;

  /// True for every tablet/desktop class, including a phone in landscape once
  /// its real width crosses the 600dp breakpoint.
  bool get usesTabletPresentation => !isMobile;
  bool get usesBottomNavigation => isMobile;
  bool get usesNavigationRail => usesTabletPresentation;

  /// Compact tablets keep navigation + content as the two primary columns;
  /// wider tablets add the persistent event-detail pane as a third column.
  int get homeColumnCount => switch (layoutClass) {
    AppLayoutClass.mobile => 1,
    AppLayoutClass.compactTablet => 2,
    AppLayoutClass.tablet || AppLayoutClass.desktop => 3,
  };

  /// Calendar always pairs the full month with the event list once there is
  /// tablet width available. Phones keep the month above the list.
  int get calendarColumnCount => isMobile ? 1 : 2;

  bool get splitCalendarLayout => !isMobile;
  bool get showPersistentDetailPane => width >= AppBreakpoints.tabletMinWidth;

  /// Event cards stay single-column on phones and tablets; a desktop window
  /// with enough room for two readable cards switches to a compact grid.
  int get eventGridColumns => width >= AppBreakpoints.eventGridMinWidth ? 2 : 1;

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
  bool get extendedNavigationRail => isDesktop && width >= 1400;

  double get railMinWidth => isDesktop ? 88 : 76;
  double get railExtendedWidth => 184;

  /// The list + detail canvases share this upper bound on ultrawide windows.
  double get contentMaxWidth => 1720;

  /// Width of the tablet editor side panel. It never drops below 420dp so the
  /// existing editor form keeps a comfortable reading width, and caps at 560dp
  /// to preserve context from the home panes.
  double get editorPanelWidth => (width * 0.46).clamp(420.0, 560.0).toDouble();

  /// Minimum card extent used only by the lazy two-column desktop grid.
  double get eventGridExtent => 336;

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
