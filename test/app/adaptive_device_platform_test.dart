import 'dart:ui';

import 'package:countdown_days/app/adaptive_display_engine.dart';
import 'package:countdown_days/app/device_capability.dart';
import 'package:countdown_days/app/display_topology.dart';
import 'package:countdown_days/app/wide_slab_layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

DisplayFeature _verticalFold(double x, {double height = 1366}) {
  return DisplayFeature(
    bounds: Rect.fromLTWH(x, 0, 4, height),
    type: DisplayFeatureType.fold,
    state: DisplayFeatureState.postureFlat,
  );
}

void main() {
  group('WideSlabLayout', () {
    test(
      'detects wide portrait and wide landscape slabs without brand IDs',
      () {
        final landscape = WideSlabLayout.detect(
          windowSize: const Size(706, 440),
          devicePixelRatio: 3,
        );
        expect(landscape.isWideSlab, isTrue);
        expect(landscape.aspectClass, SlabAspectClass.wideLandscape);
        expect(landscape.pageHorizontalPadding, 14);
        expect(landscape.goldenSlug, 'wide_slab_landscape');

        final portrait = WideSlabLayout.detect(
          windowSize: const Size(440, 706),
          devicePixelRatio: 3,
        );
        expect(portrait.isWideSlab, isTrue);
        expect(portrait.aspectClass, SlabAspectClass.widePortrait);
        expect(portrait.pageHorizontalPadding, 16);
        expect(portrait.contentMaxWidth, 460);
      },
    );

    test('keeps tall phones and tablets in their existing classes', () {
      final phone = WideSlabLayout.detect(windowSize: const Size(430, 932));
      expect(phone.isWideSlab, isFalse);
      expect(phone.aspectClass, SlabAspectClass.standard);
      expect(phone.goldenSlug, 'standard_slab_portrait');

      final oldWidePhone = WideSlabLayout.detect(
        windowSize: const Size(932, 430),
      );
      expect(oldWidePhone.isWideSlab, isFalse);

      final frontier = WideSlabLayout.detect(windowSize: const Size(667, 375));
      expect(frontier.isWideSlab, isFalse);
      expect(frontier.aspectClass, SlabAspectClass.standard);

      final tablet = WideSlabLayout.detect(windowSize: const Size(1024, 1366));
      expect(tablet.isWideSlab, isFalse);
      expect(tablet.isLargeDisplay, isTrue);
      expect(tablet.goldenSlug, 'large_display_portrait');
    });

    test('uses a readable grid and responsive columns for wide slabs', () {
      final landscape = WideSlabLayout.detect(
        windowSize: const Size(706, 440),
        padding: const EdgeInsets.only(top: 24),
      );
      expect(
        landscape.gridColumnsFor(availableWidth: 618, availableHeight: 416),
        2,
      );
      expect(
        landscape.gridColumnsFor(availableWidth: 300, availableHeight: 416),
        1,
      );
      expect(
        landscape.gridColumnsFor(availableWidth: 618, availableHeight: 300),
        1,
      );
      expect(landscape.cardMaxWidth, 460);

      final split = WideSlabLayout.detect(
        windowSize: const Size(706, 440),
        isSplitScreen: true,
        isMultiWindow: true,
      );
      expect(
        split.gridColumnsFor(availableWidth: 706, availableHeight: 440),
        1,
      );
    });

    test('treats multi-window and split-screen large displays as large', () {
      final multiWindow = WideSlabLayout.detect(
        windowSize: const Size(620, 800),
        isMultiWindow: true,
      );
      expect(multiWindow.isLargeDisplay, isTrue);
      expect(multiWindow.isWideSlab, isFalse);
    });
  });

  group('DeviceCapability', () {
    test('maps screen, fold, watch and window capabilities explicitly', () {
      final capability = DeviceCapability.resolve(
        windowSize: const Size(440, 706),
        devicePixelRatio: 3,
        isResizable: true,
      );
      expect(capability.screen.form, ScreenForm.wideSlab);
      expect(capability.screen.isWideSlab, isTrue);
      expect(capability.screen.physicalSize, const Size(1320, 2118));
      expect(capability.fold.isFoldable, isFalse);
      expect(capability.fold.panelMode, FoldPanelMode.none);
      expect(capability.watch.isWatch, isFalse);
      expect(capability.window.isResizable, isTrue);
    });

    test('recognizes inner/outer fold roles and triple panel mode', () {
      final dual = DeviceCapability.resolve(
        windowSize: const Size(1024, 1366),
        displayFeatures: <DisplayFeature>[_verticalFold(510)],
      );
      expect(dual.screen.form, ScreenForm.largeDisplay);
      expect(dual.fold.isFoldable, isTrue);
      expect(dual.fold.isDualPanel, isTrue);
      expect(dual.fold.isInnerDisplay, isTrue);
      expect(dual.fold.panelCount, 2);

      final outer = DeviceCapability.resolve(
        windowSize: const Size(520, 780),
        displayFeatures: <DisplayFeature>[_verticalFold(260, height: 780)],
        foldRole: FoldDisplayRole.outerDisplay,
      );
      expect(outer.fold.isOuterDisplay, isTrue);
      expect(outer.fold.panelMode, FoldPanelMode.none);

      final triple = DeviceCapability.resolve(
        windowSize: const Size(1600, 900),
        displayFeatures: <DisplayFeature>[
          _verticalFold(530, height: 900),
          _verticalFold(1060, height: 900),
        ],
      );
      expect(triple.fold.isTriplePanel, isTrue);
      expect(triple.fold.panelCount, 3);
    });

    test('describes round and square watch capabilities', () {
      final round = DeviceCapability.resolve(
        windowSize: const Size(396, 484),
        isWatch: true,
        watchShape: WatchDisplayShape.round,
      );
      expect(round.watch.isWatch, isTrue);
      expect(round.watch.isRound, isTrue);
      expect(round.watch.isSmallScreen, isFalse);
      expect(round.screen.form, ScreenForm.standardSlab);

      final smallSquare = DeviceCapability.resolve(
        windowSize: const Size(210, 210),
        isWatch: true,
        watchShape: WatchDisplayShape.square,
      );
      expect(smallSquare.watch.isSquare, isTrue);
      expect(smallSquare.watch.isSmallScreen, isTrue);
    });

    test(
      'infers windowed and split mode when a smaller window is reported',
      () {
        final capability = DeviceCapability.resolve(
          windowSize: const Size(720, 620),
          displaySize: const Size(1024, 1366),
        );
        expect(capability.window.isMultiWindow, isTrue);
        expect(capability.window.isSplitScreen, isTrue);
      },
    );
  });

  group('AdaptiveDisplayEngine', () {
    test('dual panel keeps list and detail side by side with crease gap', () {
      final plan = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(1024, 1366),
        displayFeatures: <DisplayFeature>[_verticalFold(510)],
      );
      expect(plan.paneMode, AdaptivePaneMode.dual);
      expect(plan.showDetailPane, isTrue);
      expect(plan.showTimelinePane, isFalse);
      expect(plan.isDualPane, isTrue);
      expect(plan.hasCreaseAvoidance, isTrue);
      expect(plan.detailPaneWidth, inInclusiveRange(240, 380));
      expect(plan.paneGap, greaterThanOrEqualTo(12));
      expect(plan.goldenSlug, contains('dual_panel'));
      expect(
        plan.paneAssignments.map((entry) => entry.role).toList(),
        <AdaptivePaneRole>[AdaptivePaneRole.list, AdaptivePaneRole.detail],
      );
      expect(plan.topology.safeContentRects, isNotEmpty);
    });

    test('triple panel assigns list, detail and timeline to three regions', () {
      final plan = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(1600, 900),
        displayFeatures: <DisplayFeature>[
          _verticalFold(530, height: 900),
          _verticalFold(1060, height: 900),
        ],
      );
      expect(plan.paneMode, AdaptivePaneMode.triple);
      expect(plan.showDetailPane, isTrue);
      expect(plan.showTimelinePane, isTrue);
      expect(plan.isTriplePane, isTrue);
      expect(plan.detailPaneWidth, inInclusiveRange(220, 340));
      expect(plan.timelinePaneWidth, inInclusiveRange(200, 300));
      expect(plan.goldenSlug, contains('triple_panel'));
      expect(
        plan.paneAssignments.map((entry) => entry.role).toList(),
        <AdaptivePaneRole>[
          AdaptivePaneRole.list,
          AdaptivePaneRole.detail,
          AdaptivePaneRole.timeline,
        ],
      );
      expect(plan.topology.verticalCreaseGap, greaterThan(0));
    });

    test('tabletop half-open posture collapses to one safe pane', () {
      final plan = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(1024, 1366),
        displayFeatures: const <DisplayFeature>[
          DisplayFeature(
            bounds: Rect.fromLTWH(0, 680, 1024, 6),
            type: DisplayFeatureType.hinge,
            state: DisplayFeatureState.postureHalfOpened,
          ),
        ],
        foldRole: FoldDisplayRole.innerDisplay,
      );
      expect(plan.topology.isTabletop, isTrue);
      expect(plan.paneMode, AdaptivePaneMode.single);
      expect(plan.showDetailPane, isFalse);
      expect(plan.showTimelinePane, isFalse);
      expect(plan.paneAssignments, isEmpty);
    });

    test('wide slab keeps readable single-column grid and golden slug', () {
      final plan = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(706, 440),
        devicePixelRatio: 3,
      );
      expect(plan.isWideSlab, isTrue);
      expect(plan.paneMode, AdaptivePaneMode.single);
      expect(plan.showDetailPane, isFalse);
      expect(plan.goldenSlug, 'wide_slab_landscape');
      expect(plan.layout.eventGridColumns, 2);
      expect(plan.layout.isWideSlab, isTrue);
      expect(plan.layout.eventGridSpacing, 12);
    });

    test('watch plans stay single-pane for round and square shapes', () {
      final round = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(396, 484),
        isWatch: true,
        watchShape: WatchDisplayShape.round,
      );
      expect(round.paneMode, AdaptivePaneMode.single);
      expect(round.goldenSlug, 'watch_round');
      expect(round.showDetailPane, isFalse);

      final square = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(210, 210),
        isWatch: true,
        watchShape: WatchDisplayShape.square,
      );
      expect(square.paneMode, AdaptivePaneMode.single);
      expect(square.goldenSlug, 'watch_square');
    });
  });
}
