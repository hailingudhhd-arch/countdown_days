import 'dart:convert';
import 'dart:io';

import 'audit/change_impact.dart';

/// Result of one external verification command in a gate snapshot.
class GateCheckResult {
  const GateCheckResult({
    required this.name,
    required this.command,
    required this.exitCode,
    required this.passed,
    required this.durationMs,
    required this.summary,
    this.totalTests,
    this.passedTests,
    this.skippedTests,
    this.failedTests = const <String>[],
  });

  final String name;
  final String command;
  final int exitCode;
  final bool passed;
  final int durationMs;
  final String summary;
  final int? totalTests;
  final int? passedTests;
  final int? skippedTests;
  final List<String> failedTests;

  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'command': command,
    'exitCode': exitCode,
    'passed': passed,
    'durationMs': durationMs,
    'summary': summary,
    'totalTests': totalTests,
    'passedTests': passedTests,
    'skippedTests': skippedTests,
    'failedTests': failedTests,
  };

  factory GateCheckResult.fromJson(Map<String, Object?> json) {
    return GateCheckResult(
      name: json['name']! as String,
      command: json['command']! as String,
      exitCode: json['exitCode']! as int,
      passed: json['passed']! as bool,
      durationMs: json['durationMs'] as int? ?? 0,
      summary: json['summary'] as String? ?? '',
      totalTests: json['totalTests'] as int?,
      passedTests: json['passedTests'] as int?,
      skippedTests: json['skippedTests'] as int?,
      failedTests: (json['failedTests'] as List<Object?>? ?? const <Object?>[])
          .cast<String>(),
    );
  }
}

/// Baseline or post-change verification snapshot.
class GateSnapshot {
  const GateSnapshot({
    required this.label,
    required this.gitHead,
    required this.generatedAt,
    required this.checks,
  });

  final String label;
  final String gitHead;
  final String generatedAt;
  final List<GateCheckResult> checks;

  Map<String, Object?> toJson() => <String, Object?>{
    'schemaVersion': 1,
    'label': label,
    'gitHead': gitHead,
    'generatedAt': generatedAt,
    'checks': checks.map((check) => check.toJson()).toList(growable: false),
  };

  factory GateSnapshot.fromJson(Map<String, Object?> json) {
    final rawChecks = json['checks']! as List<Object?>;
    return GateSnapshot(
      label: json['label'] as String? ?? '',
      gitHead: json['gitHead'] as String? ?? '',
      generatedAt: json['generatedAt'] as String? ?? '',
      checks: rawChecks
          .map(
            (item) => GateCheckResult.fromJson(
              (item! as Map<Object?, Object?>).cast<String, Object?>(),
            ),
          )
          .toList(growable: false),
    );
  }

  GateCheckResult? checkNamed(String name) {
    for (final check in checks) {
      if (check.name == name) {
        return check;
      }
    }
    return null;
  }
}

class TestRunSummary {
  const TestRunSummary({
    required this.totalTests,
    required this.passedTests,
    required this.skippedTests,
    required this.failedTests,
  });

  final int totalTests;
  final int passedTests;
  final int skippedTests;
  final List<String> failedTests;
}

/// Parses `flutter test --machine` JSON event lines into stable test counts
/// and failure identifiers (`suitePath::testName`).
TestRunSummary parseFlutterTestMachineOutput(String output, {String? root}) {
  final suites = <int, String>{};
  final testIds = <int, String>{};
  final passed = <String>{};
  final skipped = <String>{};
  final failed = <String>{};
  var total = 0;
  for (final line in const LineSplitter().convert(output)) {
    if (!line.startsWith('{')) {
      continue;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(line);
    } on FormatException {
      continue;
    }
    if (decoded is! Map<Object?, Object?>) {
      continue;
    }
    final event = decoded.cast<String, Object?>();
    final type = event['type'];
    if (type == 'suite') {
      final id = event['suite'] is Map<Object?, Object?>
          ? (event['suite']! as Map<Object?, Object?>)['id'] as int?
          : event['suiteID'] as int?;
      final path = event['suite'] is Map<Object?, Object?>
          ? (event['suite']! as Map<Object?, Object?>)['path'] as String?
          : event['path'] as String?;
      if (id != null && path != null) {
        suites[id] = _relativeSuitePath(path, root);
      }
      continue;
    }
    if (type == 'testStart') {
      final test = event['test'];
      if (test is! Map<Object?, Object?>) {
        continue;
      }
      final id = test['id'] as int?;
      final suiteID = test['suiteID'] as int?;
      final name = test['name'] as String?;
      if (id != null) {
        testIds[id] =
            '${suites[suiteID] ?? suiteID ?? 'unknown'}::${name ?? ''}';
      }
      continue;
    }
    if (type == 'testDone') {
      final id = event['testID'] as int?;
      if (id == null) {
        continue;
      }
      if (event['hidden'] == true) {
        continue;
      }
      final key = testIds[id] ?? 'unknown::$id';
      total += 1;
      if (event['skipped'] == true) {
        skipped.add(key);
      } else if (event['result'] == 'success') {
        passed.add(key);
      } else {
        failed.add(key);
      }
    }
  }
  return TestRunSummary(
    totalTests: total,
    passedTests: passed.length,
    skippedTests: skipped.length,
    failedTests: failed.toList()..sort(),
  );
}

