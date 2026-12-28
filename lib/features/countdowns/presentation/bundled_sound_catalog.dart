class BundledSoundOption {
  const BundledSoundOption({required this.assetPath, required this.label});

  final String assetPath;
  final String label;
}

/// The single bundled sound kept with the app. The OGG file itself is
/// excluded from Git by `.gitignore` and is packaged only when present in a
/// local build workspace.
const List<BundledSoundOption> bundledSoundOptions = <BundledSoundOption>[
  BundledSoundOption(assetPath: 'assets/audio/library/暮春.ogg', label: '暮春'),
];
