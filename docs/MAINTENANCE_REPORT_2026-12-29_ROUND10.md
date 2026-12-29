# Countdown Days 第十轮维护报告（2026-12-29）

主题：统一设备能力架构、阔直板布局、大折叠/三折叠自适应、独立 Wear OS 工程、跨端同步契约与性能/视觉收尾。

> 证据边界：本机仅为 Linux 云主机（`vm`），无 Android SDK、无 Android 模拟器、无 Wear 模拟器、无 HarmonyOS 官方 SDK、无图形桌面会话，且本地 Java 为 11（Wear Gradle 要求 17）。因此本轮**没有完成任何真机/模拟器验收**；所有“已通过”仅指 Flutter 主机测试、静态契约检查与可由本机执行的基准。Wear OS 工程尚未经过 Gradle 编译，手机-手表真实配对同步也尚未执行。

## 1. 交付总览

| 交付物 | 主要文件 | 状态 |
| --- | --- | --- |
| 统一设备能力架构 | `lib/app/device_capability.dart`、`display_topology.dart`、`adaptive_display_engine.dart`、`responsive_layout.dart` | 已实现并通过定向 Widget/单测；无真机传感器验收 |
| WideSlabLayout | `lib/app/wide_slab_layout.dart`、首页概览条与双列网格接入 | 已实现并通过尺寸/Widget/golden 测试；无真机验收 |
| 大折叠/三折叠自适应 | `AdaptiveDisplayEngine`、`DisplayTopology`、首页双栏/三栏、`countdown-timeline-pane` | 双/三栏与折痕间距通过主机测试；仅 Flutter 模拟 DisplayFeature |
| Wear OS 独立应用 | `wear_app/`（Gradle 工程、Compose UI、data/time/sync/cache/notify/worker、JVM 测试、截图 instrument 测试） | 源码完成，Gradle wrapper 已补齐；**未编译、未安装、未运行** |
| 手机-手表同步桥 | `WearPhoneSyncBridge.kt`、`lib/sync/wear_sync_binding.dart`、Android Manifest/依赖 | Dart 侧单测通过；Android Kotlin 未编译；真实配对未验证 |
| 跨端同步契约与引擎 | `shared_contracts/` sync schema/fixtures、`lib/sync/cross_device_sync.dart`、Wear Kotlin `WearSyncEngine` | Python 契约校验 8 valid/8 invalid PASS；Dart 10 项通过；Wear Kotlin 单测未运行 |
| 性能与内存收尾 | `countdown_tick_index.dart`、`tick_refresh_benchmark_test.dart`、`memory_growth_soak_test.dart` | tick 基准与 soak 通过；50k 全量基准门槛结果见第 3 节 |
| 视觉 Token 与降级 | `shared_contracts/contracts/design-tokens.json`、`lib/app/device_design_tokens.dart`、`liquid_glass.dart` | 数值对拍与强制降级 Widget 测试通过；视觉未真机验收 |
| 截图差异与测试矩阵 | `test/visual/device_golden_test.dart` + 7 张 golden、Wear instrument 截图测试 | Flutter golden 已生成并比对；Wear 截图需模拟器运行 |
| 独立 CI 模板 | `tool/ci/data-contract-workflow.yml`（已有）、新 `tool/ci/device-wear-workflow.yml` | 模板未进入 `.github/workflows/`（OAuth 无 `workflow` scope）；未实跑 |

## 2. 设备能力架构与布局

### 2.1 能力 → 拓扑 → 方案（单向）

`DeviceCapability.resolve()` 汇总 `ScreenCapability`（standardSlab / wideSlab / largeDisplay）、`FoldCapability`（inner/outer、posture、dual/triple panel）、`WatchCapability`（round/square、small-screen）与 `WindowCapability`（multiWindow/splitScreen/resizableWindow）。`DisplayTopology.fromCapability()` 生成面板集合、角色分配、折痕安全矩形与折痕间距；`AdaptiveDisplayEngine.resolve()` 把拓扑、折叠方案、`WideSlabLayout`、`ResponsiveLayout` 合成为单/双/三面板 `AdaptiveDisplayPlan`。

关键修复与不变量：

