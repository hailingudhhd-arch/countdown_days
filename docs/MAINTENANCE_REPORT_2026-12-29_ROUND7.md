# Countdown Days 第七轮维护报告（2026-12-29：手机 / 平板双形态响应式 UI 改造）

本轮以 `ff4e62c`（第六轮文档提交，前序代码 `cdccf35`）为基线，按照“手机和平板是两种交互形态、而不是把同一套页面按比例放大”的目标重构 Presentation 层。**Application 与 Data 层未改一行代码**：事件控制器、仓库、schema、导入导出、完整备份、健康修复与宠物奖励规则全部沿用第六轮实现。

## 1. 验收结论摘要

| 验收项 | 本地状态 | 证据与边界 |
| --- | --- | --- |
| 统一响应式布局服务与自适应骨架 | 通过 | `lib/app/responsive_layout.dart`：`AppBreakpoints`、`ResponsiveLayout`、`AdaptiveScaffold`；5 项断点单测 |
| 手机优先操作效率 | 通过（Widget 自动化） | 底部导航、单列卡片、可拖动详情面板、独立编辑页、独立宠物区、上下堆叠日历；手机竖屏/大小屏/横屏/大字矩阵通过 |
| 平板优先信息密度 | 通过（Widget 自动化） | 侧边 `NavigationRail`、`>=840dp` 三栏首页、常驻详情列、左右分栏日历、右侧滑入编辑面板、独立宠物小组件；多尺寸矩阵通过 |
| 不复制业务页面 | 通过 | 首页只有一个 `CountdownHomeScreen` State；详情卡片、宠物组件、编辑页、控制器和仓库全部复用；无平行 Application/Data 类 |
| 按实际可用宽度而非设备型号判断 | 通过 | 所有断点来自根 `LayoutBuilder` 约束；单测显式覆盖不读取 `Platform`、相同宽度跨平台结果一致 |
| 初始宽度断点 | 通过 | `<600dp` 手机单栏、`600–839dp` 紧凑平板双栏、`840–1199dp` 平板多栏、`>=1200dp` 桌面布局；附加 `>=1360dp` 双列网格 |
| UI 自动化尺寸矩阵 | 通过 | 新增 9 项 Widget 矩阵测试：手机竖屏、小屏/大屏、手机横屏、紧凑平板竖屏、平板竖屏、平板横屏、桌面、大字体、动态缩放 |
| 页面切换与动态缩放状态保留 | 通过 | 独立首页/日历 `ScrollController` + `PageStorageKey`；390↔1024dp 缩放与首页/日历切换测试通过，选中日期不丢 |
| 编辑防重复提交/状态覆盖 | 通过 | 侧边面板连续保存两次只更新一次、仓库记录数不增加；保留既有 `_isOpeningEditor` 锁与编辑器内部保存锁 |
| 全量回归、静态分析 | 通过 | `dart format` 0 改动；`flutter analyze --fatal-infos --fatal-warnings` 无问题；450 项测试（449 通过、1 项仅 Windows 本地用例跳过） |
| 覆盖率门槛 | 通过 | 核心 92.32%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.25%；`responsive_layout.dart` 90.48% |
| 50,000 条性能回归门槛 | **未通过，开放** | 共享主机明显变慢；对已提交 round6 基线跑 `check_regression.dart` 有 23 项超阈。同机控制组显示数据层未退化，但 Widget 切回列表/排序等指标存在真实额外壳层成本，详见第 6 节 |
| Windows / Android / Linux 真实运行验收 | **未执行** | 当前仅 Linux 无桌面/无 Android SDK 云主机；响应式矩阵是 WidgetTester 逻辑尺寸验证，不等同真机视觉、触控与帧率验收 |

## 2. 响应式架构

### 2.1 布局服务

新增 `lib/app/responsive_layout.dart`：

- `AppBreakpoints.compactTabletMinWidth = 600`、`tabletMinWidth = 840`、`desktopMinWidth = 1200`、`eventGridMinWidth = 1360`。
- `ResponsiveLayout.fromConstraints` / `fromWidth` / `fromMediaQuery` 计算：
  - `layoutClass`：`mobile` / `compactTablet` / `tablet` / `desktop`；
  - `usesBottomNavigation`：仅 `<600dp`；`usesNavigationRail`：`>=600dp`；
  - `homeColumnCount`：1 / 2 / 3 / 3；
  - `calendarColumnCount`：1（`<600dp`）/ 2（`>=600dp`）；
  - `showPersistentDetailPane`：`>=840dp`；
  - `eventGridColumns`：`>=1360dp` 为 2，否则 1；
  - 详情列宽度 `320 / 360 / 400dp`，编辑侧栏宽度 `clamp(width * 0.46, 420, 560)`，`extendedNavigationRail`：`>=1400dp`。
