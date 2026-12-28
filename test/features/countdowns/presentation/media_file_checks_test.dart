import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/media_file_checks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('classifies missing, empty, corrupt and valid cover headers', () {
    final directory = Directory.systemTemp.createTempSync(
      'countdown_media_checks_',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    File write(String name, List<int> bytes) {
      return File('${directory.path}${Platform.pathSeparator}$name')
        ..writeAsBytesSync(bytes);
    }

    expect(
      checkCoverFileStatus(
        '${directory.path}${Platform.pathSeparator}missing.png',
      ),
      CoverFileStatus.missing,
    );
    expect(
      checkCoverFileStatus(write('empty.jpg', <int>[]).path),
      CoverFileStatus.missing,
    );
    expect(
      checkCoverFileStatus(write('tiny.png', <int>[0x89, 0x50]).path),
      CoverFileStatus.unreadable,
    );
    expect(
      checkCoverFileStatus(write('text.png', 'not an image'.codeUnits).path),
      CoverFileStatus.unreadable,
    );
    expect(
      checkCoverFileStatus(
        write('cover.png', <int>[
          0x89,
          0x50,
          0x4E,
          0x47,
          0x0D,
          0x0A,
          0x1A,
          0x0A,
        ]).path,
      ),
      CoverFileStatus.ok,
    );
    expect(
      checkCoverFileStatus(
        write('cover.jpg', <int>[0xFF, 0xD8, 0xFF, 0xE0]).path,
      ),
      CoverFileStatus.ok,
    );
    expect(
      checkCoverFileStatus(write('cover.gif', 'GIF89a'.codeUnits).path),
      CoverFileStatus.ok,
    );
    expect(
      checkCoverFileStatus(
        write('cover.bmp', <int>[
          0x42,
          0x4D,
          0x36,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x00,
          0x36,
          0x00,
          0x00,
          0x00,
        ]).path,
      ),
      CoverFileStatus.ok,
    );
    expect(
      checkCoverFileStatus(
        write('cover.webp', <int>[
          0x52,
          0x49,
          0x46,
          0x46,
          0,
          0,
          0,
          0,
          0x57,
          0x45,
          0x42,
          0x50,
        ]).path,
      ),
      CoverFileStatus.ok,
    );
  });

  test('checks readable media files without decoding', () {
    final directory = Directory.systemTemp.createTempSync(
      'countdown_media_file_checks_',
    );
    addTearDown(() => directory.deleteSync(recursive: true));
    final missing = '${directory.path}${Platform.pathSeparator}missing.ogg';
    final empty = File('${directory.path}${Platform.pathSeparator}empty.ogg')
      ..writeAsBytesSync(<int>[]);
    final audio = File('${directory.path}${Platform.pathSeparator}audio.ogg')
      ..writeAsBytesSync(<int>[1, 2, 3]);

    expect(isReadableMediaFile(missing), isFalse);
    expect(isReadableMediaFile(empty.path), isFalse);
    expect(isReadableMediaFile(audio.path), isTrue);
  });

  test('cached cover checks avoid re-statting the same path on rebuilds', () {
    final directory = Directory.systemTemp.createTempSync(
      'countdown_media_cache_checks_',
    );
    addTearDown(() {
      clearCoverFileStatusCache();
      directory.deleteSync(recursive: true);
    });
    final valid = File('${directory.path}${Platform.pathSeparator}valid.jpg')
      ..writeAsBytesSync(<int>[0xFF, 0xD8, 0xFF, 0xE0, 0x00]);
    clearCoverFileStatusCache();

    expect(checkCoverFileStatusCached(valid.path), CoverFileStatus.ok);
    valid.deleteSync();
    expect(checkCoverFileStatusCached(valid.path), CoverFileStatus.ok);
    clearCoverFileStatusCache();
    expect(checkCoverFileStatusCached(valid.path), CoverFileStatus.missing);
  });
}
