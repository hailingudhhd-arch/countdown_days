import 'dart:convert';
import 'dart:io';

const _pubspecPath = 'pubspec.yaml';
const _installerPath = 'installer/countdown_days.iss';
const _changelogPath = 'CHANGELOG.md';
const _harmonyAppPath = 'harmony_app/AppScope/app.json5';
const _harmonyBundleName = 'io.github.hailingudhhd.countdown_days';

void main(List<String> args) {
  try {
    final options = _parseArgs(args);
    if (options.help) {
      stdout.writeln(_usage);
      return;
    }

    final pubspec = File(_pubspecPath).readAsStringSync();
    final version = parsePubspecVersion(pubspec);
    final installer = File(_installerPath).readAsStringSync();
    verifyInstallerVersion(installer, version.versionName);
    final harmonyApp = File(_harmonyAppPath).readAsStringSync();
    verifyHarmonyAppVersion(harmonyApp, version);

    if (options.manifestOnly) {
      stdout.writeln(
        'Release manifest OK: $_pubspecPath version ${version.full}; '
        '$_installerPath defaults to ${version.versionName}; '
        '$_harmonyAppPath uses $_harmonyBundleName ${version.full}.',
      );
      return;
    }

    final expectedTag = 'v${version.versionName}';
    final tag = options.tag == null || options.tag!.isEmpty
        ? expectedTag
        : options.tag!;
    if (tag != expectedTag) {
      throw FormatException(
        'Tag "$tag" does not match $_pubspecPath version '
        '"${version.full}" (expected "$expectedTag").',
      );
    }

    final changelog = File(_changelogPath).readAsStringSync();
    final section = extractChangelogSection(changelog, version.versionName);
    final previousTag = findPreviousTag(tag);
    final notes = buildReleaseNotes(
      tag: tag,
      version: version.full,
      date: section.date,
      body: section.body,
      previousTag: previousTag,
      repository: Platform.environment['GITHUB_REPOSITORY'],
    );

    if (options.outputPath != null) {
      final output = File(options.outputPath!);
      output.parent.createSync(recursive: true);
      output.writeAsStringSync(notes);
      stdout.writeln(
        'Validated release $tag (version ${version.full}); '
        'wrote ${options.outputPath}.',
      );
    } else {
      stdout.write(notes);
    }
  } on Object catch (error) {
    stderr.writeln('Release check failed: $error');
    exitCode = 1;
  }
}

class _Options {
  const _Options({
    required this.tag,
    required this.outputPath,
    required this.manifestOnly,
    required this.help,
  });

  final String? tag;
  final String? outputPath;
  final bool manifestOnly;
  final bool help;
}

const _usage = '''
Usage: dart tool/release_check.dart [options]

Options:
  --tag <tag>         Release tag to verify (default: v<versionName> from pubspec.yaml)
  --output <path>     Write generated release notes to a file
  --manifest-only     Only verify pubspec version and installer default version
  --help              Show this help
''';

_Options _parseArgs(List<String> args) {
  String? tag;
  String? outputPath;
  var manifestOnly = false;
  var help = false;

  for (var index = 0; index < args.length; index++) {
    final arg = args[index];
    if (arg == '--help' || arg == '-h') {
      help = true;
      continue;
    }
    if (arg == '--manifest-only') {
      manifestOnly = true;
      continue;
    }
    if (arg == '--tag' || arg == '--output') {
      if (index + 1 >= args.length) {
        throw FormatException('Missing value for $arg');
      }
      final value = args[++index];
      if (arg == '--tag') {
        tag = value;
      } else {
        outputPath = value;
      }
      continue;
    }
    throw FormatException('Unknown argument: $arg');
  }

  return _Options(
    tag: tag,
    outputPath: outputPath,
    manifestOnly: manifestOnly,
    help: help,
  );
}

class AppVersion {
  const AppVersion({required this.versionName, required this.buildNumber});

  final String versionName;
  final int buildNumber;

  String get full => '$versionName+$buildNumber';
}

class ChangelogSection {
  const ChangelogSection({required this.date, required this.body});

  final String date;
  final String body;
}

AppVersion parsePubspecVersion(String pubspec) {
  final match = RegExp(
    r'^version:\s*([^\s#]+)',
    multiLine: true,
  ).firstMatch(pubspec);
  if (match == null) {
    throw FormatException(
      '$_pubspecPath is missing a top-level version field.',
    );
  }
  final raw = match.group(1)!;
  final versionMatch = RegExp(
    r'^([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([1-9][0-9]*)$',
  ).firstMatch(raw);
  if (versionMatch == null) {
    throw FormatException(
      'Release versions must look like MAJOR.MINOR.PATCH+BUILD (got "$raw").',
    );
  }
  return AppVersion(
    versionName: versionMatch.group(1)!,
    buildNumber: int.parse(versionMatch.group(2)!),
  );
}

void verifyInstallerVersion(String installer, String versionName) {
  final match = RegExp(
    r'^#define\s+MyAppVersion\s+"([^"]+)"',
    multiLine: true,
  ).firstMatch(installer);
  if (match == null) {
    throw FormatException(
      '$_installerPath is missing the default "#define MyAppVersion" value.',
    );
  }
  final installerVersion = match.group(1)!;
  if (installerVersion != versionName) {
    throw FormatException(
      '$_installerPath defaults to version "$installerVersion" but '
      'pubspec.yaml uses "$versionName".',
    );
  }
}

