# Countdown Days 第十一轮维护报告：跨平台工程收敛

日期：2026-12-30  
基线：`main` 分支上一提交 `e5a636b`（第十轮文档提交；代码提交 `9a1869c`），本轮改动在其上完成。  
主题：设备能力仲裁层、跨端数据一致性、50k 内存治理、真实设备验证矩阵、Wear OS / HarmonyOS 收敛、设计 Token、Debug 性能诊断中心、跨语言兼容性实验室。

> 结论先行：**本轮完成的是工程底座与可复核的本地验证，不是五平台真机/模拟器验收完成。** `flutter analyze` 0 问题，Flutter 全量测试 558 项中 557 项通过、1 项 Windows-only 跳过；Python/Dart/JS-ArkTS 兼容向量、共享契约、设计 Token 与 OpenHarmony 公共 SDK 预检通过。Wear OS Gradle 编译/模拟器、官方 HarmonyOS SDK/签名/真机、五平台实际运行时证据在本主机受环境限制全部未完成，下文逐项标明，不把测试或构建预检写成运行验收。

## 1. 统一设备能力仲裁层（P0）

### 1.1 实现

- 新增 `lib/app/device_capability_snapshot.dart`：
  - `CapabilitySource` 固定优先级：`physicalDisplay` > `systemWindow` > `windowMetrics` > `appLayoutPolicy`。
  - `CapabilityClaim<T>` / `CapabilityArbiter.choose`：同优先级保留先声明来源并记录冲突；`CapabilityDecisionRecord` 保留每个能力的选中来源、被覆盖来源与冲突列表。
  - `DeviceCapabilitySignals` / `DeviceCapabilityInput.fromMediaQuery`：聚合屏幕几何、窗口尺寸、padding/viewInsets/displayFeatures、输入能力（touch/mouse/stylus/keyboard 推断）、系统特性（低功耗/减少动画/外接显示/多窗口）。
  - `DeviceCapabilitySnapshot`：统一输出 `capability`、`foldSnapshot`、`DisplayTopology`、window/display/physicalSize、orientation、textScale、inputs、features、decisions、fingerprint；提供 `toDiagnosticJson()`。
  - `DeviceCapabilityTracker`：revision 只在指纹变化时递增，记录 32 条变更历史并广播 `DeviceCapabilityChangeEvent`（rotation / windowResize / splitScreen / fold / externalDisplay 等）。
  - `DeviceCapabilityHost` + `DeviceCapabilitySnapshotScope`：监听 `didChangeMetrics`，在构建期同步 MediaQuery 快照并在帧后通知依赖者；本轮修复了两个关键问题：注入 tracker 时 Host 不更新快照、`maybeOf` 默认不订阅导致依赖者不重建。
- `AdaptiveDisplayEngine.resolve` 统一先经 `DeviceCapabilitySnapshotArbiter` 生成快照，布局层只消费快照/能力，不读取品牌或具体机型；`AdaptiveDisplayPlan` 携带 `snapshot`。
- `app.dart` 在 `FoldableCapabilityHost` 外层注入 `DeviceCapabilityHost`；首页与编辑页传入实时快照。

### 1.2 测试

- `test/app/device_capability_arbiter_test.dart`（12 项）：来源优先级、同优先级冲突、物理显示覆盖 systemWindow、systemWindow 覆盖 windowMetrics、multi-window/split 推断、指纹包含输入/系统能力、引擎快照一致、旋转/窗口拖动/分屏/折叠展开/外接显示器切换、未变化不递增 revision。
- `test/app/device_capability_host_test.dart`（1 项 Widget 测试）：运行中旋转 `tester.view.physicalSize` 后 tracker revision 递增、snapshot 尺寸更新、依赖者收到新 snapshot，并记录 rotation + windowResize。
- 定向回归：capability 相关 32 项全部通过。

## 2. 跨端数据一致性与同步冲突机制（P0/P1）

### 2.1 协议与引擎

