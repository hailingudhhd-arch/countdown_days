# Countdown Days 响应式 UI 架构（手机 / 平板双交互形态）

本文件记录第七轮响应式改造的布局契约、实现边界和自动化尺寸矩阵。目标是把手机与平板视为两种交互形态，而不是把同一套页面按比例放大：**只分离 Presentation 层，Application 与 Data 层完全共用**。

## 1. 宽度断点与布局矩阵

所有响应式判断都来自当前窗口的 **实际可用宽度**，不读取设备型号、`Platform.isAndroid` / `Platform.isIOS` 或屏幕方向。手机横屏一旦宽度越过 600dp，也会自然进入平板类布局；桌面窄窗口同样会回落到手机单栏。

| 可用宽度 | `AppLayoutClass` | 导航 | 首页 | 日历 | 事件编辑 | 事件列表 |
| --- | --- | --- | --- | --- | --- | --- |
| `< 600dp` | `mobile` | 底部 `NavigationBar`，4 个入口 | 单栏；顶部标题 + 概览，宠物独立紧凑区 | 月视图在上、事件列表在下 | 独立页面 `MaterialPageRoute` | 单列 |
| `600–839dp` | `compactTablet` | 左侧 `NavigationRail` | 导航 + 内容双栏；不常驻详情列 | 左侧完整月视图 + 右侧事件列表 | 右侧滑入侧边面板 | 单列 |
| `840–1199dp` | `tablet` | 左侧 `NavigationRail` | 导航 + 事件列表 + 事件详情三栏；详情列 320dp | 左侧完整月视图 + 右侧事件列表 | 右侧滑入侧边面板 | 单列 |
| `>= 1200dp` | `desktop` | 左侧 `NavigationRail`；`>=1400dp` 展开文字标签 | 三栏；详情列 360dp（`>=1500dp` 为 400dp） | 左侧完整月视图 + 右侧事件列表 | 右侧滑入侧边面板，宽度 420–560dp | `>=1360dp` 切换为懒加载紧凑双列网格 |

补充密度参数：

- 事件列表网格断点为 `1360dp`，仅影响桌面大窗口的卡片列数；`1280×900` 性能基准仍使用单列列表。
- 编辑器侧边面板宽度按 `width * 0.46` 计算并夹在 `420–560dp`，保证表单可读宽度。
- 内容画布最大宽度 `1720dp`；详情列宽度为 `320 / 360 / 400dp` 三档。
- 超宽桌面（`>=1400dp`）导航栏扩展为 `184dp` 并显示常驻文字标签；其余平板/桌面窗口使用紧凑 `76 / 88dp` 图标栏（横屏矮窗口只显示选中标签，避免高度溢出）。

布局服务集中在 `lib/app/responsive_layout.dart`：

- `AppBreakpoints`：`600 / 840 / 1200 / 1360` 四个阈值常量和说明。
- `ResponsiveLayout`：由 `BoxConstraints` 或 `MediaQueryData` 构造，提供 `layoutClass`、`homeColumnCount`、`calendarColumnCount`、`showPersistentDetailPane`、`eventGridColumns`、`editorPanelWidth`、`extendedNavigationRail` 等派生属性。
- `AdaptiveScaffold`：统一页面骨架，手机渲染 `NavigationBar`，`>=600dp` 渲染 `NavigationRail`；body 由调用方只传一份。
- `AdaptiveDestination`：导航项数据模型，携带图标、选中图标、标签和稳定测试 key。

页面不再各自写 `width < 600` 一类判断；`CountdownHomeScreen` 在根部只构造一次 `ResponsiveLayout`，后续所有分栏、网格、面板和侧栏决策都读取这个对象。

## 2. 手机形态：操作效率优先

- **导航**：底部 `NavigationBar` 固定四项：首页、日历、宠物、设置。顶部标题区只保留品牌、标题与“数据概览”入口，避免 4 个图标挤占横向空间；窄屏文字缩放由 `MediaQuery.withClampedTextScaling` 限制在 1.2/1.35，避免标题和导航标签互相挤压。
- **事件列表**：单列、全宽卡片；卡片内容与手势（滑动操作、置顶、播放声音、更多菜单）沿用原组件。卡片新增显式“查看详情”按钮（`countdown-details-<id>`），避免改变原有点击卡片即编辑的行为。
- **可拖动详情面板**：点击详情按钮后打开 `DraggableScrollableSheet`（初始高度 62%，可拖动范围 40%–92%，外层 `showModalBottomSheet` 最大宽度 600dp）。详情内容由 `_CountdownDetailCard` 渲染，编辑、复制、置顶、复制摘要、删除全部回调首页 State，不维护第二套业务逻辑。
- **日历**：月视图、摘要行、事件列表纵向排列，保持原有日点击、切月、当天新建交互。
- **宠物独立区**：`_PetHomeWidget` 位于标题下方、工具栏上方的独立玻璃卡片，展示宠物名/等级/金币/快乐/精力；打开既有 `PetCompanionSheet` 或桌面悬浮层时自动隐藏该入口，关闭后恢复。不占用事件卡片或搜索工具栏空间。
- **新建 / 编辑**：仍使用独立 `CountdownEditorScreen` 页面（`MaterialPageRoute`），不引入小屏弹窗。

