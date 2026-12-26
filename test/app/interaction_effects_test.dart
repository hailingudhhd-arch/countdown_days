import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/interaction_effects.dart';
import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget host(
    Widget child, {
    bool reduceMotion = false,
    bool bounceEnabled = true,
  }) {
    final app = MaterialApp(
      builder: (context, inner) {
        if (!reduceMotion) {
          return inner!;
        }
        return MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: inner!,
        );
      },
      home: Scaffold(
        body: Center(child: SizedBox(width: 340, height: 160, child: child)),
      ),
    );
    return GlassMotionScope(buttonBounceEnabled: bounceEnabled, child: app);
  }

  testWidgets('MagneticPointer follows a hovering mouse and springs back', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        Center(
          child: MagneticPointer(
            child: TextButton(
              onPressed: () => taps += 1,
              child: const Text('磁吸按钮'),
            ),
          ),
        ),
      ),
    );

    final transform = find.byKey(const ValueKey('magnetic-pointer-transform'));
    expect(transform, findsOneWidget);
    expect(tester.widget<Transform>(transform).transform.getTranslation().x, 0);

    final center = tester.getCenter(find.text('磁吸按钮'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(center + const Offset(30, 12));
    await tester.pumpAndSettle();

    final pulled = tester.widget<Transform>(transform).transform;
    expect(pulled.getTranslation().x, greaterThan(1));
    expect(pulled.getTranslation().y, greaterThan(0.5));

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    final rested = tester.widget<Transform>(transform).transform;
    expect(rested.getTranslation().x, closeTo(0, 0.01));
    expect(rested.getTranslation().y, closeTo(0, 0.01));

    await tester.tap(find.text('磁吸按钮'));
    await tester.pumpAndSettle();
    expect(taps, 1);
  });

  testWidgets('TapBurst paints one short burst and never blocks taps', (
    tester,
  ) async {
    var taps = 0;
    await tester.pumpWidget(
      host(
        Center(
          child: TapBurst(
            color: Colors.blue,
            child: TextButton(
              onPressed: () => taps += 1,
              child: const Text('爆发按钮'),
            ),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('tap-burst-paint')), findsNothing);
    await tester.tap(find.text('爆发按钮'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byKey(const ValueKey('tap-burst-paint')), findsOneWidget);
    expect(taps, 1);

    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('tap-burst-paint')), findsNothing);
  });

  testWidgets('PointerTilt tilts toward the pointer and clears after exit', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        PointerTilt(
          child: DecoratedBox(
            decoration: BoxDecoration(color: Colors.blue.shade100),
            child: const Center(child: Text('倾斜卡片')),
          ),
        ),
      ),
    );

    final transform = find.byKey(const ValueKey('pointer-tilt-transform'));
    expect(transform, findsOneWidget);
    expect(
      tester.widget<Transform>(transform).transform.storage[9],
      closeTo(0, 0.0001),
    );

    final center = tester.getCenter(find.text('倾斜卡片'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    await mouse.moveTo(center + const Offset(120, 45));
    await tester.pumpAndSettle();

    final tilted = tester.widget<Transform>(transform).transform;
    expect(tilted.storage[9].abs(), greaterThan(0.0001));
    expect(find.byKey(const ValueKey('pointer-tilt-glow')), findsOneWidget);

    await mouse.moveTo(Offset.zero);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('pointer-tilt-glow')), findsNothing);
  });

  testWidgets('StaggeredReveal fades rows in and settles at full opacity', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(const StaggeredReveal(index: 2, child: Center(child: Text('错峰入场')))),
    );

    Opacity opacityOf() => tester.widget<Opacity>(
      find.descendant(
        of: find.byType(StaggeredReveal),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacityOf().opacity, lessThan(0.05));
    await tester.pumpAndSettle();
    expect(opacityOf().opacity, 1);
  });

  testWidgets('SwipeActions reveals, triggers and closes actions', (
    tester,
  ) async {
    var copied = 0;
    var pinned = 0;
    var deleted = 0;

    await tester.pumpWidget(
      host(
        SwipeActions(
          leftActions: <SwipeAction>[
            SwipeAction(
              id: 'copy',
              label: '复制',
              icon: Icons.copy_rounded,
              color: Colors.blue,
              onPressed: () => copied += 1,
            ),
          ],
          rightActions: <SwipeAction>[
            SwipeAction(
              id: 'pin',
              label: '置顶',
              icon: Icons.push_pin,
              color: Colors.indigo,
              onPressed: () => pinned += 1,
            ),
            SwipeAction(
              id: 'delete',
              label: '删除',
              icon: Icons.delete_outline_rounded,
              color: Colors.red,
              onPressed: () => deleted += 1,
            ),
          ],
          child: const ColoredBox(
            color: Colors.white,
            child: Center(child: Text('可滑动卡片')),
          ),
        ),
      ),
    );

    expect(find.byKey(const ValueKey('swipe-action-pin')), findsNothing);

    // Swipe left reveals the right-side actions and delete fires.
    await tester.drag(find.text('可滑动卡片'), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swipe-action-pin')), findsOneWidget);
    expect(find.byKey(const ValueKey('swipe-action-delete')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swipe-action-delete')));
    await tester.pumpAndSettle();
    expect(deleted, 1);
    expect(find.byKey(const ValueKey('swipe-action-delete')), findsNothing);

    // Swipe right reveals the left-side action and copy fires.
    await tester.drag(find.text('可滑动卡片'), const Offset(180, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swipe-action-copy')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swipe-action-copy')));
    await tester.pumpAndSettle();
    expect(copied, 1);

    // A tap on the shifted card closes the revealed pane without triggering.
    await tester.drag(find.text('可滑动卡片'), const Offset(-220, 0));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swipe-action-pin')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('swipe-close-barrier')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('swipe-action-pin')), findsNothing);
    expect(pinned, 0);
  });

  testWidgets('ShakeOnInvalid shakes once on demand and returns to rest', (
    tester,
  ) async {
    final key = GlobalKey<ShakeOnInvalidState>();
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              ShakeOnInvalid(
                key: key,
                child: const SizedBox(height: 40, child: Text('需要抖动的表单')),
              ),
              TextButton(
                onPressed: () => key.currentState?.shake(),
                child: const Text('触发抖动'),
              ),
            ],
          ),
        ),
      ),
    );

    final transform = find.byKey(const ValueKey('shake-on-invalid-transform'));
    Transform current() => tester.widget<Transform>(transform);
    expect(current().transform.getTranslation().x, 0);

    await tester.tap(find.text('触发抖动'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 40));
    expect(current().transform.getTranslation().x.abs(), greaterThan(1));
    await tester.pumpAndSettle();
    expect(current().transform.getTranslation().x, closeTo(0, 0.001));
  });

  testWidgets('reduced motion and the bounce switch disable rich motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        const MagneticPointer(child: Center(child: Text('静态按钮'))),
        bounceEnabled: false,
      ),
    );
    expect(
      find.byKey(const ValueKey('magnetic-pointer-transform')),
      findsNothing,
    );
    expect(find.text('静态按钮'), findsOneWidget);

    await tester.pumpWidget(
      host(
        const StaggeredReveal(index: 4, child: Center(child: Text('静态入场'))),
        reduceMotion: true,
      ),
    );
    final opacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(StaggeredReveal),
        matching: find.byType(Opacity),
      ),
    );
    expect(opacity.opacity, 1);
  });

  testWidgets(
    'home cards expose swipe pin and duplicate without opening menus',
    (tester) async {
      final now = DateTime(2026, 12, 26, 10);
      final event = CountdownEvent(
        id: 'project',
        title: '项目上线',
        targetAt: DateTime(2027, 1, 15),
        createdAt: DateTime(2026, 12, 1),
        allDay: true,
        emoji: '🚀',
        colorValue: 0xFF0061A4,
      );
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[event],
      );
      await tester.pumpWidget(App(now: now, repository: repository));
      await tester.pumpAndSettle();

      final card = find.byKey(const ValueKey('countdown-project'));
      expect(card, findsOneWidget);
      expect(
        find.byKey(const ValueKey('countdown-reveal-project')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('pointer-tilt-transform')),
        findsWidgets,
      );

      await tester.drag(card, const Offset(-240, 0));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('swipe-action-project-pin')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('swipe-action-project-pin')));
      await tester.pumpAndSettle();
      expect((await repository.load())!.single.isPinned, isTrue);

      final updatedCard = find.byKey(const ValueKey('countdown-project'));
      await tester.drag(updatedCard, const Offset(220, 0));
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('swipe-action-project-duplicate')),
        findsOneWidget,
      );
      await tester.tap(
        find.byKey(const ValueKey('swipe-action-project-duplicate')),
      );
      await tester.pumpAndSettle();
      expect(await repository.load(), hasLength(2));
    },
  );
}
