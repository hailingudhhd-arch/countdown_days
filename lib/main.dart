import 'dart:async';

import 'package:countdown_days/app/app.dart';
import 'package:countdown_days/app/liquid_glass_sampled.dart';
import 'package:countdown_days/app/memory_safe_image.dart';
import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_audio_player.dart';
import 'package:countdown_days/features/countdowns/presentation/startup_media_check.dart';
import 'package:flutter/material.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  configureMemorySafeImageCache();
  registerLiquidGlassLicenses();
  unawaited(cleanupStaleCountdownAudioPreviews());
  // Load package programs once before the app; handle a load failure through
  // the existing local fallback, without changing any saved preference.
  await glass.LiquidGlassWidgets.initialize(enablePerformanceMonitor: false);
  try {
    await preparePackageGlass();
  } on Object catch (error) {
    SampledGlassRuntime.failure = 'Package initialization: $error';
  }
  // First-run media check never blocks startup: missing optional audio enters
  // the explicit silent/local-import path and only feeds debug diagnostics.
  unawaited(
    runStartupMediaCheck()
        .then((mediaCheck) {
          PerformanceDiagnosticsCenter.instance.recordStartupMediaCheck(
            mediaCheck.toJson(),
          );
        })
        .catchError((Object _) {}),
  );
  runApp(
    glass.LiquidGlassWidgets.wrap(
      brightnessResolver: Theme.maybeBrightnessOf,
      child: const App(),
    ),
  );
}