String _relativeSuitePath(String path, String? root) {
  var normalized = path.replaceAll('\\', '/');
  if (root != null) {
    var normalizedRoot = root.replaceAll('\\', '/');
    while (normalizedRoot.endsWith('/')) {
      normalizedRoot = normalizedRoot.substring(0, normalizedRoot.length - 1);
    }
    if (normalized.startsWith('$normalizedRoot/')) {
      normalized = normalized.substring(normalizedRoot.length + 1);
    }
  }
  return normalized;
}

class GateComparison {
  const GateComparison({
    required this.newFailures,
    required this.historicalFailures,
    required this.resolvedFailures,
  });

  final List<String> newFailures;
  final List<String> historicalFailures;
  final List<String> resolvedFailures;

  bool get passed => newFailures.isEmpty;
}

/// Compares a post-change snapshot with a recorded baseline.
GateComparison compareSnapshots(GateSnapshot baseline, GateSnapshot current) {
  final newFailures = <String>[];
  final historical = <String>[];
  final resolved = <String>[];
  final baselineChecks = <String, GateCheckResult>{
    for (final check in baseline.checks) check.name: check,
  };
  final currentChecks = <String, GateCheckResult>{
    for (final check in current.checks) check.name: check,
  };

  for (final check in current.checks) {
    final base = baselineChecks[check.name];
    if (check.name == 'tests') {
      _compareTestChecks(
        base: base,
        current: check,
        newFailures: newFailures,
        historical: historical,
        resolved: resolved,
      );
      continue;
    }
    if (base == null) {
      if (!check.passed) {
        newFailures.add('[新增检查失败] ${check.name}（exit ${check.exitCode}）');
      }
      continue;
    }
    if (!base.passed && check.passed) {
      resolved.add('${check.name}: 基线失败 -> 当前通过');
    } else if (base.passed && !check.passed) {
      newFailures.add(
        '[检查退化] ${check.name}: 基线通过 -> 当前失败（exit ${check.exitCode}）',
      );
    } else if (!base.passed && !check.passed) {
      historical.add('${check.name}: 基线已失败，当前仍失败（exit ${check.exitCode}）');
    }
  }
  for (final check in baseline.checks) {
    if (!currentChecks.containsKey(check.name)) {
      newFailures.add('[检查缺失] 基线包含 ${check.name}，当前快照未执行');
    }
  }

  return GateComparison(
    newFailures: newFailures,
    historicalFailures: historical,
    resolvedFailures: resolved,
  );
}

