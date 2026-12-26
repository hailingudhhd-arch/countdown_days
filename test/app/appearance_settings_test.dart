import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/glass_settings.dart';
import 'package:countdown_days/app/liquid_glass_design.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('switches glass appearance entries from settings', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(900, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final store = MemoryGlassSettingsStore();

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21),
        repository: MemoryCountdownRepository(initialEvents: const []),
        glassSettingsStore: store,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('liquid-glass-settings')));
    await tester.pumpAndSettle();

    Future<void> tapEntry(String key) async {
      final finder = find.byKey(ValueKey(key));
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tapEntry('visual-theme-ocean');
    expect(await store.loadVisualTheme(), GlassVisualTheme.ocean);
    await tapEntry('visual-theme-sunset');
    expect(await store.loadVisualTheme(), GlassVisualTheme.sunset);
    await tapEntry('card-tone-clear');
    expect(await store.loadCardToneMode(), CardToneMode.clear);
    await tapEntry('card-density-compact');
    expect(await store.loadCardDensity(), GlassCardDensity.compact);
    await tapEntry('button-bounce-switch');
    expect(await store.loadButtonBounceEnabled(), isFalse);

    final close = find.byKey(const ValueKey('close-glass-settings'));
    await tester.ensureVisible(close);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
