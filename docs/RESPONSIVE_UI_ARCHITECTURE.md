# Countdown Days 响应式 UI 架构（手机 / 平板 / 桌面 / 折叠）

本文件记录第七轮响应式改造及第八轮复核修订后的布局契约、实现边界和自动化尺寸矩阵。目标是把手机、平板与折叠设备视为不同交互形态，而不是把同一套页面按比例放大：**只分离 Presentation 层，Application 与 Data 层完全共用**。

## 1. 宽度断点与布局矩阵

第八轮起，响应式判断来自 **实际可用宽度 + 可用高度 + 键盘占用 + 折叠面板限制**，不读取设备型号、`Platform.isAndroid` / `Platform.isIOS` 或屏幕方向。宽度仍决定布局类（`mobile / compactTablet / tablet / desktop`），但低高度窗口和弹出键盘会撤销多栏、分栏日历、常驻详情和侧边编辑面板，避免 844×390、667×375 一类横屏手机因宽度超过 840dp 被强行判成三栏。阈值与高度约束见 `lib/app/responsive_layout.dart` 的 `AppBreakpoints`、`ResponsiveLayout.availableHeight`、`availableContentHeight`、`isHeightConstrained`、`usesEditorSidePanel`。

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

- `AppBreakpoints`：`600 / 840 / 1200 / 1360` 四个宽度阈值，以及多栏首页 560/460、分栏日历 480/360、事件网格 620/480、编辑器侧栏 492/420、展开导航栏可用高 520、头部 72、手机底栏 80、键盘可见阈值 80 等高度/可用空间常量。
- `ResponsiveLayout`：由 `BoxConstraints` 或 `MediaQueryData` 构造（含 `viewInsets` 与可选的 `foldPanelLimit`），提供 `layoutClass`、`availableHeight`、`availableContentHeight`、`isHeightConstrained`、`homeColumnCount`、`calendarColumnCount`、`showPersistentDetailPane`、`eventGridColumns`、`usesEditorSidePanel`、`editorPanelWidth`、`extendedNavigationRail` 等派生属性。
- `FoldableLayoutPlan`（`lib/app/foldable_capability.dart`）：由 `DisplayFeature` 几何推导面板数与姿态，对 `homeColumnCount`、`calendarColumnCount`、`eventGridColumns` 取面板上限；无折叠能力的设备自动退化为普通响应式布局。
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
- 平板横屏（例如 `1180×820`）在高度足够时进入三栏；平板竖屏 `800×1280` 保持紧凑双栏，`1024×1366` 进入三栏。布局由宽高联合约束与键盘占用决定，不按“横竖屏”单独写分支。低高度横屏（`844×390`、`667×375`）保留 `NavigationRail`，但 `homeColumnCount=1`、无常驻详情；键盘弹出导致可用内容高不足时同样退回单列。

### 3.3 日历联动

- `>=600dp` 的日历视图为左右两栏：左侧完整月视图 + 摘要行（可独立纵向滚动，避免矮横屏溢出），右侧为选中日期事件列表或整月按日期排序的事件列表。
- 选中日期、月份、排序、搜索筛选继续由同一个首页 State 持有；切换到首页再切回日历后，选中日期、月份和各自列表的滚动位置都保留。

### 3.4 编辑器侧边面板

- 平板/桌面在高度和键盘可用空间足够时（`responsive_layout.dart` 的 `usesEditorSidePanel`，窗口高 ≥492dp 且可用内容高 ≥420dp）通过不透明 `PageRouteBuilder` 从右侧滑入 `CountdownEditorScreen`，面板宽度 420–560dp，圆角 28dp；短横屏或键盘顶起导致高度不足时自动改用独立编辑页。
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
  - 首页列表使用独立 `_listScrollController`（`_RestoringScrollController`）；日历列表使用独立 `_calendarScrollController`，两者互不串位。
  - 动态缩放导致列表重新挂载时，`_RestoringScrollController` 用记住的 offset 作为新 `ScrollPosition` 初值，小/中列表（事件数 `< 2000`）切回列表保持原位置；日历列表继续使用 `PageStorageKey('countdown-calendar-list-scroll')` 和 `calendar-month-pane-scroll`。
  - 50k 等大列表（`>= 2000` 条）离开首页列表去日历后，下次挂载主动回到顶部（`resetOnNextAttach`），避免深偏移 remount 时可变高度 `RenderSliverList` 从索引 0 逐张构建到目标偏移造成数百毫秒卡顿；这是有意的大列表性能折中。
  - 首页列表 Key 由 `PageStorageKey('countdown-event-scroll')` 改为 `ValueKey('countdown-event-scroll')`，防止 PageStorage 旁路恢复触发上述大列表重建；原有测试 key 名称保持不变。
- **重建隔离**：首页外层 `build` 不监听 `CountdownController`；标题事件数、主内容列表/日历、常驻详情分别通过独立 `ListenableBuilder` / `ValueListenableBuilder` 订阅，导航栏、宠物小组件、FAB 与侧栏外壳不随每次控制器通知重建。`_filteredEvents`、`_sortEvents`、`_filterCounts` 按事件 identity、筛选/搜索/排序条件缓存；`_selectedEventId`、`_heroLensIndex` 改用 `ValueNotifier` 局部更新；常驻详情空态复用 `_filterCounts`，不再每次扫描 50k 事件；`_buildAdaptiveBody` 在允许常驻详情时保持“主列 + 详情”父结构稳定，切换日历/列表只替换主列内部子树。
- **页面切换状态**：进入日历不再重置月份/选中日期；切换离开再返回保留原状态。动态缩放只改变布局树，不重建首页 State。
- **数据层零改动**：本轮未改 `CountdownController`、仓库、schema、导入导出、备份格式或宠物奖励逻辑；只消费既有控制器状态和公开 API。

