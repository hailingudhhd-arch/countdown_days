import 'dart:ui' show DisplayFeature, DisplayFeatureState, DisplayFeatureType;

import 'package:countdown_days/app/adaptive_display_engine.dart';
import 'package:countdown_days/app/device_capability_snapshot.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

DeviceCapabilityInput _foldableInput({double keyboardInset = 0}) {
  return DeviceCapabilityInput(
    windowSize: const Size(1200, 900),
    displaySize: const Size(1200, 900),
    padding: const EdgeInsets.only(top: 24),
    viewInsets: EdgeInsets.only(bottom: keyboardInset),
    displayFeatures: const <DisplayFeature>[
      DisplayFeature(
        bounds: Rect.fromLTWH(598, 0, 4, 900),
        type: DisplayFeatureType.fold,
        state: DisplayFeatureState.postureFlat,
      ),
    ],
  );
}

void main() {
  test(
    'snapshot records keyboard inset and layout is snapshot-authoritative',
    () {
      final base = DeviceCapabilitySnapshotArbiter.resolve(
        input: _foldableInput(),
      );
      final basePlan = AdaptiveDisplayEngine.resolveFromSnapshot(base);
      expect(basePlan.paneMode, AdaptivePaneMode.dual);
      expect(base.softwareKeyboardVisible, isFalse);
      expect(base.keyboardInset, 0);

      final typing = DeviceCapabilitySnapshotArbiter.resolve(
        input: _foldableInput(keyboardInset: 360),
      );
      expect(typing.softwareKeyboardVisible, isTrue);
      expect(typing.keyboardInset, 360);
      expect(typing.viewInsets.bottom, 360);
      expect(typing.availableSize.height, closeTo(900 - 24 - 360, 0.01));
      expect(typing.toDiagnosticJson()['keyboardVisible'], isTrue);
      expect(typing.toDiagnosticJson()['viewInsets']['bottom'], 360);

      final typingPlan = AdaptiveDisplayEngine.resolveFromSnapshot(typing);
      expect(typingPlan.paneMode, AdaptivePaneMode.single);
      expect(typingPlan.showDetailPane, isFalse);
      expect(
        typingPlan.toDiagnosticJson()['reason'],
        'software-keyboard-visible-single-pane',
      );
      // Raw geometry arguments cannot override an explicit snapshot: the
      // keyboard-inset snapshot must stay single-pane even though width/height
      // alone would otherwise permit two panes.
      final viaResolve = AdaptiveDisplayEngine.resolve(
        windowSize: const Size(1200, 900),
        capabilitySnapshot: typing,
      );
      expect(viaResolve.snapshot.revision, typing.revision);
      expect(viaResolve.paneMode, AdaptivePaneMode.single);
    },
  );

  test('tracker emits one keyboardInset change per real inset change', () {
    final tracker = DeviceCapabilityTracker(initial: _foldableInput());
    addTearDown(tracker.dispose);
    final before = tracker.snapshot.revision;

    final opened = tracker.update(_foldableInput(keyboardInset: 300));
    expect(opened, isNotNull);
    expect(tracker.snapshot.revision, before + 1);
    expect(opened!.kinds, contains(CapabilityChangeKind.keyboardInset));
    expect(opened.kinds, isNot(contains(CapabilityChangeKind.windowResize)));
    expect(tracker.snapshot.softwareKeyboardVisible, isTrue);

    // Same window, pose and inset repeated during rebuilds must be a no-op.
    expect(tracker.update(_foldableInput(keyboardInset: 300)), isNull);
    expect(tracker.snapshot.revision, before + 1);

    final closed = tracker.update(_foldableInput());
    expect(closed, isNotNull);
    expect(closed!.kinds, contains(CapabilityChangeKind.keyboardInset));
    expect(tracker.snapshot.softwareKeyboardVisible, isFalse);
    expect(tracker.snapshot.revision, before + 2);
  });
}
