/// Curated open-source wallpapers bundled with the app.
///
/// Every entry comes from a high-star GitHub repository with an explicit
/// MIT or CC0 license. The original files were resized to at most 1920 px
/// and re-encoded as JPEG (quality 86) to keep the installer small; the
/// originals and licenses stay available in the linked repositories and in
/// `assets/licenses/`.
class CountdownBackgroundPreset {
  const CountdownBackgroundPreset({
    required this.id,
    required this.label,
    required this.assetPath,
    required this.author,
    required this.repositoryUrl,
    required this.license,
    required this.originalPath,
  });

  final String id;
  final String label;
  final String assetPath;
  final String author;
  final String repositoryUrl;
  final String license;
  final String originalPath;

  String get sourceLabel => '$author · $license';
}

const List<CountdownBackgroundPreset>
countdownBackgroundPresets = <CountdownBackgroundPreset>[
  CountdownBackgroundPreset(
    id: 'aurora_waves',
    label: '极光波谷',
    assetPath: 'assets/images/backgrounds/aurora_waves.jpg',
    author: 'D3Ext',
    repositoryUrl: 'https://github.com/D3Ext/aesthetic-wallpapers',
    license: 'MIT',
    originalPath: 'images/minimal_gradient.png',
  ),
  CountdownBackgroundPreset(
    id: 'painted_coast',
    label: '彩岩海岸',
    assetPath: 'assets/images/backgrounds/painted_coast.jpg',
    author: 'Nordic',
    repositoryUrl: 'https://github.com/linuxdotexe/nordic-wallpapers',
    license: 'MIT',
    originalPath:
        'dynamic-wallpapers/MaterialMountains/ign_MaterialMountains-1.png',
  ),
  CountdownBackgroundPreset(
    id: 'moonlit_mountains',
    label: '月夜雪山',
    assetPath: 'assets/images/backgrounds/moonlit_mountains.jpg',
    author: 'D3Ext',
    repositoryUrl: 'https://github.com/D3Ext/aesthetic-wallpapers',
    license: 'MIT',
    originalPath: 'images/minimal_landscape.jpg',
  ),
  CountdownBackgroundPreset(
    id: 'glacier_lake',
    label: '冰川蓝湖',
    assetPath: 'assets/images/backgrounds/glacier_lake.jpg',
    author: 'Nordic',
    repositoryUrl: 'https://github.com/linuxdotexe/nordic-wallpapers',
    license: 'MIT',
    originalPath: 'dynamic-wallpapers/Ocean/ign_Ocean-1.png',
  ),
  CountdownBackgroundPreset(
    id: 'confetti_geometry',
    label: '几何星屑',
    assetPath: 'assets/images/backgrounds/confetti_geometry.jpg',
    author: 'Rosé Pine',
    repositoryUrl: 'https://github.com/rose-pine/wallpapers',
    license: 'CC0',
    originalPath: 'generative/shape.png',
  ),
  CountdownBackgroundPreset(
    id: 'sunset_lake',
    label: '暮色湖面',
    assetPath: 'assets/images/backgrounds/sunset_lake.jpg',
    author: 'D3Ext',
    repositoryUrl: 'https://github.com/D3Ext/aesthetic-wallpapers',
    license: 'MIT',
    originalPath: 'images/lake.jpg',
  ),
  CountdownBackgroundPreset(
    id: 'minimal_dots',
    label: '留白点阵',
    assetPath: 'assets/images/backgrounds/minimal_dots.jpg',
    author: 'Rosé Pine',
    repositoryUrl: 'https://github.com/rose-pine/wallpapers',
    license: 'CC0',
    originalPath: 'illustration/block-wave-dawn.png',
  ),
  CountdownBackgroundPreset(
    id: 'violet_mountains',
    label: '紫夜山影',
    assetPath: 'assets/images/backgrounds/violet_mountains.jpg',
    author: 'Dracula Theme',
    repositoryUrl: 'https://github.com/dracula/wallpaper',
    license: 'MIT',
    originalPath:
        'second-collection/illustrations/trees-and-mountains/'
        'dracula-mnt-bd93f9.png',
  ),
  CountdownBackgroundPreset(
    id: 'mist_fluid',
    label: '浅雾流体',
    assetPath: 'assets/images/backgrounds/mist_fluid.jpg',
    author: 'Nordic',
    repositoryUrl: 'https://github.com/linuxdotexe/nordic-wallpapers',
    license: 'MIT',
    originalPath: 'dynamic-wallpapers/FluidifiedST/ign_FluidifiedST-1.png',
  ),
  CountdownBackgroundPreset(
    id: 'forest_traveler',
    label: '林间旅人',
    assetPath: 'assets/images/backgrounds/forest_traveler.jpg',
    author: 'D3Ext',
    repositoryUrl: 'https://github.com/D3Ext/aesthetic-wallpapers',
    license: 'MIT',
    originalPath: 'images/4k-ai-mountain.jpg',
  ),
  CountdownBackgroundPreset(
    id: 'cloud_tower',
    label: '云上塔影',
    assetPath: 'assets/images/backgrounds/cloud_tower.jpg',
    author: 'Rosé Pine',
    repositoryUrl: 'https://github.com/rose-pine/wallpapers',
    license: 'CC0',
    originalPath: 'illustration/tower-horizon.jpg',
  ),
  CountdownBackgroundPreset(
    id: 'pink_fluid',
    label: '粉雾流体',
    assetPath: 'assets/images/backgrounds/pink_fluid.jpg',
    author: 'Dracula Theme',
    repositoryUrl: 'https://github.com/dracula/wallpaper',
    license: 'MIT',
    originalPath: 'second-collection/soft-waves/dracula-soft-waves-ff79c6.png',
  ),
  CountdownBackgroundPreset(
    id: 'desert_glow',
    label: '沙丘微光',
    assetPath: 'assets/images/backgrounds/desert_glow.jpg',
    author: 'Nordic',
    repositoryUrl: 'https://github.com/linuxdotexe/nordic-wallpapers',
    license: 'MIT',
    originalPath: 'dynamic-wallpapers/Minimal_Mojave/ign_Minimal_Mojave-1.jpg',
  ),
  CountdownBackgroundPreset(
    id: 'planet_rings',
    label: '星环旅途',
    assetPath: 'assets/images/backgrounds/planet_rings.jpg',
    author: 'Dracula Theme',
    repositoryUrl: 'https://github.com/dracula/wallpaper',
    license: 'MIT',
    originalPath:
        'second-collection/illustrations/galaxy/dracula-galaxy-bd93f9.png',
  ),
];

CountdownBackgroundPreset? countdownBackgroundPresetById(String? id) {
  if (id == null || id.trim().isEmpty) {
    return null;
  }
  for (final preset in countdownBackgroundPresets) {
    if (preset.id == id) {
      return preset;
    }
  }
  return null;
}
