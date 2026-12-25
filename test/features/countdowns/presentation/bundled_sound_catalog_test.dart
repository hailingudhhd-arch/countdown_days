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

      final springSong = bundledSoundOptions.singleWhere(
        (option) => option.assetPath.endsWith('/calm3.ogg'),
      );
      expect(springSong.label, '暮春（自定义音频）');
    },
  );
}