void _compareTestChecks({
  required GateCheckResult? base,
  required GateCheckResult current,
  required List<String> newFailures,
  required List<String> historical,
  required List<String> resolved,
}) {
  final baseFailed = base?.failedTests.toSet() ?? <String>{};
  final currentFailed = current.failedTests.toSet();
  final newFailed = currentFailed.difference(baseFailed).toList()..sort();
  final historicalFailed = currentFailed.intersection(baseFailed).toList()
    ..sort();
  final resolvedFailed = baseFailed.difference(currentFailed).toList()..sort();

  for (final test in newFailed) {
    newFailures.add('[新增失败测试] $test');
  }
  for (final test in historicalFailed) {
    historical.add('[历史失败测试仍存在] $test');
  }
  for (final test in resolvedFailed) {
    resolved.add('[历史失败测试已恢复] $test');
  }

  if (base == null) {
    if (!current.passed) {
      newFailures.add('[新增测试失败] tests（exit ${current.exitCode}）');
    }
    return;
  }
  if (current.exitCode != 0 && currentFailed.isEmpty) {
    final baselineAlsoCrashed =
        !base.passed && base.exitCode != 0 && base.failedTests.isEmpty;
    if (baselineAlsoCrashed) {
      historical.add('[历史测试执行失败仍存在] tests（exit ${current.exitCode}）');
    } else {
      newFailures.add('[新增测试执行失败] tests（exit ${current.exitCode}，无逐项结果）');
    }
  }
  if (base.passed && !current.passed && currentFailed.isNotEmpty) {
    // Individual new failures are already listed above; keep a check-level
    // marker only when something else failed without a named test.
  }
  if (!base.passed && current.exitCode == 0 && currentFailed.isEmpty) {
    resolved.add('tests: 基线失败 -> 当前通过');
  }
  if (base.totalTests != null &&
      current.totalTests != null &&
      current.totalTests! < base.totalTests!) {
    newFailures.add(
      '[测试数量下降] 基线 ${base.totalTests} -> 当前 ${current.totalTests}（禁止删除测试）',
    );
  }
  if (base.skippedTests != null &&
      current.skippedTests != null &&
      current.skippedTests! > base.skippedTests!) {
    newFailures.add(
      '[跳过测试增加] 基线 ${base.skippedTests} -> 当前 ${current.skippedTests}（禁止新增跳过）',
    );
  }
}

typedef GateCommandRunner = Future<ProcessResult> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
});

Future<GateSnapshot> runGateSnapshot({
  required String root,
  String label = 'baseline',
  bool coverage = false,
  GateCommandRunner? runner,
}) async {
  final execute = runner ?? _runProcess;
  final checks = <GateCheckResult>[];

  checks.add(
    await _runNamedCheck(
      name: 'format',
      command: 'dart format --output=none --set-exit-if-changed lib test tool',
      executable: 'dart',
      arguments: const <String>[
        'format',
        '--output=none',
        '--set-exit-if-changed',
        'lib',
        'test',
        'tool',
      ],
      root: root,
      runner: execute,
    ),
  );
  checks.add(
    await _runNamedCheck(
      name: 'analyze',
      command: 'flutter analyze --no-pub --fatal-infos --fatal-warnings',
      executable: 'flutter',
      arguments: const <String>[
        'analyze',
        '--no-pub',
        '--fatal-infos',
        '--fatal-warnings',
      ],
      root: root,
      runner: execute,
    ),
  );

  final testArguments = <String>[
    'test',
    '--no-pub',
    '--machine',
    '--timeout',
    '5m',
    if (coverage) ...<String>[
      '--coverage',
      '--coverage-path=coverage/lcov.info',
    ],
  ];
  checks.add(
    await _runNamedCheck(
      name: 'tests',
      command: 'flutter ${testArguments.join(' ')}',
      executable: 'flutter',
      arguments: testArguments,
      root: root,
      runner: execute,
      parseFlutterTests: true,
    ),
  );

  checks.add(
    await _runNamedCheck(
      name: 'contracts',
      command: 'python3 shared_contracts/scripts/verify_contracts.py',
      executable: 'python3',
      arguments: const <String>['shared_contracts/scripts/verify_contracts.py'],
      root: root,
      runner: execute,
    ),
  );
  checks.add(
    await _runNamedCheck(
      name: 'compat_vectors',
      command: 'python3 shared_contracts/scripts/verify_compat_vectors.py',
      executable: 'python3',
      arguments: const <String>[
        'shared_contracts/scripts/verify_compat_vectors.py',
      ],
      root: root,
      runner: execute,
    ),
  );
  checks.add(
    await _runNamedCheck(
      name: 'architecture',
      command:
          'dart tool/audit/architecture_audit.dart '
          '--output .dart_tool/regression_gate/architecture-dependencies.md',
      executable: 'dart',
      arguments: const <String>[
        'tool/audit/architecture_audit.dart',
        '--output',
        '.dart_tool/regression_gate/architecture-dependencies.md',
      ],
      root: root,
      runner: execute,
    ),
  );
  if (coverage) {
    checks.add(
      await _runNamedCheck(
        name: 'coverage',
        command: 'dart tool/coverage_report.dart --enforce',
        executable: 'dart',
        arguments: const <String>['tool/coverage_report.dart', '--enforce'],
        root: root,
        runner: execute,
      ),
    );
  }

  return GateSnapshot(
    label: label,
    gitHead: _gitHead(root),
    generatedAt: DateTime.now().toUtc().toIso8601String(),
    checks: checks,
  );
}

