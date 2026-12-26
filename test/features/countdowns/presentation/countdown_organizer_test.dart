import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  final now = DateTime(2026, 12, 26, 10);
  final sampleEvents = <CountdownEvent>[
    CountdownEvent(
      id: 'past',
      title: '旧目标',
      targetAt: DateTime(2026, 1, 1),
      createdAt: DateTime(2025, 12, 1),
      emoji: '✅',
      colorValue: 0xFF735C00,
      note: '已完成复盘',
    ),
    CountdownEvent(
      id: 'today',
      title: '今天交表',
      targetAt: DateTime(2026, 12, 26),
      createdAt: DateTime(2026, 12, 20),
      emoji: '📄',
      colorValue: 0xFF0061A4,
      note: '带上身份证',
    ),
    CountdownEvent(
      id: 'trip',
      title: '寒假旅行',
      targetAt: DateTime(2027, 1, 15),
      createdAt: DateTime(2026, 12, 10),
      emoji: '✈️',
      colorValue: 0xFF8B5000,
      note: '记得带相机和充电宝',
    ),
    CountdownEvent(
      id: 'birthday',
      title: '生日',
      targetAt: DateTime(2027, 2, 1),
      createdAt: DateTime(2026, 12, 1),
      emoji: '🎂',
      colorValue: 0xFF8C4A60,
      isPinned: true,
      repeatRule: RepeatRule.yearly,
      note: '订蛋糕',
    ),
  ];

  Future<MemoryCountdownRepository> pumpHome(
    WidgetTester tester,
    List<CountdownEvent> events,
  ) async {
    final repository = MemoryCountdownRepository(initialEvents: events);
    await tester.pumpWidget(App(now: now, repository: repository));
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets('shows notes and supports search, filters, and empty recovery', (
    tester,
  ) async {
    await pumpHome(tester, sampleEvents);

    expect(find.byKey(const ValueKey('countdown-note-birthday')), findsOne);
    expect(find.text('订蛋糕'), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-search')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('countdown-search')),
      '相机',
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('countdown-trip')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-note-trip')), findsOneWidget);
    expect(find.text('记得带相机和充电宝'), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-birthday')), findsNothing);
    expect(
      find.byKey(const ValueKey('clear-countdown-search')),
      findsOneWidget,
    );

    // Multiple space-separated tokens all have to match title/note/date.
    await tester.enterText(
      find.byKey(const ValueKey('countdown-search')),
      '2027 相机',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-trip')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-birthday')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('clear-countdown-search')));
    await tester.pumpAndSettle();
    final searchField = tester.widget<TextField>(
      find.byKey(const ValueKey('countdown-search')),
    );
    expect(searchField.controller!.text, isEmpty);
    expect(find.byKey(const ValueKey('countdown-birthday')), findsOneWidget);
    expect(find.text('订蛋糕'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('countdown-filter-pinned')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-birthday')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-trip')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('countdown-filter-past')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-past')), findsOneWidget);
    expect(find.text('旧目标'), findsOneWidget);
    expect(find.text('已完成复盘'), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-birthday')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('countdown-filter-today')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-today')), findsOneWidget);
    expect(find.text('今天交表'), findsOneWidget);
    expect(find.text('带上身份证'), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-past')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('countdown-filter-upcoming')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-birthday')), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-past')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('countdown-filter-today')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-search')),
      '不存在',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-filter-empty')),
      findsOneWidget,
    );
    expect(find.textContaining('没有找到同时符合'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('clear-countdown-filters')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('countdown-filter-empty')), findsNothing);
    expect(find.byKey(const ValueKey('countdown-birthday')), findsOneWidget);
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('countdown-search')))
          .controller!
          .text,
      isEmpty,
    );

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('duplicates a countdown from the card menu', (tester) async {
    final repository = await pumpHome(tester, [sampleEvents[2]]);

    await tester.tap(find.byKey(const ValueKey('countdown-more-actions-trip')));
    await tester.pumpAndSettle();
    expect(find.text('复制一份'), findsOneWidget);

    await tester.tap(find.text('复制一份'));
    await tester.pumpAndSettle();

    final stored = await repository.load();
    expect(stored, hasLength(2));
    final copy = stored!.firstWhere((event) => event.id != 'trip');
    expect(copy.title, '寒假旅行 副本');
    expect(copy.note, '记得带相机和充电宝');
    expect(copy.isPinned, isFalse);
    expect(find.text('寒假旅行 副本'), findsOneWidget);
    expect(find.byKey(ValueKey('countdown-note-${copy.id}')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('creates and edits a note from the editor', (tester) async {
    final repository = await pumpHome(tester, const []);

    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '期末考试',
    );
    await tester.enterText(
      find.byKey(const ValueKey('countdown-note')),
      '带准考证和黑色签字笔',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    var stored = await repository.load();
    expect(stored!.single.title, '期末考试');
    expect(stored.single.note, '带准考证和黑色签字笔');
    expect(find.text('带准考证和黑色签字笔'), findsOneWidget);

    await tester.tap(find.text('期末考试'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-note')),
      '考前再看一遍公式',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    stored = await repository.load();
    expect(stored!.single.note, '考前再看一遍公式');
    expect(find.text('考前再看一遍公式'), findsOneWidget);
    expect(find.text('带准考证和黑色签字笔'), findsNothing);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Ctrl+F focuses the home search field', (tester) async {
    await pumpHome(tester, [sampleEvents[2]]);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pump();

    final field = tester.widget<TextField>(
      find.byKey(const ValueKey('countdown-search')),
    );
    expect(field.focusNode!.hasFocus, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Escape clears search and Ctrl+N opens the editor', (
    tester,
  ) async {
    await pumpHome(tester, [sampleEvents[2]]);

    await tester.tap(find.byKey(const ValueKey('countdown-search')));
    await tester.pump();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-search')),
      '不存在',
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('countdown-filter-empty')),
      findsOneWidget,
    );

    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pump();
    expect(
      tester
          .widget<TextField>(find.byKey(const ValueKey('countdown-search')))
          .controller!
          .text,
      isEmpty,
    );
    expect(find.byKey(const ValueKey('countdown-trip')), findsOneWidget);

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyN);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();
    expect(find.text('新建倒数日'), findsOneWidget);
    expect(find.byKey(const ValueKey('countdown-title')), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