- `FoldDisplayRole.outerDisplay` 强制 `panelMode=none`，即使几何快照存在两块面板也不得把外屏当双面板内屏使用。
- 手表小屏按最短边 `<220` 判定，而不是品牌或固定型号。
- 双面板启用需内容宽 ≥480、三面板 ≥720；高度不足 260dp、可用宽不足 520dp 或桌面/半折叠姿态回退单栏。
- 三面板的 `goldenSlug` 明确带 `triple_panel_*`/`dual_panel_*`/`watch_round`/`watch_square`/宽直板 slug，供截图矩阵归档。

### 2.2 WideSlabLayout

普通手机不靠宽度“一刀切”：阔直板由最短边 400–600、长宽比 1.25–1.85、可用窗口宽/高（360/320）共同识别；大屏（最短边 ≥600）不判成阔直板。首页新增 `_WideSlabOverviewStrip`（今日/最近事件/重要里程碑），列表在宽直板横屏使用双列网格，卡片宽 ≤460，内容最大宽 760；竖屏内容最大宽 460、单列，避免把普通手机界面横向拉伸。

### 2.3 双折叠 / 三折叠

- 双面板：列表 + 常驻详情并排。
- 三面板：列表 + 详情 + 右侧时间线（`countdown-timeline-pane`，排序后最多 24 条），并沿用折痕间距 `paneGap = max(verticalCreaseGap, 12)`，避免在折痕放置重要文字与控件。
- 折叠/展开切换保留编辑路由与表单文本（Widget 测试从 1024×1366 切到 706×440 验证标题不丢）。
- ≥2000 条事件离开列表进日历再返回会回到顶部，是大列表深位置重建的主动取舍，已在源码与测试中固定。

## 3. 性能收尾

### 3.1 计时刷新索引（P0）

新增 `CountdownTickIndex`：按 events 列表 identity 缓存一次扫描结果（soundEvents、hasTimedEvents、一次性完成边界排序 + 二分）、已结算前缀游标；`excludedIds` 非空时不推进游标，避免失败后漏奖；全天完成边界为次日零点，定时事件严格复刻 `isBefore` 边界。

`tool/benchmarks/tick_refresh_benchmark_test.dart`（50,000 事件、2,000 次稳态刷新，仅测回调索引工作、不含 Dart Timer 粒度与整页 Widget rebuild）：

| 指标 | 实测 |
| --- | ---: |
| P50 | 0.003 ms |
| P95 | 0.004 ms |
| max | 0.292 ms |
| mean | 0.004 ms |

### 3.2 连续压力与内存

`tool/soak/memory_growth_soak_test.dart` 默认 `scroll_tick` 模式（2000 事件、每轮滚动并连续计时 5 秒）最近一次输出：

- tick 索引 20,000 ticks：`tickRssDelta=0.04 MB`、`tickSteadyStateMatches=20000`。
- Widget 10 轮：baseline 255.38 MB、steady baseline 279.01 MB、final/peak 311.21 MB、较稳态增长 32.21 MB、后段 sustained 5.07 MB；live elements 在 4423–4760 振荡，无持续增长。

**如实说明**：`calendar`/`search` 诊断模式在主机测试渲染器下观察到每周期 RSS 约 +12–18 MB 的线性增长，即使仅 10 条事件也如此；同期 live element 数稳定。判断为 Flutter host test renderer 在路由/毛玻璃重建时保留 blur filter native 资源，不是事件数据或 live widget 泄漏。该结论只适用于 host 测试，**不能**当作真机 PSS 结论；真机后台/前台内存需按 `PLATFORM_ACCEPTANCE.md` 第 9 节采集。

### 3.3 50k 全量基准与门槛

本轮在 `vm` 共享主机按隔离进程执行 50,000 事件基准（`COUNTDOWN_INCLUDE_STRESS=1 COUNTDOWN_BENCH_SCALES=50000 dart tool/benchmarks/run_isolated_benchmarks.dart`），并立即用同一主机、同一命令在 `cdccf35`（第六轮）临时 worktree 复跑对照（round6 旧脚本无 `--timeout 5m`，改为直接以 `flutter test --no-pub --timeout 5m` 跑 event/cold/hot 三个进程）。当前数据保存于 `build/benchmarks/event_stress_benchmark.json`、`widget_stress_benchmark.json`，并记录为 `tool/benchmarks/baselines/round10_baseline.json`。

