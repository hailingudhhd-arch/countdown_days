import 'dart:convert';
import 'dart:io';

const coverageGroups = <CoverageGroup>[
  CoverageGroup(
    id: 'core_business',
    label: '核心业务（领域模型 + 控制器）',
    minimumPercent: 90,
    prefixes: <String>[
      'lib/features/countdowns/domain/',
      'lib/features/countdowns/application/',
      'lib/features/pet/domain/',
      'lib/features/pet/application/',
    ],
  ),
  CoverageGroup(
    id: 'storage',
    label: '存储与文件读写',
    minimumPercent: 83,
    prefixes: <String>[
      'lib/features/countdowns/data/',
      'lib/features/pet/data/',
    ],
  ),
  CoverageGroup(
    id: 'import_export',
    label: 'JSON 导入导出链路',
    minimumPercent: 84,
    files: <String>{
      'lib/features/countdowns/application/countdown_controller.dart',
      'lib/features/countdowns/data/countdown_exchange.dart',
      'lib/features/countdowns/data/countdown_repository.dart',
      'lib/features/countdowns/data/countdown_store_codec.dart',
      'lib/features/countdowns/presentation/countdown_data_transfer_dialogs.dart',
    },
  ),
];

const _overallMinimumPercent = 82;

class CoverageGroup {
  const CoverageGroup({
    required this.id,
    required this.label,
    required this.minimumPercent,
    this.prefixes = const <String>[],
    this.files = const <String>{},
  });

  final String id;
  final String label;
  final double minimumPercent;
  final List<String> prefixes;
  final Set<String> files;

  bool matches(String path) {
    if (files.contains(path)) {
      return true;
    }
    return prefixes.any(path.startsWith);
  }
}

class FileCoverage {
  const FileCoverage({
    required this.path,
    required this.coveredLines,
    required this.totalLines,
  });

  final String path;
  final int coveredLines;
  final int totalLines;

  double get percent => totalLines == 0 ? 0 : coveredLines * 100 / totalLines;
}

class CoverageSummary {
  const CoverageSummary({required this.coveredLines, required this.totalLines});

  final int coveredLines;
  final int totalLines;

  double get percent => totalLines == 0 ? 0 : coveredLines * 100 / totalLines;
}

class GroupSummary {
  const GroupSummary({
    required this.group,
    required this.coveredLines,
    required this.totalLines,
  });

  final CoverageGroup group;
  final int coveredLines;
  final int totalLines;

  double get percent => totalLines == 0 ? 0 : coveredLines * 100 / totalLines;

  bool get passed => totalLines > 0 && percent >= group.minimumPercent;
}

void main(List<String> args) {
  try {
    final options = _parseArgs(args);
    if (options.help) {
      stdout.writeln(_usage);
      return;
    }

    final input = File(options.inputPath);
    if (!input.existsSync()) {
      throw FormatException('Coverage input not found: ${options.inputPath}');
    }
    final files = parseLcov(input.readAsStringSync());
    if (files.isEmpty) {
      throw FormatException(
        'No lib/ coverage records found in ${options.inputPath}.',
      );
    }

    final sortedFiles = files.values.toList()
      ..sort((left, right) => left.path.compareTo(right.path));
    final overall = CoverageSummary(
      coveredLines: sortedFiles.fold<int>(
        0,
        (sum, file) => sum + file.coveredLines,
      ),
      totalLines: sortedFiles.fold<int>(
        0,
        (sum, file) => sum + file.totalLines,
      ),
    );
    final groups = <GroupSummary>[
      for (final group in coverageGroups) _summarizeGroup(group, sortedFiles),
    ];

    final markdown = buildMarkdownReport(
      files: sortedFiles,
      overall: overall,
      groups: groups,
    );
    final markdownFile = File(options.markdownPath);
    markdownFile.parent.createSync(recursive: true);
    markdownFile.writeAsStringSync(markdown);

    if (options.jsonPath != null) {
      final jsonFile = File(options.jsonPath!);
      jsonFile.parent.createSync(recursive: true);
      jsonFile.writeAsStringSync(
        const JsonEncoder.withIndent('  ').convert(
          _buildJsonReport(
            files: sortedFiles,
            overall: overall,
            groups: groups,
          ),
        ),
      );
      jsonFile.writeAsStringSync('\n', mode: FileMode.append);
    }

    stdout.writeln(markdown);

    final failed = <String>[
      if (!overall.passed) 'overall (${overall.percent.toStringAsFixed(2)}%)',
      for (final group in groups)
        if (!group.passed)
          '${group.group.id} (${group.percent.toStringAsFixed(2)}%)',
    ];
    if (options.enforce && failed.isNotEmpty) {
      stderr.writeln(
        'Coverage threshold failed: ${failed.join(', ')}. '
        'See ${options.markdownPath} for details.',
      );
      exitCode = 1;
    }
  } on Object catch (error) {
    stderr.writeln('Coverage report failed: $error');
    exitCode = 1;
  }
}

