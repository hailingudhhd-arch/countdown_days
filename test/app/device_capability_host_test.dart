import 'package:countdown_days/app/device_capability_snapshot.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('DeviceCapabilityHost updates snapshot on runtime rotation', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(780, 1688);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final tracker = DeviceCapabilityTracker();
    addTearDown(tracker.dispose);
    DeviceCapabilitySnapshot? observed;
    await tester.pumpWidget(
      MaterialApp(
        home: DeviceCapabilityHost(
          tracker: tracker,
          child: Builder(
            builder: (context) {
              observed = DeviceCapabilitySnapshotScope.maybeOf(context);
              return const SizedBox.expand();
            },
          ),
        ),
      ),
    );
    expect(observed, isNotNull);
    expect(tracker.snapshot.windowSize.width, closeTo(390, 0.01));
    expect(tracker.snapshot.windowSize.height, closeTo(844, 0.01));
    final before = tracker.snapshot.revision;

    tester.view.physicalSize = const Size(1688, 780);
    await tester.pumpAndSettle();
    expect(tracker.snapshot.windowSize.width, closeTo(844, 0.01));
    expect(tracker.snapshot.windowSize.height, closeTo(390, 0.01));
    expect(tracker.snapshot.revision, greaterThan(before));
    expect(observed!.windowSize.width, closeTo(844, 0.01));
    expect(
      tracker.recentChanges.last.kinds,
      containsAll(<CapabilityChangeKind>[
        CapabilityChangeKind.rotation,
        CapabilityChangeKind.windowResize,
      ]),
    );
  });
}
