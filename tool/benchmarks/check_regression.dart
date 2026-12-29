import 'dart:convert';
import 'dart:io';

/// Compares the current 50,000-event isolated benchmark output against the
/// committed previous-round baseline and fails on material regressions.
///
/// Usage:
///   dart tool/benchmarks/check_regression.dart
///   dart tool/benchmarks/check_regression.dart \
///     --current build/benchmarks \
///     --baseline tool/benchmarks/baselines/round5_baseline.json \
///     --output build/benchmarks/regression_gate.md
///
/// If a regression is intentional and understood, pass a non-empty
/// `--allow-regression-reason "..."`; the gate still records the regression
/// and reason in its output instead of silently passing.
Future<void> main(List<String> arguments) async {
  final options = _parseArguments(arguments);
  final currentDirectory = options['current'] ?? 'build/benchmarks';
  final baselinePath =
      options['baseline'] ?? 'tool/benchmarks/baselines/round5_baseline.json';
  final outputPath = options['output'];
  final allowReason = options['allow-regression-reason']?.trim();

  final baseline =
      jsonDecode(File(baselinePath).readAsStringSync()) as Map<String, dynamic>;
  final eventFile = _firstExisting(<File>[
    File('$currentDirectory/event_stress_benchmark.json'),
    File('$currentDirectory/event_scale_benchmark.json'),
  ]);
  final widgetFile = _firstExisting(<File>[
    File('$currentDirectory/widget_stress_benchmark.json'),
    File('$currentDirectory/widget_scale_benchmark.json'),
  ]);
  final eventRow = _rowFor(eventFile, 50000);
  final widgetRow = _rowFor(widgetFile, 50000);

  final checks = <_Check>[];
  void compare(
    String group,
    Map<String, dynamic> currentRow,
    Map<String, dynamic> baselineRow,
    List<_Metric> metrics,
  ) {
    for (final metric in metrics) {
      final current = (currentRow[metric.key] as num?)?.toDouble();
      if (current == null) {
        checks.add(
          _Check(
            group: group,
            metric: metric,
            baseline: null,
            current: null,
            allowed: null,
            status: _Status.missingCurrent,
          ),
        );
        continue;
      }
      final baseline = (baselineRow[metric.key] as num?)?.toDouble();
      if (baseline == null) {
        checks.add(
          _Check(
            group: group,
            metric: metric,
            baseline: null,
            current: current,
            allowed: null,
            status: _Status.newMetric,
          ),
        );
        continue;
      }
      final allowed = metric.allowed(baseline);
      checks.add(
        _Check(
          group: group,
          metric: metric,
          baseline: baseline,
          current: current,
          allowed: allowed,
          status: current > allowed ? _Status.regressed : _Status.passed,
        ),
      );
    }
  }

  compare(
    'event50000',
    eventRow,
    (baseline['event50000'] as Map<String, dynamic>),
    _eventMetrics,
  );
  compare(
    'widget50000',
    widgetRow,
    (baseline['widget50000'] as Map<String, dynamic>),
    _widgetMetrics,
  );

  final regressions = checks
      .where((check) => check.status == _Status.regressed)
      .toList(growable: false);
  final pending = checks
      .where(
        (check) =>
            check.status == _Status.newMetric ||
            check.status == _Status.missingCurrent,
      )
      .toList(growable: false);
  final waived = regressions.isNotEmpty && (allowReason?.isNotEmpty ?? false);
  final failed = regressions.isNotEmpty && !waived;

  final lines = StringBuffer()
    ..writeln('# Countdown Days 50000 条事件性能回归门槛')
    ..writeln()
    ..writeln('- 基线：`$baselinePath`（${baseline['baselineName']}）')
    ..writeln('- 当前数据目录：`$currentDirectory`')
    ..writeln(
      '- 结论：${failed
          ? '未通过（存在明显退化）'
          : waived
          ? '通过（已记录并豁免退化原因）'
          : regressions.isEmpty
          ? '通过'
          : '未通过'}',
    )
    ..writeln();
  if (waived) {
    lines.writeln('- 已说明的退化原因：$allowReason');
    lines.writeln();
  }
  lines
    ..writeln('| 组 | 指标 | 基线 | 当前 | 允许上限 | 结果 |')
    ..writeln('| --- | --- | ---: | ---: | ---: | --- |');
  for (final check in checks) {
    lines.writeln(
      '| ${check.group} | ${check.metric.label} | '
      '${_fmt(check.baseline)} | ${_fmt(check.current)} | '
      '${_fmt(check.allowed)} | ${check.status.label} |',
    );
  }
  if (pending.isNotEmpty) {
    lines
      ..writeln()
      ..writeln('> 已记录但基线中没有的新指标（不计入本轮失败）：')
      ..writeln(
        '> ${pending.map((check) => '${check.group}.${check.metric.key}').join(', ')}',
      );
  }
  final report = lines.toString();
  stdout.write(report);
  if (outputPath != null && outputPath.isNotEmpty) {
    final file = File(outputPath);
    file.parent.createSync(recursive: true);
    file.writeAsStringSync(report, flush: true);
  }
  if (failed) {
    stderr.writeln('性能回归门槛失败：${regressions.length} 项超过允许上限。');
    exitCode = 1;
  }
}

