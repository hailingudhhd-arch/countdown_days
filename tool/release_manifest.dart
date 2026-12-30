import 'dart:convert';
import 'dart:io';

const String _pubspecPath = 'pubspec.yaml';
const String _toolchainPath = 'toolchain_versions.json';
const String _lockfilePath = 'pubspec.lock';
const String _testReportPath = 'docs/TEST_REPORT.md';

void main(List<String> args) {
  try {
    final options = _parseArgs(args);
    if (options.help) {
      stdout.writeln(_usage);
      return;
    }
    final assets = Directory(options.assetsDir);
    if (!assets.existsSync()) {
      throw FormatException('Assets directory not found: ${assets.path}');
    }
    final repository =
        options.repository ?? Platform.environment['GITHUB_REPOSITORY'] ?? '';
    final runId =
        options.ciRunId ?? Platform.environment['GITHUB_RUN_ID'] ?? '';
    final manifest = buildReleaseManifest(
      assetsDirectory: assets,
      pubspecText: File(_pubspecPath).readAsStringSync(),
      toolchainJson: File(_toolchainPath).readAsStringSync(),
      lockFile: File(_lockfilePath),
      testReportFile: File(_testReportPath),
      tag: options.tag ?? '',
      commit: options.commit ?? _resolveCommit(),
      ref:
          Platform.environment['GITHUB_REF_NAME'] ??
          Platform.environment['GITHUB_REF'] ??
          '',
      repository: repository,
      ciRunId: runId,
      generatedAt:
          options.generatedAt ??
          '${DateTime.now().toUtc().toIso8601String().split('.').first}Z',
    );
    final output = File(options.outputPath);
    output.parent.createSync(recursive: true);
    output.writeAsStringSync(
      '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
    );
    stdout.writeln(
      'Wrote ${output.path}: ${(manifest['assets'] as List).length} assets, '
      'commit ${manifest['commit']}, version ${(manifest['version'] as Map)['full']}',
    );
  } on Object catch (error) {
    stderr.writeln('Release manifest failed: $error');
    exitCode = 1;
  }
}

class _Options {
  const _Options({
    required this.assetsDir,
    required this.outputPath,
    this.tag,
    this.commit,
    this.repository,
    this.ciRunId,
    this.generatedAt,
    this.help = false,
  });

  final String assetsDir;
  final String outputPath;
  final String? tag;
  final String? commit;
  final String? repository;
  final String? ciRunId;
  final String? generatedAt;
  final bool help;
}

const String _usage = '''
Usage: dart tool/release_manifest.dart [options]

Options:
  --assets <dir>          Directory containing release assets (default: release-assets)
  --output <path>         Output manifest path (default: <assets>/release-manifest.json)
  --tag <tag>             Release tag (default: empty)
  --commit <sha>          Git commit SHA (default: GITHUB_SHA or git rev-parse HEAD)
  --repository <owner/repo> GitHub repository (default: GITHUB_REPOSITORY)
  --ci-run-id <id>        GitHub Actions run id (default: GITHUB_RUN_ID)
  --generated-at <iso>    Override generation time (UTC ISO-8601)
  --help                  Show this help
''';

_Options _parseArgs(List<String> args) {
  var assetsDir = 'release-assets';
  String? outputPath;
  String? tag;
  String? commit;
  String? repository;
  String? ciRunId;
  String? generatedAt;
  for (var index = 0; index < args.length; index++) {
    final arg = args[index];
    if (arg == '--help' || arg == '-h') {
      return _Options(
        assetsDir: assetsDir,
        outputPath: outputPath ?? 'release-assets/release-manifest.json',
        help: true,
      );
    }
    if (!const <String>{
      '--assets',
      '--output',
      '--tag',
      '--commit',
      '--repository',
      '--ci-run-id',
      '--generated-at',
    }.contains(arg)) {
      throw FormatException('Unknown argument: $arg');
    }
    if (index + 1 >= args.length) {
      throw FormatException('Missing value for $arg');
    }
    final value = args[++index];
    switch (arg) {
      case '--assets':
        assetsDir = value;
        break;
      case '--output':
        outputPath = value;
        break;
      case '--tag':
        tag = value;
        break;
      case '--commit':
        commit = value;
        break;
      case '--repository':
        repository = value;
        break;
      case '--ci-run-id':
        ciRunId = value;
        break;
      case '--generated-at':
        generatedAt = value;
        break;
    }
  }
  return _Options(
    assetsDir: assetsDir,
    outputPath: outputPath ?? '$assetsDir/release-manifest.json',
    tag: tag,
    commit: commit,
    repository: repository,
    ciRunId: ciRunId,
    generatedAt: generatedAt,
  );
}

