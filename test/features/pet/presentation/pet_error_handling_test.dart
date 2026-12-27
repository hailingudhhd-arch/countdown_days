import 'dart:async';
import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/pet/application/pet_controller.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:countdown_days/features/pet/presentation/pet_companion_sheet.dart';
import 'package:countdown_days/features/pet/presentation/pet_desktop_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('companion sheet shows load errors and disables mutations', (
    tester,
  ) async {
    final controller = PetController(
      repository: _LoadFailingPetRepository(),
      clock: () => DateTime(2026, 8, 21, 9),
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PetCompanionSheet(controller: controller)),
      ),
    );
    await tester.pump();

    expect(find.byKey(const ValueKey('pet-storage-error')), findsOneWidget);
    expect(find.text(controller.loadError!), findsOneWidget);
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('pet-check-in')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('pet-invite-friend')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('pet-action-feed')))
          .onPressed,
      isNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('companion sheet reports save failures without changing coins', (
    tester,
  ) async {
    final repository = _SaveFailingPetRepository();
    final controller = PetController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21, 9),
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: PetCompanionSheet(controller: controller)),
      ),
    );
    await tester.pump();

    final coinsBefore = controller.companion.coins;
    await tester.tap(find.byKey(const ValueKey('pet-check-in')));
    await tester.pumpAndSettle();

    expect(repository.saves, 1);
    expect(controller.companion.coins, coinsBefore);
    expect(find.text('操作未保存，请稍后重试。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop overlay reports save failures and keeps old state', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final repository = _SaveFailingPetRepository();
    final controller = PetController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21, 9),
    );
    await controller.initialize();

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PetDesktopOverlay(controller: controller, onClose: () {}),
        ),
      ),
    );
    await tester.pump();

    final coinsBefore = controller.companion.coins;
    await tester.tap(find.byKey(const ValueKey('pet-check-in')));
    await tester.pumpAndSettle();

    expect(repository.saves, 1);
    expect(controller.companion.coins, coinsBefore);
    expect(find.text('宠物操作没有保存成功，请重试。'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('desktop overlay disables actions while pet data is loading', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1000, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final loadCompleter = Completer<PetCompanion?>();
    final repository = _PendingLoadPetRepository(loadCompleter.future);
    final controller = PetController(
      repository: repository,
      clock: () => DateTime(2026, 8, 21, 9),
    );
    unawaited(controller.initialize());

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PetDesktopOverlay(controller: controller, onClose: () {}),
        ),
      ),
    );
    await tester.pump();

    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('pet-action-feed')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('pet-check-in')))
          .onPressed,
      isNull,
    );
    expect(
      tester
          .widget<IconButton>(find.byKey(const ValueKey('rename-pet-desktop')))
          .onPressed,
      isNull,
    );

    loadCompleter.complete(null);
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<TextButton>(find.byKey(const ValueKey('pet-action-feed')))
          .onPressed,
      isNotNull,
    );
    expect(controller.isLoading, isFalse);
    controller.dispose();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('countdown creation succeeds when the pet reward cannot save', (
    tester,
  ) async {
    final events = MemoryCountdownRepository(initialEvents: const []);
    final pets = _SaveFailingPetRepository();

    await tester.pumpWidget(
      App(
        now: DateTime(2026, 8, 21, 9),
        repository: events,
        petRepository: pets,
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('create-countdown')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('countdown-title')),
      '宠物奖励失败仍创建',
    );
    await tester.tap(find.byKey(const ValueKey('save-countdown')));
    await tester.pumpAndSettle();

    final stored = await events.load();
    expect(stored, hasLength(1));
    expect(stored!.single.title, '宠物奖励失败仍创建');
    expect(pets.saves, 1);
    expect(find.text('倒数日已创建'), findsOneWidget);
    expect(find.text('操作失败，请重试'), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

class _LoadFailingPetRepository implements PetRepository {
  @override
  Future<PetCompanion?> load() async {
    throw const FormatException('corrupt pet data');
  }

  @override
  Future<void> save(PetCompanion companion) async {}
}

class _SaveFailingPetRepository implements PetRepository {
  int saves = 0;

  @override
  Future<PetCompanion?> load() async => null;

  @override
  Future<void> save(PetCompanion companion) async {
    saves++;
    throw const FileSystemException('simulated pet save failure');
  }
}

class _PendingLoadPetRepository implements PetRepository {
  _PendingLoadPetRepository(this._loadResult);

  final Future<PetCompanion?> _loadResult;

  @override
  Future<PetCompanion?> load() => _loadResult;

  @override
  Future<void> save(PetCompanion companion) async {}
}
