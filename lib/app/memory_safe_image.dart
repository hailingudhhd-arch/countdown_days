import 'package:countdown_days/app/platform_file_image.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:flutter/painting.dart';

// These bounds are deliberately close to the application's normal logical
// window size. A single 1920 x 1200 RGBA decode costs about 9 MB before the
// compositor keeps its own copy; large camera covers multiply that cost.
const int memorySafeBackgroundWidth = 1024;
const int memorySafeBackgroundHeight = 640;
const int memorySafeCoverWidth = 720;
const int memorySafeCoverHeight = 540;

/// Decodes photographs inside a bounded pixel box while retaining their
/// aspect ratio. A small compressed JPG can otherwise expand into hundreds of
/// megabytes when Flutter uploads the original camera resolution to the GPU.
ImageProvider<Object> memorySafeImageProvider(
  ImageProvider<Object> source, {
  required int maxWidth,
  required int maxHeight,
}) {
  return ResizeImage(
    source,
    width: maxWidth,
    height: maxHeight,
    policy: ResizeImagePolicy.fit,
  );
}

void configureMemorySafeImageCache() {
  final cache = PaintingBinding.instance.imageCache;
  cache.maximumSize = Platform.isWindows ? 12 : 48;
  cache.maximumSizeBytes = (Platform.isWindows ? 12 : 48) * 1024 * 1024;
}

void releaseCachedImagesUnderMemoryPressure() {
  final cache = PaintingBinding.instance.imageCache;
  cache
    ..clear()
    ..clearLiveImages();
}

/// Evicts the background image providers that share one managed file path.
///
/// `FileImage` cache keys contain only the path and scale, not the file
/// modification time. Replacing `custom-background.png` with another PNG
/// keeps the same path, so without eviction both the full-screen backdrop and
/// its 128px settings thumbnail would keep showing the previous decoded photo.
Future<void> evictBackgroundImageCache(String path) async {
  const sizes = <(int, int)>[
    (memorySafeBackgroundWidth, memorySafeBackgroundHeight),
    (128, 128),
  ];
  for (final (width, height) in sizes) {
    final provider = memorySafeImageProvider(
      platformFileImage(path),
      maxWidth: width,
      maxHeight: height,
    );
    await provider.evict();
  }
}
