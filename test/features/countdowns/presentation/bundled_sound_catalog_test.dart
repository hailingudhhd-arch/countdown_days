import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/bundled_sound_catalog.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('only 暮春 is listed and bundled files match it when present', () async {
    const expectedSoundCount = 1;
    final catalogPaths = bundledSoundOptions
        .map((option) => option.assetPath)
        .toList(growable: false);
    final files = Directory('assets/audio/library')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.ogg'))
        .toList(growable: false);
    final diskPaths = files
        .map((file) => 'assets/audio/library/${file.uri.pathSegments.last}')
        .toSet();

    expect(bundledSoundOptions, hasLength(expectedSoundCount));
    expect(catalogPaths.toSet(), hasLength(expectedSoundCount));
    expect(
      catalogPaths.every(
        (path) =>
            path.startsWith('assets/audio/library/') && path.endsWith('.ogg'),
      ),
      isTrue,
    );

    final springSong = bundledSoundOptions.single;
    expect(springSong.assetPath, 'assets/audio/library/暮春.ogg');
    expect(springSong.label, '暮春');

    if (diskPaths.isEmpty) {
      // assets/audio/library/*.ogg 被 .gitignore 排除：干净检出（CI）时
      // 仓库不包含音频文件，只校验目录中只登记了“暮春”；本地有音频时
      // 再校验磁盘清单、打包资源与非空。
      return;
    }

    expect(diskPaths, hasLength(expectedSoundCount));
    expect(catalogPaths.toSet(), diskPaths);

    final hashes = <String>{};
    for (final option in bundledSoundOptions) {
      final data = await rootBundle.load(option.assetPath);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      expect(bytes, isNotEmpty, reason: option.assetPath);
      expect(
        hashes.add(sha256.convert(bytes).toString()),
        isTrue,
        reason: 'Duplicate bundled audio: ${option.assetPath}',
      );
    }
  });
}
