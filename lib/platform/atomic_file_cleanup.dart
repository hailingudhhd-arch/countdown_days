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
  } on Object {
    // Preserve the original write failure even when cleanup itself fails
    // (for example a stale entry is locked or became a directory).
  }
}

/// Preserves a damaged regular file beside itself as `<path><suffix>` before
/// recovery replaces it. Returns `false` when the path is not a regular file
/// or the copy fails, so callers can avoid deleting unarchived user data.
Future<bool> preserveDamagedRegularFile(
  File source, {
  String suffix = '.corrupt',
}) async {
  try {
    final type = await FileSystemEntity.type(source.path, followLinks: false);
    if (type == FileSystemEntityType.notFound) {
      return true;
    }
    if (type != FileSystemEntityType.file) {
      return false;
    }
    await source.copy('${source.path}$suffix');
    return true;
  } on Object {
    return false;
  }
}
