import 'dart:io';

import 'package:countdown_days/platform/atomic_file_cleanup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('atomic-cleanup-test-');
  });

  tearDown(() async {
    if (await root.exists()) {
      await root.delete(recursive: true);
    }
  });

  test('removes a regular temporary file and is idempotent', () async {
    final file = File('${root.path}${Platform.pathSeparator}state.json.tmp');
    await file.writeAsString('partial');

    await deleteTemporaryArtifactQuietly(file);
    await deleteTemporaryArtifactQuietly(file);

    expect(
      await FileSystemEntity.type(file.path, followLinks: false),
      FileSystemEntityType.notFound,
    );
  });

  test('removes a symlink itself without touching its target', () async {
    final target = File('${root.path}${Platform.pathSeparator}keep.txt');
    await target.writeAsString('keep me');
    final link = Link('${root.path}${Platform.pathSeparator}state.json.tmp');
    await link.create(target.path);

    await deleteTemporaryArtifactQuietly(File(link.path));

    expect(
      await FileSystemEntity.type(link.path, followLinks: false),
      FileSystemEntityType.notFound,
    );
    expect(await target.readAsString(), 'keep me');
  });

  test('never recursively removes a directory at the temporary path', () async {
    final directory = Directory(
      '${root.path}${Platform.pathSeparator}state.json.tmp',
    );
    await directory.create();
    final nested = File('${directory.path}${Platform.pathSeparator}keep.txt');
    await nested.writeAsString('do not delete');

    await deleteTemporaryArtifactQuietly(File(directory.path));
    await deleteTemporaryArtifactQuietly(File(directory.path));

    expect(await directory.exists(), isTrue);
    expect(await nested.readAsString(), 'do not delete');
  });

  test(
    'preserves repeated damaged files as numbered archives without overwrite',
    () async {
      final source = File('${root.path}${Platform.pathSeparator}store.json');
      const payloads = <String>[
        'first damage',
        'second damage',
        'third damage',
      ];
      for (var index = 0; index < payloads.length; index++) {
        await source.writeAsString(payloads[index]);
        expect(await preserveDamagedRegularFile(source), isTrue);
      }

      expect(await File('${source.path}.corrupt').readAsString(), payloads[0]);
      expect(
        await File('${source.path}.corrupt.1').readAsString(),
        payloads[1],
      );
      expect(
        await File('${source.path}.corrupt.2').readAsString(),
        payloads[2],
      );
      expect(await source.readAsString(), payloads[2]);
      final partials = root
          .listSync(followLinks: false)
          .where((entity) => entity.path.endsWith('.partial'))
          .toList();
      expect(partials, isEmpty);
    },
  );

  test(
    'does not overwrite an existing corrupt archive with a directory',
    () async {
      final source = File('${root.path}${Platform.pathSeparator}store.json');
      await source.writeAsString('damaged');
      final occupied = Directory('${source.path}.corrupt');
      await occupied.create();
      final marker = File('${occupied.path}${Platform.pathSeparator}keep.txt');
      await marker.writeAsString('keep');

      expect(await preserveDamagedRegularFile(source), isTrue);

      expect(await marker.readAsString(), 'keep');
      expect(await File('${source.path}.corrupt.1').readAsString(), 'damaged');
    },
  );

  test('refuses to archive a symlink instead of regular user data', () async {
    final target = File('${root.path}${Platform.pathSeparator}target.json');
    await target.writeAsString('external');
    final source = Link(sourcePath(root, 'store-link.json'));
    await source.create(target.path);

    expect(await preserveDamagedRegularFile(File(source.path)), isFalse);
    expect(
      await FileSystemEntity.type(source.path, followLinks: false),
      FileSystemEntityType.link,
    );
    expect(await target.readAsString(), 'external');
  });
}

String sourcePath(Directory root, String name) {
  return '${root.path}${Platform.pathSeparator}$name';
}
