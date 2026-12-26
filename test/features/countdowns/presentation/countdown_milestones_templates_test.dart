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

  Future<MemoryCountdownRepository> pumpHome(
    WidgetTester tester,
    List<CountdownEvent> events,
  ) async {
    final repository = MemoryCountdownRepository(initialEvents: events);
    await tester.pumpWidget(App(now: now, repository: repository));
    await tester.pumpAndSettle();
    return repository;
  }

  testWidgets(
    'applies the exam template, shows milestone strip, search, and overview',
    (tester) async {
      final repository = await pumpHome(tester, const <CountdownEvent>[]);

      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      expect(find.text('快速模板'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('template-exam')));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<TextFormField>(
              find.byKey(const ValueKey('countdown-title')),
            )
            .controller!
            .text,
        '考试',
      );

      await tester.tap(find.byKey(const ValueKey('save-countdown')));
      await tester.pumpAndSettle();

      final saved = (await repository.load())!;
      expect(saved, hasLength(1));
      final event = saved.single;
      expect(event.title, '考试');
      expect(event.emoji, '📝');
      expect(event.allDay, isTrue);
      expect(event.repeatRule, RepeatRule.none);
      expect(event.targetAt, DateTime(2027, 1, 25));
      expect(event.startAt, DateTime(2026, 12, 26));
      expect(event.note, contains('复习计划'));
      expect(event.milestones.map((milestone) => milestone.label), <String>[
        '基础复习',
        '模拟冲刺',
        '考前检查',
      ]);

      final strip = find.byKey(ValueKey('countdown-milestones-${event.id}'));
      expect(strip, findsOneWidget);
      expect(find.text('下一里程碑 · 基础复习'), findsOneWidget);
      expect(find.text('还有 7 天'), findsOneWidget);
      expect(find.textContaining('已完成 0/3'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('countdown-search')),
        '模拟冲刺',
      );
      await tester.pumpAndSettle();
      expect(find.byKey(ValueKey('countdown-${event.id}')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('clear-countdown-search')));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const ValueKey('countdown-overview')));
      await tester.pumpAndSettle();
      final milestonePanel = find.byKey(
        const ValueKey('countdown-overview-next-milestone'),
      );
      expect(milestonePanel, findsOneWidget);
      expect(
        find.descendant(
          of: milestonePanel,
          matching: find.textContaining('最近里程碑'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: milestonePanel, matching: find.text('基础复习')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: milestonePanel, matching: find.text('还有 7 天')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('close-countdown-overview')));
      await tester.pumpAndSettle();

      // The birthday template repeats yearly and therefore leaves milestones out.
      await tester.tap(find.byKey(const ValueKey('create-countdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('template-birthday')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('save-countdown')));
      await tester.pumpAndSettle();
      final allEvents = (await repository.load())!;
      final birthday = allEvents.singleWhere(
        (candidate) => candidate.title == '生日',
      );
      expect(birthday.repeatRule, RepeatRule.yearly);
      expect(birthday.milestones, isEmpty);
      expect(
        find.byKey(ValueKey('countdown-milestones-${birthday.id}')),
        findsNothing,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('adds and removes milestones while editing an event', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'project',
      title: '项目上线',
      targetAt: DateTime(2027, 1, 15),
      createdAt: DateTime(2026, 12, 1),
      allDay: true,
      emoji: '🚀',
      colorValue: 0xFF0061A4,
      milestones: <CountdownMilestone>[
        CountdownMilestone(label: '内测', targetAt: DateTime(2027, 1, 5)),
        CountdownMilestone(label: '上线准备', targetAt: DateTime(2027, 1, 12)),
      ],
    );
    final repository = await pumpHome(tester, <CountdownEvent>[event]);

    final strip = find.byKey(const ValueKey('countdown-milestones-project'));
    expect(strip, findsOneWidget);
    expect(find.text('下一里程碑 · 内测'), findsOneWidget);
    expect(find.text('还有 10 天'), findsOneWidget);

    await tester.tap(
      find.byKey(const ValueKey('countdown-more-actions-project')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.byKey(const ValueKey('add-milestone')),
      find.byType(ListView),
      const Offset(0, -300),
    );
    await tester.tap(find.byKey(const ValueKey('add-milestone')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('milestone-label')), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('milestone-label')),
      '发布复盘',
    );
    await tester.tap(find.byKey(const ValueKey('milestone-save')));
    await tester.pumpAndSettle();
    expect(find.text('发布复盘'), findsOneWidget);

    await tester.ensureVisible(
      find.byKey(const ValueKey('remove-milestone-0')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('remove-milestone-0')));
    await tester.pumpAndSettle();
    expect(find.text('内测'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    final saved = (await repository.load())!.single;
    expect(saved.milestones.map((milestone) => milestone.label), <String>[
      '发布复盘',
      '上线准备',
    ]);
    expect(saved.milestones.first.targetAt, DateTime(2027, 1, 8));
    expect(find.text('下一里程碑 · 发布复盘'), findsOneWidget);
    expect(find.text('还有 13 天'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('repeating events hide milestones and clear them on save', (
    tester,
  ) async {
    final event = CountdownEvent(
      id: 'weekly',
      title: '每周复盘',
      targetAt: DateTime(2027, 1, 2, 20),
      createdAt: DateTime(2026, 12, 1),
      allDay: false,
      repeatRule: RepeatRule.weekly,
      emoji: '🗓️',
      colorValue: 0xFF006C4C,
      milestones: <CountdownMilestone>[
        CountdownMilestone(label: '旧里程碑', targetAt: DateTime(2027, 1, 1)),
      ],
    );
    final repository = await pumpHome(tester, <CountdownEvent>[event]);
    expect(
      find.byKey(const ValueKey('countdown-milestones-weekly')),
      findsNothing,
    );

    await tester.tap(
      find.byKey(const ValueKey('countdown-more-actions-weekly')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('编辑'));
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
      find.byKey(const ValueKey('milestones-disabled')),
      find.byType(ListView),
      const Offset(0, -300),
    );
    expect(find.text('重复倒数日暂不使用里程碑'), findsOneWidget);
    expect(find.byKey(const ValueKey('add-milestone')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();
    final saved = (await repository.load())!.single;
    expect(saved.repeatRule, RepeatRule.weekly);
    expect(saved.milestones, isEmpty);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('copies a readable countdown summary from the card menu', (
    tester,
  ) async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    String? copied;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') {
        copied = (call.arguments as Map<Object?, Object?>)['text'] as String?;
      }
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    final event = CountdownEvent(
      id: 'trip',
      title: '寒假旅行',
      targetAt: DateTime(2027, 1, 15),
      createdAt: DateTime(2026, 12, 10),
      allDay: true,
      emoji: '✈️',
      colorValue: 0xFF8B5000,
    );
    await pumpHome(tester, <CountdownEvent>[event]);

    await tester.tap(find.byKey(const ValueKey('countdown-more-actions-trip')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('复制摘要'));
    await tester.pumpAndSettle();

    expect(copied, '寒假旅行：还有 20 天');
    expect(find.textContaining('已复制摘要：寒假旅行：还有 20 天'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });
}
