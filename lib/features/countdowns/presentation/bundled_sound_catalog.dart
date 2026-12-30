import 'package:flutter/services.dart';

class BundledSoundOption {
  const BundledSoundOption({required this.assetPath, required this.label});

  final String assetPath;
  final String label;

  /// File extension used when a bundled asset is copied into the managed audio
  /// store. Derived from the asset path instead of assuming OGG.
  String get extension {
    final slash = assetPath.lastIndexOf('/');
    final dot = assetPath.lastIndexOf('.');
    if (dot <= slash || dot == assetPath.length - 1) {
      return 'ogg';
    }
    return assetPath.substring(dot + 1).toLowerCase();
  }
}

/// Optional bundled sounds.
///
/// `sample_chime.wav` is a tiny self-authored CC0 chime so a clean checkout has
/// a working built-in example. `暮春.ogg` is never committed (license/size);
/// it is offered only when present in the local workspace and AssetManifest.
const List<BundledSoundOption> bundledSoundOptions = <BundledSoundOption>[
  BundledSoundOption(
    assetPath: 'assets/audio/library/sample_chime.wav',
    label: '示例提示音',
  ),
  BundledSoundOption(assetPath: 'assets/audio/library/暮春.ogg', label: '暮春'),
];

/// Resolves which catalog entries are actually packaged in the current build.
///
/// A missing optional file, an empty manifest or a manifest read failure is a
/// normal "no bundled audio" state: callers show the silent/local-import path
/// instead of surfacing a load error. Never throws.
Future<Set<String>> resolveAvailableBundledSoundPaths({
  AssetBundle? bundle,
}) async {
  try {
    final manifest = await AssetManifest.loadFromAssetBundle(
      bundle ?? rootBundle,
    );
    final packaged = manifest.listAssets().toSet();
    return <String>{
      for (final option in bundledSoundOptions)
        if (packaged.contains(option.assetPath)) option.assetPath,
    };
  } on Object {
    return const <String>{};
  }
}