class _Options {
  const _Options({
    required this.inputPath,
    required this.markdownPath,
    required this.jsonPath,
    required this.enforce,
    required this.help,
  });

  final String inputPath;
  final String markdownPath;
  final String? jsonPath;
  final bool enforce;
  final bool help;
}

const _usage = '''
Usage: dart tool/coverage_report.dart [options]

Options:
  --input <path>      LCOV input path (default: coverage/lcov.info)
  --markdown <path>   Markdown report path (default: coverage/coverage-summary.md)
  --json <path>       Optional JSON report path
  --enforce           Exit non-zero when a module threshold is missed
  --help              Show this help
''';

_Options _parseArgs(List<String> args) {
  var inputPath = 'coverage/lcov.info';
  var markdownPath = 'coverage/coverage-summary.md';
  String? jsonPath;
  var enforce = false;
  var help = false;

  for (var index = 0; index < args.length; index++) {
    final arg = args[index];
    if (arg == '--help' || arg == '-h') {
      help = true;
      continue;
    }
    if (arg == '--enforce') {
      enforce = true;
      continue;
    }
    if (arg == '--input' || arg == '--markdown' || arg == '--json') {
      if (index + 1 >= args.length) {
        throw FormatException('Missing value for $arg');
      }
      final value = args[++index];
      switch (arg) {
        case '--input':
          inputPath = value;
        case '--markdown':
          markdownPath = value;
        case '--json':
          jsonPath = value;
      }
      continue;
    }
    throw FormatException('Unknown argument: $arg');
  }

  return _Options(
    inputPath: inputPath,
    markdownPath: markdownPath,
    jsonPath: jsonPath,
    enforce: enforce,
    help: help,
  );
}

Map<String, FileCoverage> parseLcov(String contents) {
  final records = <String, FileCoverage>{};
  String? sourcePath;
  int? explicitTotal;
  int? explicitCovered;
  var discoveredTotal = 0;
  var discoveredCovered = 0;

  void finishRecord() {
    if (sourcePath == null) {
      return;
    }
    final normalized = _normalizeLibPath(sourcePath!);
    if (normalized != null) {
      final total = explicitTotal ?? discoveredTotal;
      final covered = explicitCovered ?? discoveredCovered;
      records[normalized] = FileCoverage(
        path: normalized,
        coveredLines: covered,
        totalLines: total,
      );
    }
    sourcePath = null;
    explicitTotal = null;
    explicitCovered = null;
    discoveredTotal = 0;
    discoveredCovered = 0;
  }

  for (final rawLine in const LineSplitter().convert(contents)) {
    final line = rawLine.trim();
    if (line.startsWith('SF:')) {
      finishRecord();
      sourcePath = line.substring(3).trim();
      continue;
    }
    if (line.startsWith('DA:')) {
      final parts = line.substring(3).split(',');
      if (parts.length >= 2) {
        discoveredTotal += 1;
        final hits = int.tryParse(parts[1]) ?? 0;
        if (hits > 0) {
          discoveredCovered += 1;
        }
      }
      continue;
    }
    if (line.startsWith('LF:')) {
      explicitTotal = int.tryParse(line.substring(3).trim());
      continue;
    }
    if (line.startsWith('LH:')) {
      explicitCovered = int.tryParse(line.substring(3).trim());
      continue;
    }
    if (line == 'end_of_record') {
      finishRecord();
    }
  }
  finishRecord();
  return records;
}

String? _normalizeLibPath(String rawPath) {
  final normalized = rawPath.replaceAll('\\', '/');
  if (normalized == 'lib' || normalized.startsWith('lib/')) {
    return normalized;
  }
  final markerIndex = normalized.lastIndexOf('/lib/');
  if (markerIndex >= 0) {
    return normalized.substring(markerIndex + 1);
  }
  return null;
}