String _resolveCommit() {
  final envCommit = Platform.environment['GITHUB_SHA']?.trim();
  if (envCommit != null && envCommit.isNotEmpty) {
    return envCommit;
  }
  final result = Process.runSync('git', const <String>['rev-parse', 'HEAD']);
  if (result.exitCode == 0) {
    final value = result.stdout.toString().trim();
    if (value.isNotEmpty) {
      return value;
    }
  }
  return '';
}

Map<String, Object?> buildReleaseManifest({
  required Directory assetsDirectory,
  required String pubspecText,
  required String toolchainJson,
  required File lockFile,
  required File testReportFile,
  String tag = '',
  String commit = '',
  String ref = '',
  String repository = '',
  String ciRunId = '',
  String generatedAt = '',
}) {
  final version = _parseVersion(pubspecText);
  final toolchain = jsonDecode(toolchainJson);
  if (toolchain is! Map<String, dynamic>) {
    throw const FormatException('toolchain_versions.json must be an object.');
  }
  final files = assetsDirectory.listSync().whereType<File>().where((file) {
    final name = _baseName(file);
    return name != 'release-manifest.json' &&
        name != 'SHA256SUMS.txt' &&
        !name.startsWith('SHA256SUMS-');
  }).toList()..sort((a, b) => _baseName(a).compareTo(_baseName(b)));
  final assets = <Map<String, Object?>>[];
  for (final file in files) {
    final name = _baseName(file);
    final identity = _classifyAsset(name);
    assets.add(<String, Object?>{
      'file': name,
      'platform': identity.$1,
      'architecture': identity.$2,
      'bytes': file.lengthSync(),
      'sha256': _sha256File(file),
    });
  }
  final runUrl = repository.isNotEmpty && ciRunId.isNotEmpty
      ? 'https://github.com/$repository/actions/runs/$ciRunId'
      : '';
  return <String, Object?>{
    'schemaVersion': 1,
    'project': 'countdown-days',
    'appName': '倒数日',
    'version': <String, Object?>{
      'full': version.$1,
      'name': version.$2,
      'build': version.$3,
    },
    'tag': tag,
    'commit': commit,
    'ref': ref,
    'repository': repository,
    'generatedAt': generatedAt,
    'generatedAtMeaning': 'Release packaging time (UTC), not the individual platform build timestamp',
    'toolchain': toolchain,
    'dependencies': <String, Object?>{
      'lockfile': 'pubspec.lock',
      'sha256': _sha256File(lockFile),
    },
    'tests': <String, Object?>{
      'status': 'passed-in-ci-before-publish',
      'evidence': 'docs/TEST_REPORT.md',
      'sha256': _sha256File(testReportFile),
    },
    'ci': <String, Object?>{
      'runId': ciRunId,
      'runUrl': runUrl,
      'workflow': 'Release',
      'headCommit': Platform.environment['GITHUB_SHA'] ?? '',
    },
    'assets': assets,
  };
}

(String, String, int) _parseVersion(String pubspec) {
  final raw = RegExp(
    r'^version:\s*([^\s#]+)',
    multiLine: true,
  ).firstMatch(pubspec)?.group(1);
  if (raw == null) {
    throw const FormatException('pubspec.yaml is missing a version field.');
  }
  final match = RegExp(
    r'^([0-9]+\.[0-9]+\.[0-9]+(?:-[0-9A-Za-z.-]+)?)\+([1-9][0-9]*)$',
  ).firstMatch(raw);
  if (match == null) {
    throw FormatException('Invalid pubspec version: $raw');
  }
  return (raw, match.group(1)!, int.parse(match.group(2)!));
}

(String, String) _classifyAsset(String name) {
  if (name.contains('-android.apk')) {
    return ('android', 'universal');
  }
  if (name.contains('-windows-x64')) {
    return ('windows', 'x64');
  }
  if (name.contains('-linux-x64.')) {
    return ('linux', 'x64');
  }
  if (name.contains('-macos-x64.')) {
    return ('macos', 'x64');
  }
  if (name.contains('-ios-simulator')) {
    return ('ios', 'simulator');
  }
  return ('unknown', 'unknown');
}

String _baseName(File file) => file.uri.pathSegments.last;

String _sha256File(File file) {
  final result = Process.runSync('sha256sum', <String>[file.path]);
  if (result.exitCode == 0) {
    final match = RegExp(r'^([0-9a-f]{64})\b')
        .firstMatch(result.stdout.toString().trim());
    if (match != null) {
      return match.group(1)!;
    }
  }
  final shasum = Process.runSync('shasum', <String>['-a', '256', file.path]);
  if (shasum.exitCode == 0) {
    final match = RegExp(r'^([0-9a-f]{64})\b')
        .firstMatch(shasum.stdout.toString().trim());
    if (match != null) {
      return match.group(1)!;
    }
  }
  throw StateError('Unable to compute SHA-256 for ${file.path}');
}