- `AdaptiveScaffold` 负责手机底部 `NavigationBar` 与平板 `NavigationRail` 的切换，保留单个 FAB 注入点、`SafeArea` 与稳定的导航 key（`adaptive-nav-home`、`toggle-countdown-view`、`pet-companion`、`liquid-glass-settings`）。

### 2.2 手机形态（`<600dp`）

- 底部 4 个入口（首页 / 日历 / 宠物 / 设置）；标题区只保留品牌、标题与数据概览按钮，避免在窄屏堆叠 4 个操作图标；标题区文字缩放限制在 1.2（副标题 1.35）。
- 首页单列事件列表，保留原有滑动操作、置顶、播放声音、更多菜单与创建 FAB。
- 卡片新增“查看详情”按钮，打开 `DraggableScrollableSheet`（`event-detail-sheet`，初始 62%，40%–92% 可拖，最大宽度 600dp）；详情卡片与平板第三栏共用 `_CountdownDetailCard`，编辑/复制/置顶/复制摘要/删除全部回调首页 State。
- 日历为上下结构：月视图、摘要行、事件列表。
- 新增独立宠物小组件 `home-pet-widget`，位于标题与工具栏之间；打开宠物面板后自动隐藏，关闭后恢复，不挤占事件区域。
- 新建/编辑使用 `MaterialPageRoute` 独立页面，保留 `CountdownEditorScreen` 全部表单、校验与保存逻辑。

### 2.3 平板 / 桌面形态（`>=600dp`）

- 使用左侧 `NavigationRail`，取消底部导航；宠物与设置为动作型 destination，不切换首页/日历选中页签。
- `600–839dp` 紧凑平板：导航 + 内容两栏；不常驻详情列，详情仍用可拖动面板。宠物小组件在内容列顶部。
- `>=840dp` 平板多栏 / 桌面：导航 + 事件列表 + 常驻详情列（`countdown-detail-pane`），详情列顶部为宠物小组件；未选中事件时显示空状态。
- `>=600dp` 日历：左侧完整月视图 + 摘要行（可独立滚动），右侧选中日期/整月事件列表（`calendar-split-layout` / `calendar-events-pane`）。
- 编辑：`PageRouteBuilder` 从右侧滑入不透明侧边面板（`countdown-editor-side-panel`），宽度 420–560dp，复用同一个 `CountdownEditorScreen`，不复制表单或保存逻辑；不透明路由确保语义树中同一时刻只有前景编辑器 onstage。
- `>=1360dp` 首页列表使用 `GridView.builder` 两列懒加载（`mainAxisExtent = 336`），50k 事件仍按视口构建；`1280dp` 及以下保持单列列表。

### 2.4 单一状态、滚动与业务边界

- `CountdownHomeScreen` 仍是唯一首页 State，新增 `_selectedEventId`、`_petCompanionOpen`、`_detailSheetOpen`、`_isOpeningEditor`、独立 `_listScrollController` / `_calendarScrollController`；未新增任何按布局复制的 Controller。
- 列表/日历滚动容器使用 `PageStorageKey('countdown-event-scroll')`、`PageStorageKey('countdown-calendar-list-scroll')`，日历左侧月区使用 `calendar-month-pane-scroll`；保留旧测试键 `countdown-list`、`countdown-calendar-list`。
- 切换首页/日历不再强制回滚顶部；选中日期、月份、筛选、搜索与排序在切换和窗口缩放后保持。
- 删除当前详情事件时清空 `_selectedEventId`；`_runMutation` 返回成功布尔值供删除流程清理选中项。
- 原有业务测试依赖的键位全部保持：`create-countdown` 仍是单个 FAB，`countdown-overview` 保留在标题区，四个导航图标 key 在手机底部导航与平板 rail 中均可点击。

## 3. 新增与修改文件

