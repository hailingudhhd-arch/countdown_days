import 'package:countdown_days/features/countdowns/presentation/bundled_sound_catalog.dart';
import 'package:flutter/services.dart';

/// First-run media capability check.
///
/// Missing optional audio/video assets are not an error: the app starts in an
/// explicit silent/local-import mode. The result is plain JSON so it can be
/// attached to debug diagnostics without retaining any asset bytes.
class StartupMediaCheckResult {
  const StartupMediaCheckResult({
    required this.availableBundledPaths,
    required this.catalogCount,
  });

  final Set<String> availableBundledPaths;
  final int catalogCount;

  bool get silentFallbackActive =>
      catalogCount > 0 && availableBundledPaths.isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'checked': true,
    'catalogCount': catalogCount,
    'availableBundledCount': availableBundledPaths.length,
    'availableBundledPaths': availableBundledPaths.toList(growable: false),
    'silentFallbackActive': silentFallbackActive,
    'localImportAvailable': true,
  };
}

Future<StartupMediaCheckResult> runStartupMediaCheck({
  AssetBundle? bundle,
}) async {
  final paths = await resolveAvailableBundledSoundPaths(bundle: bundle);
  return StartupMediaCheckResult(
    availableBundledPaths: paths,
    catalogCount: bundledSoundOptions.length,
  );
}