## 3. 平板 / 桌面形态：信息密度优先

### 3.1 导航

- `>=600dp` 使用左侧 `NavigationRail`，取消手机式底部导航；四项顺序与手机一致：首页、日历、宠物、设置。
- 首页/日历为可选中 destination；宠物/设置为动作型 destination，点击后打开既有面板/对话框，不改变当前选中页签。
- 首页顶部只保留“数据概览”按钮；导航入口不再在标题栏重复一套图标。

### 3.2 首页三栏

`>=840dp` 且处于列表视图时，内容区为：

1. 左侧 `NavigationRail`；
2. 中间事件区：标题、宠物小组件（紧凑平板时位于此）、搜索/筛选/排序工具栏、事件列表或日历；
3. 右侧详情列：顶部宠物小组件，下方常驻详情面板（`countdown-detail-pane`）。

- 详情列默认显示空状态（只显示今日/进行中/置顶计数与提示，不显示任何事件标题，避免重复文本和键冲突）；点击卡片上的详情按钮后填充当前事件。
- 详情与列表共用 `CountdownEvent` 快照和首页 State 回调；编辑、删除、置顶、复制后详情随控制器更新，删除当前事件会清空选中。
- `600–839dp` 紧凑平板只有“导航 + 内容”两栏，不常驻详情列；点击详情按钮使用与手机相同的可拖动详情面板，避免在 600dp 宽度内强行塞入三栏导致卡片不可读。
- 平板横屏（例如 `1180×820`）按宽度进入三栏；平板竖屏 `800×1280` 保持紧凑双栏，`1024×1366` 进入三栏。布局始终由宽度决定，不按“横竖屏”单独写分支。

### 3.3 日历联动

- `>=600dp` 的日历视图为左右两栏：左侧完整月视图 + 摘要行（可独立纵向滚动，避免矮横屏溢出），右侧为选中日期事件列表或整月按日期排序的事件列表。
- 选中日期、月份、排序、搜索筛选继续由同一个首页 State 持有；切换到首页再切回日历后，选中日期、月份和各自列表的滚动位置都保留。

### 3.4 编辑器侧边面板

- 平板/桌面不再整页跳转：通过不透明 `PageRouteBuilder` 从右侧滑入 `CountdownEditorScreen`，面板宽度 420–560dp，圆角 28dp，外层保留半透明遮罩与阴影，视觉上是首页上的侧边编辑面板。
- **没有复制编辑器页面**：校验、里程碑、封面/音频选择、保存和错误处理仍全部复用 `CountdownEditorScreen`。
- `_isOpeningEditor` 仍负责防重复打开；编辑器内部的保存锁继续阻止双击重复提交。`PageRouteBuilder` 设为 opaque，确保同一时刻只有当前编辑器在语义树中处于 onstage，避免底层首页按钮文本干扰自动化测试和读屏。
- 保存/删除后数据 epoch 校验、并发写入队列与第六轮数据层完全一致。

### 3.5 桌面事件网格

- 仅当宽度 `>=1360dp` 时，首页列表使用 `GridView.builder` 两列懒加载网格（`SliverGridDelegateWithFixedCrossAxisCount`，`mainAxisExtent = 336`，间距 10/14dp 跟随卡片密度设置）。
- 50,000 条事件下仍只构建视口附近卡片，不把事件一次性放进 `Column`。
- `1280dp` 及以下保持单列 `ListView.separated`，因此 50k 事件基准仍走单列路径。

## 4. 状态、滚动与数据边界

