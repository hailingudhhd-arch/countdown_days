import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/first_run_onboarding.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_editor_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('first run onboarding shows once and can be skipped', (
    tester,
  ) async {
    final settings = MemoryGlassSettingsStore(
      initialOnboardingCompleted: false,
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 30, 9),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settings,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('first-run-onboarding')), findsOneWidget);
    expect(find.text('重要日子，一眼记住'), findsOneWidget);
    expect(find.text('跳过'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-skip')));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('first-run-onboarding')), findsNothing);
    expect(await settings.loadOnboardingCompleted(), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets(
    'onboarding overlay blocks taps to the home controls underneath',
    (tester) async {
      final semantics = tester.ensureSemantics();
      final settings = MemoryGlassSettingsStore(
        initialOnboardingCompleted: false,
      );
      final event = CountdownEvent(
        id: 'underlay',
        title: '底层事件',
        targetAt: DateTime(2027, 1, 15),
        createdAt: DateTime(2026, 12, 1),
        allDay: true,
        emoji: '🚀',
        colorValue: 0xFF0061A4,
      );
      await tester.pumpWidget(
        App(
          now: DateTime(2026, 12, 30, 9),
          repository: MemoryCountdownRepository(
            initialEvents: <CountdownEvent>[event],
          ),
          glassSettingsStore: settings,
        ),
      );
      await tester.pumpAndSettle();
      final more = find.byKey(
        const ValueKey('countdown-more-actions-underlay'),
      );
      expect(more, findsOneWidget);
      await tester.tapAt(tester.getCenter(more));
      await tester.pumpAndSettle();

      expect(
        find.byKey(const ValueKey('first-run-onboarding')),
        findsOneWidget,
      );
      expect(find.byType(CountdownEditorScreen), findsNothing);
      expect(find.text('编辑'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('底层事件')),
        findsNothing,
        reason: 'the modal guide must hide home semantics from screen readers',
      );
      await tester.pumpWidget(const SizedBox.shrink());
      semantics.dispose();
    },
  );

  testWidgets('first run onboarding walks through pages and starts the app', (
    tester,
  ) async {
    final settings = MemoryGlassSettingsStore(
      initialOnboardingCompleted: false,
    );
    await tester.pumpWidget(
      App(
        now: DateTime(2026, 12, 30, 9),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: settings,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('数据保存在你的设备上'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.text('从一条倒数日开始'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('first-run-onboarding')), findsNothing);
    expect(await settings.loadOnboardingCompleted(), isTrue);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('onboarding respects reduced motion and keeps its semantics', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var completed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(disableAnimations: true),
          child: FirstRunOnboarding(
            onCompleted: () async {
              completed = true;
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('倒数日首次启动引导'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('onboarding-next')));
    await tester.pump();
    expect(find.text('数据保存在你的设备上'), findsOneWidget);
    await tester.pumpAndSettle();
    expect(completed, isFalse);
    semantics.dispose();
  });

  test(
    'file settings default onboarding to incomplete and persist it',
    () async {
      final directory = await Directory.systemTemp.createTemp(
        'countdown-onboarding-',
      );
      addTearDown(() => directory.delete(recursive: true));
      final store = JsonFileGlassSettingsStore(
        directoryProvider: () async => directory,
      );

      expect(await store.loadOnboardingCompleted(), isFalse);
      await store.saveOnboardingCompleted(true);
      expect(await store.loadOnboardingCompleted(), isTrue);
    },
  );
}
