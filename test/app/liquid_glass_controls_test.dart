import 'package:countdown_days/app/liquid_glass_controls.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

void main() {
  testWidgets(
    'fractional drag/reverse/release preserves the last actual value',
    (tester) async {
      var value = 43.61;
      double? committed;
      const key = ValueKey('precise-control');
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Center(
              child: SizedBox(
                width: 400,
                child: StatefulBuilder(
                  builder: (context, setState) => LiquidGlassSlider(
                    key: key,
                    min: 0,
                    max: 100,
                    value: value,
                    onChanged: (next) => setState(() => value = next),
                    onChangeEnd: (next) => committed = next,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      final rect = tester.getRect(find.byKey(key));
      Offset position(double v) =>
          Offset(rect.left + 24 + (rect.width - 48) * v / 100, rect.center.dy);
      final drag = await tester.startGesture(position(value));
      await drag.moveTo(position(80.25));
      await tester.pump(const Duration(milliseconds: 16));
      await drag.moveTo(position(2.37));
      await tester.pump(const Duration(milliseconds: 16));
      await drag.moveTo(position(80.25));
      // Deliberately release before any parent rebuild of the final move.
      await drag.up();
      await tester.pumpAndSettle();
      expect(value, closeTo(80.25, .00001));
      expect(committed, closeTo(80.25, .00001));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('keyboard increment and Shift fine adjustment stay continuous', (
    tester,
  ) async {
    var value = 43.61;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: StatefulBuilder(
                builder: (context, setState) => LiquidGlassSlider(
                  min: 0,
                  max: 100,
                  value: value,
                  focusNode: focus,
                  onChanged: (next) => setState(() => value = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    focus.requestFocus();
    await tester.pumpAndSettle();
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.pumpAndSettle();
    expect(value, closeTo(44.61, .00001));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
    await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
    await tester.pumpAndSettle();
    expect(value, closeTo(44.62, .00001));
  });

  testWidgets('switch thumb supports actual touch drag in both directions', (
    tester,
  ) async {
    var value = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 500,
              child: StatefulBuilder(
                builder: (context, setState) => LiquidGlassSwitchTile(
                  value: value,
                  title: const Text('Glass'),
                  onChanged: (next) => setState(() => value = next),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final rect = tester.getRect(find.byType(glass.GlassSwitch));
    for (final direction in [true, false]) {
      final start = Offset(
        direction ? rect.left + 18 : rect.right - 18,
        rect.center.dy,
      );
      final end = Offset(
        direction ? rect.right - 5 : rect.left + 5,
        rect.center.dy,
      );
      final drag = await tester.startGesture(start);
      await drag.moveTo(end);
      await tester.pump(const Duration(milliseconds: 16));
      await drag.up();
      await tester.pumpAndSettle();
      expect(value, direction);
    }
    expect(tester.takeException(), isNull);
  });
}
