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

    final pubspecVersion = RegExp(
      r'^version:\s*([^\s#]+)',
      multiLine: true,
    ).firstMatch(File('pubspec.yaml').readAsStringSync())!.group(1)!;
    final harmonyApp = jsonDecode(
      File('harmony_app/AppScope/app.json5').readAsStringSync(),
    ) as Map<String, dynamic>;
    final harmonyValues = harmonyApp['app'] as Map<String, dynamic>;
    expect(
      harmonyValues['bundleName'],
      'io.github.hailingudhhd.countdown_days',
    );
    expect(harmonyValues['versionName'], pubspecVersion.split('+').first);
    expect(
      harmonyValues['versionCode'].toString(),
      pubspecVersion.split('+').last,
    );

    for (final path in <String>[
      'android/app/build.gradle.kts',
      'android/app/src/main/AndroidManifest.xml',
      'ios/Runner/Info.plist',
      'ios/Runner.xcodeproj/project.pbxproj',
      'macos/Runner/Info.plist',
      'macos/Runner/Configs/AppInfo.xcconfig',
      'macos/Runner.xcodeproj/project.pbxproj',
      'linux/CMakeLists.txt',
      'windows/runner/main.cpp',
      'windows/runner/Runner.rc',
      'harmony_app/AppScope/app.json5',
      'README.md',
    ]) {
      expect(
        File(path).readAsStringSync(),
        isNot(contains('com.example')),
        reason: '$path should not keep the template application identifier',
      );
    }
  });

  test(
    'CI keeps Apple builds on pinned Intel runners and summary covers all jobs',
    () {
      final ci = File('.github/workflows/ci.yml').readAsStringSync();

      String jobBlock(String job) {
        final marker = '\n  $job:\n';
        final start = ci.indexOf(marker);
        expect(start, greaterThanOrEqualTo(0), reason: 'missing CI job $job');
        final rest = ci.substring(start + 1);
        final nextJob = RegExp(r'\n  [a-zA-Z0-9_-]+:\n')
            .firstMatch(rest.substring(marker.length));
        return nextJob == null
            ? rest
            : rest.substring(0, marker.length + nextJob.start);
      }

      for (final job in <String>['macos', 'ios']) {
        final block = jobBlock(job);
        expect(
          block,
          contains('runs-on: macos-15-intel'),
          reason:
              '$job must stay on the pinned Intel runner pool used since #46',
        );
        expect(block, contains('timeout-minutes: 45'));
        expect(
          block,
          isNot(contains('continue-on-error: true')),
          reason: '$job must not hide a failed Apple build',
        );
      }
      expect(
        ci,
        contains('  summary:\n    name: CI summary\n    if: always()'),
      );
      expect(
        ci,
        contains(
          'needs: [quality, dependency-audit, android, linux, windows, macos, ios]',
        ),
      );
    },
  );

  test('README, ROADMAP and TEST_REPORT share the current test baseline', () {
    final report = File('docs/TEST_REPORT.md').readAsStringSync();
    final baseline = RegExp(r'当前基线为 \*\*(\d+) 项（(\d+) 通过 \+ 1 跳过）\*\*')
        .firstMatch(report);
    expect(baseline, isNotNull);

    final total = baseline!.group(1)!;
    final passed = baseline.group(2)!;
    expect(
      File('README.md').readAsStringSync(),
      contains('本地 **$total 项测试（$passed 通过 + 1 项 Windows-only 跳过）**'),
    );
    final roadmap = File('ROADMAP.md').readAsStringSync();
    expect(
      roadmap,
      contains('全量 Flutter 测试 **$total 项（$passed 通过、1 项 Windows-only 跳过）**'),
    );
    expect(
      roadmap,
      contains(
        '本地 `flutter test` 为 **$total 项（$passed 通过 + 1 项 Windows-only 跳过）**',
      ),
    );
  });

  test('CI workflows pin actions and cache all five platform builds', () {
    final workflowFiles = Directory('.github')
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .where(
          (file) => file.path.endsWith('.yml') || file.path.endsWith('.yaml'),
        )
        .toList();
    expect(workflowFiles, isNotEmpty);

    final usesPattern = RegExp(r'uses:\s*([^\s#]+)(?:\s*#\s*(.*))?$');
    for (final file in workflowFiles) {
      for (final line in file.readAsLinesSync()) {
        final match = usesPattern.firstMatch(line.trim());
        if (match == null) {
          continue;
        }
        final action = match.group(1)!;
        if (action.startsWith('./')) {
          continue;
        }
        expect(
          action,
          matches(RegExp(r'^[^@]+@[0-9a-f]{40}$')),
          reason: '${file.path} must pin $action to a full commit SHA',
        );
      }
    }

    final ci = File('.github/workflows/ci.yml').readAsStringSync();
    expect(
      RegExp(r'actions/checkout@[0-9a-f]{40} # v7\.0\.1').allMatches(ci).length,
      7,
    );
    expect(ci, isNot(contains('actions/checkout@v4')));
    for (final job in <String>['android', 'linux', 'windows', 'macos', 'ios']) {
      expect(
        RegExp('^  $job:', multiLine: true).hasMatch(ci),
        isTrue,
        reason: 'ci.yml must keep the $job platform job',
      );
    }
    expect(
      RegExp(r'name: Cache pub dependencies').allMatches(ci).length,
      6,
      reason: 'quality and all five platform jobs must cache pub dependencies',
    );
    expect(ci, contains("hashFiles('pubspec.lock')"));
    expect(ci, contains('name: Cache Gradle dependencies'));
    expect(
      ci,
      contains(
        "hashFiles('android/**/*.gradle*', "
        "'android/gradle/wrapper/gradle-wrapper.properties', "
        "'android/gradle.properties')",
      ),
    );
    expect(ci, contains('--enforce'));
    expect(
      ci,
      contains(
        'needs: [quality, dependency-audit, android, linux, windows, macos, ios]',
      ),
    );

    final release = File('.github/workflows/release.yml').readAsStringSync();
    expect(release, contains('uses: ./.github/actions/setup-toolchain'));
    expect(release, contains('dart tool/release_manifest.dart'));
    expect(release, contains('release-assets/release-manifest.json'));
    expect(
      release,
      contains('sha256sum release-manifest.json >> SHA256SUMS.txt'),
    );
    final dataContract = File('.github/workflows/data-contract.yml')
        .readAsStringSync();
    expect(dataContract, contains('verify_contracts.py'));
    expect(
      dataContract,
      contains('harmony_app/scripts/run_openharmony_preflight.sh'),
    );
    expect(dataContract, contains('io.github.hailingudhhd.countdown_days'));
  });
}