| 文件 | 性质 | 说明 |
| --- | --- | --- |
| `lib/app/responsive_layout.dart` | 新增 | 断点服务、布局派生属性、`AdaptiveDestination`、`AdaptiveScaffold` |
| `lib/features/countdowns/presentation/countdown_home_screen.dart` | 重构 | 自适应骨架、双形态首页、网格、分栏日历、详情面板/第三栏、宠物小组件、编辑侧边面板、独立滚动控制器 |
| `test/app/responsive_layout_test.dart` | 新增 | 5 项断点与布局派生单测 |
| `test/features/countdowns/presentation/countdown_responsive_matrix_test.dart` | 新增 | 9 项 Widget 尺寸矩阵与交互回归 |
| `tool/benchmarks/run_isolated_benchmarks.dart` | 修改 | isolated `flutter test` 追加 `--timeout 5m`，避免慢主机上 50k event 受默认 30 秒测试超时影响 |
| `tool/benchmarks/widget_scale_benchmark_test.dart` | 修改 | 适配新导航语义：切到日历后用 `adaptive-nav-home` 回首页，断言改用 `countdown-calendar` |
| `docs/RESPONSIVE_UI_ARCHITECTURE.md` | 新增 | 布局契约、交互设计、状态边界与测试矩阵 |
| `docs/ARCHITECTURE.md`、`README.md`、`CHANGELOG.md` | 更新 | 响应式架构入口与本轮变更记录 |

## 4. 自动化尺寸矩阵

`test/features/countdowns/presentation/countdown_responsive_matrix_test.dart` 9 项：

1. 手机竖屏 `390×844`：底部导航、无 rail、单列列表、宠物区、可拖动详情、底部宠物/设置、独立编辑页、无溢出。
2. 手机小屏 `320×640` 与大屏 `430×932`：底部导航、单列、无溢出、创建按钮可达。
3. 手机横屏 `844×390`（越 840dp 成三栏）与 `667×375`（紧凑双栏）：无底栏、rail 出现、双栏/三栏与日历分栏、无溢出。
4. 紧凑平板竖屏 `800×1280`：双栏、无常驻详情、宠物区、日历左右分栏。
5. 平板竖屏 `1024×1366`：三栏几何、点击详情填充第三栏、编辑侧边面板 471dp、连续双击保存不重复新增、日历选日切首页返回后仍保留。
6. 平板横屏 `1180×820`：三栏顺序（rail → 列表 → 详情）与左右分栏日历。
7. 桌面 `1440×900`：双列 `GridView` 懒加载（前两张同顶、第三张换行）、详情列、560dp 编辑侧栏。
8. 大字体：手机 `360×800 @1.8`、平板 `800×1280 @1.5`、桌面 `1440×900` 长标题/两行备注：无 RenderFlex 溢出、网格定高不裁切。
9. 动态缩放 `390×844 → 1024×900 → 日历 → 390×844 → 1024×900 → 390×844`：实时切换骨架/分栏；首页列表与日历列表滚动 offset 各自保留、选中日期保留、无溢出。

断点单测同时覆盖 `599.99 / 600 / 839.99 / 840 / 1199.99 / 1200 / 1359.99 / 1360` 全部边界，以及不按平台判断、面板宽度 clamp 等。

## 5. 最终验证结果（2026-12-29，本轮工作区）

