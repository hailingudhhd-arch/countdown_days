import 'dart:async';
import 'dart:convert';

import 'package:countdown_days/app/performance_diagnostics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Debug/Profile-only engineering diagnostics page.
///
/// The route is only exposed when [PerformanceDiagnosticsCenter.isEnabled] is
/// true (debug build + compile-time flag/override). It never starts timers or
/// samples anything when diagnostics are disabled.
class PerformanceDiagnosticsPage extends StatefulWidget {
  const PerformanceDiagnosticsPage({
    this.refreshInterval = const Duration(seconds: 2),
    super.key,
  });

  final Duration refreshInterval;

  @override
  State<PerformanceDiagnosticsPage> createState() =>
      _PerformanceDiagnosticsPageState();
}

class _PerformanceDiagnosticsPageState
    extends State<PerformanceDiagnosticsPage> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    final center = PerformanceDiagnosticsCenter.instance;
    if (center.isEnabled) {
      _refreshTimer = Timer.periodic(widget.refreshInterval, (_) {
        if (mounted) {
          setState(() {});
        }
      });
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _copyJson() async {
    final center = PerformanceDiagnosticsCenter.instance;
    if (!center.isEnabled) {
      return;
    }
    await Clipboard.setData(ClipboardData(text: center.exportJson()));
    if (!mounted) {
      return;
    }
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已复制诊断 JSON 报告')));
  }

  @override
  Widget build(BuildContext context) {
    final center = PerformanceDiagnosticsCenter.instance;
    final enabled = center.isEnabled;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('工程诊断中心'),
        actions: [
          if (enabled)
            IconButton(
              key: const ValueKey('diagnostics-refresh'),
              tooltip: '刷新',
              onPressed: () {
                center.sampleMemoryNow();
                setState(() {});
              },
              icon: const Icon(Icons.refresh_rounded),
            ),
          if (enabled)
            IconButton(
              key: const ValueKey('diagnostics-copy-json'),
              tooltip: '复制 JSON 报告',
              onPressed: _copyJson,
              icon: const Icon(Icons.copy_all_rounded),
            ),
        ],
      ),
      body: !enabled
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  '工程诊断中心仅在 Debug 构建且启用 COUNTDOWN_DIAGNOSTICS 时可用；Release 构建不采样。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
              ),
            )
          : _DiagnosticsBody(data: center.snapshot()),
    );
  }
}