Future<ProcessResult> _runProcess(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
}) {
  return Process.run(
    executable,
    arguments,
    workingDirectory: workingDirectory,
    stdoutEncoding: utf8,
    stderrEncoding: utf8,
  );
}

Future<GateCheckResult> _runNamedCheck({
  required String name,
  required String command,
  required String executable,
  required List<String> arguments,
  required String root,
  required GateCommandRunner runner,
  bool parseFlutterTests = false,
}) async {
  final stopwatch = Stopwatch()..start();
  try {
    final result = await runner(executable, arguments, workingDirectory: root);
    stopwatch.stop();
    final stdoutText = result.stdout.toString();
    final stderrText = result.stderr.toString();
    if (parseFlutterTests) {
      final summary = parseFlutterTestMachineOutput(stdoutText, root: root);
      final passed = result.exitCode == 0 && summary.failedTests.isEmpty;
      return GateCheckResult(
        name: name,
        command: command,
        exitCode: result.exitCode,
        passed: passed,
        durationMs: stopwatch.elapsedMilliseconds,
        summary: _tail(stderrText.trim().isEmpty ? stdoutText : stderrText),
        totalTests: summary.totalTests,
        passedTests: summary.passedTests,
        skippedTests: summary.skippedTests,
        failedTests: summary.failedTests,
      );
    }
    return GateCheckResult(
      name: name,
      command: command,
      exitCode: result.exitCode,
      passed: result.exitCode == 0,
      durationMs: stopwatch.elapsedMilliseconds,
      summary: _tail('$stdoutText\n$stderrText'),
    );
  } on Object catch (error) {
    stopwatch.stop();
    return GateCheckResult(
      name: name,
      command: command,
      exitCode: -1,
      passed: false,
      durationMs: stopwatch.elapsedMilliseconds,
      summary: '执行失败：$error',
    );
  }
}

String _tail(String text, {int maxCharacters = 2000}) {
  final trimmed = text.trim();
  if (trimmed.length <= maxCharacters) {
    return trimmed;
  }
  return trimmed.substring(trimmed.length - maxCharacters);
}

String _gitHead(String root) {
  try {
    final result = Process.runSync('git', const <String>[
      'rev-parse',
      'HEAD',
    ], workingDirectory: root);
    if (result.exitCode == 0) {
      return result.stdout.toString().trim();
    }
  } on ProcessException {
    // Outside a git checkout, keep an explicit unknown marker.
  }
  return 'unknown';
}

Future<void> _writeSnapshot(GateSnapshot snapshot, String path) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  await file.writeAsString(
    '${const JsonEncoder.withIndent('  ').convert(snapshot.toJson())}\n',
    flush: true,
  );
}

Future<GateSnapshot> _readSnapshot(String path) async {
  final decoded = jsonDecode(await File(path).readAsString());
  if (decoded is! Map<Object?, Object?>) {
    throw const FormatException('基线文件格式无效：顶层必须是对象');
  }
  final map = decoded.cast<String, Object?>();
  if (map['schemaVersion'] != 1) {
    throw FormatException('不支持的基线文件版本：${map['schemaVersion']}');
  }
  return GateSnapshot.fromJson(map);
}

void _printComparison(GateComparison comparison) {
  stdout.writeln('Regression gate: ${comparison.passed ? 'PASS' : 'FAIL'}');
  stdout.writeln('新增失败（newFailures）: ${comparison.newFailures.length}');
  for (final item in comparison.newFailures) {
    stdout.writeln('  - $item');
  }
  stdout.writeln(
    '历史失败（historicalFailures）: '
    '${comparison.historicalFailures.length}',
  );
  for (final item in comparison.historicalFailures) {
    stdout.writeln('  - $item');
  }
  stdout.writeln(
    '已恢复（resolvedFailures）: ${comparison.resolvedFailures.length}',
  );
  for (final item in comparison.resolvedFailures) {
    stdout.writeln('  - $item');
  }
}

