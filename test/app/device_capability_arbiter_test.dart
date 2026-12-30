import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:countdown_days/app/adaptive_display_engine.dart';
import 'package:countdown_days/app/device_capability.dart';
import 'package:countdown_days/app/device_capability_snapshot.dart';
import 'package:countdown_days/app/foldable_capability.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

DisplayFeature _verticalFold(
  double x, {
  double height = 900,
  DisplayFeatureState state = DisplayFeatureState.postureFlat,
}) {
  return DisplayFeature(
    bounds: Rect.fromLTWH(x, 0, 4, height),
    type: DisplayFeatureType.fold,
    state: state,
  );
}

void main() {
  group('CapabilityArbiter', () {
    test('chooses strict priority physical > system > metrics > policy', () {
      final decision = CapabilityArbiter.choose<bool>(
        domain: 'test',
        fallback: false,
        claims: const <CapabilityClaim<bool>>[
          CapabilityClaim<bool>(
            source: CapabilitySource.appLayoutPolicy,
            value: false,
            reason: 'policy',
          ),
          CapabilityClaim<bool>(
            source: CapabilitySource.physicalDisplay,
            value: true,
            reason: 'physical',
          ),
          CapabilityClaim<bool>(
            source: CapabilitySource.systemWindow,
            value: false,
            reason: 'system',
          ),
          CapabilityClaim<bool>(
            source: CapabilitySource.windowMetrics,
            value: false,
            reason: 'metrics',
          ),
        ],
      );
      expect(decision.value, isTrue);
      expect(decision.source, CapabilitySource.physicalDisplay);
      expect(decision.hadConflict, isTrue);
      expect(decision.conflicts.map((item) => item.loser.source), [
        CapabilitySource.systemWindow,
        CapabilitySource.windowMetrics,
        CapabilitySource.appLayoutPolicy,
      ]);
    });

    test('equal-priority conflict keeps first claim and reports it', () {
      final decision = CapabilityArbiter.choose<int>(
        domain: 'same-priority',
        fallback: 0,
        claims: const <CapabilityClaim<int>>[
          CapabilityClaim<int>(
            source: CapabilitySource.physicalDisplay,
            value: 1,
            reason: 'first adapter',
          ),
          CapabilityClaim<int>(
            source: CapabilitySource.physicalDisplay,
            value: 2,
            reason: 'second adapter',
          ),
        ],
      );
      expect(decision.value, 1);
      expect(decision.conflicts.single.samePriority, isTrue);
    });
  });

  group('DeviceCapabilitySnapshotArbiter', () {
    test('records priority conflicts without letting policy win', () {
      final snapshot = DeviceCapabilitySnapshotArbiter.resolve(
        input: DeviceCapabilityInput(
          windowSize: const Size(1024, 1366),
          displayFeatures: <DisplayFeature>[
            _verticalFold(
              510,
              height: 1366,
              state: DisplayFeatureState.postureHalfOpened,
            ),
          ],
          signals: const DeviceCapabilitySignals(
            systemPosture: FoldPosture.flat,
            systemFoldRole: FoldDisplayRole.outerDisplay,
          ),
        ),
      );
      expect(snapshot.capability.fold.posture, FoldPosture.halfOpened);
      expect(
        snapshot.capability.fold.displayRole,
        FoldDisplayRole.innerDisplay,
      );
      expect(snapshot.capability.fold.isDualPanel, isTrue);
      expect(snapshot.hasConflicts, isTrue);
      final postureDecision = snapshot.decisions.singleWhere(
        (decision) => decision.domain == 'foldPosture',
      );
      expect(postureDecision.source, CapabilitySource.physicalDisplay);
      expect(postureDecision.conflictSources, contains('systemWindow'));
      final roleDecision = snapshot.decisions.singleWhere(
        (decision) => decision.domain == 'displayRole',
      );
      expect(roleDecision.conflictSources, contains('systemWindow'));
    });

    test('system window bounds outrank measured window metrics', () {
      final snapshot = DeviceCapabilitySnapshotArbiter.resolve(
        input: const DeviceCapabilityInput(
          windowSize: Size(480, 900),
          signals: DeviceCapabilitySignals(systemWindowSize: Size(1024, 768)),
        ),
      );
      expect(snapshot.windowSize, const Size(1024, 768));
      expect(snapshot.orientation, Orientation.landscape);
      final decision = snapshot.decisions.singleWhere(
        (entry) => entry.domain == 'windowSize',
      );
      expect(decision.source, CapabilitySource.systemWindow);
      expect(decision.conflictSources, contains('windowMetrics'));
    });

    test('physical display size exposes multi-window and split state', () {
      final snapshot = DeviceCapabilitySnapshotArbiter.resolve(
        input: const DeviceCapabilityInput(
          windowSize: Size(540, 680),
          signals: DeviceCapabilitySignals(
            physicalDisplaySize: Size(1080, 2400),
          ),
        ),
      );
      expect(snapshot.capability.window.isMultiWindow, isTrue);
      expect(snapshot.capability.window.isSplitScreen, isTrue);
      expect(snapshot.features.externalDisplayActive, isTrue);
      expect(snapshot.displaySize, const Size(1080, 2400));
    });

    test('input and system features are part of the snapshot fingerprint', () {
      const left = DeviceCapabilityInput(
        windowSize: Size(390, 844),
        signals: DeviceCapabilitySignals(
          inputCapabilities: InputCapabilitySnapshot(hasRotary: true),
        ),
      );
      const right = DeviceCapabilityInput(
        windowSize: Size(390, 844),
        signals: DeviceCapabilitySignals(
          inputCapabilities: InputCapabilitySnapshot(hasMouse: true),
        ),
      );
      final a = DeviceCapabilitySnapshotArbiter.resolve(input: left);
      final b = DeviceCapabilitySnapshotArbiter.resolve(input: right);
      expect(a.fingerprint, isNot(b.fingerprint));
      expect(a.inputs.hasRotary, isTrue);
      expect(b.inputs.hasMouse, isTrue);
    });

    test('AdaptiveDisplayEngine plan carries the same snapshot', () {
      final plan = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(1024, 1366),
        displayFeatures: <DisplayFeature>[_verticalFold(510, height: 1366)],
      );
      expect(plan.snapshot.windowSize, const Size(1024, 1366));
      expect(plan.snapshot.capability.fold.isDualPanel, isTrue);
      expect(plan.capability, same(plan.snapshot.capability));
    });
  });

  group('DeviceCapabilityTracker runtime changes', () {
    late DeviceCapabilityTracker tracker;

    setUp(() {
      tracker = DeviceCapabilityTracker(
        initial: const DeviceCapabilityInput(windowSize: Size(390, 844)),
      );
    });

    tearDown(() {
      tracker.dispose();
    });

    test('rotation increments revision and classifies rotation + resize', () {
      final event = tracker.update(
        const DeviceCapabilityInput(windowSize: Size(844, 390)),
      );
      expect(event, isNotNull);
      expect(tracker.snapshot.revision, 1);
      expect(event!.revision, 1);
      expect(event.kinds, contains(CapabilityChangeKind.rotation));
      expect(event.kinds, contains(CapabilityChangeKind.windowResize));
    });

    test('unchanged input does not emit or bump revision', () {
      final before = tracker.snapshot.revision;
      final event = tracker.update(
        const DeviceCapabilityInput(windowSize: Size(390, 844)),
      );
      expect(event, isNull);
      expect(tracker.snapshot.revision, before);
      expect(tracker.recentChanges, isEmpty);
    });

    test('window drag and split screen are distinct runtime changes', () {
      tracker.update(const DeviceCapabilityInput(windowSize: Size(390, 844)));
      final split = tracker.update(
        const DeviceCapabilityInput(
          windowSize: Size(390, 420),
          signals: DeviceCapabilitySignals(
            physicalDisplaySize: Size(390, 844),
            systemSplitScreen: true,
            systemMultiWindow: true,
          ),
        ),
      );
      expect(split, isNotNull);
      expect(split!.kinds, contains(CapabilityChangeKind.splitScreen));
      expect(split.kinds, contains(CapabilityChangeKind.multiWindow));
      expect(split.kinds, contains(CapabilityChangeKind.windowResize));

      final resized = tracker.update(
        const DeviceCapabilityInput(
          windowSize: Size(320, 420),
          signals: DeviceCapabilitySignals(
            physicalDisplaySize: Size(390, 844),
            systemSplitScreen: true,
            systemMultiWindow: true,
          ),
        ),
      );
      expect(resized!.kinds, contains(CapabilityChangeKind.windowResize));
      expect(resized.current.capability.window.isSplitScreen, isTrue);
    });

    test('fold unfold cycle preserves earlier identity and bumps revision', () {
      final unfolded = tracker.update(
        DeviceCapabilityInput(
          windowSize: const Size(1024, 1366),
          displayFeatures: <DisplayFeature>[_verticalFold(510, height: 1366)],
        ),
      );
      expect(unfolded!.kinds, contains(CapabilityChangeKind.foldPosture));
      expect(tracker.snapshot.capability.fold.isDualPanel, isTrue);

      final folded = tracker.update(
        const DeviceCapabilityInput(
          windowSize: Size(430, 932),
          signals: DeviceCapabilitySignals(
            systemFoldRole: FoldDisplayRole.outerDisplay,
            systemPosture: FoldPosture.folded,
          ),
        ),
      );
      expect(folded!.kinds, contains(CapabilityChangeKind.foldPosture));
      expect(folded.kinds, contains(CapabilityChangeKind.displaySwitch));
      expect(tracker.snapshot.capability.fold.isOuterDisplay, isTrue);
      expect(tracker.snapshot.capability.fold.panelMode, FoldPanelMode.none);
      expect(tracker.snapshot.revision, 2);
    });

    test(
      'external display switch is detected from physical display change',
      () {
        final external = tracker.update(
          const DeviceCapabilityInput(
            windowSize: Size(1280, 720),
            signals: DeviceCapabilitySignals(
              physicalDisplaySize: Size(1280, 720),
              systemFeatures: SystemFeatureSnapshot(
                supportsExternalDisplay: true,
                externalDisplayActive: true,
              ),
            ),
          ),
        );
        expect(external!.kinds, contains(CapabilityChangeKind.externalDisplay));
        expect(tracker.snapshot.externalDisplayActive, isTrue);
        expect(tracker.snapshot.orientation, Orientation.landscape);
      },
    );
  });
}
