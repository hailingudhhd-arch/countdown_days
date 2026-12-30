# 设备能力架构与自适应显示引擎（第十轮）

第十轮把“设备识别”和“布局决策”拆成两条单向链路，页面只消费布局方案，不读取品牌、机型或固定分辨率：

```text
DisplaySnapshot（窗口尺寸、DPR、文字缩放、内边距、viewInsets、DisplayFeature、折叠快照）
  → DeviceCapability.resolve()
      ScreenCapability  : standardSlab / wideSlab / largeDisplay
      FoldCapability    : innerDisplay / outerDisplay / dualPanel / triplePanel / posture
      WatchCapability   : round / square / small-screen / cover
      WindowCapability  : multiWindow / splitScreen / resizableWindow
  → DisplayTopology.fromCapability()
      DisplayPanel(primary/inner/outer)、面板分配、折痕安全区、
      verticalCreaseGap/horizontalCreaseGap、tabletop 判定
  → WideSlabLayout.detect()
      阔直板宽高比/逻辑尺寸/可用窗口/多窗口判定、卡片宽度、内容宽度、网格列与间距
  → ResponsiveLayout
      AppBreakpoints 高度门槛、单栏/双栏/三栏、导航与详情宽
  → FoldableCapabilityScope（Flutter 折叠几何包装）
  → AdaptiveDisplayEngine.resolve() → AdaptiveDisplayPlan
      single / dual / triple 面板模式、list/detail/timeline 列、折痕间距、
      回退条件（面板不足、tabletop、高度不足、可用宽不足）、goldenSlug
  → CountdownHomeScreen / CountdownEditorScreen
```

## 1. 统一设备能力

| 文件 | 职责 | 不做什么 |
| --- | --- | --- |
| `lib/app/device_capability.dart` | 汇总屏幕、折叠、手表、窗口能力；`outer` 外屏强制 `panelMode=none`；手表小屏按最短边 <220 判定 | 不读取机型名、不走 Android Build 品牌分支 |
| `lib/app/display_topology.dart` | 从能力生成独立面板列表和折痕安全矩形；`panelAt/intersectsCrease/safeContentRects` | 不决定组件样式 |
| `lib/app/wide_slab_layout.dart` | 阔直板横竖方向识别（最短边 400–600、长宽比 1.25–1.85、可用窗口阈值）、内容最大宽、卡片最大宽、网格列数与间距、动态 goldenSlug | 不直接绘制组件 |
| `lib/app/adaptive_display_engine.dart` | 把拓扑、折叠、宽直板与响应式布局合成 `AdaptiveDisplayPlan`，决定单/双/三栏及折痕避让间距 | 不在内部访问 Theme/MediaQuery，输入全部是值对象 |
| `lib/app/responsive_layout.dart` | 既有断点与高度门槛；接入 `wideSlab` 字段并保留 `withFoldPanelLimit` | 保留旧尺寸矩阵兼容 |

折叠与外屏的关键不变量：

- `FoldDisplayRole.outerDisplay` 即使几何快照含两个面板，也不得启用双面板。
- 三面板只在能力、拓扑、宽度（≥720）与高度均满足时启用；否则逐级回退到 dual/single。
- 折痕间距取 `max(topology.verticalCreaseGap, 12)`，列表/详情/时间线列之间用 `plan.paneGap`，避免重要文字和按钮落在折痕。
- 设备形态切换只重建 `LayoutBuilder` 下的内容树；编辑页路由与表单状态由 `CountdownEditorScreen` 保持，Widget 测试验证从 1024×1366 展开态切到折叠态时输入文本不丢。

## 2. WideSlabLayout（阔直板）

| 判定输入 | 阈值/规则 | 说明 |
| --- | --- | --- |
| 最短边 | `400 ≤ shortest ≤ 600` | 排除普通小手机与平板/大屏 |
| 长宽比 | `1.25 ≤ longest/shortest ≤ 1.85` | 区分 16:9 普通手机与 4:3 平板 |
| 可用窗口宽/高 | `≥360 / ≥320` | 分屏/小窗空间不足时退回普通布局 |
| 大屏 | `shortest ≥ 600` | 进入 largeDisplay，不当作阔直板 |

布局结果：普通手机 `pageHorizontal=20`、`contentMaxWidth=1720`、单列；宽直板竖屏 `pageHorizontal=16`、`contentMaxWidth=460`、卡片最大宽 440；宽直板横屏 `pageHorizontal=14`、`contentMaxWidth=760`、卡片最大宽 460、可用时双列网格（`gridColumnsFor`、`eventGridSpacing`）。宽直板首页有独立概览条 `wide-slab-overview-strip`（今日/最近事件/重要里程碑），不是把普通手机页面横向拉伸。所有判定仅用逻辑尺寸、宽高比和窗口可用区，不含品牌/机型白名单。

## 3. 大折叠与三折叠

- 双面板：`AdaptivePaneMode.dual`，`showDetailPane=true`；列表 + 详情并排，默认选中首条或已选事件。
- 三面板：`AdaptivePaneMode.triple`，`showTimelinePane=true`；列表 + 详情 + 右侧时间线（`countdown-timeline-pane`，最多 24 条按目标时间排序）。
- 保留状态：首页滚动/筛选由已挂载的 `ScrollController`/`ValueNotifier` 持有；编辑器输入由独立路由 State 持有；尺寸变化不会重新 `initState` 整个页面。
- 已知取舍：事件数 ≥2000 时离开列表进入日历再返回列表会回到顶部，以避免超大列表深位置重建；小列表保留滚动位置。

## 4. 验证边界

主机 Widget 测试与 golden 只证明逻辑布局、列数、折痕间距、文本保持和渲染基准；**不能代替**真实三折叠/大折叠/阔直板/手表设备的折痕传感器、转轴姿态、窗口连续缩放、GPU 帧时间与触控体验验收。真机验收清单见 `docs/PLATFORM_ACCEPTANCE.md` 第 9 节。

## 第十一轮：统一能力快照与仲裁

- 新增 `lib/app/device_capability_snapshot.dart`，布局输入收敛为 `DeviceCapabilitySnapshot`：屏幕几何、窗口尺寸、铰链/折痕（DisplayFeature）、姿态、输入设备、系统特性、决策日志与指纹。
- 仲裁优先级固定为：`physicalDisplay`（物理显示/铰链/外接显示）> `systemWindow`（系统窗口/分屏/多窗口）> `windowMetrics`（窗口逻辑尺寸/方向）> `appLayoutPolicy`（应用布局策略）。同优先级保留先声明项并记录冲突，每个被覆盖决定均可在 `decisions` 中追溯。
- `AdaptiveDisplayEngine.resolve` 只消费快照生成 `AdaptiveDisplayPlan`，布局层不判断具体品牌或机型；`DeviceCapabilityHost` 监听 MediaQuery/metrics 实时更新，旋转/分屏/折叠/窗口拖动/外接显示器均递增 revision 并广播事件；`DeviceCapabilitySnapshotScope.maybeOf` 默认可订阅重建。
- 设备识别负责提供能力，布局引擎负责决定界面；Wear OS 使用独立 `WearLayoutPolicy`，不把手机 UI 缩小塞入手表。