GroupSummary _summarizeGroup(CoverageGroup group, List<FileCoverage> files) {
  final matched = files.where((file) => group.matches(file.path));
  return GroupSummary(
    group: group,
    coveredLines: matched.fold<int>(0, (sum, file) => sum + file.coveredLines),
    totalLines: matched.fold<int>(0, (sum, file) => sum + file.totalLines),
  );
}

extension on CoverageSummary {
  bool get passed => totalLines > 0 && percent >= _overallMinimumPercent;
}

String buildMarkdownReport({
  required List<FileCoverage> files,
  required CoverageSummary overall,
  required List<GroupSummary> groups,
}) {
  final buffer = StringBuffer()
    ..writeln('# 测试覆盖率报告')
    ..writeln()
    ..writeln('统计来源：`coverage/lcov.info`（Flutter 行覆盖率）。')
    ..writeln()
    ..writeln('## 模块覆盖率')
    ..writeln()
    ..writeln('| 分组 | 已覆盖 / 总行数 | 行覆盖率 | 最低要求 | 结果 |')
    ..writeln('| --- | ---: | ---: | ---: | --- |');
  for (final group in groups) {
    buffer.writeln(
      '| ${group.group.label} | ${group.coveredLines} / ${group.totalLines} | '
      '${group.percent.toStringAsFixed(2)}% | '
      '${group.group.minimumPercent.toStringAsFixed(0)}% | '
      '${group.passed ? '通过' : '未达标'} |',
    );
  }
  buffer
    ..writeln(
      '| 全部 `lib/` 代码 | ${overall.coveredLines} / ${overall.totalLines} | '
      '${overall.percent.toStringAsFixed(2)}% | '
      '${_overallMinimumPercent.toStringAsFixed(0)}% | '
      '${overall.passed ? '通过' : '未达标'} |',
    )
    ..writeln();

  final allPassed = overall.passed && groups.every((group) => group.passed);
  buffer
    ..writeln(
      allPassed ? '**结论：全部覆盖率门槛通过。**' : '**结论：存在未达到覆盖率门槛的模块，请补充测试后再提交。**',
    )
    ..writeln()
    ..writeln('## 覆盖率最低的文件')
    ..writeln();

  final lowest = files.toList()
    ..sort((left, right) {
      final byPercent = left.percent.compareTo(right.percent);
      return byPercent != 0 ? byPercent : left.path.compareTo(right.path);
    });
  buffer
    ..writeln('| 文件 | 已覆盖 / 总行数 | 行覆盖率 |')
    ..writeln('| --- | ---: | ---: |');
  for (final file in lowest.take(10)) {
    buffer.writeln(
      '| `${file.path}` | ${file.coveredLines} / ${file.totalLines} | '
      '${file.percent.toStringAsFixed(2)}% |',
    );
  }
  buffer
    ..writeln()
    ..writeln('<details>')
    ..writeln('<summary>全部文件覆盖率</summary>')
    ..writeln()
    ..writeln('| 文件 | 已覆盖 / 总行数 | 行覆盖率 |')
    ..writeln('| --- | ---: | ---: |');
  for (final file in files) {
    buffer.writeln(
      '| `${file.path}` | ${file.coveredLines} / ${file.totalLines} | '
      '${file.percent.toStringAsFixed(2)}% |',
    );
  }
  buffer
    ..writeln()
    ..writeln('</details>');
  return buffer.toString();
}

Map<String, Object?> _buildJsonReport({
  required List<FileCoverage> files,
  required CoverageSummary overall,
  required List<GroupSummary> groups,
}) {
  return <String, Object?>{
    'generatedAt': DateTime.now().toUtc().toIso8601String(),
    'overall': <String, Object?>{
      'coveredLines': overall.coveredLines,
      'totalLines': overall.totalLines,
      'percent': double.parse(overall.percent.toStringAsFixed(2)),
      'minimumPercent': _overallMinimumPercent,
      'passed': overall.passed,
    },
    'groups': <Map<String, Object?>>[
      for (final group in groups)
        <String, Object?>{
          'id': group.group.id,
          'label': group.group.label,
          'coveredLines': group.coveredLines,
          'totalLines': group.totalLines,
          'percent': double.parse(group.percent.toStringAsFixed(2)),
          'minimumPercent': group.group.minimumPercent,
          'passed': group.passed,
        },
    ],
    'files': <Map<String, Object?>>[
      for (final file in files)
        <String, Object?>{
          'path': file.path,
          'coveredLines': file.coveredLines,
          'totalLines': file.totalLines,
          'percent': double.parse(file.percent.toStringAsFixed(2)),
        },
    ],
  };
}
