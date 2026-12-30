import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/release_manifest.dart';

void main() {
  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('release-manifest-'));
  tearDown(() {
    if (temp.existsSync()) {
      temp.deleteSync(recursive: true);
    }
  });

  test(
    'release manifest records commit, toolchain, lock, tests and assets',
    () {
      final assets = Directory('${temp.path}/assets')..createSync();
      File('${assets.path}/countdown-days-0.1.2-3-android.apk')
          .writeAsStringSync('apk');
      File('${assets.path}/countdown-days-0.1.2-3-windows-x64-setup.exe')
          .writeAsStringSync('exe');
      File('${assets.path}/countdown-days-0.1.2-3-linux-x64.tar.gz')
          .writeAsStringSync('tar');
      File('${assets.path}/countdown-days-0.1.2-3-macos-x64.zip')
          .writeAsStringSync('zip');
      File('${assets.path}/SHA256SUMS.txt').writeAsStringSync('ignored');
      File('${assets.path}/release-manifest.json').writeAsStringSync('{}');

      final lock = File('${temp.path}/pubspec.lock')..writeAsStringSync('lock');
      final report = File('${temp.path}/TEST_REPORT.md')
        ..writeAsStringSync('report');
      final manifest = buildReleaseManifest(
        assetsDirectory: assets,
        pubspecText: 'name: countdown_days\nversion: 0.1.2+3\n',
        toolchainJson: jsonEncode(<String, String>{
          'flutter': '3.47.1',
          'dart': '3.13.1',
        }),
        lockFile: lock,
        testReportFile: report,
        tag: 'v0.1.2',
        commit: 'abc123',
        ref: 'main',
        repository: 'hailingudhhd-arch/countdown_days',
        ciRunId: '42',
        generatedAt: '2026-12-30T12:00:00Z',
      );

      expect(manifest['schemaVersion'], 1);
      expect(manifest['commit'], 'abc123');
      expect((manifest['version'] as Map)['full'], '0.1.2+3');
      expect((manifest['version'] as Map)['build'], 3);
      expect((manifest['toolchain'] as Map)['flutter'], '3.47.1');
      expect(
        (manifest['dependencies'] as Map)['sha256'],
        matches(RegExp(r'^[0-9a-f]{64}$')),
      );
      expect(
        (manifest['tests'] as Map)['status'],
        'passed-in-ci-before-publish',
      );
      expect(
        (manifest['ci'] as Map)['runUrl'],
        'https://github.com/hailingudhhd-arch/countdown_days/actions/runs/42',
      );
      final rows = (manifest['assets'] as List).cast<Map<String, Object?>>();
      expect(rows, hasLength(4));
      expect(
        rows.map((row) => '${row['platform']}:${row['architecture']}').toSet(),
        <String>{'android:universal', 'windows:x64', 'linux:x64', 'macos:x64'},
      );
      expect(
        rows.every(
          (row) =>
              (row['bytes'] as int) > 0 &&
              RegExp(r'^[0-9a-f]{64}$').hasMatch(row['sha256'] as String),
        ),
        isTrue,
      );
      expect(rows.any((row) => row['file'] == 'SHA256SUMS.txt'), isFalse);
    },
  );

  test('release manifest rejects an invalid pubspec version', () {
    final assets = Directory('${temp.path}/assets')..createSync();
    final lock = File('${temp.path}/pubspec.lock')..writeAsStringSync('x');
    final report = File('${temp.path}/report')..writeAsStringSync('x');
    expect(
      () => buildReleaseManifest(
        assetsDirectory: assets,
        pubspecText: 'name: countdown_days\nversion: 1.0\n',
        toolchainJson: '{}',
        lockFile: lock,
        testReportFile: report,
      ),
      throwsFormatException,
    );
  });
}
