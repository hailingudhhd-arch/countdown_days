import 'dart:async';
import 'dart:io';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/features/countdowns/data/countdown_repository.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/pet/data/pet_repository.dart';
import 'package:countdown_days/features/pet/domain/pet_companion.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

CountdownEvent _pastEvent(String id, String title, DateTime now) {
  return CountdownEvent(
    id: id,
    title: title,
    targetAt: now.subtract(const Duration(days: 1)),
    createdAt: DateTime(2026, 1, 1),
    allDay: true,
    emoji: '📅',
    colorValue: 0xFF0061A4,
  );
}

Future<void> _tapDeleteFlow(
  WidgetTester tester,
  String eventId, {
  bool expectSuccess = true,
}) async {
  final more = find.byKey(ValueKey('countdown-more-actions-$eventId'));
  await tester.ensureVisible(more);
  await tester.tap(more);
  await tester.pumpAndSettle();
  await tester.tap(find.text('删除'));
  await tester.pumpAndSettle();
  expect(find.text('删除倒数日？'), findsOneWidget);
  await tester.tap(find.widgetWithText(FilledButton, '删除'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 20));
  if (expectSuccess) {
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'deleting an event while its reward transaction is in flight keeps the ledger reward',
    (tester) async {
      final now = DateTime(2026, 12, 29, 9);
      final event = _pastEvent('past-delete', '完成即删除', now);
      final pets = _GatedPetRepository();
      final repository = MemoryCountdownRepository(
        initialEvents: <CountdownEvent>[event],
      );

      await tester.pumpWidget(
        App(now: now, repository: repository, petRepository: pets),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(pets.saveStarted.isCompleted, isTrue);
      expect(pets.attemptedSaves, 1);
      expect(pets.stored, isNull);

      await _tapDeleteFlow(tester, event.id);
      expect(await repository.load(), isEmpty);

      // The reward save finishes after the event was deleted. It must still
      // commit to the pet ledger once and not be cancelled or duplicated.
      pets.release();
      await tester.pump();
      await tester.pumpAndSettle();
      final stored = pets.stored;
      expect(stored, isNotNull);
      expect(stored!.completedCountdownIds, <String>['past-delete']);
      expect(stored.coins, 40 + 50);
      expect(pets.attemptedSaves, 1);
      expect(pets.successfulSaves, 1);

      // Extra ticks must not write a second reward or resurrect the event.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(pets.attemptedSaves, 1);
      expect(await repository.load(), isEmpty);

      // Re-importing/restarting with the same completed ID must be treated as
      // already rewarded because the ledger, not event existence, is the record.
      final secondPets = _CountingPetRepository(initial: stored);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        App(
          now: now,
          repository: MemoryCountdownRepository(
            initialEvents: <CountdownEvent>[
              _pastEvent('past-delete', '重新导入同一 ID', now),
            ],
          ),
          petRepository: secondPets,
        ),
      );
      await tester.pumpAndSettle();
      expect(secondPets.attemptedSaves, 0);
      expect(secondPets.stored!.coins, stored.coins);
      expect(secondPets.stored!.completedCountdownIds, <String>['past-delete']);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'reward committed before a failed event deletion stays traceable and deletion can retry',
    (tester) async {
      final now = DateTime(2026, 12, 29, 9);
      final event = _pastEvent('past-save-fail', '删除保存失败', now);
      final pets = _CountingPetRepository();
      final repository = _FailOnceShrinkRepository(
        MemoryCountdownRepository(initialEvents: <CountdownEvent>[event]),
      );

      await tester.pumpWidget(
        App(now: now, repository: repository, petRepository: pets),
      );
      await tester.pumpAndSettle();
      expect(pets.successfulSaves, 1);
      expect(pets.stored!.completedCountdownIds, <String>['past-save-fail']);
      expect(pets.stored!.coins, 40 + 50);

      repository.failNextShrinkSave = true;
      await _tapDeleteFlow(tester, event.id, expectSuccess: false);
      await tester.pumpAndSettle();

      // Event deletion failed: the event and disk still hold the event, while
      // the already committed pet reward remains in the ledger.
      expect(await repository.load(), hasLength(1));
      expect(find.text('删除保存失败'), findsOneWidget);
      expect(find.text('删除倒数日？'), findsNothing);
      expect(pets.stored!.completedCountdownIds, <String>['past-save-fail']);
      expect(pets.stored!.coins, 40 + 50);
      expect(pets.attemptedSaves, 1);
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(pets.attemptedSaves, 1);

      // Retry delete now succeeds; the reward ledger is never awarded twice.
      await _tapDeleteFlow(tester, event.id);
      expect(await repository.load(), isEmpty);
      expect(pets.attemptedSaves, 1);
      expect(pets.stored!.coins, 40 + 50);
      expect(pets.stored!.completedCountdownIds, <String>['past-save-fail']);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _GatedPetRepository implements PetRepository {
  final Completer<void> saveStarted = Completer<void>();
  final Completer<void> _gate = Completer<void>();
  PetCompanion? stored;
  int attemptedSaves = 0;
  int successfulSaves = 0;

  void release() {
    if (!_gate.isCompleted) {
      _gate.complete();
    }
  }

  @override
  Future<PetCompanion?> load() async => stored;

  @override
  Future<void> save(PetCompanion companion) async {
    attemptedSaves += 1;
    if (!saveStarted.isCompleted) {
      saveStarted.complete();
    }
    await _gate.future;
    stored = companion;
    successfulSaves += 1;
  }
}

class _CountingPetRepository implements PetRepository {
  _CountingPetRepository({this.initial});

  final PetCompanion? initial;
  PetCompanion? stored;
  int attemptedSaves = 0;
  int successfulSaves = 0;

  @override
  Future<PetCompanion?> load() async {
    stored ??= initial;
    return stored;
  }

  @override
  Future<void> save(PetCompanion companion) async {
    attemptedSaves += 1;
    stored = companion;
    successfulSaves += 1;
  }
}

class _FailOnceShrinkRepository implements CountdownRepository {
  _FailOnceShrinkRepository(this._delegate);

  final MemoryCountdownRepository _delegate;
  bool failNextShrinkSave = false;
  int _lastLength = 0;

  @override
  Future<List<CountdownEvent>?> load() async {
    final events = await _delegate.load();
    _lastLength = events?.length ?? 0;
    return events;
  }

  @override
  Future<void> save(List<CountdownEvent> events) {
    if (failNextShrinkSave && events.length < _lastLength) {
      failNextShrinkSave = false;
      throw const FileSystemException('simulated event state save failure');
    }
    final snapshot = List<CountdownEvent>.of(events);
    return _delegate.save(snapshot).then((_) {
      _lastLength = snapshot.length;
    });
  }

  @override
  Future<String?> createBackupSnapshot(
    List<CountdownEvent> events, {
    String reason = 'pre-import',
  }) {
    return _delegate.createBackupSnapshot(events, reason: reason);
  }
}