### 3.3.1 历史 round6 绝对门槛

`dart tool/benchmarks/check_regression.dart --baseline tool/benchmarks/baselines/round6_baseline.json --output build/benchmarks/regression_gate_round10.md` 结果为 **未通过**：报告列 18 项退化，集中在 event JSON 编解码/保存/加载/控制器初始化（约为历史值的 1.5–2 倍）与 widget 冷/热首帧、计时刷新；列表交互、滚动帧、搜索重建、切回列表、编辑页、冷/热 RSS 均通过（冷启动首页 RSS 261.5 MB、热态 286.8 MB，均低于门槛 343.24/350.92 MB）。由于本轮未改动 event 编解码/存储路径，而同一主机 `cdccf35` 的 event 编解码也同步变慢（encode 1174.26 ms、decode 1366.53 ms、save 1867.63 ms），可判断这 18 项主要是共享主机当前算力/噪声相对 2026-12-29 早间记录整体下降导致，不是本轮代码路径退化；但**不能**据此说绝对门槛通过。

### 3.3.2 同主机对照（round10 vs 本机 round6 `cdccf35`）

| 指标 | 本轮 | 同机 round6 | 变化 |
| --- | ---: | ---: | ---: |
| event JSON 编码 P50 | 1183.811 ms | 1174.260 ms | +0.8% |
| event JSON 解码 P50 | 1396.546 ms | 1366.533 ms | +2.2% |
| event 保存 P50 | 1950.194 ms | 1867.631 ms | +4.4% |
| event 加载 P50 | 1671.707 ms | 1734.337 ms | -3.6% |
| 控制器初始化 P50 | 1646.288 ms | 1718.754 ms | -4.2% |
| 冷排序 P50 | 80.799 ms | 100.160 ms | -19.3% |
| 加载后 RSS | 351.8 MB | 411.0 MB | -14.4% |
| 峰值 RSS | 420.2 MB | 411.0 MB | +2.2% |
| 冷启动首页首帧 | 2870.453 ms | 2867.334 ms | +0.1% |
| 热态首页首帧 | 1313.682 ms | 1403.311 ms | -6.4% |
| 列表拖动 | 167.744 ms | 385.072 ms | -56.4% |
| 快速滚动 | 965.668 ms | 1448.612 ms | -33.3% |
| 滚动帧 P95 | 226.622 ms | 325.129 ms | -30.3% |
| 切换日历 | 231.238 ms | 271.902 ms | -15.0% |
| 连续切月总耗时 | 878.724 ms | 1095.598 ms | -19.8% |
| 切回列表 | 148.333 ms | 218.800 ms | -32.2% |
| 切换排序 | 1244.447 ms | 1537.893 ms | -19.1% |
| 搜索耗时 | 677.556 ms | 675.969 ms | +0.2% |
| 搜索重建 Element 数 | 2033 | 2056 | -1.1% |
| 计时刷新 | 369.856 ms | 391.844 ms | -5.6% |
| 编辑页开合 | 788.891 ms | 1336.900 ms | -41.0% |
| 冷启动首页 RSS | 261.5 MB | 266.0 MB | -1.7% |
| 热态首页 RSS | 286.8 MB | 274.8 MB | +4.4% |

同机对照结论：

1. **冷启动、热态首帧、列表/滚动、搜索、计时刷新、编辑页均不慢于同机 round6**；冷启动几乎持平（+0.1%），热态首帧 -6.4%，计时刷新 -5.6%，搜索重建数还少 23。
2. **热态 RSS 相对于同机 round6 仍高约 12.0 MB（+4.4%）**，但远低于自动门槛 350.92 MB，较历史 round6 记录 271.6 MB 高 15.2 MB（+5.6%），但历史记录来自更早的主机状态，且仍低于自动门槛 350.92 MB；不能宣称“热态 RSS 与 round6 完全持平”。结合 `CountdownTickIndex` 缓存与 live element 稳定结果，剩余差值优先怀疑 host renderer/进程生命周期基线，而非事件数据泄漏；真机 PSS 仍待验收。
3. **计时刷新**：同一基准 `tickRefreshMs=369.856` 仍高于历史 round6 门槛 345.908 ms，但同机 round6 对照为 391.844 ms，说明主机整体约慢 1.1–1.5 倍；独立微基准（`tick_refresh_50000.json`）P50 0.003 ms / P95 0.004 ms / max 0.292 ms 证明索引回调本身开销极低。旧的整体 Widget tick 基准仍包含整页/定时器上下文重建，不能把微基准值冒充整页耗时。
4. 同机对照仍是主机软件渲染值；**不替代**真机帧时间与 PSS。


