import 'dart:io';

import 'package:countdown_days/features/countdowns/presentation/bundled_sound_catalog.dart';
import 'package:countdown_days/features/countdowns/presentation/startup_media_check.dart';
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

  test('catalog carries only the CC0 sample with a unique path', () async {
    expect(bundledSoundOptions, hasLength(1));
    final option = bundledSoundOptions.single;
    expect(option.assetPath, 'assets/audio/library/sample_chime.wav');
    expect(option.label, '示例提示音');
    expect(option.extension, 'wav');

    final sampleFile = File(option.assetPath);
    expect(sampleFile.existsSync(), isTrue);
    expect(sampleFile.lengthSync(), greaterThan(1000));
    final sampleBytes = await rootBundle.load(option.assetPath);
    expect(sampleBytes.lengthInBytes, sampleFile.lengthSync());
    final header = sampleBytes.buffer.asUint8List(
      sampleBytes.offsetInBytes,
      sampleBytes.lengthInBytes,
    );
    expect(String.fromCharCodes(header.take(4)), 'RIFF');
  });

  test(
    'availability exposes only the bundled sample in clean checkout',
    () async {
      final available = await resolveAvailableBundledSoundPaths();
      expect(available, <String>{'assets/audio/library/sample_chime.wav'});
      final check = await runStartupMediaCheck();
      expect(check.silentFallbackActive, isFalse);
      expect(check.availableBundledPaths, available);
      expect(check.toJson()['catalogCount'], 1);
      expect(check.toJson()['availableBundledCount'], 1);
      expect(check.toJson()['localImportAvailable'], isTrue);
    },
  );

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