## 5. 自动化尺寸矩阵

`test/app/responsive_layout_test.dart`（单元测试，10 项）与 `test/features/countdowns/presentation/countdown_responsive_matrix_test.dart`（Widget 测试，14 项），另有 `test/app/foldable_capability_test.dart` 6 项、`test/contracts/shared_data_contract_test.dart` 6 项。第八轮新增/修订覆盖如下：

| 场景 | 尺寸 / 条件 | 核心断言 |
| --- | --- | --- |
| 断点边界（单元） | 599.99 / 600 / 839.99 / 840 / 1199.99 / 1200 / 1359.99 / 1360；高度不足、键盘 `viewInsets`、`foldPanelLimit` | 布局类、导航形式、栏数、详情列、网格列数、编辑面板宽高判断、`usesEditorSidePanel` |
| 手机竖屏标准 | 390×844 | 底部导航、无侧栏、单列列表、宠物区、可拖动详情、底部宠物/设置、独立编辑器、无溢出 |
| 手机小屏 / 大屏 | 320×640、430×932 | 底部导航、无侧栏、单列列表、创建按钮、无溢出 |
| 低高度横屏手机 | 844×390、667×375 | 保留 `NavigationRail` 但单内容列、无常驻详情、日历堆叠用单一滚动容器、编辑器独立页，无溢出 |
| 紧凑平板竖屏 | 800×1280 | 侧栏 + 内容双栏、无常驻详情列、宠物区、日历左右分栏 |
| 平板竖屏多栏 | 1024×1366 | 导航/列表/详情三栏；详情按钮填充第三列；编辑器侧边面板宽度 471dp；双击保存不产生重复记录；日历选中日后切换首页再返回仍保留 |
| 平板横屏 | 1180×820 | 三栏几何顺序（rail → list → detail）；日历左右分栏 |
| 桌面大窗口 | 1440×900 | 懒加载 `GridView` 双列（前两张同顶、第三张换行）；详情列；编辑器侧栏 560dp |
| 大字体 | 360×800 @1.8；800×1280 @1.5；1440×900 长标题/长备注 @1.0 | 各布局无 RenderFlex 溢出异常；网格定高不裁切长内容 |
| 动态缩放 | 390×844 → 1024×900 → 日历 → 390×844 → 1024×900 → 390×844 | 实时切换底部导航/侧栏/双栏/三栏/日历分栏；首页与日历滚动位置各自保留；无溢出 |
| 切换状态 | 平板日历选中 2026-12-30 → 首页 → 日历 | 选中日期保留（`calendar-clear-day` 仍存在） |
| 编辑防重复 | 侧栏内连续两次触发保存 | 仓库仍为 5 条事件，目标事件仅更新一次，详情同步更新 |
| 平板键盘弹出 | 1024×1366 加 `viewInsets.bottom=900` | 常驻详情撤回、编辑器改独立页；复位键盘后恢复三栏 |
| 控制器刷新重建隔离 | 1024×1366，分钟 tick 触发 `refreshTime()` | 有 widget 重建，但 `tablet-navigation-rail`、`home-pet-widget`、`create-countdown` 不重建 |
| 折叠几何 | 三面板 1320×900、双面板 720×900、半折叠横向铰链 840×900 | 三面板最多 3 栏、双面板最多 2 栏、半折叠退化单列；普通设备不受影响 |

第八轮全量 Flutter 测试 472 项（471 通过、1 项 Windows-only 用例在 Linux 跳过）；原有测试使用的 `create-countdown`、`toggle-countdown-view`、`pet-companion`、`liquid-glass-settings`、`countdown-overview`、`countdown-list` 等键位语义保持可用（手机在底部导航图标、平板在 `NavigationRail` destination 图标；标题栏保留概览按钮）。

## 6. 非目标与已知限制

- 上述只验证 Flutter Widget 测试环境中的逻辑窗口尺寸、键盘 Insets、折叠几何与文字缩放；**不等同于 Windows、Android、Linux、macOS、iOS 真机/桌面窗口的真实运行验收**。真机触控、输入法、系统字体渲染和 GPU 帧时间仍需在对应平台执行 `docs/PLATFORM_ACCEPTANCE.md` 中的检查。
- 折叠能力层只提供 Flutter 侧的几何抽象与布局限幅；普通设备自动退化，真实三折叠设备的面板变化、铰链姿态仍待 Android/三折叠真机验收。HarmonyOS 原生工程中的折叠窗口接入尚未实现。
- `50k` 压力档主机关联结果受共享主机波动影响，同机 round6 对照与原始输出须一起阅读；不得把主机 WidgetTester 耗时写成真机帧率。
- 桌面双列网格为定高懒加载实现（336dp）；当前自动化已覆盖普通字号的长标题/两行备注，但极端系统大字体下的桌面网格尚未纳入真机验收。
- 平板编辑侧边面板通过不透明滑入路由实现，背景为统一遮罩而非实时首页画面，这是为了保持单一 onstage 语义树、避免底层首页同名文本与按钮重复进入读屏/测试查找。