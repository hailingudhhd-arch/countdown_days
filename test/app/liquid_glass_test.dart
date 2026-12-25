import 'package:countdown_days/app/liquid_glass.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(LiquidGlassScope.allowRuntimeShaderRetryForSession);

  test('UV lensing is gated by preference, hardware, and high slider tier', () {
    expect(
      LiquidGlassScope.shouldRunLensShader(
        enabled: true,
        supported: true,
        transparency: LiquidGlassScope.lensActivationStart,
      ),
      isFalse,
    );
    expect(
      LiquidGlassScope.shouldRunLensShader(
        enabled: true,
        supported: true,
        transparency: 0.82,
      ),
      isTrue,
    );
    expect(
      LiquidGlassScope.shouldRunLensShader(
        enabled: false,
        supported: true,
        transparency: 1,
      ),
      isFalse,
    );
    expect(
      LiquidGlassScope.shouldRunLensShader(
        enabled: true,
        supported: false,
        transparency: 1,
      ),
      isFalse,
    );
  });

  test(
    'high tier ramps smoothly and extreme clear material never vanishes',
    () {
      expect(LiquidGlassScope.lensMixFor(0.4), 0);
      expect(LiquidGlassScope.lensMixFor(0.82), closeTo(0.5, 0.001));
      expect(LiquidGlassScope.lensMixFor(1), 1);

      expect(LiquidGlassScope.materialFillAlphaFor(0), 1);
      expect(LiquidGlassScope.materialFillAlphaFor(1), closeTo(0.022, 0.0001));
      expect(LiquidGlassScope.materialFillAlphaFor(1), greaterThan(0));
      expect(
        LiquidGlassScope.blurFor(1),
        lessThan(LiquidGlassScope.blurFor(0.5)),
      );
      expect(
        LiquidGlassScope.portableBackdropSigmaFor(1),
        lessThan(LiquidGlassScope.portableBackdropSigmaFor(0.5)),
      );
      expect(LiquidGlassScope.portableBackdropSigmaFor(1), greaterThan(0));
    },
  );

  test('lightweight lens follows the full user-facing slider range', () {
    expect(LiquidGlassScope.visualLensMixFor(0), 0);
    expect(LiquidGlassScope.visualLensMixFor(0.25), greaterThan(0));
    expect(
      LiquidGlassScope.visualLensMixFor(0.65),
      greaterThan(LiquidGlassScope.visualLensMixFor(0.25)),
    );
    expect(LiquidGlassScope.visualLensMixFor(1), 1);
  });

  test(
    'only a concrete runtime failure forces fallback and retry clears it',
    () {
      expect(LiquidGlassScope.runtimeShaderFailureReason, isNull);

      LiquidGlassScope.reportRuntimeShaderFailure(
        LensShaderFallbackReason.filterCreationFailed,
      );

      expect(
        LiquidGlassScope.runtimeShaderFailureReason,
        LensShaderFallbackReason.filterCreationFailed,
      );
      expect(
        LiquidGlassScope.fallbackReasonDescription(
          LensShaderFallbackReason.filterCreationFailed,
        ),
        contains('创建'),
      );

      LiquidGlassScope.allowRuntimeShaderRetryForSession();
      expect(LiquidGlassScope.runtimeShaderFailureReason, isNull);
    },
  );

  testWidgets('lens-disabled capsules allocate no shared viewport image', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassScope(
          transparency: 1,
          lensShaderEnabled: true,
          lensIntensity: 1,
          lensShaderSupported: true,
          backgroundImage: const AssetImage(
            'assets/images/default_background.png',
          ),
          child: const Scaffold(
            body: LiquidGlassCapsule(child: SizedBox(width: 120, height: 48)),
          ),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
      findsNothing,
    );
  });

  testWidgets('native DWM mode keeps a custom background provider', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: LiquidGlassBackdrop(
          transparency: 0.9,
          lensShaderEnabled: true,
          lensIntensity: 1,
          nativeDwmBackdropEnabled: true,
          backgroundPath: 'C:/fixtures/custom-background.jpg',
          child: SizedBox.expand(),
        ),
      ),
    );

    expect(
      find.byKey(const ValueKey('liquid-glass-background')),
      findsOneWidget,
    );
    final scope = tester.widget<LiquidGlassScope>(
      find.byType(LiquidGlassScope),
    );
    expect(scope.backgroundImage, isA<ResizeImage>());
    final resized = scope.backgroundImage as ResizeImage;
    expect(resized.imageProvider, isA<FileImage>());
    expect(
      (resized.imageProvider as FileImage).file.path.replaceAll('\\', '/'),
      endsWith('/fixtures/custom-background.jpg'),
    );
  });

  testWidgets(
    'global glass shares one backdrop group and overlays can isolate theirs',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidGlassBackdrop(
            transparency: 0.5,
            lensShaderEnabled: true,
            lensIntensity: 1,
            lensShaderSupportedOverride: true,
            child: Scaffold(
              body: Column(
                children: [
                  const LiquidGlassSurface(
                    child: SizedBox(width: 160, height: 80),
                  ),
                  LiquidGlassSurface(
                    key: const ValueKey('isolated-overlay-glass'),
                    isolateBackdropGroup: true,
                    child: const SizedBox(width: 160, height: 80),
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('liquid-glass-backdrop-group')),
        findsOneWidget,
      );
      expect(find.byType(BackdropGroup), findsNWidgets(2));
      expect(
        tester
            .widget<LiquidGlassSurface>(
              find.byKey(const ValueKey('isolated-overlay-glass')),
            )
            .isolateBackdropGroup,
        isTrue,
      );
    },
  );

  testWidgets('DWM backdrop does not allocate an implicit shared photo lens', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassBackdrop(
          transparency: 0.84,
          lensShaderEnabled: true,
          lensIntensity: 0.75,
          lensShaderSupportedOverride: false,
          nativeDwmBackdropEnabled: true,
          child: const Scaffold(
            backgroundColor: Colors.transparent,
            body: LiquidGlassSurface(
              enableLensShader: true,
              child: SizedBox(width: 180, height: 96),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('liquid-glass-background')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('liquid-glass-shader-filter')),
      findsNothing,
    );
    expect(
      tester
          .widget<LiquidGlassScope>(find.byType(LiquidGlassScope))
          .nativeDwmBackdropEnabled,
      isTrue,
    );
  });

  testWidgets('DWM backdrop retains an explicitly budgeted shared lens', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LiquidGlassBackdrop(
          transparency: 0.84,
          lensShaderEnabled: true,
          lensIntensity: 0.75,
          lensShaderSupportedOverride: false,
          nativeDwmBackdropEnabled: true,
          child: const Scaffold(
            backgroundColor: Colors.transparent,
            body: LiquidGlassSurface(
              enableLensShader: true,
              enableSharedLens: true,
              child: SizedBox(width: 180, height: 96),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
      findsOneWidget,
    );
  });

  testWidgets(
    'unsupported shader backend skips shader but keeps grouped local glass',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidGlassBackdrop(
            transparency: 0.84,
            lensShaderEnabled: true,
            lensIntensity: 0.63,
            lensShaderSupportedOverride: false,
            child: const Scaffold(
              body: LiquidGlassSurface(
                key: ValueKey('portable-fallback-glass'),
                enableLensShader: true,
                enableSharedLens: true,
                isolateBackdropGroup: true,
                child: SizedBox(width: 180, height: 96),
              ),
            ),
          ),
        ),
      );

      expect(
        find.byType(BackdropGroup),
        findsNWidgets(2),
        reason: 'Standard blur remains shareable; the isolated overlay owns its nested group.',
      );
      expect(
        find.byKey(const ValueKey('liquid-glass-shader-filter')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('liquid-glass-portable-backdrop-filter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
        findsOneWidget,
      );

      final scope = tester.widget<LiquidGlassScope>(
        find.byType(LiquidGlassScope),
      );
      expect(scope.transparency, 0.84);
      expect(scope.lensShaderEnabled, isTrue);
      expect(scope.lensIntensity, 0.63);
      expect(scope.lensShaderSupported, isFalse);
    },
  );

  testWidgets(
    'user lens switch stays editable while portable base glass remains',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LiquidGlassBackdrop(
            transparency: 0.95,
            lensShaderEnabled: false,
            lensIntensity: 0.4,
            lensShaderSupportedOverride: false,
            child: const Scaffold(
              body: LiquidGlassSurface(
                enableLensShader: true,
                enableSharedLens: true,
                child: SizedBox(width: 180, height: 96),
              ),
            ),
          ),
        ),
      );

      expect(
        find.byKey(const ValueKey('liquid-glass-portable-backdrop-filter')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('global-liquid-glass-photo-lens')),
        findsNothing,
      );
      final scope = tester.widget<LiquidGlassScope>(
        find.byType(LiquidGlassScope),
      );
      expect(scope.lensShaderEnabled, isFalse);
      expect(scope.lensIntensity, 0.4);
    },
  );

  testWidgets(
    'reduced motion keeps static heavy optics and stops interaction',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: LiquidGlassScope(
              transparency: 1,
              lensShaderEnabled: true,
              lensIntensity: 1,
              lensShaderSupported: true,
              backgroundImage: const AssetImage(
                'assets/images/default_background.png',
              ),
              child: Scaffold(
                body: LiquidGlassSurface(
                  enableLensShader: true,
                  enableSharedLens: true,
                  child: const SizedBox(width: 220, height: 120),
                ),
              ),
            ),
          ),
        ),
      );

      final activeHeavyOrCapabilityFallback =
          find
              .byKey(const ValueKey('liquid-glass-shader-filter'))
              .evaluate()
              .length +
          find
              .byKey(const ValueKey('global-liquid-glass-photo-lens'))
              .evaluate()
              .length;
      expect(
        activeHeavyOrCapabilityFallback,
        1,
        reason: 'Reduced motion must not remove static optics; only a concrete test-renderer ShaderFilter failure may use the capability fallback.',
      );
      expect(find.byKey(const ValueKey('glass-optics-paint')), findsOneWidget);
    },
  );
}