- `cross_device_sync.dart`：
  - `SyncEventRevision { revision, deviceId, updatedAt }`：每个事件独立逻辑时钟。
  - `SyncTombstone { eventId, revision, deviceId, deletedAt }`：保留删除墓碑，防止长期离线设备复活已删除事件。
  - `SyncEnvelope` 增加 `eventRevisions` 与 `tombstones`（缺省空，兼容旧数据）；`schemaVersion >= 2` 的 payload digest 纳入两者，`schemaVersion=1` 保持旧摘要范围并可通过 `upcastToCurrent()` 迁移。
  - `CrossDeviceSyncEngine.apply`：
    - 全局 baseRevision 不一致仍先产生 pending 冲突，不覆盖本地。
    - 事件级比较：低 revision 拒绝；相同 revision 且 canonical JSON 不同则报冲突并冻结；不同事件互不影响。
    - 删除与编辑冲突：本地事件 revision 高于墓碑时保留本地并报冲突；较新墓碑删除事件并保留墓碑。
    - 旧版 `deletedEventIds` 合成墓碑；无显式 per-event revision 的事件面对墓碑按 0 时钟处理，避免旧快照复活。
    - 过期 `fullSnapshot` 不删除本地更高 revision 的事件。
    - 同一 envelope 中重复 `opId` 只应用一次；`restore/upsert/delete/complete` 统一按事件 revision 检查。
    - `SyncApplyResult` 增加 `eventRevisions`/`tombstones`，`OfflineSyncQueue.acknowledgeOperations` 幂等确认，`SyncRetryPolicy` 指数退避 1s–5min、最多 6 次。
- `shared_contracts`：更新 `sync-envelope.schema.json`、`platform-contract.json`、`verify_contracts.py`、两个 v2 合法 fixture（加入 eventRevisions/tombstones 并重算摘要）；非法 fixture 仍能作为结构样本被拒。
- Wear Kotlin：`WearModels.kt` 增加 `WearEventRevision`/`WearTombstone` 并持久化到 `WearCacheSnapshot`；`WearSyncProtocol.kt` 解析/序列化/摘要对齐；`WearSyncEngine.kt` 加入与 Dart 对齐的事件级冲突、墓碑、旧 deletedEventIds 兼容、重复 opId 幂等与冲突保留；`WearCompatVectorsTest.kt` 增加共享向量测试源码。**本机没有 JDK 17/Android SDK，未执行 Gradle 编译或 JVM 测试。**

### 2.2 测试

- 新增 `test/sync/sync_conflict_resolution_test.dart`（8 项）：三设备同 revision 编辑冲突、不同事件独立时钟、离线删除 vs 在线编辑冲突、较新墓碑删除并保留墓碑、长期离线不复活、过期 fullSnapshot 不删本地新编辑、重复 opId 幂等、重试退避与 ack 幂等。
- 原 `test/sync/`（11 项）全部通过；`flutter analyze` 无问题。

## 3. 50k 内存治理与分页（P0）

### 3.1 生命周期统计与分页

- 新增 `lib/features/countdowns/domain/event_lifecycle_tracker.dart`：统计 generation/liveCount/peakLiveCount/createdTotal/releasedTotal/mutations/lastReason，不持有旧事件引用。
- `CountdownController` 在 load/import/importRollback/fullBackupRestore/mutation/mutationRollback 路径记录生命周期；新增 `eventLifecycleSnapshot` getter。
- 新增 `lib/features/countdowns/domain/event_paging.dart`（`EventPager`，初始 60 条、每次 +60）；首页只渲染分页前缀，搜索/筛选/排序变化重置，List/Grid 追加“再加载 visible / total”入口（key `countdown-load-more`）。
- 测试：`event_paging_test.dart` 4 项、`event_lifecycle_test.dart` 2 项通过。

### 3.2 1k / 10k / 50k 内存曲线（主机 RSS，非真机 PSS）

- 工具：`tool/benchmarks/memory_curve_benchmark_test.dart` + `run_memory_curve.py`；每个规模独立 `flutter test` 进程，16 cycles，记录搜索/排序/筛选耗时、RSS 曲线、生命周期和 imageCache 统计，原始结果归档 `docs/benchmarks/round11/memory_curve.json`。
- 结果（2026-12-30，本 Linux 主机）：

| 规模 | 采样前 RSS | 前半均值 | 后半均值 | 后半-前半 | 线性斜率/cycle | 搜索 P95 | 排序 P95 | 筛选 P95 | 控制器 live/peak/created |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | --- |
| 1,000 | 85.578 MB | 85.956 MB | 87.949 MB | +1.994 MB | +0.249 MB | 0.942 ms | 0.018 ms | 3.024 ms | 1000 / 1000 / 1000 |
| 10,000 | 92.793 MB | 99.089 MB | 102.811 MB | +3.721 MB | +0.541 MB | 2.308 ms | 0.178 ms | 9.627 ms | 10000 / 10000 / 10000 |
| 50,000 | 120.309 MB | 123.908 MB | 125.942 MB | +2.034 MB | +0.236 MB | 6.837 ms | 0.654 ms | 29.204 ms | 50000 / 50000 / 50000 |