void verifyHarmonyAppVersion(String harmonyApp, AppVersion version) {
  final Object? decoded;
  try {
    decoded = jsonDecode(harmonyApp);
  } on FormatException catch (error) {
    throw FormatException('$_harmonyAppPath is not valid JSON: $error');
  }
  final app = decoded is Map<String, dynamic> ? decoded['app'] : null;
  if (app is! Map<String, dynamic>) {
    throw FormatException('$_harmonyAppPath is missing the app object.');
  }
  if (app['bundleName'] != _harmonyBundleName) {
    throw FormatException(
      '$_harmonyAppPath bundleName "${app['bundleName']}" does not match '
      '"$_harmonyBundleName".',
    );
  }
  if (app['versionName'] != version.versionName ||
      app['versionCode'] != version.buildNumber) {
    throw FormatException(
      '$_harmonyAppPath uses ${app['versionName']}+${app['versionCode']} but '
      '$_pubspecPath uses ${version.full}.',
    );
  }
}

ChangelogSection extractChangelogSection(String changelog, String versionName) {
  final headingPattern = RegExp(
    '^## \\[${RegExp.escape(versionName)}\\] - '
    r'([0-9]{4}-[0-9]{2}-[0-9]{2})\s*$',
    multiLine: true,
  );
  final heading = headingPattern.firstMatch(changelog);
  if (heading == null) {
    throw FormatException(
      '$_changelogPath is missing a dated "## [$versionName] - YYYY-MM-DD" section.',
    );
  }
  final date = heading.group(1)!;
  final parsedDate = DateTime.tryParse('${date}T00:00:00Z');
  if (parsedDate == null ||
      '${parsedDate.year.toString().padLeft(4, '0')}-'
              '${parsedDate.month.toString().padLeft(2, '0')}-'
              '${parsedDate.day.toString().padLeft(2, '0')}' !=
          date) {
    throw FormatException(
      '$_changelogPath has an invalid release date: $date.',
    );
  }

  final bodyStart = heading.end;
  final rest = changelog.substring(bodyStart);
  final nextHeading = RegExp(r'^## ', multiLine: true).firstMatch(rest);
  final rawBody =
      (nextHeading == null ? rest : rest.substring(0, nextHeading.start))
          .trim();
  final meaningfulLines = rawBody
      .split('\n')
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty && !line.startsWith('---'))
      .toList();
  if (meaningfulLines.isEmpty) {
    throw FormatException(
      '$_changelogPath section "$versionName" has no release notes.',
    );
  }
  return ChangelogSection(date: date, body: rawBody);
}

String? findPreviousTag(String currentTag) {
  try {
    final result = Process.runSync('git', const <String>[
      'tag',
      '--merged',
      'HEAD',
      '--sort=-v:refname',
      '--list',
      'v*',
    ], workingDirectory: Directory.current.path);
    if (result.exitCode != 0) {
      return null;
    }
    for (final line in const LineSplitter().convert(result.stdout.toString())) {
      final candidate = line.trim();
      if (candidate.isNotEmpty && candidate != currentTag) {
        return candidate;
      }
    }
  } on ProcessException {
    return null;
  }
  return null;
}

String buildReleaseNotes({
  required String tag,
  required String version,
  required String date,
  required String body,
  String? previousTag,
  String? repository,
}) {
  final buffer = StringBuffer()
    ..writeln('# 倒数日 $tag')
    ..writeln()
    ..writeln('- 版本：`$version`')
    ..writeln('- 发布日期：$date')
    ..writeln()
    ..writeln('## 变更内容')
    ..writeln()
    ..writeln(body.trim())
    ..writeln();

  final repo = repository?.trim();
  if (repo != null && repo.isNotEmpty && previousTag != null) {
    buffer
      ..writeln(
        '**完整变更对比：** '
        'https://github.com/$repo/compare/$previousTag...$tag',
      )
      ..writeln();
  }

  buffer
    ..writeln('## 下载与验证')
    ..writeln()
    ..writeln('- 下载下方 Release Assets 中的平台构建产物。')
    ..writeln('- 使用同页的 `SHA256SUMS.txt` 校验文件完整性。')
    ..writeln()
    ..writeln('## 已知限制')
    ..writeln()
    ..writeln(
      '- 默认内置自著 CC0 示例提示音 `sample_chime.wav`；可选曲目《暮春.ogg》不随仓库分发，缺失时自动隐藏并保留静音/本地导入。',
    )
    ..writeln(
      '- Android APK 在未配置 `android/key.properties` 的 CI 环境回退 debug 签名，仅用于测试；正式发布需按 `docs/ANDROID_RELEASE_SIGNING.md` 配置 keystore 并校验签名。',
    )
    ..writeln('- macOS 构建未签名、未公证；iOS 仅提供模拟器构建验证，未生成签名 IPA。')
    ..writeln('- CI 构建成功不等同于五个平台的真机交互验证。');
  return '${buffer.toString().trimRight()}\n';
}
