import 'dart:io';

import 'package:countdown_days/app/app_background_store.dart';
import 'package:countdown_days/app/memory_safe_image.dart';
import 'package:countdown_days/app/platform_file_image.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('same-extension background replacement keeps the same FileImage cache key until evicted', () async {
    final root = await Directory.systemTemp.createTemp(
      'countdown_background_cache_test_',
    );
    addTearDown(() async {
      if (await root.exists()) {
        await root.delete(recursive: true);
      }
    });
    final cache = PaintingBinding.instance.imageCache;
    cache
      ..clear()
      ..clearLiveImages();
    addTearDown(() {
      cache
        ..clear()
        ..clearLiveImages();
    });

    final store = FileAppBackgroundStore(directoryProvider: () async => root);
    final firstPath = await store.save(
      bytes: const <int>[1, 1, 1, 1],
      extension: 'png',
    );
    final secondPath = await store.save(
      bytes: const <int>[2, 2, 2, 2],
      extension: 'png',
    );
    // Root cause: the managed filename only depends on the extension.
    expect(secondPath, firstPath);

    final firstBackdrop = memorySafeImageProvider(
      platformFileImage(firstPath),
      maxWidth: memorySafeBackgroundWidth,
      maxHeight: memorySafeBackgroundHeight,
    );
    final secondBackdrop = memorySafeImageProvider(
      platformFileImage(secondPath),
      maxWidth: memorySafeBackgroundWidth,
      maxHeight: memorySafeBackgroundHeight,
    );
    final firstKey = await firstBackdrop.obtainKey(ImageConfiguration.empty);
    final secondKey = await secondBackdrop.obtainKey(ImageConfiguration.empty);
    expect(
      secondKey,
      equals(firstKey),
      reason: 'FileImage keys ignore file bytes, so a rebuild alone reuses the stale decoded photo',
    );

    final thumbnailProvider = memorySafeImageProvider(
      platformFileImage(firstPath),
      maxWidth: 128,
      maxHeight: 128,
    );
    final thumbnailKey = await thumbnailProvider.obtainKey(
      ImageConfiguration.empty,
    );
    final info = ImageInfo(
      image: await createTestImage(width: 1, height: 1),
      scale: 1.0,
    );
    ImageStreamCompleter completer() =>
        OneFrameImageStreamCompleter(Future<ImageInfo>.value(info));
    cache
      ..putIfAbsent(firstKey, completer)
      ..putIfAbsent(thumbnailKey, completer);
    expect(cache.containsKey(firstKey), isTrue);
    expect(cache.containsKey(thumbnailKey), isTrue);

    await evictBackgroundImageCache(secondPath);

    expect(cache.containsKey(firstKey), isFalse);
    expect(cache.containsKey(thumbnailKey), isFalse);
  });
}