File _firstExisting(List<File> candidates) {
  for (final file in candidates) {
    if (file.existsSync()) {
      return file;
    }
  }
  throw StateError(
    'Missing benchmark output. Run COUNTDOWN_INCLUDE_STRESS=1 '
    'dart tool/benchmarks/run_isolated_benchmarks.dart first. '
    'Checked: ${candidates.map((file) => file.path).join(', ')}',
  );
}

Map<String, dynamic> _rowFor(File file, int eventCount) {
  final payload = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
  final rows = (payload['rows'] as List<dynamic>)
      .cast<Map<dynamic, dynamic>>()
      .map((row) => row.cast<String, dynamic>())
      .where((row) => row['eventCount'] == eventCount)
      .toList(growable: false);
  if (rows.length != 1) {
    throw StateError(
      '${file.path} expected one row for $eventCount events, found ${rows.length}',
    );
  }
  return rows.single;
}

Map<String, String> _parseArguments(List<String> arguments) {
  final result = <String, String>{};
  for (var index = 0; index < arguments.length; index += 1) {
    final argument = arguments[index];
    if (!argument.startsWith('--')) {
      throw ArgumentError('Unexpected argument: $argument');
    }
    final key = argument.substring(2);
    if (index + 1 >= arguments.length) {
      throw ArgumentError('Missing value for --$key');
    }
    result[key] = arguments[index + 1];
    index += 1;
  }
  return result;
}

String _fmt(double? value) {
  if (value == null) {
    return '—';
  }
  return value == value.roundToDouble()
      ? value.toStringAsFixed(0)
      : value.toStringAsFixed(3);
}

enum _Status {
  passed('通过'),
  regressed('退化'),
  newMetric('新增记录'),
  missingCurrent('缺少当前值');

  const _Status(this.label);

  final String label;
}

class _Check {
  const _Check({
    required this.group,
    required this.metric,
    required this.baseline,
    required this.current,
    required this.allowed,
    required this.status,
  });

  final String group;
  final _Metric metric;
  final double? baseline;
  final double? current;
  final double? allowed;
  final _Status status;
}

class _Metric {
  const _Metric(
    this.key,
    this.label, {
    this.relativeTolerance = 0.30,
    this.absoluteTolerance = 30,
  });

  final String key;
  final String label;
  final double relativeTolerance;
  final double absoluteTolerance;

  double allowed(double baseline) => double.parse(
    (baseline * (1 + relativeTolerance) + absoluteTolerance).toStringAsFixed(3),
  );
}

