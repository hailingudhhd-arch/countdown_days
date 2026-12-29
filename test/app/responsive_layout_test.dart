import 'package:countdown_days/app/responsive_layout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ResponsiveLayout width breakpoints', () {
    test('uses the exact 600 / 840 / 1200dp boundaries', () {
      expect(
        ResponsiveLayout.fromWidth(599.99).layoutClass,
        AppLayoutClass.mobile,
      );
      expect(
        ResponsiveLayout.fromWidth(600).layoutClass,
        AppLayoutClass.compactTablet,
      );
      expect(
        ResponsiveLayout.fromWidth(839.99).layoutClass,
        AppLayoutClass.compactTablet,
      );
      expect(
        ResponsiveLayout.fromWidth(840).layoutClass,
        AppLayoutClass.tablet,
      );
      expect(
        ResponsiveLayout.fromWidth(1199.99).layoutClass,
        AppLayoutClass.tablet,
      );
      expect(
        ResponsiveLayout.fromWidth(1200).layoutClass,
        AppLayoutClass.desktop,
      );
    });

    test('derives navigation, columns and detail pane from width only', () {
      final phone = ResponsiveLayout.fromWidth(390, height: 844);
      final compact = ResponsiveLayout.fromWidth(800, height: 1280);
      final tablet = ResponsiveLayout.fromWidth(1024, height: 1366);
      final desktop = ResponsiveLayout.fromWidth(1280, height: 900);
      final ultrawide = ResponsiveLayout.fromWidth(1600, height: 900);

      expect(phone.usesBottomNavigation, isTrue);
      expect(phone.usesNavigationRail, isFalse);
      expect(phone.homeColumnCount, 1);
      expect(phone.calendarColumnCount, 1);
      expect(phone.showPersistentDetailPane, isFalse);
      expect(phone.splitCalendarLayout, isFalse);
      expect(phone.eventGridColumns, 1);

      expect(compact.usesBottomNavigation, isFalse);
      expect(compact.usesNavigationRail, isTrue);
      expect(compact.homeColumnCount, 2);
      expect(compact.calendarColumnCount, 2);
      expect(compact.showPersistentDetailPane, isFalse);
      expect(compact.splitCalendarLayout, isTrue);
      expect(compact.eventGridColumns, 1);

      expect(tablet.usesNavigationRail, isTrue);
      expect(tablet.homeColumnCount, 3);
      expect(tablet.calendarColumnCount, 2);
      expect(tablet.showPersistentDetailPane, isTrue);
      expect(tablet.splitCalendarLayout, isTrue);
      expect(tablet.eventGridColumns, 1);
      expect(tablet.extendedNavigationRail, isFalse);

      expect(desktop.isDesktop, isTrue);
      expect(desktop.homeColumnCount, 3);
      expect(desktop.showPersistentDetailPane, isTrue);
      expect(desktop.eventGridColumns, 1);
      expect(desktop.extendedNavigationRail, isFalse);

      expect(ultrawide.eventGridColumns, 2);
      expect(ultrawide.useEventGrid, isTrue);
      expect(ultrawide.extendedNavigationRail, isTrue);
    });

    test('uses real available width rather than a platform or model check', () {
      final phoneInLandscape = ResponsiveLayout.fromWidth(844, height: 390);
      final desktopNarrowWindow = ResponsiveLayout.fromWidth(540, height: 900);

      expect(phoneInLandscape.layoutClass, AppLayoutClass.tablet);
      expect(phoneInLandscape.usesNavigationRail, isTrue);
      expect(desktopNarrowWindow.layoutClass, AppLayoutClass.mobile);
      expect(desktopNarrowWindow.usesBottomNavigation, isTrue);
    });

    test('caps the tablet editor panel while keeping a usable minimum', () {
      expect(ResponsiveLayout.fromWidth(600).editorPanelWidth, 420);
      expect(ResponsiveLayout.fromWidth(800).editorPanelWidth, 420);
      expect(ResponsiveLayout.fromWidth(1200).editorPanelWidth, 552);
      expect(ResponsiveLayout.fromWidth(1600).editorPanelWidth, 560);
    });

    test('maps width boundaries for the 1360dp compact grid', () {
      expect(ResponsiveLayout.fromWidth(1359.99).eventGridColumns, 1);
      expect(ResponsiveLayout.fromWidth(1360).eventGridColumns, 2);
    });
  });
}
