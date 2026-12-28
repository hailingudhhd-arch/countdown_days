import 'dart:io';

enum CoverFileStatus { ok, missing, unreadable }

/// Performs a cheap synchronous check so UI can show an explicit placeholder
/// before handing a cover to the asynchronous image decoder. A valid header
/// can still fail to decode later; `Image.errorBuilder` handles that case.
CoverFileStatus checkCoverFileStatus(String path) {
  try {
    final file = File(path);
    if (!file.existsSync()) {
      return CoverFileStatus.missing;
    }
    final length = file.lengthSync();
    if (length <= 0) {
      return CoverFileStatus.missing;
    }
    if (length < 4) {
      return CoverFileStatus.unreadable;
    }
    final handle = file.openSync();
    try {
      final header = handle.readSync(16);
      return _hasKnownImageHeader(header)
          ? CoverFileStatus.ok
          : CoverFileStatus.unreadable;
    } finally {
      handle.closeSync();
    }
  } on Object {
    return CoverFileStatus.unreadable;
  }
}

/// Per-path status cache so list cards and the editor do not repeat file
/// existence/header checks on every rebuild. Managed media paths are immutable
/// (each import gets a new storage ID), so the path is a stable cache key.
final Map<String, CoverFileStatus> _coverStatusCache =
    <String, CoverFileStatus>{};

CoverFileStatus checkCoverFileStatusCached(String path) {
  return _coverStatusCache.putIfAbsent(path, () => checkCoverFileStatus(path));
}

void clearCoverFileStatusCache() {
  _coverStatusCache.clear();
}

bool _hasKnownImageHeader(List<int> bytes) {
  bool startsWith(List<int> signature) {
    if (bytes.length < signature.length) {
      return false;
    }
    for (var index = 0; index < signature.length; index += 1) {
      if (bytes[index] != signature[index]) {
        return false;
      }
    }
    return true;
  }

  // PNG
  if (startsWith(<int>[0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return true;
  }
  // JPEG
  if (startsWith(<int>[0xFF, 0xD8, 0xFF])) {
    return true;
  }
  // GIF
  if (startsWith(<int>[0x47, 0x49, 0x46, 0x38])) {
    return true;
  }
  // BMP
  if (startsWith(<int>[0x42, 0x4D])) {
    return true;
  }
  // WebP: RIFF....WEBP
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50) {
    return true;
  }
  return false;
}

bool isReadableMediaFile(String path) {
  try {
    final file = File(path);
    return file.existsSync() && file.lengthSync() > 0;
  } on Object {
    return false;
  }
}