| 命令 | 结果 |
| --- | --- |
| `dart format --output=none --set-exit-if-changed lib test tool` | 128 个文件，0 改动 |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!` |
| `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` | **450 项：449 通过、1 跳过**（Windows 本地用例在 Linux 跳过）；原有 436 项保持通过/跳过结果不变，新增 14 项全部通过；耗时约 3 分 35 秒 |
| `dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce` | 全部门槛通过：核心业务 877/950 = 92.32%（≥90%）；存储与文件读写 2879/3381 = 85.15%（≥83%）；JSON 导入导出链路 1494/1749 = 85.42%（≥84%）；全部 `lib/` 11592/13440 = 86.25%（≥82%） |

新增/重构文件覆盖率：`lib/app/responsive_layout.dart` 114/126 = 90.48%；`countdown_home_screen.dart` 2398/2648 = 90.56%。覆盖率统计只按行覆盖计，未纳入真机/性能验收。

## 6. 50,000 条性能复核（未形成通过门槛的结论）

### 6.1 实际执行

- `COUNTDOWN_INCLUDE_STRESS=1 COUNTDOWN_BENCH_SCALES=50000 COUNTDOWN_BENCH_SAMPLES=5 dart tool/benchmarks/run_isolated_benchmarks.dart` 成功产出 50k event 与 widget 压力产物（`build/benchmarks/`，不入库）。
- 对已提交 `tool/benchmarks/baselines/round6_baseline.json` 执行 `check_regression.dart --output build/benchmarks/regression_gate_round7.md`：**23 项超阈，结论未通过**。超阈包括 event 编码/解码/保存/加载/控制器初始化 P50/P95，以及 widget 冷/热首页首帧、快速滚动 P95、切回列表、排序、搜索、计时刷新、编辑页开合等；RSS、冷排序、切日历、连续切月等仍在阈值内。

### 6.2 同机控制组与噪声说明

在同一台共享主机上用临时 worktree 检出基线 `ff4e62c` 重跑控制组（运行后已删除 worktree，未入库）：

| 指标（50k） | 同机 round6 控制组 | 本轮代码同机测得 | 说明 |
| --- | ---: | ---: | --- |
| Event JSON 编码 P50 | 1233.7 ms | 986.4 ms | 本轮代码更快；数据层无改动 |
| Event JSON 解码 P50 | 1264.3 ms | 1244.9 ms | 基本持平 |
| Event 仓库保存 P50 | 1973.6 ms | 1639.0 ms | 控制组也明显慢于已提交 round6 基线 1050.5 ms，说明主机变慢约 1.5x |
| Event 仓库加载 P50 | 1709.0 ms | 1523.5 ms | 同上 |
| Widget 冷/热首页首帧 | 2652.2 / 898.1 ms | 2560–2766 / 1173–1574 ms | 冷启动相近，热态波动大 |
| Widget 快速滚动 | 1623.5 / 1385.3 ms | 1687–1912 / 1879 ms | 慢于同机控制组 |
| Widget 切回列表 | 325.6 / 211.7 ms | 553–558 / 553 ms | 明显慢于控制组 |
| Widget 切换排序 | 1375.6 / 1169.1 ms | 1899–2002 ms | 慢于控制组 |
| Widget 搜索 | 663.7 / 593.6 ms | 720–764 ms | 略慢；搜索重建 Element 数由 2056 增至 2607（门槛 3184，通过） |
| Widget 编辑页开合 | 1348.7 / 1205.1 ms | 1281–1563 ms | 区间重叠、波动明显 |
| Widget RSS 冷/热首页 | 252 / 276 MB | 244–256 / 280–284 MB | 基本持平；门槛内 |

（控制组为临时 worktree 单次运行记录；本轮新代码多次运行区间见上表。所有数字均为主机侧 WidgetTester 软件渲染或数据层微基准，不代表真机帧时间、触控延迟或移动端内存。）

### 6.3 结论与开放项

- **数据层**：本轮没有改动 Application/Data；同机控制组数据也显示数据层编码/解码/保存/加载没有相对退化，主要是共享主机整体变慢。
- **Widget 层**：`切换排序`、`切回列表`、`计时刷新` 等指标超出门槛，除主机噪声外，新壳层在每次控制器通知时连同 rail、宠物小组件、常驻详情空状态一起重建，以及卡片新增详情按钮，都会增加重建成本；这属于本轮 UI 改造引入的额外成本，不能全部归因于噪声。
- 因此本轮**不宣称性能门槛通过**，保留 `R7-OPEN-01`：在稳定/非共享主机复跑同机控制组与基线，并在后续优化自适应壳层重建范围（例如将导航壳与事件内容重建隔离）后重新判定门槛；`round7_baseline.json` 当前**未生成、未提交**，避免把慢主机/未达标数据固化成新基线。

## 7. 遗留项与后续建议

1. **真实平台运行验收（R7-OPEN-02）**：当前环境只有 Linux 云主机，无 Android SDK、GTK、clang 与桌面会话；手机/平板布局目前只经过 WidgetTester 多尺寸逻辑窗口与文字缩放验证。需在 Windows/Android/Linux 真实运行环境执行 `docs/PLATFORM_ACCEPTANCE.md` 中对应条目，检查真机视觉、系统字体、输入法、触控手势和 GPU 帧时间。
2. **性能门槛复核与壳层优化（R7-OPEN-01）**：见第 6 节。
3. **第六轮延续开放项**：真实墙钟 30/60 分钟 soak、Windows/Android/Linux 真实运行验收仍未完成；iOS/macOS 继续暂缓。
4. **可选的后续增强**：紧凑平板（600–839dp）当前为单列事件卡片，仅桌面 `>=1360dp` 使用双列网格；如后续要求紧凑平板也双列，需要重新评估 800×600 默认尺寸下既有交互测试与可读性，而不是仅改一个断点。