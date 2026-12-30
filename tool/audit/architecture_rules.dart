import 'dart:io';

/// Result of the cross-module architecture audit.
class ArchitectureAudit {
  const ArchitectureAudit({
    required this.fileCount,
    required this.importCount,
    required this.layerEdges,
    required this.cycles,
    required this.knownCycles,
    required this.violations,
    required this.deviceDecisionCallSites,
    required this.presentationPlatformChecks,
  });

  final int fileCount;
  final int importCount;
  final Map<String, Map<String, int>> layerEdges;
  final List<List<String>> cycles;
  final Set<String> knownCycles;
  final List<String> violations;
  final List<String> deviceDecisionCallSites;
  final List<String> presentationPlatformChecks;

  List<List<String>> get newCycles => cycles
      .where((cycle) => !knownCycles.contains(_cycleKey(cycle)))
      .toList(growable: false);

  bool get passed => violations.isEmpty && newCycles.isEmpty;

  String toMarkdown() {
    final buffer = StringBuffer()
      ..writeln('# Countdown Days 模块依赖审计（自动生成）')
      ..writeln()
      ..writeln('- 扫描 Dart 文件：$fileCount')
      ..writeln('- 内部 import：$importCount')
      ..writeln('- 分层违规：${violations.length}')
      ..writeln(
        '- 文件级循环依赖：${cycles.length}（已知/白名单 ${cycles.length - newCycles.length}，新增 ${newCycles.length}）',
      )
      ..writeln('- 布局决策入口：${deviceDecisionCallSites.length} 处')
      ..writeln(
        '- 界面层平台分支：${presentationPlatformChecks.length} 处（仅审计清单，不用于设备形态判断）',
      )
      ..writeln()
      ..writeln('## 分层依赖')
      ..writeln()
      ..writeln('| 来源层 | 目标层 | import 数 |')
      ..writeln('| --- | --- | ---: |');
    final keys = layerEdges.keys.toList()..sort();
    for (final from in keys) {
      final targets = layerEdges[from]!;
      final targetNames = targets.keys.toList()..sort();
      for (final to in targetNames) {
        buffer.writeln('| `$from` | `$to` | ${targets[to]} |');
      }
    }
    buffer
      ..writeln()
      ..writeln('## 分层规则')
      ..writeln()
      ..writeln('- `domain` 只能依赖同层文件，不依赖数据、应用、界面或平台代码。')
      ..writeln('- `data` 只能依赖数据层/领域层（含跨功能领域模型，供完整备份聚合使用）与 `platform` 文件适配。')
      ..writeln(
        '- `application` 只能依赖领域、数据、同层与共享基础设施（`lib/app` 下的诊断/设置等），不得依赖界面。',
      )
      ..writeln('- `presentation` 可依赖应用/数据/领域/共享基础设施，界面之间允许同层组合。')
      ..writeln('- `platform` 只依赖同层与领域模型，不依赖界面或应用。')
      ..writeln('- `sync` 只依赖同步协议与事件应用层。')
      ..writeln(
        '- `app` 是应用壳/共享基础设施与装配根，可装配 features；features 不得反向依赖 `app.dart` 装配入口。',
      );
    if (violations.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('## 违规')
        ..writeln();
      for (final item in violations) {
        buffer.writeln('- $item');
      }
    }
    if (cycles.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('## 循环依赖')
        ..writeln();
      for (final cycle in cycles) {
        final isKnown = knownCycles.contains(_cycleKey(cycle));
        buffer.writeln(
          '- `${cycle.join(' ↔ ')}` — ${isKnown ? '已知（见治理文档）' : '新增违规'}',
        );
      }
    }
    if (deviceDecisionCallSites.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('## 设备形态/布局决策入口清单')
        ..writeln();
      for (final item in deviceDecisionCallSites) {
        buffer.writeln('- `$item`');
      }
    }
    buffer
      ..writeln()
      ..writeln('## 界面层平台分支审计清单')
      ..writeln();
    for (final item in presentationPlatformChecks) {
      buffer.writeln('- `$item`');
    }
    return buffer.toString();
  }
}

String _cycleKey(List<String> cycle) {
  final sorted = List<String>.of(cycle)..sort();
  return sorted.join('|');
}

String layerOf(String path) {
  if (path == 'main.dart' || path.startsWith('main_')) {
    return 'main';
  }
  final parts = path.split('/');
  if (parts.length >= 3 && parts[0] == 'features') {
    final layer = parts[2];
    if (layer == 'domain' ||
        layer == 'data' ||
        layer == 'application' ||
        layer == 'presentation') {
      return 'features/$layer';
    }
  }
  return parts.first;
}

bool _allowed(String fromPath, String toPath) {
  final from = layerOf(fromPath);
  final to = layerOf(toPath);
  if (from == 'main') {
    return true;
  }
  if (from == 'features/domain') {
    return to == 'features/domain';
  }
  if (from == 'features/data') {
    return to == 'features/data' || to == 'features/domain' || to == 'platform';
  }
  if (from == 'features/application') {
    return to == 'features/domain' ||
        to == 'features/data' ||
        to == 'features/application' ||
        to == 'app';
  }
  if (from == 'features/presentation') {
    return to == 'features/domain' ||
        to == 'features/data' ||
        to == 'features/application' ||
        to == 'features/presentation' ||
        to == 'app' ||
        to == 'platform';
  }
  if (from == 'platform') {
    return to == 'platform' || to == 'features/domain';
  }
  if (from == 'sync') {
    return to == 'sync' ||
        to == 'features/domain' ||
        to == 'features/application';
  }
  if (from == 'app') {
    // app.dart is the composition root; other app/* files are shared
    // infrastructure consumed by every feature. Keep the dependency direction
    // one-way at layer level: features/* may import app/*, but app.dart is the
    // only app entry allowed to import presentation/application/data.
    if (to == 'app' || to == 'platform') {
      return true;
    }
    if (fromPath == 'app/app.dart') {
      return to.startsWith('features/') || to == 'sync';
    }
    if (fromPath == 'app/glass_settings.dart' ||
        fromPath == 'app/app_background_store.dart') {
      return to == 'features/data';
    }
    return false;
  }
  // Unknown top-level files are allowed only within their own bucket.
  return from == to;
}