- 解释与限制：
  - 生命周期统计显示三档均无事件对象残留累积（live = peak = created = n，released = 0；控制器只做一次 load 替换），imageCache 为 0 张/0 B，音频会话不持有事件级缓存。
  - RSS 在 10k 后半段出现平台期（最后多个采样点相同），但主机 RSS 仍呈小幅正斜率（约 0.24–0.54 MB/cycle），符合 Dart/allocator 堆水位与测试宿主渲染缓存的慢漂移；**这是主机 RSS，不能当作 Android/iOS 真机 PSS 结论，也不能声称内存零增长**。真机 PSS 与连续压力曲线仍需在设备上复测。
  - 搜索/筛选耗时仍随规模近线性增长（排序因结果集小保持低耗时）；分页只降低列表构建量，不改变全量内存中的事件对象数。

### 3.3 缓存与离屏对象审计

- 封面：`memorySafeImageProvider` 统一用 `ResizeImage(fit)` 限宽 720、高 540；背景 1024×640；`configureMemorySafeImageCache` 将 Flutter imageCache 上限收紧到 48MB（Windows 12MB）；`releaseCachedImagesUnderMemoryPressure` 清空缓存与 live images。
- 音频：`GlobalCountdownAudioSession` 全程只保留一个 `CountdownAudioPlayer`，切换曲目先取消旧订阅；调试计数器暴露创建/播放/停止次数。
- 离屏列表：首页使用分页前缀 + Sliver/ListView/GridView 懒构建；无额外全局事件列表副本（控制器缓存仅排序索引，随数据替换失效）。
- 未发现明显重复持有同一封面/音频的全局 Map；主要风险仍是不同尺寸的 `ResizeImage` 变体可能另占解码缓存，已由 imageCache 上限约束并在诊断中心暴露 currentSizeBytes/liveImageCount。

## 4. 五平台运行时验证矩阵与证据校验（P0，受环境阻塞）

