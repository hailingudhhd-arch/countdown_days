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

  test('platform app identifiers, names and version sources stay aligned', () {
    final androidGradle = File('android/app/build.gradle.kts')
        .readAsStringSync();
    expect(
      androidGradle,
      contains('namespace = "io.github.hailingudhhd.countdown_days"'),
    );
    expect(
      androidGradle,
      contains('applicationId = "io.github.hailingudhhd.countdown_days"'),
    );
    expect(androidGradle, contains('versionCode = flutter.versionCode'));
    expect(androidGradle, contains('versionName = flutter.versionName'));

    final mainActivity = File(
      'android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/'
      'MainActivity.kt',
    );
    expect(mainActivity.existsSync(), isTrue);
    expect(
      mainActivity.readAsStringSync(),
      startsWith('package io.github.hailingudhhd.countdown_days'),
    );
    expect(
      File('android/app/src/main/AndroidManifest.xml').readAsStringSync(),
      contains('android:label="倒数日"'),
    );

    final iosProject = File('ios/Runner.xcodeproj/project.pbxproj')
        .readAsStringSync();
    expect(
      RegExp(
        r'PRODUCT_BUNDLE_IDENTIFIER = io\.github\.hailingudhhd\.countdownDays;',
      ).allMatches(iosProject).length,
      3,
    );
    expect(
      iosProject,
      contains('io.github.hailingudhhd.countdownDays.RunnerTests'),
    );
    final iosInfo = File('ios/Runner/Info.plist').readAsStringSync();
    expect(iosInfo, contains('<string>倒数日</string>'));
    expect(iosInfo, contains(r'$(FLUTTER_BUILD_NAME)'));
    expect(iosInfo, contains(r'$(FLUTTER_BUILD_NUMBER)'));

    final macosConfig = File('macos/Runner/Configs/AppInfo.xcconfig')
        .readAsStringSync();
    expect(macosConfig, contains('PRODUCT_NAME = 倒数日'));
    expect(
      macosConfig,
      contains(
        'PRODUCT_BUNDLE_IDENTIFIER = io.github.hailingudhhd.countdownDays',
      ),
    );
    final macosProject = File('macos/Runner.xcodeproj/project.pbxproj')
        .readAsStringSync();
    expect(
      macosProject,
      contains('io.github.hailingudhhd.countdownDays.RunnerTests'),
    );
    expect(macosProject, isNot(contains('countdown_days.app')));

    expect(
      File('linux/CMakeLists.txt').readAsStringSync(),
      contains('set(APPLICATION_ID "io.github.hailingudhhd.countdown_days")'),
    );
    expect(
      File('linux/runner/my_application.cc').readAsStringSync(),
      contains('gtk_window_set_title(window, "倒数日")'),
    );

    final windowsMain = File('windows/runner/main.cpp').readAsStringSync();
    expect(
      windowsMain,
      contains(
        r'L"Local\\io.github.hailingudhhd.countdown_days.single_instance"',
      ),
    );
    final windowsRc = File('windows/runner/Runner.rc').readAsStringSync();
    expect(windowsRc, contains('VALUE "ProductName", "倒数日"'));
    expect(windowsRc, contains('VALUE "ProductVersion", VERSION_AS_STRING'));

    for (final path in <String>[
      'android/app/build.gradle.kts',
      'android/app/src/main/AndroidManifest.xml',
      'ios/Runner/Info.plist',
      'macos/Runner/Info.plist',
      'linux/CMakeLists.txt',
      'windows/runner/main.cpp',
      'windows/runner/Runner.rc',
      'README.md',
    ]) {
      expect(
        File(path).readAsStringSync(),
        isNot(contains('com.example')),
        reason: '$path should not keep the template application identifier',
      );
    }
  });
}