class _DiagnosticsBody extends StatelessWidget {
  const _DiagnosticsBody({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final frames = _map(data['frames']);
    final total = _map(frames['total']);
    final build = _map(frames['build']);
    final raster = _map(frames['raster']);
    final memory = _map(data['memory']);
    final breakdown = _map(memory['breakdown']);
    final rebuilds = _map(data['widgetRebuilds']);
    final imageCache = _map(data['imageCache']);
    final audio = _map(data['audio']);
    final capability = _map(data['deviceCapability']);
    final layout = _map(data['layoutDecision']);
    final sync = _map(data['sync']);
    final startupMedia = _map(data['startupMedia']);
    final operations = _map(data['operations']);
    final byWidget = _map(rebuilds['byWidget']);

    String ms(Object? micros) {
      final value = micros is num ? micros / 1000 : 0.0;
      return '${value.toStringAsFixed(2)} ms';
    }

    String mb(Object? bytes) {
      final value = bytes is num ? bytes / (1024 * 1024) : 0.0;
      return '${value.toStringAsFixed(2)} MB';
    }

    String bytesOrUnavailable(Object? bytes) =>
        bytes is num ? mb(bytes) : '未采集（需真机或 VM Service）';

    final capabilityLines = capability['available'] == false
        ? <String>['${capability['reason'] ?? '暂无设备能力快照'}']
        : <String>[
            'revision ${capability['revision']} · ${capability['screenForm']} · ${capability['orientation']}',
            '窗口 ${_sizeText(capability['windowSize'])} · 可用 ${_sizeText(capability['availableSize'])}',
            '折叠 ${capability['posture']} · 面板 ${capability['panelMode']} · ${capability['panelCount']} 块',
            '系统键盘可见：${capability['keyboardVisible'] == true ? '是' : '否'}',
            '输入：${_enabledInputs(capability['inputs'])}',
            '系统特性：${_enabledFeatures(capability)}',
            '冲突来源：${_conflictCount(capability['decisions'])} 项决策被覆盖',
          ];

    final layoutLines = layout['available'] == false
        ? <String>['${layout['reason'] ?? '等待首页布局决策'}']
        : <String>[
            '${layout['paneMode']} · ${layout['goldenSlug']} · ${layout['reason']}',
            '详情栏：${layout['showDetailPane'] == true ? '开' : '关'} · 时间线：${layout['showTimelinePane'] == true ? '开' : '关'}',
            '详情宽 ${_number(layout['detailPaneWidth'])} · 时间线宽 ${_number(layout['timelinePaneWidth'])} · 折痕间距 ${_number(layout['paneGap'])}',
            '导航栏：${layout['usesNavigationRail'] == true ? 'rail' : 'bottom/none'} · 可用内容高 ${_number(layout['availableContentHeight'])}',
          ];

    final operationLines = operations.isEmpty
        ? <String>['暂无操作耗时记录']
        : operations.entries
              .map((entry) {
                final summary = _map(entry.value);
                return '${entry.key}: ${ms(summary['p50Us'])} / ${ms(summary['p95Us'])} / ${ms(summary['maxUs'])}（P50/P95/max，${summary['count']} 次）';
              })
              .toList(growable: false);

    return SingleChildScrollView(
      key: const ValueKey('diagnostics-scroll'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Section(
            title: '设备能力快照与布局决策',
            subtitle: '所有页面共享同一 revision 快照；键盘、旋转、折叠与窗口变化只经仲裁层进入。',
            lines: <String>[
              ...capabilityLines,
              '布局：${layoutLines.join(' ｜ ')}',
            ],
          ),
          _Section(
            title: '帧耗时',
            lines: <String>[
              '样本 ${frames['recorded']} / 容量 ${frames['capacity']}',
              '总耗时 P50 ${ms(total['p50Us'])} · P95 ${ms(total['p95Us'])} · P99 ${ms(total['p99Us'])} · max ${ms(total['maxUs'])}',
              'build P95 ${ms(build['p95Us'])} · raster P95 ${ms(raster['p95Us'])}',
            ],
          ),
          _Section(
            title: '内存（RSS 与分项）',
            lines: <String>[
              '采样 ${memory['count']} 次 · 首 ${mb(memory['firstBytes'])} → 末 ${mb(memory['lastBytes'])} · 差值 ${mb(memory['deltaBytes'])}',
              'RSS ${bytesOrUnavailable(breakdown['rssBytes'])}',
              'PSS ${bytesOrUnavailable(breakdown['pssBytes'])}',
              'Dart Heap ${bytesOrUnavailable(breakdown['dartHeapBytes'])}',
              'Native Heap ${bytesOrUnavailable(breakdown['nativeHeapBytes'])}',
              '${breakdown['note'] ?? ''}',
            ],
          ),
          _Section(
            title: 'Widget 重建与缓存',
            lines: <String>[
              '重建总数 ${rebuilds['total']} · 组件 ${byWidget.length} 个',
              ...byWidget.entries.map(
                (entry) => '${entry.key}: ${entry.value}',
              ),
              '图片缓存：${imageCache['currentSize']} 张 / ${mb(imageCache['currentSizeBytes'])}，上限 ${mb(imageCache['maximumSizeBytes'])}，live ${imageCache['liveImageCount']}，pending ${imageCache['pendingImageCount']}',
              '音频：${audio['available'] == false ? '不可用' : '播放器 ${audio['playerCreated']} · 播放 ${audio['playRequest']} · 停止 ${audio['stopRequest']} · 监听 ${audio['listener']} · 当前源 ${audio['currentSource'] ?? '无'}'}',
            ],
          ),
          _Section(
            title: '数据操作与同步队列',
            lines: <String>[
              ...operationLines,
              '同步：${sync['available'] == false ? (sync['reason'] ?? '未启用') : 'revision ${sync['revision']} · 操作日志 ${sync['opLogCount']} · 请求 ${sync['requestCount']} · 冲突 ${sync['conflictCount']} · base ${sync['lastRequestedBaseRevision']}'}',
              '首次运行媒体检查：${startupMedia['checked'] == true ? (startupMedia['silentFallbackActive'] == true ? '无内置音频，已进入静音可用路径' : '可用内置音频 ${startupMedia['availableBundledCount']} 个') : (startupMedia['note'] ?? '尚未检查')}',
            ],
          ),
          const SizedBox(height: 8),
          ExpansionTile(
            key: const ValueKey('diagnostics-raw-json'),
            title: const Text('原始 JSON 报告'),
            childrenPadding: const EdgeInsets.all(12),
            children: [
              SelectableText(
                const JsonEncoder.withIndent('  ').convert(data),
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _number(Object? value) {
    final number = value is num ? value : 0;
    return number.toStringAsFixed(1);
  }

  static String _sizeText(Object? raw) {
    final map = _map(raw);
    return '${_number(map['width'])} × ${_number(map['height'])}';
  }

  static String _enabledInputs(Object? raw) {
    final map = _map(raw);
    final labels = <String>[];
    if (map['touch'] == true) labels.add('触控');
    if (map['mouse'] == true) labels.add('鼠标');
    if (map['stylus'] == true) labels.add('触控笔');
    if (map['keyboard'] == true) labels.add('键盘');
    if (map['rotary'] == true) labels.add('表冠');
    if (map['hover'] == true) labels.add('悬停');
    return labels.isEmpty ? '未知' : labels.join(' / ');
  }

  static String _enabledFeatures(Map<String, dynamic> capability) {
    // Decision rows capture the resolved window/system facts; keep this
    // compact and truthful without re-deriving any capability in the page.
    final window = _map(capability['window']);
    final labels = <String>[];
    if (window['multiWindow'] == true) labels.add('多窗口');
    if (window['splitScreen'] == true) labels.add('分屏');
    if (capability['externalDisplayActive'] == true) labels.add('外接显示');
    return labels.isEmpty ? '单窗口/常规' : labels.join(' / ');
  }

  static String _conflictCount(Object? raw) {
    if (raw is! List) return '0';
    var count = 0;
    for (final entry in raw) {
      final conflicts = _map(entry)['conflictSources'];
      if (conflicts is List) count += conflicts.length;
    }
    return '$count';
  }

  static Map<String, dynamic> _map(Object? raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is Map) {
      return raw.map((key, value) => MapEntry('$key', value));
    }
    return const <String, dynamic>{};
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, this.subtitle, required this.lines});

  final String title;
  final String? subtitle;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Text(
                subtitle!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            ...lines.map(
              (line) => Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line, style: theme.textTheme.bodySmall),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
