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
/// recovery replaces it. If that archive already exists a numbered suffix
/// (`.corrupt.1`, `.corrupt.2`, ...) is used so an earlier failure's evidence
/// is never overwritten. The copy is staged under a temporary archive name
/// and renamed into place before returning success. Returns `false` when the
/// path is not a regular file or no archive could be completed, so callers
/// can avoid deleting unarchived user data.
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
    for (var index = 0; index < 10000; index++) {
      final archivePath = index == 0
          ? '${source.path}$suffix'
          : '${source.path}$suffix.$index';
      if (await FileSystemEntity.type(archivePath, followLinks: false) !=
          FileSystemEntityType.notFound) {
        continue;
      }
      // A unique staging path avoids following or overwriting a stale entry
      // left by an interrupted archive copy and is never mistaken for a
      // completed `.corrupt` archive.
      final stamp = DateTime.now().microsecondsSinceEpoch;
      final stagingPath = '$archivePath.$stamp.partial';
      try {
        await source.copy(stagingPath);
        await File(stagingPath).rename(archivePath);
        return true;
      } on Object {
        await deleteTemporaryArtifactQuietly(File(stagingPath));
      }
    }
    return false;
  } on Object {
    return false;
  }
}
