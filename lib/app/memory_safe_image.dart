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