- 新增 `tool/verification/runtime_evidence.py`：校验 manifest 的 `schemaVersion`、五平台覆盖、状态枚举、commit、environment、launchLog、步骤日志、PNG 魔数与尺寸、artifacts SHA-256；`passed` 缺任一证据即拒绝，`blocked/failed/not_run` 必须有 reason。
- 新增 `tool/verification/assemble_manifest.py` 与 `tool/verification/README.md`；新增 `tool/ci/runtime-five-platform-workflow.yml` 模板（Android 模拟器、iOS 模拟器、Windows、Linux Xvfb、macOS 各自构建/启动/截图/日志/环境/manifest 校验），独立于 `ci.yml`，待 `workflow` scope 激活。
- 本机事实：`docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 五个平台全部 `blocked`：
  - Linux：`flutter build linux --debug` 失败，缺 `clang++` 与 GTK3 开发头（日志 `linux_build_attempt.log`）；无已构建二进制，无法用 xvfb 启动。
  - Android：无 Android SDK/adb/模拟器；iOS/macOS：非 macOS 主机无 Xcode；Windows：非 Windows 主机。
- 因此**五平台运行时验收项本轮没有通过项**；工作流模板与校验器只降低后续补证据成本，不替代真实截图/日志。

## 5. Wear OS 独立交互（P1，源码完成但未编译/运行）

- 基于第十轮 `wear_app/`：圆/方屏 `WearLayoutPolicy`（padding、字号、圆角、compact、goldenSlug）、今日核心倒数卡片、最近事件列表与里程碑、复杂功能/同步页、触摸滚动、旋转表冠、实体按键（DPAD/Back/Center/Right）、离线缓存与同步冲突展示。
- 本轮新增“最近事件快速切换”条：`WearQuickSwitch.resolve` 纯逻辑 + `QuickSwitchRow` 横向芯片，点击可在首页今日卡快速切换最近事件，不必离开首页；新增 JVM 单测源码（`WearTimeAndLayoutTest`）。
- `tool/ci/device-wear-workflow.yml` 模拟器模板扩展为 round/square 矩阵，包含安装、启动、首页截图、切断网络后强制停止再启动的离线截图与 logcat 采集。
- 限制：本机只有 JDK 11、无 Android SDK/模拟器，未运行 Gradle 编译、单元测试、connectedAndroidTest 或模拟器截图；**Wear OS 验收仍为未验证**，新增 Kotlin 改动未经编译器校验。

## 6. HarmonyOS 与跨端契约向量（P1）

- 本轮新增 `harmony_app/scripts/verify_compat_vectors.mjs`（JS/ArkTS 兼容侧）校验 8 个 canonical/SHA-256 向量、4 个日期语义向量及 sync payload 摘要；已实际执行通过。
- 共享契约扩展到 sync v2 eventRevisions/tombstones 与 design token v2 后，重新运行 `harmony_app/scripts/verify_design_tokens.mjs`（89 个数值 token、4 主题）与 `verify_contract_logic.mjs` 通过。
- 重新执行 `harmony_app/scripts/run_openharmony_preflight.sh`：OpenHarmony 5.0.3.135 公共 SDK + hvigor 编译成功，产出未签名 `entry-default-unsigned.hap`（sha256 `9c04aefd210afa667fd0ebb89cb864c992832eff6c606cda7786b79e4492fb74`；`signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false`）。
- **未完成**：官方 HarmonyOS SDK 编译、HAP 签名与真机安装、Stage 生命周期/通知授权/AVPlayer 音频焦点/折叠窗口/.cdbak 双向真机验证。OpenHarmony 预检 HAP 不等同于 HarmonyOS 官方验收。

## 7. 统一设计 Token 与无障碍（P2）

- `shared_contracts/contracts/design-tokens.json` 增补 `tokenSetRevision: 2`：spacingScale、typographyScale（display/headline/title/subtitle/body/caption/overline）、elevation（none/low/card/dialog/wear/scrim）、motionCurves（standard/emphasized/exit/linear/spring）、accessibility（高对比/减少动态/字体缩放范围/最小触控目标）以及各 deviceProfiles 的 shadowTier/motionCurve/minimumTouchTarget。
- 新增 `lib/app/unified_design_tokens.dart`（`UnifiedDesignTokens`、`TypeToken`、`ElevationToken`、`AccessibilityPolicy`）：字体缩放钳制 0.85–2.0、减少动态时长缩放到 0.01、高对比或手表关闭玻璃、各形态触控目标 48/40、阴影/动效选择；测试 `test/app/unified_design_tokens_test.dart` 3 项通过。
- HarmonyOS `DesignTokens.ets` 同步新增常量；`verify_design_tokens.mjs` 扩展到 89 个数值 token 并校验 motion curve 数组。
- 限制：视觉 token 已对齐数值，但真机字体缩放、高对比主题、减少动态效果与截图差异检测仍未在设备上验收；Wear 仍使用独立平铺 OLED 视觉，不照搬手机玻璃。

## 8. Debug 性能诊断中心（P2）

- 新增 `lib/app/performance_diagnostics.dart`：
  - `FrameTimingRingBuffer`（容量 240，记录 build/raster/total 的 P50/P95/P99/max，不保留旧帧）；`RssRingBuffer`（容量 120，趋势首尾/差值/min/max）。
  - `PerformanceDiagnosticsCenter`：`recordWidgetRebuild`、`recordOperation`、`recordFrame`、`timed`、`recordEventCount`、`imageCacheStats`、`audioStatsProvider`、`exportJson()`。
  - 编译开关 `COUNTDOWN_DIAGNOSTICS`（默认 false）+ `kDebugMode` 双重门禁；Release 下所有记录/attach 为 no-op，不注册回调、不启动内存定时器。
- 接入点：`app.dart` 挂载/卸载与音频统计 provider；首页/卡片重建计数；控制器 `load`/`exportFullBackup` 耗时与事件数记录；`GlobalCountdownAudioSession` 调试计数器。
- 测试 `test/app/performance_diagnostics_test.dart`（5 项）：Release 门禁、关闭时 no-op、环形缓冲边界与分位数、RSS 趋势、重建/操作/JSON 导出。

## 9. 自动化跨语言数据兼容性实验室（P2）

- 新增 `shared_contracts/fixtures/compat/` 与 `shared_contracts/scripts/generate_compat_vectors.py` / `verify_compat_vectors.py`：
  - 8 个 canonical/SHA-256 向量：带时区事件、全天事件、带里程碑/Unicode/换行/引号事件、store v2、备份 manifest、sync envelope、design tokens、canonical 特殊字符对象。
  - 4 个日期语义向量：+08 偏移、UTC、含里程碑偏移、负偏移；验证 epochMs、UTC ISO、dateKey、里程碑相对偏移。
  - 本轮实际发现并修正了设计 Token 中整数值浮点（`7.0`/`2.0`）导致的 Python/JS canonical JSON 差异（规范化为整数 `7`/`2`）。
- 对拍实现：
  - Python：`verify_compat_vectors.py` → PASS 12 checks；
  - JS/ArkTS 兼容侧：`harmony_app/scripts/verify_compat_vectors.mjs` → PASS 13 checks（含 sync payload digest）；
  - Dart/Flutter：`test/contracts/cross_language_compat_test.dart` 3 项通过；
  - Kotlin/Wear：`WearCompatVectorsTest.kt` 源码已加入，本机无 JDK17/Android SDK 未执行。
- 汇总：`tool/compat/run_compat_lab.py` 生成 `build/compat/lab_report.json`，归档 `docs/benchmarks/round11/compat_lab_report.json`；新增独立模板 `tool/ci/compat-lab-workflow.yml`。

## 10. 验证汇总与验收门槛对照

| 验收项 | 结果 | 说明 |
| --- | --- | --- |
| Flutter 静态分析 | 通过 | `flutter analyze --no-pub --fatal-infos --fatal-warnings`：No issues found，0 warning/error |
| 现有测试 | 通过 | `flutter test --no-pub`：558 项（557 通过、1 项 Windows-only 跳过）；`dart format --set-exit-if-changed` 0 改动 |
| 数据契约对拍 | 部分通过 | Python 12 checks、JS/ArkTS-compatible 13 checks、Dart 3 项通过；共享契约 9 合法/8 非法 fixture PASS，设计 Token 89 数值 + 4 主题 PASS，Harmony 静态检查 PASS；Kotlin 源码已就绪但本机未执行；未运行任何 HarmonyOS 原生契约单测 |
| 50k 性能 | 无未解释回归 | 本轮未重跑旧轮完整隔离基准；50k memory curve 搜索 P95 6.837ms、排序 0.654ms、筛选 29.204ms（主机 CPU，非真机） |
| 内存 | 有基准与趋势，有限解释 | 16 cycles 三档曲线归档；主机 RSS 正斜率 0.236–0.541 MB/cycle，真机 PSS 未测 |
| 设备形态动态变化 | 代码+定向测试通过，真机未验证 | 旋转/分屏/折叠/拖动/外接显示通过仲裁测试；Host 旋转 Widget 测试通过；无真实折叠/阔直板设备 |
| Wear OS | 未通过（源码） | 本机无 JDK17/Android SDK/模拟器，未编译/安装/运行 |
| HarmonyOS | 仅 OpenHarmony 预检通过 | 非官方 SDK/签名/安装/真机；官方验收未完成 |
| 五平台运行证据 | 未通过（全阻塞） | `docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 五平台 blocked；无合法运行截图/日志 |

