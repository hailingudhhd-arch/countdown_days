import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/bundled_sound_catalog.dart';
import 'package:countdown_days/features/countdowns/presentation/startup_media_check.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _ThrowingAssetBundle extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    throw StateError('missing asset manifest: $key');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'catalog carries the CC0 sample and optional 暮春 with unique paths',
    () async {
      final catalogPaths = bundledSoundOptions
          .map((option) => option.assetPath)
          .toList(growable: false);
      expect(catalogPaths.toSet(), hasLength(catalogPaths.length));
      expect(
        catalogPaths,
        containsAll(<String>[
          'assets/audio/library/sample_chime.wav',
          'assets/audio/library/暮春.ogg',
        ]),
      );
      for (final option in bundledSoundOptions) {
        expect(option.assetPath, startsWith('assets/audio/library/'));
        expect(<String>['ogg', 'wav'], contains(option.extension));
      }

      final sampleOption = bundledSoundOptions.firstWhere(
        (option) => option.assetPath.endsWith('sample_chime.wav'),
      );
      expect(sampleOption.label, '示例提示音');
      expect(sampleOption.extension, 'wav');
      final sampleFile = File('assets/audio/library/sample_chime.wav');
      expect(sampleFile.existsSync(), isTrue);
      expect(sampleFile.lengthSync(), greaterThan(1000));
      final sampleBytes = await rootBundle.load(sampleOption.assetPath);
      expect(sampleBytes.lengthInBytes, sampleFile.lengthSync());
      final header = sampleBytes.buffer.asUint8List(
        sampleBytes.offsetInBytes,
        sampleBytes.lengthInBytes,
      );
      expect(String.fromCharCodes(header.take(4)), 'RIFF');

      final optionalSpring = File('assets/audio/library/暮春.ogg');
      if (optionalSpring.existsSync()) {
        expect(optionalSpring.lengthSync(), greaterThan(0));
        final spring = await rootBundle.load('assets/audio/library/暮春.ogg');
        final hashes = <String>{
          sha256.convert(header).toString(),
          sha256
              .convert(
                spring.buffer.asUint8List(
                  spring.offsetInBytes,
                  spring.lengthInBytes,
                ),
              )
              .toString(),
        };
        expect(hashes, hasLength(2));
      }
    },
  );

  test('availability hides missing optional audio and uses sample in clean checkout', () async {
    final available = await resolveAvailableBundledSoundPaths();
    expect(available, contains('assets/audio/library/sample_chime.wav'));
    final hasOptionalSpring = File('assets/audio/library/暮春.ogg').existsSync();
    expect(
      available.contains('assets/audio/library/暮春.ogg'),
      hasOptionalSpring,
    );
    final check = await runStartupMediaCheck();
    expect(check.silentFallbackActive, isFalse);
    expect(check.availableBundledPaths, available);
    expect(check.toJson()['localImportAvailable'], isTrue);
  });

  test(
    'missing or unreadable asset manifest degrades to silent fallback',
    () async {
      final throwing = _ThrowingAssetBundle();
      expect(
        await resolveAvailableBundledSoundPaths(bundle: throwing),
        isEmpty,
      );
      final check = await runStartupMediaCheck(bundle: throwing);
      expect(check.silentFallbackActive, isTrue);
      expect(check.availableBundledPaths, isEmpty);
      final json = check.toJson();
      expect(json['checked'], isTrue);
      expect(json['catalogCount'], bundledSoundOptions.length);
      expect(json['availableBundledCount'], 0);
      expect(json['silentFallbackActive'], isTrue);
      expect(json['localImportAvailable'], isTrue);
    },
  );
}