const List<_Metric> _eventMetrics = <_Metric>[
  _Metric('encodeMs', 'JSON 编码 P50 (ms)'),
  _Metric('encodeP50Ms', 'JSON 编码 P50 字段 (ms)'),
  _Metric('encodeP95Ms', 'JSON 编码 P95 (ms)'),
  _Metric('decodeMs', 'JSON 解码 P50 (ms)'),
  _Metric('decodeP50Ms', 'JSON 解码 P50 字段 (ms)'),
  _Metric('decodeP95Ms', 'JSON 解码 P95 (ms)'),
  _Metric('repositorySaveMs', '保存耗时 P50 (ms)'),
  _Metric('repositorySaveP50Ms', '保存耗时 P50 字段 (ms)'),
  _Metric('repositorySaveP95Ms', '保存耗时 P95 (ms)'),
  _Metric('repositoryLoadMs', '加载耗时 P50 (ms)'),
  _Metric('repositoryLoadP50Ms', '加载耗时 P50 字段 (ms)'),
  _Metric('repositoryLoadP95Ms', '加载耗时 P95 (ms)'),
  _Metric('controllerInitializeMs', '控制器初始化 P50 (ms)'),
  _Metric('controllerInitializeP95Ms', '控制器初始化 P95 (ms)'),
  _Metric('sortColdMs', '冷排序 P50 (ms)'),
  _Metric('sortColdP95Ms', '冷排序 P95 (ms)'),
  _Metric('sortWarmMs', '热排序 P50 (ms)'),
  _Metric('sortWarmP95Ms', '热排序 P95 (ms)'),
  _Metric(
    'rssAfterLoadMb',
    '加载后 RSS (MB)',
    relativeTolerance: 0.20,
    absoluteTolerance: 25,
  ),
  _Metric(
    'rssPeakMb',
    '峰值 RSS (MB)',
    relativeTolerance: 0.20,
    absoluteTolerance: 25,
  ),
];

const List<_Metric> _widgetMetrics = <_Metric>[
  _Metric(
    'coldHomeFirstFrameMs',
    '冷启动首页首帧 (ms)',
    relativeTolerance: 0.30,
    absoluteTolerance: 50,
  ),
  _Metric(
    'hotHomeFirstFrameMs',
    '热态首页首帧 (ms)',
    relativeTolerance: 0.30,
    absoluteTolerance: 50,
  ),
  _Metric('listDragMs', '列表拖动 (ms)'),
  _Metric('fastScrollMs', '快速滚动 (ms)'),
  _Metric('scrollFrameP50Ms', '滚动帧 P50 (ms)'),
  _Metric('scrollFrameP95Ms', '滚动帧 P95 (ms)'),
  _Metric('calendarToggleMs', '切换到日历 (ms)'),
  _Metric('monthSwitchMs', '连续切月总耗时 (ms)'),
  _Metric('monthSwitchP50Ms', '切月 P50 (ms)'),
  _Metric('monthSwitchP95Ms', '切月 P95 (ms)'),
  _Metric('backToListMs', '切回列表 (ms)'),
  _Metric('sortSwitchMs', '切换排序 (ms)'),
  _Metric('searchMs', '搜索 (ms)'),
  _Metric(
    'searchRebuildCount',
    '搜索重建 Element 数',
    relativeTolerance: 0.50,
    absoluteTolerance: 100,
  ),
  _Metric('tickRefreshMs', '计时刷新 (ms)'),
  _Metric('editorOpenCloseMs', '编辑页开合 (ms)'),
  _Metric(
    'rssAfterColdHomeMb',
    '冷启动首页 RSS (MB)',
    relativeTolerance: 0.20,
    absoluteTolerance: 25,
  ),
  _Metric(
    'rssAfterHotHomeMb',
    '热态首页 RSS (MB)',
    relativeTolerance: 0.20,
    absoluteTolerance: 25,
  ),
];