- **单一 State**：`CountdownHomeScreen` 仍是唯一首页 State，持有 `_view`、`_filter`、`_searchQuery`、`_sort`、`_calendarMonth`、`_selectedCalendarDay`、`_selectedEventId`、`_petCompanionOpen`、编辑器/详情面板并发锁等；没有按布局复制 Controller、Repository 或业务方法。
- **滚动保留**：
  - 首页列表使用独立 `_listScrollController`；日历列表使用独立 `_calendarScrollController`，两者互不串位。
  - 滚动容器使用 `PageStorageKey`：`countdown-event-scroll`（首页单列/网格共用）、`countdown-calendar-list-scroll`、`calendar-month-pane-scroll`。
  - 原有测试使用的 `ValueKey('countdown-list')`、`ValueKey('countdown-calendar-list')` 保留在外层 `KeyedSubtree`/回调上，键名不破坏旧测试。
  - 切换首页/日历不再把列表强制滚回顶部；筛选、搜索、排序或日历选日时只滚动当前视图的控制器。
- **页面切换状态**：进入日历不再重置月份/选中日期；切换离开再返回保留原状态。动态缩放只改变布局树，不重建首页 State。
- **数据层零改动**：本轮未改 `CountdownController`、仓库、schema、导入导出、备份格式或宠物奖励逻辑；只消费既有控制器状态和公开 API。

## 5. 自动化尺寸矩阵

新增 `test/app/responsive_layout_test.dart`（单元测试，5 项）与 `test/features/countdowns/presentation/countdown_responsive_matrix_test.dart`（Widget 测试，9 项）。覆盖如下：

| 场景 | 尺寸 / 条件 | 核心断言 |
| --- | --- | --- |
| 断点边界（单元） | 599.99 / 600 / 839.99 / 840 / 1199.99 / 1200 / 1359.99 / 1360 | 布局类、导航形式、栏数、详情列、网格列数、编辑面板宽度 |
| 手机竖屏标准 | 390×844 | 底部导航、无侧栏、单列列表、宠物区、可拖动详情、底部宠物/设置、独立编辑器、无溢出 |
| 手机小屏 / 大屏 | 320×640、430×932 | 底部导航、无侧栏、单列列表、创建按钮、无溢出 |
| 手机横屏 | 844×390（平板多栏）；667×375（紧凑平板双栏） | 宽度切换后出现 `NavigationRail`、无底部导航；三栏/双栏与日历左右分栏正常、无溢出 |
| 紧凑平板竖屏 | 800×1280 | 侧栏 + 内容双栏、无常驻详情列、宠物区、日历左右分栏 |
| 平板竖屏多栏 | 1024×1366 | 导航/列表/详情三栏；详情按钮填充第三列；编辑器侧边面板宽度 471dp；双击保存不产生重复记录；日历选中日后切换首页再返回仍保留 |
| 平板横屏 | 1180×820 | 三栏几何顺序（rail → list → detail）；日历左右分栏 |
| 桌面大窗口 | 1440×900 | 懒加载 `GridView` 双列（前两张同顶、第三张换行）；详情列；编辑器侧栏 560dp |
| 大字体 | 360×800 @1.8；800×1280 @1.5；1440×900 长标题/长备注 @1.0 | 各布局无 RenderFlex 溢出异常；网格定高不裁切长内容 |
| 动态缩放 | 390×844 → 1024×900 → 日历 → 390×844 → 1024×900 → 390×844 | 实时切换底部导航/侧栏/双栏/三栏/日历分栏；首页与日历滚动位置各自保留；无溢出 |
| 切换状态 | 平板日历选中 2026-12-30 → 首页 → 日历 | 选中日期保留（`calendar-clear-day` 仍存在） |
| 编辑防重复 | 侧栏内连续两次触发保存 | 仓库仍为 5 条事件，目标事件仅更新一次，详情同步更新 |

同时保留并继续通过原有 435 项通过（1 项 Windows-only 跳过）的全量回归；原有测试使用的 `create-countdown`、`toggle-countdown-view`、`pet-companion`、`liquid-glass-settings`、`countdown-overview`、`countdown-list` 等键位语义保持可用（手机在底部导航图标、平板在 `NavigationRail` destination 图标；标题栏保留概览按钮）。

## 6. 非目标与已知限制

- 本轮只验证 Flutter Widget 测试环境中的不同逻辑窗口尺寸与文字缩放；**不等同于 Windows、Android、Linux 真机/桌面窗口的真实运行验收**。真机触控、输入法、系统字体渲染和 GPU 帧时间仍需在对应平台执行 `docs/PLATFORM_ACCEPTANCE.md` 中的检查。
- iOS / macOS 按既定安排继续暂缓。
- 桌面双列网格为定高懒加载实现（336dp）；当前自动化已覆盖普通字号的长标题/两行备注，但极端系统大字体下的桌面网格尚未纳入真机验收。
- 平板编辑侧边面板通过不透明滑入路由实现，背景为统一遮罩而非实时首页画面，这是为了保持单一 onstage 语义树、避免底层首页同名文本与按钮重复进入读屏/测试查找。