## 11. 本轮文件与后续建议

- 核心新增/修改：`lib/app/device_capability_snapshot.dart`、`adaptive_display_engine.dart`、`app.dart`、`device_design_tokens.dart` 相关测试；`lib/app/performance_diagnostics.dart`、`lib/app/unified_design_tokens.dart`；`lib/features/countdowns/domain/event_paging.dart`、`event_lifecycle_tracker.dart`、`countdown_controller.dart`、`countdown_home_screen.dart`；`lib/sync/cross_device_sync.dart`；`shared_contracts/*`；`harmony_app/scripts/verify_compat_vectors.mjs`、`harmony_app/entry/src/main/ets/theme/DesignTokens.ets`；`wear_app/*/Wear*.kt`；`tool/benchmarks/*`、`tool/verification/*`、`tool/compat/*`、`tool/ci/*`；测试文件与 `docs/benchmarks/round11/*`。
- 后续优先级建议：在配备 JDK17 + Android SDK 的机器上先跑 Wear `testDebugUnitTest` 与 round/square 模拟器；在 macOS/Windows/Linux 桌面 runner 上运行 `runtime-five-platform-workflow.yml` 并用校验器验收；在真实 HarmonyOS 设备上完成官方 SDK/签名/安装；在真机复测 50k PSS、折叠/阔直板动态布局与截图差异。
