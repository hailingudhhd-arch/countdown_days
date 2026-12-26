import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('toolchain manifest pins exact versions and matches project files', () {
    final manifest = jsonDecode(
      File('toolchain_versions.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final fvm =
        jsonDecode(File('.fvmrc').readAsStringSync()) as Map<String, dynamic>;

    expect(manifest['flutter'], matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(manifest['dart'], matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(manifest['xcode'], matches(RegExp(r'^\d+(?:\.\d+)+$')));
    expect(manifest['osvScanner'], matches(RegExp(r'^\d+\.\d+\.\d+$')));
    expect(fvm['flutter'], manifest['flutter']);

    final pubspec = File('pubspec.yaml').readAsStringSync();
    final sdkConstraint = RegExp(
      r'^\s*sdk:\s*\^?([^\s#]+)\s*$',
      multiLine: true,
    ).firstMatch(pubspec)?.group(1);
    expect(sdkConstraint, manifest['dart']);
  });

  test('pubspec, installer, and changelog versions stay aligned', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([^\s#]+)',
      multiLine: true,
    ).firstMatch(pubspec)?.group(1);
    expect(version, isNotNull);

    final versionName = version!.split('+').first;
    final installer = File('installer/countdown_days.iss').readAsStringSync();
    final installerVersion = RegExp(
      r'^#define\s+MyAppVersion\s+"([^"]+)"',
      multiLine: true,
    ).firstMatch(installer)?.group(1);
    expect(installerVersion, versionName);

    final changelog = File('CHANGELOG.md').readAsStringSync();
    expect(changelog, contains('## [$versionName] - '));
  });
}