final RegExp _importPattern = RegExp(
  r"(?:import|export)\s+'package:countdown_days/([^']+)'",
);
final RegExp _layoutDecisionPattern = RegExp(
  r'AdaptiveDisplayEngine\.(?:resolve|resolveFromSnapshot)\(',
);
final RegExp _presentationPlatformPattern = RegExp(
  r'Platform\.is[A-Z]|defaultTargetPlatform|TargetPlatform\.',
);

ArchitectureAudit runArchitectureAudit({String root = '.'}) {
  final lib = Directory('$root/lib');
  final files = lib
      .listSync(recursive: true)
      .whereType<File>()
      .where((file) => file.path.endsWith('.dart'))
      .toList(growable: false);
  final filesByPath = <String, File>{};
  for (final file in files) {
    final relative = file.path
        .substring(lib.path.length + 1)
        .replaceAll(Platform.pathSeparator, '/');
    filesByPath[relative] = file;
  }
  final graph = <String, List<String>>{
    for (final path in filesByPath.keys) path: <String>[],
  };
  final edges = <String, Map<String, int>>{};
  final violations = <String>[];
  var importCount = 0;
  for (final entry in filesByPath.entries) {
    final source = entry.value.readAsStringSync();
    for (final match in _importPattern.allMatches(source)) {
      final target = match.group(1)!;
      if (!graph.containsKey(target) || target == entry.key) {
        continue;
      }
      graph[entry.key]!.add(target);
      importCount += 1;
      final fromLayer = layerOf(entry.key);
      final toLayer = layerOf(target);
      edges.putIfAbsent(fromLayer, () => <String, int>{});
      edges[fromLayer]![toLayer] = (edges[fromLayer]![toLayer] ?? 0) + 1;
      if (!_allowed(entry.key, target)) {
        violations.add('${entry.key} ($fromLayer) -> $target ($toLayer)');
      }
    }
  }
  for (final targets in graph.values) {
    targets.sort();
  }
  final cycles = _stronglyConnectedCycles(graph);
  cycles.sort((a, b) => _cycleKey(a).compareTo(_cycleKey(b)));
  final deviceCallSites = <String>[];
  final platformChecks = <String>[];
  for (final entry in filesByPath.entries) {
    final lines = entry.value.readAsStringSync().split('\n');
    for (var index = 0; index < lines.length; index += 1) {
      final line = lines[index];
      if (_layoutDecisionPattern.hasMatch(line)) {
        deviceCallSites.add('${entry.key}:${index + 1}: ${line.trim()}');
      }
      if (entry.key.startsWith('features/') &&
          entry.key.contains('/presentation/') &&
          _presentationPlatformPattern.hasMatch(line)) {
        platformChecks.add('${entry.key}:${index + 1}: ${line.trim()}');
      }
    }
  }
  return ArchitectureAudit(
    fileCount: filesByPath.length,
    importCount: importCount,
    layerEdges: edges,
    cycles: cycles,
    knownCycles: const <String>{
      // Flutter's conditional/IO audio backend exposes its player interface
      // and factory in one file while the backend imports the session types.
      'features/countdowns/presentation/countdown_audio_backend_io.dart|'
          'features/countdowns/presentation/countdown_audio_player.dart',
      // Existing Glass scope/runtime pair shares the scope type; audited as a
      // known pair to be split only if the glass subsystem is reworked.
      'app/liquid_glass.dart|app/liquid_glass_sampled.dart',
    },
    violations: violations..sort(),
    deviceDecisionCallSites: deviceCallSites..sort(),
    presentationPlatformChecks: platformChecks..sort(),
  );
}

List<List<String>> _stronglyConnectedCycles(Map<String, List<String>> graph) {
  var nextIndex = 0;
  final index = <String, int>{};
  final low = <String, int>{};
  final stack = <String>[];
  final onStack = <String>{};
  final result = <List<String>>[];

  void visit(String node) {
    index[node] = nextIndex;
    low[node] = nextIndex;
    nextIndex += 1;
    stack.add(node);
    onStack.add(node);
    for (final target in graph[node] ?? const <String>[]) {
      if (!index.containsKey(target)) {
        visit(target);
        final targetLow = low[target]!;
        if (targetLow < low[node]!) {
          low[node] = targetLow;
        }
      } else if (onStack.contains(target)) {
        final targetIndex = index[target]!;
        if (targetIndex < low[node]!) {
          low[node] = targetIndex;
        }
      }
    }
    if (low[node] == index[node]) {
      final component = <String>[];
      while (stack.isNotEmpty) {
        final item = stack.removeLast();
        onStack.remove(item);
        component.add(item);
        if (item == node) {
          break;
        }
      }
      if (component.length > 1) {
        component.sort();
        result.add(component);
      }
    }
  }

  final nodes = graph.keys.toList()..sort();
  for (final node in nodes) {
    if (!index.containsKey(node)) {
      visit(node);
    }
  }
  return result;
}