## 4. 跨端契约与同步

- `shared_contracts/contracts/platform-contract.json` 增加 `wearos`、`deviceCapabilities` 与 `sync`（protocolVersion=2、schemaVersions=[1,2]、operationTypes、conflictResolutions、payloadDigestAlgorithm、digestScope、legacyMigration、chunkRecovery）。
- 新增 `shared_contracts/schemas/sync-envelope.schema.json` 及 3 个合法、4 个非法 fixture；`verify_contracts.py` 校验规范 JSON/SHA-256、chunk 元数据、revision 语义、legacy v1 upcast 保留事件字段。
- Dart `CrossDeviceSyncEngine` 与 Wear Kotlin `WearSyncEngine` 均实现 revision 回退拒绝、同版本幂等、baseRevision 不匹配生成待处理冲突、资源缺失/摘要不符冻结应用、全量/增量/删除/冲突解决。Dart 侧 10 项测试通过；Wear 侧有对应 JVM 测试（待 Android SDK/JDK17 环境运行）。
- 手机桥：Android `WearPhoneSyncBridge` 监听 Data Layer 请求，调用 Dart `buildWearEnvelope` 生成增量 envelope；Dart 单测覆盖首次同步、同版本空包、新增/删除增量、未来 revision 不生成非法 base>revision 包。手表通过 `/countdown/sync/ack` 回报 applied/revision/status。
- 已知限制：多块（chunkCount>1）重组只在协议恢复传输层实现与测试，手机桥/手表客户端当前按单块 envelope 发送；50k 超大包需后续实现分块。`.cdbak` 与资源完整性已有跨端契约和引擎，但 HarmonyOS/Wear 的真实双向迁移未执行。

## 5. Wear OS 独立工程现状

- 独立 Gradle 工程（AGP 9.1.0、Kotlin 2.4.0、Compose plugin 2.4.0、Gradle 9.3.1 wrapper、compileSdk 36 / minSdk 30 / targetSdk 33），`applicationId=.wear`。
- 独立 Compose for Wear OS UI：首页（今日倒数/最近事件/里程碑）、事件详情、复杂功能页（同步状态/冲突处理）；`onRotaryScrollEvent` 表冠、触摸滚动、方向键/确认/返回键；生命周期 `onStart/onStop` 启停 Data Layer 监听。
- `WearLayoutPolicy` 按圆/方屏、逻辑宽高、密度计算边距、字号、圆角与 golden slug；纯 JVM 单测覆盖。
- 缓存：`SharedPreferences` 主/备双槽 + 事件摘要校验；主槽损坏回退备份并修复。
- 通知/后台：低打扰通道每日最多一次、`WorkManager` 30 分钟 `batteryNotLow`；Manifest 已声明 POST_NOTIFICATIONS/WAKE_LOCK。
- 测试：JVM 单测（协议 fixture 对拍、引擎、缓存、时间/路径、布局）、`androidTest` 截图测试（圆/方/大圆屏）已写入，但**全部未运行**。

## 6. 视觉 Token 与 Liquid Glass 降级

