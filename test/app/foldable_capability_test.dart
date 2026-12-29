import 'dart:ui' as ui;

import 'package:countdown_days/app/foldable_capability.dart';
import 'package:countdown_days/app/responsive_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

ui.DisplayFeature _feature({
  required Rect bounds,
  ui.DisplayFeatureType type = ui.DisplayFeatureType.fold,
  ui.DisplayFeatureState state = ui.DisplayFeatureState.postureFlat,
}) {
  return ui.DisplayFeature(bounds: bounds, type: type, state: state);
}

void main() {
  group('Foldable geometry resolution', () {
    test(
      'ordinary devices with no display features degrade to single panel',
      () {
        final snapshot = resolveFoldableSnapshot(
          windowSize: const Size(390, 844),
        );
        expect(snapshot.hasFoldGeometry, isFalse);
        expect(snapshot.formFactor, FoldPanelFormFactor.single);
        expect(snapshot.panelCount, 1);
        expect(snapshot.hingeBands, isEmpty);

        final base = ResponsiveLayout.fromWidth(1280, height: 900);
        final plan = FoldableLayoutPlan(base: base, snapshot: snapshot);
        expect(plan.isFoldAware, isFalse);
        expect(plan.paneLimit, isNull);
        expect(plan.layout.homeColumnCount, base.homeColumnCount);
        expect(plan.layout.showPersistentDetailPane, isTrue);
        expect(plan.layout.foldPanelLimit, isNull);
      },
    );

    test('a vertical hinge creates two panels and a protected hinge band', () {
      final snapshot = resolveFoldableSnapshot(
        windowSize: const Size(1024, 1366),
        displayFeatures: <ui.DisplayFeature>[
          _feature(
            bounds: const Rect.fromLTWH(510, 0, 4, 1366),
            type: ui.DisplayFeatureType.hinge,
          ),
        ],
      );
      expect(snapshot.formFactor, FoldPanelFormFactor.dualScreen);
      expect(snapshot.posture, FoldPosture.flat);
      expect(snapshot.panelCount, 2);
      // The 4dp hinge at x=510..514 expands to an 8dp safety margin on each
      // side, and usable panels exclude that protected band.
      expect(snapshot.panels[0].bounds, const Rect.fromLTRB(0, 0, 504, 1366));
      expect(
        snapshot.panels[1].bounds,
        const Rect.fromLTRB(520, 0, 1024, 1366),
      );
      expect(
        snapshot.hingeBands.single,
        const Rect.fromLTRB(504, 0, 520, 1366),
      );

      final base = ResponsiveLayout.fromWidth(1024, height: 1366);
      final plan = FoldableLayoutPlan(base: base, snapshot: snapshot);
      expect(plan.paneLimit, 2);
      expect(plan.crossesHinge(const Rect.fromLTWH(480, 80, 60, 200)), isTrue);
      expect(plan.crossesHinge(const Rect.fromLTWH(40, 80, 120, 200)), isFalse);

      final slices = plan.sliceAcrossPanels(
        const Rect.fromLTWH(0, 0, 1024, 1366),
      );
      expect(slices, hasLength(2));
      for (final slice in slices) {
        expect(plan.crossesHinge(slice.rect), isFalse);
      }
      expect(plan.layout.homeColumnCount, 2);
      expect(plan.layout.showPersistentDetailPane, isFalse);
      expect(plan.layout.calendarColumnCount, 2);
      expect(plan.layout.usesEditorSidePanel, isTrue);
    });

    test('two fold lines derive tri-fold panels without hard-coded sizes', () {
      for (final size in const <Size>[Size(1600, 900), Size(780, 600)]) {
        final first = size.width * 0.333;
        final second = size.width * 0.666;
        final snapshot = resolveFoldableSnapshot(
          windowSize: size,
          displayFeatures: <ui.DisplayFeature>[
            _feature(bounds: Rect.fromLTWH(first, 0, 3, size.height)),
            _feature(bounds: Rect.fromLTWH(second, 0, 3, size.height)),
          ],
        );
        expect(
          snapshot.formFactor,
          FoldPanelFormFactor.triFold,
          reason: '$size',
        );
        expect(snapshot.panelCount, 3, reason: '$size');
        expect(
          snapshot.panels.every((panel) => panel.bounds.width > 48),
          isTrue,
        );

        final plan = FoldableLayoutPlan(
          base: ResponsiveLayout.fromWidth(size.width, height: size.height),
          snapshot: snapshot,
        );
        expect(plan.paneLimit, 3);
        expect(plan.layout.foldPanelLimit, 3);
        expect(plan.layout.homeColumnCount, lessThanOrEqualTo(3));
      }
    });

    test('tabletop posture with a horizontal hinge collapses dense panes', () {
      final snapshot = resolveFoldableSnapshot(
        windowSize: const Size(1024, 1366),
        displayFeatures: <ui.DisplayFeature>[
          _feature(
            bounds: const Rect.fromLTWH(0, 680, 1024, 6),
            type: ui.DisplayFeatureType.hinge,
            state: ui.DisplayFeatureState.postureHalfOpened,
          ),
        ],
      );
      expect(snapshot.posture, FoldPosture.halfOpened);
      expect(snapshot.hasHorizontalFeature, isTrue);
      expect(snapshot.hasVerticalFeature, isFalse);
      expect(snapshot.panelCount, 2);

      final base = ResponsiveLayout.fromWidth(1024, height: 1366);
      final plan = FoldableLayoutPlan(base: base, snapshot: snapshot);
      expect(plan.paneLimit, 1);
      expect(plan.layout.homeColumnCount, 1);
      expect(plan.layout.showPersistentDetailPane, isFalse);
      expect(plan.layout.splitCalendarLayout, isFalse);
      expect(plan.layout.usesEditorSidePanel, isFalse);
    });

    test('cutouts and out-of-window features do not create panels', () {
      final snapshot = resolveFoldableSnapshot(
        windowSize: const Size(400, 800),
        displayFeatures: <ui.DisplayFeature>[
          _feature(
            bounds: const Rect.fromLTWH(180, 10, 40, 20),
            type: ui.DisplayFeatureType.cutout,
            state: ui.DisplayFeatureState.unknown,
          ),
          _feature(bounds: const Rect.fromLTWH(900, 0, 4, 800)),
        ],
      );
      expect(snapshot.hasFoldGeometry, isFalse);
      expect(snapshot.panelCount, 1);
      expect(snapshot.occludedRects, hasLength(1));
    });
  });

  group('Foldable window events', () {
    test(
      'emits typed events only when geometry, posture or metrics change',
      () async {
        final observer = FoldableWindowObserver();
        addTearDown(observer.dispose);
        final events = <FoldWindowEvent>[];
        final subscription = observer.windowChanges.listen(events.add);
        addTearDown(subscription.cancel);

        observer.updateGeometry(windowSize: const Size(1024, 1366));
        await Future<void>.delayed(Duration.zero);
        expect(events, hasLength(1));
        expect(events.last.type, FoldWindowEventType.windowMetricsChanged);
        expect(observer.snapshot.formFactor, FoldPanelFormFactor.single);

        observer.updateGeometry(
          windowSize: const Size(1024, 1366),
          displayFeatures: <ui.DisplayFeature>[
            _feature(bounds: const Rect.fromLTWH(510, 0, 4, 1366)),
          ],
        );
        await Future<void>.delayed(Duration.zero);
        expect(events, hasLength(2));
        expect(events.last.type, FoldWindowEventType.formFactorChanged);
        expect(events.last.current.panelCount, 2);

        observer.updateGeometry(
          windowSize: const Size(1024, 1366),
          displayFeatures: <ui.DisplayFeature>[
            _feature(
              bounds: const Rect.fromLTWH(510, 0, 4, 1366),
              state: ui.DisplayFeatureState.postureHalfOpened,
            ),
          ],
        );
        await Future<void>.delayed(Duration.zero);
        expect(events, hasLength(3));
        expect(events.last.type, FoldWindowEventType.postureChanged);
        expect(events.last.current.posture, FoldPosture.halfOpened);

        // Identical updates are deduplicated.
        observer.updateGeometry(
          windowSize: const Size(1024, 1366),
          displayFeatures: <ui.DisplayFeature>[
            _feature(
              bounds: const Rect.fromLTWH(510, 0, 4, 1366),
              state: ui.DisplayFeatureState.postureHalfOpened,
            ),
          ],
        );
        await Future<void>.delayed(Duration.zero);
        expect(events, hasLength(3));
      },
    );
  });
}
