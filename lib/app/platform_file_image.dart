import 'package:countdown_days/app/platform_file_image_io.dart' as platform;
import 'package:flutter/painting.dart';

/// Resolves a path returned by the managed cover/background stores.
///
/// Native platforms decode the real file selected by the user.
ImageProvider<Object> platformFileImage(String path) {
  return platform.platformFileImage(path);
}