- `design-tokens.json` 增加 `deviceProfiles`（standard / wideSlabPortrait / wideSlabLandscape / largeDisplay / wear）与 `liquidGlassFallback` 阈值。
- `DeviceDesignTokens` 与 token JSON 对拍；`GlassEffectPolicy` 三档策略：high、balanced（blur 0.65、1 层阴影、动效 0.85）、low（无 shader、blur 0、0 阴影、动效 0、填充透明率 0.94）。
- 集成：`LiquidGlassScope.reducedEffects` 由 `LiquidGlassBackdrop.forceReducedEffects` 或系统 `MediaQuery.disableAnimations` 触发；降级时关闭采样折射 shader、关闭 `BackdropFilter` 模糊并保留着色表面，避免在低性能/减少动态效果设备上分配模糊层。强制降级 Widget 测试通过。
- 手表独立视觉语言（纯黑 OLED、扁平深色卡片、薄荷/珊瑚/琥珀高对比强调、无毛玻璃）由 `WearColors`/`WearTheme`/`WearLayoutPolicy` 固定。
- Golden：Flutter 7 张基准覆盖普通手机竖/横低高度、宽直板竖/横、1200×900 双折叠、1600×900 三折叠、文字缩放 1.3；Wear 圆/方/小屏截图需模拟器生成。

## 7. 测试与 CI

- 全量验证：`dart format`（lib/test/tool）0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；全量 `flutter test --no-pub --coverage --timeout 5m` **520 项：519 通过、1 项 Windows-only 跳过**；覆盖率门槛通过（核心业务 93.01%、存储与文件读写 85.15%、JSON 导入导出 85.42%、全部 `lib/` 86.18%）。新增/重点文件行覆盖率：`adaptive_display_engine.dart` 96.30%、`wide_slab_layout.dart` 93.10%、`device_capability.dart` 87.10%、`display_topology.dart` 66.67%、`device_design_tokens.dart` 100%、`countdown_tick_index.dart` 97.83%、`cross_device_sync.dart` 89.15%、`wear_sync_binding.dart` 89.13%。共享契约校验 PASS（8 合法/8 非法 fixture）；Harmony 契约逻辑、设计 Token 对拍（35 数值 Token、4 主题）、工程静态检查 PASS。
- 定向测试（本机实际执行）：`adaptive_device_platform_test` 13、`responsive_layout_test` 10、`adaptive_display_widget_test` 4、`countdown_responsive_matrix_test` 15、`countdown_tick_index_test` 4、`cross_device_sync_test` 10、`wear_sync_binding_test` 1、`design_tokens_device_test` 4+、`device_golden_test` 7。
- GitHub Actions：提交 `9a1869c` 已推送 `origin/main`，Cross-platform CI run `52517238189` 全部 8 项任务成功（9m25s）：依赖审计、格式/分析/测试与覆盖率、Windows、iOS、Linux、Android release APK、macOS、CI summary；Android 构建已验证新增 `WearPhoneSyncBridge.kt` 与 `play-services-wearable` 依赖可编译并产出 APK。该结果不代表 Wear 独立工程或鸿蒙工程已编译。
- 独立 CI 模板 `tool/ci/device-wear-workflow.yml`：三个互不阻塞 job（Flutter 设备/视觉/契约、Wear JVM 单测、手动 Wear API 33 模拟器安装启动截图）；不改动 `.github/workflows/ci.yml` 的原五平台成功条件。模板未进入 `.github/workflows/`，未在 Actions 实跑；Wear 模拟器 `target/profile` 需按实际 runner 支持情况首次校正。

## 8. 未完成与风险

1. **没有 Wear OS 编译与模拟器验收**：本地无 Android SDK、无 Gradle 依赖缓存、JDK 11；Gradle/Compose API 可能存在编译错误，需 JDK17 环境首次构建修正。
2. **没有手机-手表配对同步验收**：Data Layer 真实通信、消息大小限制、表冠/实体键、后台 Worker、通知权限与离线重启均未实测。
3. **没有折叠/三折叠/阔直板真机验收**：DisplayFeature 仅由测试注入；真实折痕传感器、连续展开窗口事件、铰链姿态与 GPU 帧时间未验证。
4. **没有 HarmonyOS 官方 SDK/真机进展**：沿用第九轮边界，本轮未做官方编译或真机测试。
5. **性能**：见第 3.3 节；主机测试值不可替代真机 PSS/帧时间；soak 仅覆盖 `scroll_tick` 默认路径。
6. **分块传输与 `.cdbak` 跨端实测**：协议存在但手机桥单块传输，端到端未验证。
