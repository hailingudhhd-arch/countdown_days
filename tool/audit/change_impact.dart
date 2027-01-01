import 'dart:convert';
import 'dart:io';

/// Result of analyzing the blast radius of a set of changed files.
class ChangeImpact {
  const ChangeImpact({
    required this.base,
    required this.changedFiles,
    required this.directDependencies,
    required this.affectedLibFiles,
    required this.affectedTests,
    required this.affectedPlatforms,
    required this.requiredChecks,
  });

  final String base;
  final List<String> changedFiles;
  final List<String> directDependencies;
  final List<String> affectedLibFiles;
  final List<String> affectedTests;
  final List<String> affectedPlatforms;
  final List<String> requiredChecks;

  Map<String, Object?> toJson() => <String, Object?>{
    'base': base,
    'changedFiles': changedFiles,
    'directDependencies': directDependencies,
    'affectedLibFiles': affectedLibFiles,
    'affectedTests': affectedTests,
    'affectedPlatforms': affectedPlatforms,
    'requiredChecks': requiredChecks,
  };

  String toMarkdown() {
    final buffer = StringBuffer()
      ..writeln('# 修改影响分析')
      ..writeln()
      ..writeln('- 基线：`${base.isEmpty ? '工作区（未指定 base）' : base}`')
      ..writeln('- 变更文件：${changedFiles.length}')
      ..writeln('- 受影响 production 文件（含传递依赖方）：${affectedLibFiles.length}')
      ..writeln('- 受影响测试文件：${affectedTests.length}')
      ..writeln()
      ..writeln('## 变更文件')
      ..writeln();
    _writeList(buffer, changedFiles);
    buffer
      ..writeln()
      ..writeln('## 当前模块直接调用的内部模块')
      ..writeln();
    _writeList(buffer, directDependencies);
    buffer
      ..writeln()
      ..writeln('## 受影响 production 文件（本文件 + 传递依赖方）')
      ..writeln();
    _writeList(buffer, affectedLibFiles);
    buffer
      ..writeln()
      ..writeln('## 需要执行的关联测试')
      ..writeln();
    _writeList(buffer, affectedTests);
    buffer
      ..writeln()
      ..writeln('## 跨平台影响')
      ..writeln();
    _writeList(buffer, affectedPlatforms);
    buffer
      ..writeln()
      ..writeln('## 建议验证命令')
      ..writeln();
    for (final command in requiredChecks) {
      buffer.writeln('- `$command`');
    }
    return buffer.toString();
  }
}

void _writeList(StringBuffer buffer, List<String> values) {
  if (values.isEmpty) {
    buffer.writeln('- （无）');
    return;
  }
  for (final value in values) {
    buffer.writeln('- `$value`');
  }
}

final RegExp _directivePattern = RegExp(
  r'''(?:^|\n)\s*(?:import|export|part)\s+['"]([^'"]+)['"]''',
);
final RegExp _partOfPattern = RegExp(
  r'''(?:^|\n)\s*part\s+of\s+['"]([^'"]+)['"]''',
);

