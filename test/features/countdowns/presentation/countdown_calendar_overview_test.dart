import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_home_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  final now = DateTime(2026, 12, 26, 10);

  Future<MemoryCountdownRepository> pumpHome(
    WidgetTester tester,
    List<CountdownEvent> events,
  ) async {
    final repository = MemoryCountdownRepository(initialEvents: events);
    await tester.pumpWidget(App(now: now, repository: repository));
    await tester.pumpAndSettle();
    return repository;
  }

  List<String> builtCardIds(WidgetTester tester) {
    return tester
        .widgetList<CountdownCard>(find.byType(CountdownCard))
        .map((card) => card.event.id)
        .toList(growable: false);
  }

  testWidgets(
    'browses the month calendar, selects days, and creates on a day',
    (tester) async {
      final events = <CountdownEvent>[
        CountdownEvent(
          id: 'weekly',
          title: '每周复盘',
          targetAt: DateTime(2026, 12, 3, 9),
          createdAt: DateTime(2026, 11, 1),
          allDay: false,
          repeatRule: RepeatRule.weekly,
          emoji: '📋',
          colorValue: 0xFF0061A4,
        ),
        CountdownEvent(
          id: 'holiday',
          title: '圣诞聚会',
          targetAt: DateTime(2026, 12, 25),
          createdAt: DateTime(2026, 11, 2),
          emoji: '🎄',
          colorValue: 0xFF006C4C,
        ),
        CountdownEvent(
          id: 'today',
          title: '今天交表',
          targetAt: DateTime(2026, 12, 26),
          createdAt: DateTime(2026, 12, 20),
          emoji: '📄',
          colorValue: 0xFF8B5000,
        ),
        CountdownEvent(
          id: 'trip',
          title: '寒假旅行',
          targetAt: DateTime(2027, 1, 15, 9),
          createdAt: DateTime(2026, 12, 10),
          allDay: false,
          emoji: '✈️',
          colorValue: 0xFF8C4A60,
        ),
      ];
      await pumpHome(tester, events);

      await tester.tap(find.byKey(const ValueKey('toggle-countdown-view')));
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('countdown-calendar')), findsOneWidget);
      expect(find.text('2026年12月'), findsOneWidget);
      expect(find.textContaining('12月有 7 个日期安排了倒数日'), findsOneWidget);
      expect(builtCardIds(tester), containsAll(<String>['weekly', 'holiday']));

      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-25')));
      await tester.pumpAndSettle();
      expect(find.text('12月25日 周五 · 1 个倒数日'), findsOneWidget);
      expect(builtCardIds(tester), <String>['holiday']);

      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-24')));
      await tester.pumpAndSettle();
      expect(find.text('12月24日 周四 · 1 个倒数日'), findsOneWidget);
      expect(builtCardIds(tester), <String>['weekly']);

      // Tapping the selected day again returns to the full month.
      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-24')));
      await tester.pumpAndSettle();
      expect(find.textContaining('12月有 7 个日期安排了倒数日'), findsOneWidget);
      expect(find.byKey(const ValueKey('calendar-clear-day')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('calendar-next-month')));
      await tester.pumpAndSettle();
      expect(find.text('2027年1月'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('calendar-day-2027-01-15')),
        findsOneWidget,
      );
      // Thursdays in January (weekly) plus the trip on Jan 15.
      expect(find.textContaining('1月有 5 个日期安排了倒数日'), findsOneWidget);
      expect(builtCardIds(tester), contains('trip'));

      await tester.tap(find.byKey(const ValueKey('calendar-today-button')));
      await tester.pumpAndSettle();
      expect(find.text('2026年12月'), findsOneWidget);
      expect(find.text('12月26日 周六 · 1 个倒数日'), findsOneWidget);
      expect(builtCardIds(tester), <String>['today']);

      await tester.tap(find.byKey(const ValueKey('calendar-clear-day')));
      await tester.pumpAndSettle();
      expect(find.textContaining('12月有 7 个日期安排了倒数日'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('calendar-day-2026-12-30')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('calendar-day-empty')), findsOneWidget);
      expect(find.text('这一天没有倒数日'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('calendar-create-on-day')));
      await tester.pumpAndSettle();
      expect(find.text('新建倒数日'), findsOneWidget);
      expect(find.text('2026-12-30'), findsOneWidget);
      expect(find.byKey(const ValueKey('pick-start-date')), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('shows start-date progress and clears it by editing', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'progress',
      title: '项目上线',
      targetAt: DateTime(2027, 1, 5),
      createdAt: DateTime(2026, 11, 1),
      allDay: false,
      startAt: DateTime(2026, 12, 6),
      emoji: '🚀',
      colorValue: 0xFF0061A4,
    );
    await pumpHome(tester, [event]);

    expect(
      find.byKey(const ValueKey('countdown-progress-progress')),
      findsOneWidget,
    );
    expect(find.text('时间进度'), findsOneWidget);
    expect(find.text('68%'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('countdown-more-actions-progress')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    expect(find.text('编辑倒数日'), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-start-date')), findsOneWidget);
    expect(find.text('2026-12-06'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('clear-start-date')));
    await tester.tap(find.byKey(const ValueKey('clear-start-date')));
    await tester.pumpAndSettle();
    expect(find.text('未设置'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-progress-progress')),
      findsNothing,
    );
    expect(find.text('时间进度'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('changes countdown ordering from the sort menu', (tester) async {
    final events = <CountdownEvent>[
      CountdownEvent(
        id: 'trip',
        title: '旅行',
        targetAt: DateTime(2027, 1, 15, 9),
        createdAt: DateTime(2026, 12, 10),
        allDay: false,
        emoji: '✈️',
        colorValue: 0xFF8B5000,
      ),
      CountdownEvent(
        id: 'birthday',
        title: '生日',
        targetAt: DateTime(2027, 2, 1),
        createdAt: DateTime(2026, 12, 20),
        isPinned: true,
        repeatRule: RepeatRule.yearly,
        emoji: '🎂',
        colorValue: 0xFF8C4A60,
      ),
    ];
    await pumpHome(tester, events);

    expect(builtCardIds(tester).first, 'birthday');

    await tester.tap(find.byKey(const ValueKey('countdown-sort-button')));
    await tester.pumpAndSettle();
    expect(find.text('智能排序'), findsOneWidget);
    expect(find.text('最近到期'), findsOneWidget);
    expect(find.text('按名称'), findsOneWidget);
    expect(find.text('最近创建'), findsOneWidget);
    expect(find.text('按颜色'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('countdown-sort-title')));
    await tester.pumpAndSettle();
    expect(builtCardIds(tester).first, 'trip');

    await tester.tap(find.byKey(const ValueKey('countdown-sort-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('countdown-sort-newest')));
    await tester.pumpAndSettle();
    expect(builtCardIds(tester).first, 'birthday');

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens the overview sheet with next event, stats, and chart', (
    tester,
  ) async {
    final events = <CountdownEvent>[
      CountdownEvent(
        id: 'past',
        title: '旧目标',
        targetAt: DateTime(2026, 1, 1),
        createdAt: DateTime(2025, 12, 1),
        emoji: '✅',
        colorValue: 0xFF735C00,
      ),
      CountdownEvent(
        id: 'today',
        title: '今天交表',
        targetAt: DateTime(2026, 12, 26),
        createdAt: DateTime(2026, 12, 20),
        emoji: '📄',
        colorValue: 0xFF0061A4,
      ),
      CountdownEvent(
        id: 'trip',
        title: '寒假旅行',
        targetAt: DateTime(2027, 1, 15, 9),
        createdAt: DateTime(2026, 12, 10),
        allDay: false,
        emoji: '✈️',
        colorValue: 0xFF8B5000,
      ),
      CountdownEvent(
        id: 'birthday',
        title: '生日',
        targetAt: DateTime(2027, 2, 1),
        createdAt: DateTime(2026, 12, 1),
        isPinned: true,
        repeatRule: RepeatRule.yearly,
        emoji: '🎂',
        colorValue: 0xFF8C4A60,
      ),
    ];
    await pumpHome(tester, events);

    await tester.tap(find.byKey(const ValueKey('countdown-overview')));
    await tester.pumpAndSettle();

    expect(
      find.byKey(const ValueKey('countdown-overview-sheet')),
      findsOneWidget,
    );
    expect(find.text('倒数日概览'), findsOneWidget);
    expect(find.text('共 4 个倒数日 · 置顶 1 个'), findsOneWidget);

    final nextPanel = find.byKey(const ValueKey('countdown-overview-next'));
    expect(
      find.descendant(of: nextPanel, matching: find.text('下一个倒数日')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: nextPanel, matching: find.text('今天交表')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: nextPanel, matching: find.text('就是今天')),
      findsOneWidget,
    );

    Finder statValue(String id, String value) {
      return find.descendant(
        of: find.byKey(ValueKey('countdown-overview-stat-$id')),
        matching: find.text(value),
      );
    }

    expect(statValue('total', '4'), findsOneWidget);
    expect(statValue('upcoming', '3'), findsOneWidget);
    expect(statValue('today', '1'), findsOneWidget);
    expect(statValue('past', '1'), findsOneWidget);
    expect(find.text('共 3 个期待'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('countdown-overview-chart')),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('close-countdown-overview')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-overview-sheet')),
      findsNothing,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
