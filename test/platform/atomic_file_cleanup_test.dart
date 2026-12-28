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
}