Future<void> main(List<String> arguments) async {
  if (arguments.isEmpty ||
      arguments.first == '--help' ||
      arguments.first == '-h') {
    stdout.writeln(
      'Usage:\n'
      '  dart tool/regression_gate.dart baseline [--label <name>] '
      '[--output <json>] [--coverage]\n'
      '  dart tool/regression_gate.dart verify --baseline <json> '
      '[--base <ref>] [--report <json>] [--coverage]',
    );
    return;
  }
  final command = arguments.first;
  final options = <String, String>{};
  final flags = <String>{};
  for (var index = 1; index < arguments.length; index += 1) {
    final argument = arguments[index];
    if (!argument.startsWith('--')) {
      stderr.writeln('Unexpected argument: $argument');
      exitCode = 64;
      return;
    }
    if (argument == '--coverage') {
      flags.add(argument);
      continue;
    }
    if (index + 1 >= arguments.length) {
      stderr.writeln('Missing value for $argument');
      exitCode = 64;
      return;
    }
    options[argument] = arguments[++index];
  }
  final root = Directory.current.path;
  if (command == 'baseline') {
    final label = options['--label'] ?? 'baseline';
    final output =
        options['--output'] ?? '.dart_tool/regression_gate/baseline.json';
    final snapshot = await runGateSnapshot(
      root: root,
      label: label,
      coverage: flags.contains('--coverage'),
    );
    await _writeSnapshot(snapshot, output);
    stdout.writeln(
      'Baseline recorded: $output '
      '(commit=${snapshot.gitHead}, checks=${snapshot.checks.length})',
    );
    for (final check in snapshot.checks) {
      stdout.writeln(
        '  - ${check.name}: ${check.passed ? 'PASS' : 'FAIL'} '
        '(exit ${check.exitCode}, ${check.durationMs}ms)',
      );
      if (check.name == 'tests' && check.totalTests != null) {
        stdout.writeln(
          '    tests: total=${check.totalTests}, passed=${check.passedTests}, '
          'skipped=${check.skippedTests}, failed=${check.failedTests.length}',
        );
      }
    }
    return;
  }
  if (command == 'verify') {
    final baselinePath = options['--baseline'];
    if (baselinePath == null) {
      stderr.writeln('verify 需要 --baseline <json>');
      exitCode = 64;
      return;
    }
    final baseline = await _readSnapshot(baselinePath);
    final baseRef = options['--base'] ?? 'origin/main';
    final List<String> changedFiles;
    try {
      changedFiles = changedFilesFromGit(root, base: baseRef);
    } on Object catch (error) {
      stderr.writeln('无法建立修改影响范围（base=$baseRef）：$error');
      exitCode = 2;
      return;
    }
    final impact = computeChangeImpact(
      root: root,
      changedFiles: changedFiles,
      base: baseRef,
    );
    stdout.writeln(impact.toMarkdown());
    final runCoverage =
        flags.contains('--coverage') || baseline.checkNamed('coverage') != null;
    final current = await runGateSnapshot(
      root: root,
      label: 'verify',
      coverage: runCoverage,
    );
    final comparison = compareSnapshots(baseline, current);
    _printComparison(comparison);
    final reportPath =
        options['--report'] ?? '.dart_tool/regression_gate/verify-report.json';
    final report = File(reportPath);
    await report.parent.create(recursive: true);
    await report.writeAsString(
      '${const JsonEncoder.withIndent('  ').convert(<String, Object?>{
        'baseline': baselinePath,
        'baselineGitHead': baseline.gitHead,
        'currentGitHead': current.gitHead,
        'impact': impact.toJson(),
        'comparison': <String, Object?>{'passed': comparison.passed, 'newFailures': comparison.newFailures, 'historicalFailures': comparison.historicalFailures, 'resolvedFailures': comparison.resolvedFailures},
        'current': current.toJson(),
      })}\n',
      flush: true,
    );
    stdout.writeln('Report: $reportPath');
    if (!comparison.passed) {
      exitCode = 1;
    }
    return;
  }
  stderr.writeln('Unknown command: $command');
  exitCode = 64;
}
