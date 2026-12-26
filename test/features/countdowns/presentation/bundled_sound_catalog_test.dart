import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/bundled_sound_catalog.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'all bundled sounds are packaged, callable, and de-duplicated',
    () async {
      const expectedSoundCount = 67;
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

      final springSong = bundledSoundOptions.singleWhere(
        (option) => option.assetPath.endsWith('/暮春.ogg'),
      );
      expect(springSong.label, '暮春');

      if (diskPaths.isEmpty) {
        // assets/audio/library/*.ogg 被 .gitignore 排除：干净检出（CI）时
        // 仓库不包含版权音频，只校验 67 条目录元数据；本地有音频时再校验
        // 磁盘清单、打包资源与 SHA-256 去重。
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
    },
  );
}
