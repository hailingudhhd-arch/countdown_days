import 'dart:io';

/// Removes a temporary artifact without following symbolic links.
///
/// Atomic-write fallbacks only ever create regular temporary files. If a
/// leftover path was replaced by a symbolic link, unlinking the link is both
/// safer and more reliable than calling `File.delete`, which follows links on
/// some platforms. Failures are intentionally ignored so cleanup never masks
/// the original write error.
Future<void> deleteTemporaryArtifactQuietly(File file) async {
  try {
    final type = await FileSystemEntity.type(file.path, followLinks: false);
    if (type == FileSystemEntityType.link) {
      await Link(file.path).delete();
    } else if (type == FileSystemEntityType.file) {
      await file.delete();
    }
  } on FileSystemException {
    // Preserve the original write failure; stale temp files are reported by
    // the read-only data health check and replaced by the next save.
  }
}
