import 'package:countdown_days/app/glass_motion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('clock transition exposes only the current accessible value', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    Widget clock(String value, {bool reduced = false}) => MaterialApp(
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduced),
        child: Center(
          child: SmoothCountdownText(
            value,
            style: const TextStyle(fontSize: 32),
          ),
        ),
      ),
    );
    try {
      await tester.pumpWidget(clock('00:00:01'));
      await tester.pumpWidget(clock('00:00:00'));
      expect(find.bySemanticsLabel('00:00:00'), findsOneWidget);
      expect(find.bySemanticsLabel('00:00:01'), findsNothing);
      await tester.pumpAndSettle();
      expect(find.text('00:00:01'), findsNothing);
      expect(find.text('00:00:00'), findsOneWidget);
      await tester.pumpWidget(clock('00:00:02', reduced: true));
      expect(find.byType(AnimatedSwitcher), findsNothing);
      expect(find.text('00:00:02'), findsOneWidget);
    } finally {
      semantics.dispose();
    }
  });

  testWidgets(
    'desktop editor transition preserves navigation and form identity',
    (tester) async {
      var builds = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(
            platform: TargetPlatform.windows,
            pageTransitionsTheme: const PageTransitionsTheme(
              builders: {TargetPlatform.windows: GlassPageTransitionsBuilder()},
            ),
          ),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) {
                      builds++;
                      return const Scaffold(body: Text('editor'));
                    },
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pump();
      final before = builds;
      await tester.pump(const Duration(milliseconds: 100));
      expect(builds, before);
      await tester.pumpAndSettle();
      expect(find.text('editor'), findsOneWidget);
      final navigator = tester.state<NavigatorState>(find.byType(Navigator));
      navigator.pop();
      await tester.pumpAndSettle();
      expect(find.text('open'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