/// Computes impact using the Dart import graph of the repository at [root].
ChangeImpact computeChangeImpact({
  required String root,
  required List<String> changedFiles,
  String base = '',
}) {
  final normalizedChanged =
      changedFiles
          .map(_normalizePath)
          .where((path) => path.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  final graph = _DartImportGraph.load(root);
  final changedExisting = normalizedChanged.where(graph.nodes.contains).toSet();

  // Reverse dependency closure: changed node + every module importing it
  // directly or transitively (also includes tests importing affected code).
  final affectedNodes = <String>{...changedExisting};
  final queue = <String>[...changedExisting];
  while (queue.isNotEmpty) {
    final current = queue.removeLast();
    for (final importer in graph.reverseEdges[current] ?? const <String>{}) {
      if (affectedNodes.add(importer)) {
        queue.add(importer);
      }
    }
  }

  final directDependencies = <String>{};
  for (final changed in changedExisting) {
    for (final target in graph.edges[changed] ?? const <String>{}) {
      if (target != changed) {
        directDependencies.add(target);
      }
    }
  }

  final affectedLibFiles =
      affectedNodes.where((path) => path.startsWith('lib/')).toList()..sort();
  final affectedTests =
      affectedNodes.where((path) => path.startsWith('test/')).toSet()
        ..addAll(normalizedChanged.where((path) => path.startsWith('test/')));
  final sortedTests = affectedTests.toList()..sort();
  final affectedPlatforms = _platformsFor(normalizedChanged);
  final requiredChecks = _requiredChecks(
    changedFiles: normalizedChanged,
    affectedTests: sortedTests,
  );

  return ChangeImpact(
    base: base,
    changedFiles: normalizedChanged,
    directDependencies: directDependencies.toList()..sort(),
    affectedLibFiles: affectedLibFiles,
    affectedTests: sortedTests,
    affectedPlatforms: affectedPlatforms,
    requiredChecks: requiredChecks,
  );
}

List<String> changedFilesFromGit(String root, {String base = 'HEAD'}) {
  final diff = Process.runSync('git', <String>[
    'diff',
    '--name-only',
    base,
  ], workingDirectory: root);
  if (diff.exitCode != 0) {
    throw StateError(
      '无法读取 git diff（base=$base）：${diff.stderr.toString().trim()}',
    );
  }
  final untracked = Process.runSync('git', <String>[
    'ls-files',
    '--others',
    '--exclude-standard',
  ], workingDirectory: root);
  if (untracked.exitCode != 0) {
    throw StateError(
      '无法读取 git untracked 文件：${untracked.stderr.toString().trim()}',
    );
  }
  final lines =
      <String>{
            ...LineSplitter.split(diff.stdout.toString()),
            ...LineSplitter.split(untracked.stdout.toString()),
          }
          .map((line) => line.trim())
          .where((line) => line.isNotEmpty)
          .toSet()
          .toList()
        ..sort();
  return lines;
}

List<String> _platformsFor(List<String> changedFiles) {
  final platforms = <String>{};
  for (final path in changedFiles) {
    if (path.startsWith('lib/')) {
      platforms.add('Flutter 五平台共享 Dart 逻辑（Android/iOS/macOS/Windows/Linux）');
    }
    if (path.startsWith('lib/sync/') || path.startsWith('wear_app/')) {
      platforms.add('Wear OS 同步/手表端');
    }
    if (path.startsWith('shared_contracts/')) {
      platforms.add('Dart/HarmonyOS/Wear OS 共享契约');
    }
    if (path.startsWith('android/') ||
        path.startsWith('lib/platform/android')) {
      platforms.add('Android');
    }
    if (path.startsWith('ios/') || path.startsWith('lib/platform/ios')) {
      platforms.add('iOS');
    }
    if (path.startsWith('macos/') || path.startsWith('lib/platform/macos')) {
      platforms.add('macOS');
    }
    if (path.startsWith('windows/') ||
        path.startsWith('lib/platform/windows')) {
      platforms.add('Windows');
    }
    if (path.startsWith('linux/') || path.startsWith('lib/platform/linux')) {
      platforms.add('Linux 桌面');
    }
    if (path.startsWith('harmony_app/') ||
        path.startsWith('lib/platform/harmony')) {
      platforms.add('HarmonyOS');
    }
    if (path.startsWith('test/')) {
      platforms.add('Dart/Flutter 测试层');
    }
    if (path.startsWith('tool/') ||
        path.startsWith('.github/') ||
        path.startsWith('shared_contracts/scripts/')) {
      platforms.add('工程工具链/CI');
    }
  }
  if (platforms.isEmpty) {
    platforms.add('文档或非代码文件（需人工确认是否影响构建/发布）');
  }
  return platforms.toList()..sort();
}

List<String> _requiredChecks({
  required List<String> changedFiles,
  required List<String> affectedTests,
}) {
  final checks = <String>[];
  final touchesDart = changedFiles.any(
    (path) =>
        path.startsWith('lib/') ||
        path.startsWith('test/') ||
        path.startsWith('tool/'),
  );
  if (touchesDart) {
    checks.add('dart format --output=none --set-exit-if-changed lib test tool');
    checks.add('flutter analyze --no-pub --fatal-infos --fatal-warnings');
  }
  if (affectedTests.isNotEmpty) {
    checks.add('flutter test --no-pub ${affectedTests.join(' ')}');
  }
  if (touchesDart) {
    checks.add(
      'flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m',
    );
    checks.add('dart tool/coverage_report.dart --enforce');
  }
  final touchesContracts = changedFiles.any(
    (path) =>
        path.startsWith('shared_contracts/') ||
        path.startsWith('lib/features/countdowns/data/') ||
        path.startsWith('lib/features/countdowns/domain/') ||
        path.startsWith('lib/sync/') ||
        path.startsWith('harmony_app/') ||
        path.startsWith('wear_app/'),
  );
  if (touchesContracts) {
    checks.add('python3 shared_contracts/scripts/verify_contracts.py');
    checks.add('python3 shared_contracts/scripts/verify_compat_vectors.py');
  }
  if (changedFiles.any(
    (path) =>
        path.startsWith('lib/') ||
        path.startsWith('tool/audit/') ||
        path.startsWith('test/tooling/'),
  )) {
    checks.add('dart tool/audit/architecture_audit.dart');
  }
  checks.add(
    'dart tool/regression_gate.dart verify --baseline .dart_tool/regression_gate/baseline.json --base origin/main',
  );
  return checks;
}

class _DartImportGraph {
  const _DartImportGraph({required this.edges, required this.reverseEdges});

  final Map<String, Set<String>> edges;
  final Map<String, Set<String>> reverseEdges;

  Set<String> get nodes => edges.keys.toSet();

  static _DartImportGraph load(String root) {
    final allDart = <String>{};
    for (final directory in const <String>['lib', 'test', 'tool']) {
      final dir = Directory('$root${Platform.pathSeparator}$directory');
      if (!dir.existsSync()) {
        continue;
      }
      for (final file in dir.listSync(recursive: true).whereType<File>()) {
        if (!file.path.endsWith('.dart')) {
          continue;
        }
        final relative = _normalizePath(
          file.path
              .substring(root.length)
              .replaceAll('\\', '/')
              .replaceFirst(RegExp(r'^/+'), ''),
        );
        allDart.add(relative);
      }
    }

    final edges = <String, Set<String>>{
      for (final path in allDart) path: <String>{},
    };
    final reverse = <String, Set<String>>{
      for (final path in allDart) path: <String>{},
    };
    for (final sourcePath in allDart) {
      final file = File('$root${Platform.pathSeparator}$sourcePath');
      final source = file.readAsStringSync();
      for (final match in _directivePattern.allMatches(source)) {
        final target = _resolveUri(
          sourcePath: sourcePath,
          uri: match.group(1)!,
          allDart: allDart,
        );
        if (target == null || target == sourcePath) {
          continue;
        }
        edges[sourcePath]!.add(target);
        reverse[target]!.add(sourcePath);
      }
      for (final match in _partOfPattern.allMatches(source)) {
        final target = _resolveUri(
          sourcePath: sourcePath,
          uri: match.group(1)!,
          allDart: allDart,
        );
        if (target == null || target == sourcePath) {
          continue;
        }
        // A part file depends on its parent library; link both directions so
        // changing either file pulls in the other side of the pair.
        edges[sourcePath]!.add(target);
        reverse[target]!.add(sourcePath);
        edges[target]!.add(sourcePath);
        reverse[sourcePath]!.add(target);
      }
    }
    return _DartImportGraph(edges: edges, reverseEdges: reverse);
  }
}

String? _resolveUri({
  required String sourcePath,
  required String uri,
  required Set<String> allDart,
}) {
  if (uri.startsWith('dart:')) {
    return null;
  }
  if (uri.startsWith('package:')) {
    const prefix = 'package:countdown_days/';
    if (!uri.startsWith(prefix)) {
      return null;
    }
    final target = _normalizePath('lib/${uri.substring(prefix.length)}');
    return allDart.contains(target) ? target : null;
  }
  if (uri.startsWith('/')) {
    final target = _normalizePath(uri);
    return allDart.contains(target) ? target : null;
  }
  final slash = sourcePath.lastIndexOf('/');
  final directory = slash < 0 ? '' : sourcePath.substring(0, slash);
  final raw = directory.isEmpty ? uri : '$directory/$uri';
  final target = _normalizePath(raw);
  return allDart.contains(target) ? target : null;
}

String _normalizePath(String path) {
  final parts = <String>[];
  for (final segment in path.replaceAll('\\', '/').split('/')) {
    if (segment.isEmpty || segment == '.') {
      continue;
    }
    if (segment == '..') {
      if (parts.isNotEmpty) {
        parts.removeLast();
      }
      continue;
    }
    parts.add(segment);
  }
  return parts.join('/');
}

Future<void> main(List<String> arguments) async {
  var base = 'HEAD';
  String? filesArg;
  var asJson = false;
  String? output;
  for (var index = 0; index < arguments.length; index += 1) {
    final argument = arguments[index];
    if (argument == '--base' && index + 1 < arguments.length) {
      base = arguments[++index];
    } else if (argument == '--files' && index + 1 < arguments.length) {
      filesArg = arguments[++index];
    } else if (argument == '--json') {
      asJson = true;
    } else if (argument == '--output' && index + 1 < arguments.length) {
      output = arguments[++index];
    } else if (argument == '--help' || argument == '-h') {
      stdout.writeln(
        'Usage: dart tool/audit/change_impact.dart '
        '[--base <ref>] [--files a.dart,b.dart] [--json] [--output <path>]',
      );
      return;
    } else {
      stderr.writeln('Unknown option: $argument');
      exitCode = 64;
      return;
    }
  }
  final root = Directory.current.path;
  final changed = filesArg != null
      ? filesArg
            .split(',')
            .map((item) => item.trim())
            .where((item) => item.isNotEmpty)
            .toList()
      : changedFilesFromGit(root, base: base);
  final impact = computeChangeImpact(
    root: root,
    changedFiles: changed,
    base: filesArg != null ? '--files' : base,
  );
  final rendered = asJson
      ? const JsonEncoder.withIndent('  ').convert(impact.toJson())
      : impact.toMarkdown();
  if (output != null) {
    final file = File(output);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync('$rendered\n', flush: true);
  }
  stdout.writeln(rendered);
}
