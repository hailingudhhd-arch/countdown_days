import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('deleting an event offers a snackbar undo action', (
    tester,
  ) async {
    final repository = MemoryCountdownRepository(
      initialEvents: <CountdownEvent>[
        CountdownEvent(
          id: 'undo-me',
          title: '可撤销事件',
          targetAt: DateTime(2027, 1, 1),
          createdAt: DateTime(2026, 12, 30),
          allDay: true,
          emoji: '↩️',
          colorValue: 0xFF0061A4,
        ),
      ],
    );
    await tester.pumpWidget(
      App(now: DateTime(2026, 12, 30, 9), repository: repository),
    );
    await tester.pumpAndSettle();

    await tester.tap(
      find.byKey(const ValueKey('countdown-more-actions-undo-me')),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('删除'));
    await tester.pumpAndSettle();
    expect(find.text('删除倒数日？'), findsOneWidget);
    expect(find.textContaining('底部提示条'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, '删除'));
    await tester.pumpAndSettle();
    expect(find.text('可撤销事件'), findsNothing);
    expect(await repository.load(), isEmpty);
    expect(find.text('撤销'), findsOneWidget);

    await tester.tap(find.text('撤销'));
    await tester.pumpAndSettle();
    expect(find.text('可撤销事件'), findsOneWidget);
    expect((await repository.load())!.single.id, 'undo-me');
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
