import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_home_screen.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 29, 10);

List<CountdownEvent> _events({int count = 5}) {
  final templates = <(String, String, DateTime, String)>[
    ('today', '今天交表', DateTime(2026, 12, 29, 18), '带上身份证'),
    ('tomorrow', '明天出发', DateTime(2026, 12, 30, 9), '记得带相机和充电宝'),
    ('week', '周末见朋友', DateTime(2027, 1, 2, 14), ''),
    ('month', '月底总结', DateTime(2027, 1, 31, 20), '整理这一月的照片'),
    ('spring', '春节回家', DateTime(2027, 2, 6, 8), '提前买票'),
  ];
  return <CountdownEvent>[
    for (var index = 0; index < count; index++)
      CountdownEvent(
        id: index < templates.length ? templates[index].$1 : 'event-$index',
        title: index < templates.length ? templates[index].$2 : '计划 $index',
        targetAt: index < templates.length
            ? templates[index].$3
            : DateTime(2026, 12, 30 + (index % 2), 9),
        createdAt: DateTime(2026, 12, 1),
        emoji: index.isEven ? '📅' : '🎯',
        colorValue: 0xFF65558F,
        note: index < templates.length ? templates[index].$4 : '',
      ),
  ];
}

Future<void> _useViewport(
  WidgetTester tester,
  Size size, {
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(() async {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
    tester.view.resetDisplayFeatures();
    tester.view.resetViewInsets();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
  });
}

Future<MemoryCountdownRepository> _pumpApp(
  WidgetTester tester, {
  List<CountdownEvent>? events,
}) async {
  final repository = MemoryCountdownRepository(
    initialEvents: events ?? _events(),
  );
  await tester.pumpWidget(
    App(
      key: UniqueKey(),
      now: _now,
      repository: repository,
      petRepository: MemoryPetRepository(),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Finder _scrollFinder(String storageKey) {
  final pageStorageOwner = find.byKey(PageStorageKey<String>(storageKey));
  final owner = pageStorageOwner.evaluate().isNotEmpty
      ? pageStorageOwner
      : find.byKey(ValueKey<String>(storageKey));
  return find.descendant(of: owner, matching: find.byType(Scrollable));
}

double _scrollOffset(WidgetTester tester, String storageKey) {
  return tester
      .state<ScrollableState>(_scrollFinder(storageKey))
      .position
      .pixels;
}

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  testWidgets(
    'phone portrait uses single-column list, bottom navigation, pet dock, '
    'draggable details and standalone editor',
    (tester) async {
      await _useViewport(tester, const Size(390, 844));
      await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(
        find.byKey(const ValueKey('mobile-bottom-navigation')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('tablet-navigation-rail')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);
      expect(find.byType(GridView), findsNothing);
      expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
      expect(find.byType(CountdownCard), findsWidgets);

      // Calendar tab uses the phone stacked presentation and keeps the bottom
      // navigation in place.
      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-split-layout')), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);

      // Details open as a draggable sheet on phones.
      final details = find.byKey(const ValueKey('countdown-details-today'));
      await tester.ensureVisible(details);
      await tester.pumpAndSettle();
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event-detail-sheet')), findsOneWidget);
      expect(find.byType(DraggableScrollableSheet), findsOneWidget);
      expect(
        find.byKey(const ValueKey('countdown-detail-title-today')),
        findsOneWidget,
      );
      await tester.drag(
        find.byKey(const ValueKey('event-detail-sheet')),
        const Offset(0, -120),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      Navigator.of(
        tester.element(find.byKey(const ValueKey('event-detail-sheet'))),
      ).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('event-detail-sheet')), findsNothing);

      // Pet and settings remain one-tap destinations from the bottom bar.
      await tester.tap(find.byKey(const ValueKey('pet-companion')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pet-companion-sheet')), findsOneWidget);
      expect(find.byKey(const ValueKey('home-pet-widget')), findsNothing);
      Navigator.of(
        tester.element(find.byKey(const ValueKey('pet-companion-sheet'))),
      ).pop();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('glass-settings-sheet')),
        findsOneWidget,
      );
      Navigator.of(
        tester.element(find.byKey(const ValueKey('glass-settings-sheet'))),
      ).pop();
      await tester.pumpAndSettle();

      // The phone editor stays a standalone page rather than a side panel.
      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      expect(find.text('新建倒数日'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(BackButton), findsNothing);
    },
  );

  testWidgets('small and large phone portraits remain single-column and safe', (
    tester,
  ) async {
    for (final size in const <Size>[Size(320, 640), Size(430, 932)]) {
      await _useViewport(tester, size);
      await _pumpApp(tester);
      expect(find.byType(NavigationBar), findsOneWidget, reason: '$size');
      expect(find.byType(NavigationRail), findsNothing, reason: '$size');
      expect(
        find.byKey(const ValueKey('countdown-list')),
        findsOneWidget,
        reason: '$size',
      );
      expect(
        find.byKey(const ValueKey('create-countdown')),
        findsOneWidget,
        reason: '$size',
      );
      expect(tester.takeException(), isNull, reason: '$size');
    }
  });

  testWidgets(
    'short phone landscape keeps rail navigation but collapses dense panes',
    (tester) async {
      await _useViewport(tester, const Size(844, 390));
      await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.byKey(const ValueKey('tablet-navigation-rail')),
        findsOneWidget,
      );
      // Width alone would request three columns; the 390dp height budget
      // collapses the workspace to one scrollable content column.
      expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-split-layout')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsNothing,
      );
      expect(find.text('新建倒数日'), findsOneWidget);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      // A smaller landscape phone (667×375) also keeps rail navigation with
      // no persistent detail, split calendar, or dense pane overflow.
      tester.view.physicalSize = const Size(667, 375);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-split-layout')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('compact tablet portrait is two-column with split calendar', (
    tester,
  ) async {
    await _useViewport(tester, const Size(800, 1280));
    await _pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    expect(
      find.byKey(const ValueKey('tablet-navigation-rail')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
    expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-split-layout')), findsOneWidget);
    expect(find.byKey(const ValueKey('calendar-events-pane')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'tablet portrait 1024dp uses navigation/list/detail columns and a '
    'side-panel editor',
    (tester) async {
      await _useViewport(tester, const Size(1024, 1366));
      final repository = await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('countdown-detail-empty')),
        findsOneWidget,
      );

      // Selecting via the card's explicit details action fills the third
      // column without duplicating the list card's keys.
      final details = find.byKey(const ValueKey('countdown-details-today'));
      await tester.ensureVisible(details);
      await tester.pumpAndSettle();
      await tester.tap(details);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-detail-title-today')),
        findsOneWidget,
      );
      expect(find.byType(CountdownCard), findsWidgets);

      await tester.tap(find.byKey(const ValueKey('detail-edit-today')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsOneWidget,
      );
      expect(find.text('编辑倒数日'), findsOneWidget);
      final panelSize = tester.getSize(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
      );
      expect(panelSize.width, closeTo(1024 * 0.46, 0.5));

      await tester.enterText(
        find.byKey(const ValueKey('countdown-title')),
        '今天交表（已核对）',
      );
      final saveButton = find.byKey(const ValueKey('save-countdown'));
      final save = tester.widget<TextButton>(saveButton);
      save.onPressed!();
      save.onPressed!();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsNothing,
      );
      final stored = await repository.load();
      expect(stored, hasLength(5));
      expect(
        stored!.where((event) => event.id == 'today').single.title,
        '今天交表（已核对）',
      );
      expect(
        find.byKey(const ValueKey('countdown-detail-title-today')),
        findsOneWidget,
      );
      expect(find.text('今天交表（已核对）'), findsNWidgets(2));

      // Calendar on tablet shows the full month with the event list beside it
      // instead of the three-column event-detail workspace.
      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-split-layout')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-30')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-clear-day')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-clear-day')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'tablet landscape keeps navigation/list/detail and split calendar',
    (tester) async {
      await _useViewport(tester, const Size(1180, 820));
      await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      final railRect = tester.getRect(
        find.byKey(const ValueKey('tablet-navigation-rail')),
      );
      final listRect = tester.getRect(
        find.byKey(const ValueKey('countdown-list')),
      );
      final detailRect = tester.getRect(
        find.byKey(const ValueKey('countdown-detail-pane')),
      );
      expect(railRect.right, lessThanOrEqualTo(listRect.left + 0.5));
      expect(listRect.right, lessThanOrEqualTo(detailRect.left + 0.5));

      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-split-layout')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'desktop window uses lazy compact two-column event grid and wide rail',
    (tester) async {
      await _useViewport(tester, const Size(1440, 900));
      await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(GridView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      final cards = find.byType(CountdownCard);
      expect(cards, findsNWidgets(5));
      final first = tester.getTopLeft(cards.at(0));
      final second = tester.getTopLeft(cards.at(1));
      final third = tester.getTopLeft(cards.at(2));
      expect(first.dy, closeTo(second.dy, 0.5));
      expect(second.dx, greaterThan(first.dx));
      expect(third.dy, greaterThan(first.dy));

      await tester.tap(find.byKey(const ValueKey('countdown-details-today')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-detail-title-today')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('detail-edit-today')));
      await tester.pumpAndSettle();
      final panelSize = tester.getSize(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
      );
      expect(panelSize.width, closeTo(560, 0.5));
      expect(tester.takeException(), isNull);

      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsNothing,
      );
    },
  );

  testWidgets('large text scale stays overflow-free on phone and tablet', (
    tester,
  ) async {
    final events = <CountdownEvent>[
      CountdownEvent(
        id: 'long-title',
        title: '一个名称很长但仍然需要完整布局保护的重要纪念日',
        targetAt: DateTime(2027, 12, 31, 9),
        createdAt: DateTime(2026, 1, 1),
        note: '这是一条较长的备注，用来验证大字体下不会挤出屏幕边界。',
        emoji: '📅',
      ),
      ..._events(count: 3),
    ];

    await _useViewport(tester, const Size(360, 800), textScale: 1.8);
    await _pumpApp(tester, events: events);
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('mobile-bottom-navigation')),
      findsOneWidget,
    );
    expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);

    await _useViewport(tester, const Size(800, 1280), textScale: 1.5);
    await _pumpApp(tester, events: events);
    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('tablet-navigation-rail')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    // The lazy two-column desktop grid also has to contain long titles and
    // two-line notes without overflowing its bounded extent.
    await _useViewport(tester, const Size(1440, 900));
    await _pumpApp(tester, events: events);
    expect(find.byType(GridView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'dynamic resizing reflows live and preserves list/calendar scroll state',
    (tester) async {
      await _useViewport(tester, const Size(390, 844));
      await _pumpApp(tester, events: _events(count: 12));
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.drag(
        _scrollFinder('countdown-event-scroll'),
        const Offset(0, -420),
      );
      await tester.pumpAndSettle();
      final phoneOffset = _scrollOffset(tester, 'countdown-event-scroll');
      expect(phoneOffset, greaterThan(0));

      // Resize the same live app into a wide tablet window.
      tester.view.physicalSize = const Size(1024, 900);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      expect(
        _scrollOffset(tester, 'countdown-event-scroll'),
        closeTo(phoneOffset, 0.5),
      );
      expect(tester.takeException(), isNull);

      // Switch to calendar, scroll its own list, then return home: both lists
      // keep independent offsets instead of inheriting each other's position.
      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-split-layout')),
        findsOneWidget,
      );
      await tester.drag(
        _scrollFinder('countdown-calendar-list-scroll'),
        const Offset(0, -260),
      );
      await tester.pumpAndSettle();
      final calendarOffset = _scrollOffset(
        tester,
        'countdown-calendar-list-scroll',
      );
      expect(calendarOffset, greaterThan(0));

      await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
      await tester.pumpAndSettle();
      expect(
        _scrollOffset(tester, 'countdown-event-scroll'),
        closeTo(phoneOffset, 0.5),
      );

      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(
        _scrollOffset(tester, 'countdown-calendar-list-scroll'),
        closeTo(calendarOffset, 0.5),
      );

      // The split calendar itself reflows live between tablet and phone while
      // keeping the selected month and calendar scroll position.
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(find.byKey(const ValueKey('calendar-split-layout')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
      expect(
        _scrollOffset(tester, 'countdown-calendar-list-scroll'),
        closeTo(calendarOffset, 0.5),
      );
      expect(tester.takeException(), isNull);

      tester.view.physicalSize = const Size(1024, 900);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('calendar-split-layout')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);

      // Shrink back to a phone on the home tab: no duplicate state/overflow.
      await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(390, 844);
      await tester.pumpAndSettle();
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'keyboard insets collapse dense tablet panes and use the standalone editor',
    (tester) async {
      await _useViewport(tester, const Size(1024, 1366));
      await _pumpApp(tester);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );

      // Simulate a tall software keyboard; only available height shrinks.
      tester.view.viewInsets = const FakeViewPadding(bottom: 900);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsNothing,
      );
      expect(find.text('新建倒数日'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();

      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'controller time refresh leaves navigation, pet dock and create action intact',
    (tester) async {
      await _useViewport(tester, const Size(1024, 1366));
      var now = _now;
      final repository = MemoryCountdownRepository(initialEvents: _events());
      await tester.pumpWidget(
        App(
          key: UniqueKey(),
          clock: () => now,
          repository: repository,
          petRepository: MemoryPetRepository(),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('tablet-navigation-rail')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);
      expect(find.byKey(const ValueKey('create-countdown')), findsOneWidget);

      final protectedKeys = <Key>{
        const ValueKey('tablet-navigation-rail'),
        const ValueKey('home-pet-widget'),
        const ValueKey('create-countdown'),
      };
      final rebuiltProtected = <Key>[];
      var rebuiltTotal = 0;
      final previousHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        rebuiltTotal += 1;
        final key = element.widget.key;
        if (key != null && protectedKeys.contains(key)) {
          rebuiltProtected.add(key);
        }
      };
      try {
        now = now.add(const Duration(minutes: 1));
        await tester.pump(const Duration(minutes: 1));
        await tester.pump();
      } finally {
        debugOnRebuildDirtyWidget = previousHook;
      }

      expect(rebuiltTotal, greaterThan(0));
      expect(rebuiltProtected, isEmpty);
      expect(
        find.byKey(const ValueKey('tablet-navigation-rail')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);
      expect(find.byKey(const ValueKey('create-countdown')), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'search input rebuilds only toolbar and list, not shell or detail pane',
    (tester) async {
      await _useViewport(tester, const Size(1024, 1366));
      await _pumpApp(tester);
      expect(
        find.byKey(const ValueKey('tablet-navigation-rail')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('home-pet-widget')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('create-countdown')), findsOneWidget);

      final protectedKeys = <Key>{
        const ValueKey('tablet-navigation-rail'),
        const ValueKey('home-pet-widget'),
        const ValueKey('countdown-detail-pane'),
        const ValueKey('create-countdown'),
      };
      final rebuiltProtected = <Key>[];
      var rebuiltTotal = 0;
      final previousHook = debugOnRebuildDirtyWidget;
      debugOnRebuildDirtyWidget = (element, builtOnce) {
        rebuiltTotal += 1;
        final key = element.widget.key;
        if (key != null && protectedKeys.contains(key)) {
          rebuiltProtected.add(key);
        }
      };
      try {
        await tester.enterText(
          find.byKey(const ValueKey('countdown-search')),
          '春节',
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 16));
      } finally {
        debugOnRebuildDirtyWidget = previousHook;
      }

      expect(rebuiltTotal, greaterThan(0));
      expect(rebuiltProtected, isEmpty);
      expect(find.textContaining('春节回家'), findsWidgets);
      expect(find.textContaining('今天交表'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('dual-panel fold geometry shows list and detail side by side', (
    tester,
  ) async {
    await _useViewport(tester, const Size(1024, 1366));
    tester.view.displayFeatures = <DisplayFeature>[
      const DisplayFeature(
        bounds: Rect.fromLTWH(510, 0, 4, 1366),
        type: DisplayFeatureType.hinge,
        state: DisplayFeatureState.postureFlat,
      ),
    ];
    await _pumpApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-detail-pane')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
    final listRect = tester.getRect(
      find.byKey(const ValueKey('countdown-list')),
    );
    expect(listRect.width, lessThan(1024));

    await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('calendar-split-layout')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'three-panel fold geometry allows three home panes and a desktop grid',
    (tester) async {
      await _useViewport(tester, const Size(1600, 900));
      tester.view.displayFeatures = <DisplayFeature>[
        const DisplayFeature(
          bounds: Rect.fromLTWH(530, 0, 4, 900),
          type: DisplayFeatureType.fold,
          state: DisplayFeatureState.postureFlat,
        ),
        const DisplayFeature(
          bounds: Rect.fromLTWH(1060, 0, 4, 900),
          type: DisplayFeatureType.fold,
          state: DisplayFeatureState.postureFlat,
        ),
      ];
      await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(
        find.byKey(const ValueKey('countdown-detail-pane')),
        findsOneWidget,
      );
      expect(find.byType(GridView), findsOneWidget);
      expect(find.byType(CountdownCard), findsNWidgets(5));
      await tester.tap(find.byKey(const ValueKey('countdown-details-today')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-detail-title-today')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'half-opened horizontal hinge falls back to one dense content pane',
    (tester) async {
      await _useViewport(tester, const Size(1024, 1366));
      tester.view.displayFeatures = <DisplayFeature>[
        const DisplayFeature(
          bounds: Rect.fromLTWH(0, 680, 1024, 6),
          type: DisplayFeatureType.hinge,
          state: DisplayFeatureState.postureHalfOpened,
        ),
      ];
      await _pumpApp(tester);

      expect(tester.takeException(), isNull);
      expect(find.byKey(const ValueKey('countdown-detail-pane')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-list')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-split-layout')), findsNothing);
      expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const ValueKey('adaptive-nav-home')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('countdown-editor-side-panel')),
        findsNothing,
      );
      expect(find.text('新建倒数日'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
