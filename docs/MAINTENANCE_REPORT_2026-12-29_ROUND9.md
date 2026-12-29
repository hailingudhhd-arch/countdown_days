# Countdown Days 第九轮维护报告（2026-12-29）

- 复核基线：`acd2567`（`feat: isolate responsive shell rebuilds and add HarmonyOS contract feasibility`，第八轮，CI #48 8/8 success）
- 本轮性质：只补第八轮复核指定的三个缺口，不新增产品功能：**P0 冷启动/搜索/计时刷新性能回归 → P1 HarmonyOS 原生编译流水线、三折叠原生接入与 `.cdbak` → P2 ArkUI 设计 Token 映射**。
- 执行环境：仅 `vm` Linux x86_64 云主机（Flutter `3.47.1` / Dart `3.13.1`，Node `22.24.0`，无 Android SDK、无桌面图形会话、无 macOS/iOS、无 HarmonyOS 官方 SDK/DevEco/hdc/真机）。本轮额外用公开 **OpenHarmony 5.0.3.135 (API 15) SDK + hvigor 5.16.2** 完成了 ArkTS 编译与未签名 HAP 打包，但它是 **OpenHarmony 预检，不是官方 HarmonyOS SDK 验收，也不是设备运行**。
- 状态：本地验证完成并提交推送后的 GitHub Actions 结果以对应 commit 的 Actions 页面为准。

## 1. 实施摘要

### P0：50k 事件性能回归修复（Flutter）

1. **冷启动首帧：移除详情按钮多余玻璃表面**
   - 根因定位：在 `countdown_home_screen.dart` 中，卡片操作区为新增的“查看详情”按钮再包了一层 `LiquidGlassCapsule`，每个胶囊都创建一个 `LiquidGlassSurface`；50k 隔离基准的初始帧中玻璃表面从 round6 的 32 个增加到 38 个。冷启动首帧比同机 round6 慢约 200–280ms。
   - 修复：详情按钮改为轻量 `IconButton`（`IconButton.styleFrom(foregroundColor: foreground, backgroundColor: foreground.withValues(alpha: 0.09))`），保留 `Key('countdown-details-${event.id}')`、tooltip `查看详情` 与 `Icons.article_outlined` 图标；交互与可访问性不变，不再创建额外 `LiquidGlassSurface`。
2. **搜索输入只重建工具栏与列表**
   - `_searchQuery` 底层改为 `late final ValueNotifier<String> _searchQueryNotifier`（保留 `String get _searchQuery => _searchQueryNotifier.value`）。
   - 主内容 `AnimatedBuilder` 内以 `ValueListenableBuilder<String>(valueListenable: _searchQueryNotifier)` 只包住 `_filteredEvents` 与 `_buildMainContent`；`_onSearchChanged`、`_clearSearch`、`_resetListFilters` 只更新 notifier，不再 `setState` 整个首页壳层；`initState` 初始化、`dispose` 释放。
   - 新增 Widget 回归测试 `search input rebuilds only toolbar and list, not shell or detail pane`，用 `Key('tablet-navigation-rail')`、`Key('home-pet-widget')`、`Key('countdown-detail-pane')`、`Key('create-countdown')` 保护外壳不重建。
3. **计时刷新扫描避免 50k 全量状态对象**
   - `CountdownEvent` 新增 `bool isCompletedAt(DateTime now)`（重复事件恒 `false`；全天按 `_calendarDate`；定时严格 `targetAt.isBefore(now)`，与 `statusAt(now).isPast` 一致）。
   - `_queueCompletionRewards` 在 `_queuedCompletionRewardIds` 与 `_inFlightCompletionRewardIds` 均为空时不再构建 50k 的 `eventIds` 集合；`hasEligibleReward` 与 `_processCompletedCountdownRewards` 改用 `isCompletedAt`，避免每个 tick 为 50k 事件构造完整 `CountdownStatus`。
   - 新增 `isCompletedAt agrees with statusAt().isPast across repeats`（5 种事件 × 4 个时间点）。
4. **未改变的行为边界**：上一轮的大列表（`>= 2000`）离开列表去日历再返回回顶的策略保持；没有修改数据格式、导航结构或五平台构建。

### P1.1：HarmonyOS 原生编译验证（OpenHarmony 公开 SDK 预检）

- 官方 HarmonyOS Command Line Tools 下载被华为账号登录门控拦截，无法在本环境取得官方 HarmonyOS SDK（含 `hms` 组件）。**没有绕过登录，也没有伪造官方编译结果。**
- 从华为云公开镜像取得可复现工具链：
  - `clt-5.0.11`（hvigor `5.16.2`、ohpm `5.0.13`，SHA-256 已核对）
  - `ohos-sdk-windows_linux-public.tar.gz`（OpenHarmony 5.0.3 Release，4.35GB，SHA-256 已核对 `17cabf4a...f4cf88`），Linux 侧 `ets/js/native/previewer/toolchains` 组件版本 `5.0.3.135` / API 15。
- 新增可复现脚本 `harmony_app/scripts/run_openharmony_preflight.sh`：临时复制 `harmony_app/`，将副本改为 `compileSdkVersion: 15` / `compatibleSdkVersion: 15` / `runtimeOS: "OpenHarmony"`，`deviceTypes` 改为 `["default","tablet"]`（5.0.3 公共 SDK 没有 `phone`/`2in1` 设备定义），调用 `hvigorw assembleHap --mode module -p product=default --no-daemon`，把 HAP 与 `preflight.txt` 写入 `harmony_app/build/harmony-preview/`。
- 实测结果（最终一轮，在 `CdbackArchiveService.readWholeFile` 修改之后重跑）：
  - `BUILD SUCCESSFUL in 1 min 18 s 727 ms`
  - `entry-default-unsigned.hap`，SHA-256 `5c5975ddaeaa9b68575d3134fc9d992ed341a013544d2f1d603e66461f4a66e8`
  - `preflight.txt` 明确记录：`sdk=OpenHarmony 5.0.3.135 (API 15) public SDK`、`runtimeOS=OpenHarmony (temporary preflight copy; checked-in target is HarmonyOS)`、`deviceTypes=default,tablet (temporary preflight copy)`、`signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false`。
- 首次真实编译暴露并修复了第八轮既有 ArkTS 类型错误：`CountdownCalculator.ets` 中 `[RepeatRule...].indexOf(event.repeatRule)` 在 `event.repeatRule` 为 `string` 时类型不兼容，改为显式 `const repeatRules: string[]` 后修复。
- 仓库本身仍保持 `runtimeOS: HarmonyOS`、API 12、`phone/tablet/2in1`；预检副本修改只存在于临时目录，脚本不回写仓库配置。
- 性质说明：这一步证明 **Stage 工程、ArkTS 源码与窗口/存储/归档服务可以通过真实 ArkTS 编译器并打包为 HAP**；它**不证明** 官方 HarmonyOS SDK 可编译、签名成功、HAP 可安装、应用可启动或真机功能正常。

### P1.2：三折叠原生窗口接入（ArkTS/ArkUI）

- 新增 `harmony_app/entry/src/main/ets/domain/FoldableLayout.ets`：
  - 枚举 `FoldPosture`（`FLAT / HALF_OPENED / FOLDED / TENT / UNKNOWN`）与 `FoldPanelFormFactor`（`SINGLE / DUAL_SCREEN / TRI_FOLD / MULTI_PANEL`），`FoldableSnapshot`、`FoldableLayoutPlan`、`createDefaultFoldableSnapshot()`、`FoldableLayoutPlanner`、`HARMONY_FOLDABLE_STORAGE_KEY = 'harmonyFoldableSnapshot'`。
  - 姿态映射同时兼容 API 12 与 API 15 的 `display.FoldStatus` 数值（2/12/22 折叠；3/13/21/23 半折叠；1/11 展开/全展开）；由 crease 数量推导面板数（`1 + max(vertical, horizontal)`，全展开 status 11 至少 3 面板），不写死设备型号或分辨率。
  - 布局策略：横向折痕且半折叠时 `paneLimit=1`（桌面悬停单列）；宽度 `>=600` 使用 rail、`>=840` 且可用高 `>=560` / 内容高 `>=460` / 可用高 `>=520` 才常驻详情三栏；折叠上限裁剪 `paneCount`；`paneGapVp = min(24, largestVerticalCreaseVp + 8)` 应用折痕间距；`availableHeight` 扣除避让区与键盘；`contentMaxWidth` 为 mobile 760 / tablet 1180 / desktop 1720。
- 新增 `services/FoldableCapabilityService.ets`：
  - 真实读取 `windowStage.getMainWindowSync()`、监听 `windowSizeChange`、`avoidAreaChange`；使用 `display.isFoldable()`、`display.getFoldStatus()`、`display.on('foldStatusChange')`、`display.getCurrentFoldCreaseRegion()`（API 10+ 折痕矩形）与 `window.getWindowAvoidArea(TYPE_SYSTEM)`；以 `display.getDefaultDisplaySync().densityPixels` 将 px 转为 vp。
  - 通过 `AppStorage.setOrCreate<FoldableSnapshot>(HARMONY_FOLDABLE_STORAGE_KEY, snapshot)` 发布快照；支持 `stop()` 注销监听并对错误降级。
  - 已知缺口：`keyboardInsetVp` 目前固定 0，只避让系统区（`TYPE_SYSTEM`），未接软键盘避让。
- `EntryAbility.ets`：`loadContent` 成功后启动服务，`onWindowStageDestroy` 与 `onDestroy` 停止监听。
- `pages/Index.ets`：改为 `@StorageLink('harmonyFoldableSnapshot') foldSnapshot`，展示姿态/布局类/面板数/可用列；按 `plan.useRail` 显示 72vp 左 rail（日/列表/日历/设置）；`plan.showDetailPane` 时常驻详情，否则 inline 详情；`Row({ space: plan.paneGapVp })` 应用折痕间距；根 padding 使用避让区与设计 Token。ArkUI 首页仍是演示级页面，不等于完整 Flutter 功能复刻。

### P1.3：`.cdbak` v2 原生导入导出（ArkTS）

- 新增 `contract/ZipStoreCodec.ets`：确定性 stored(method 0) ZIP 写入器（UTF-8 文件名、CRC32、固定本地文件头/中央目录/EOCD）与只读中央目录解析器（校验条目数、方法 0/8、加密、ZIP64 不支持项）；归档成员路径先经 `isSafeArchivePath` 校验（拒绝 NUL、反斜杠、绝对路径、盘符、`.`/`..`），避免解压后才校验路径穿越。
- `contract/CryptoUtil.ets` 新增 `sha256BytesHex(bytes)`，`sha256Hex(text)` 调用它。
- 新增 `services/CdbackArchiveService.ets`：
  - 导出：读取或生成 starter pet（`{"schemaVersion":2,"name":"团子",...}`）与缺省设置（`{"schemaVersion":2}`），收集事件引用的 cover/sound 资源与设置背景；生成完整 `FullBackupManifest`（format/formatVersion 2/appName/appVersion `0.1.2+3`/createdAt/eventCount/coverCount/audioCount/dataFiles/resourceFiles/references/moduleRevisions/snapshotAttempt=1）；`moduleRevisions` 算法与 Flutter 一致（events/pet/settings/background 直接 SHA-256；covers/audio 为按路径排序后 `path:hash` 换行拼接的 SHA-256）；ZIP 保存到 picker，后缀 `.cdbak`。仅打包被引用资源，不扫描全部 managed 资源。
  - 导入：整文件大小上限 256MB、条目数 `<=5000`、解压总量 `<=512MB`；成员只允许 4 个根 JSON 与允许的 `covers/audio/background` 路径；先写临时 `archive.zip` 再 `zlib.decompressFile`；按 v2 manifest 校验必需角色、资源扩展名、计数、文件大小、SHA-256、moduleRevisions、`DataExchangeService.parseAndVerifyStore`、事件数一致、宠物/设置结构、references 与事件/设置一致；最后备份原文件并写入沙盒，失败回滚；临时目录清理。
- 限制：运行时的 picker、`zlib.decompressFile`、文件 IO 与回滚目前只通过 ArkTS 编译，**未在设备执行**；没有设备上的双向导入导出证据。

### P2：ArkUI 设计 Token 映射

- 新增机器契约 `shared_contracts/contracts/design-tokens.json`：35 个数值 Token（圆角、间距、排版、16 项断点、动效）+ 4 套主题色值与 stops + `brandHighlight`。
- 新增 `harmony_app/entry/src/main/ets/theme/DesignTokens.ets`（ArkTS 类，对应 35 个数值 + 4 主题 + `appBarTitleWeight='w800'` + brandHighlight）。
- 新增 `harmony_app/scripts/verify_design_tokens.mjs` 对拍共享 JSON 与 ArkTS 常量；新增 `test/contracts/design_tokens_contract_test.dart` 3 项对照共享 JSON 与 Flutter `GlassDesign` / `AppBreakpoints` / `GlassVisualTheme`。
- 结果：`PASS design token parity: 35 numeric tokens, 4 themes`；测试通过。这里只证明数值一致，**不代表视觉与真机验收**。

### CI 工作流模板

- `tool/ci/data-contract-workflow.yml` 更名为 `Data Contract and HarmonyOS Native CI`：
  - `contracts` job 增加 `node harmony_app/scripts/verify_design_tokens.mjs`。
  - 新增手动触发 `harmony-openharmony-preflight` job（ubuntu-24.04）：下载并校验公开 clt 5.0.11 与 OpenHarmony 5.0.3 SDK 的 SHA-256，解压五个组件并建立 `sdk/15` 软链，执行 `run_openharmony_preflight.sh`，上传 HAP 与 preflight 说明产物。
  - 新增 `harmony-official-device` job，但 `if: false`：需要自托管 runner（标签 `harmonyos-sdk`）、官方 HarmonyOS hvigor/签名/`HDC_TARGET`，当前未验证。
- 与上一轮相同，**GitHub 凭据仍只有 `repo` 等 scope，缺 `workflow` scope**，该文件仍位于 `tool/ci/`，未进入 `.github/workflows/`，所以本轮 GitHub Actions 成功不能代表 HarmonyOS 原生编译已被 CI 执行。该 job 模板本身也未经 GitHub Actions 实跑。

## 2. 自动化验证结果

| 检查 | 命令/环境 | 结果 |
| --- | --- | --- |
| 格式化 | `dart format --output=none --set-exit-if-changed lib test tool` | 132 个文件，0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | No issues found（修正新增测试 1 处未使用 import） |
| 全量测试 | `flutter test --no-pub --coverage --timeout 5m` | **477 项：476 通过 + 1 项 Windows-only 跳过** |
| 覆盖率 | `dart tool/coverage_report.dart ... --enforce` | 全部门槛通过 |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS：5 个合法 / 4 个非法 fixture |
| Harmony 契约逻辑 | `node harmony_app/scripts/verify_contract_logic.mjs` | PASS |
| 设计 Token 对拍 | `node harmony_app/scripts/verify_design_tokens.mjs` | PASS：35 numeric tokens, 4 themes |
| Harmony 工程静态布局 | `python3 harmony_app/scripts/verify_project_layout.py` | PASS（新增 `foldable_layout`、`full_backup_cdbak`、`design_tokens` 能力检查） |
| OpenHarmony 原生预检 | `harmony_app/scripts/run_openharmony_preflight.sh`（OpenHarmony 5.0.3.135 / API 15 / hvigor 5.16.2） | BUILD SUCCESSFUL，未签名 HAP，`signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false` |

覆盖率：

| 分组 / 文件 | 已覆盖 / 总行 | 覆盖率 | 门槛 | 结果 |
| --- | ---: | ---: | ---: | --- |
| 核心业务（领域模型 + 控制器） | 886 / 955 | 92.77% | 90% | 通过 |
| 存储与文件读写 | 2879 / 3381 | 85.15% | 83% | 通过 |
| JSON 导入导出链路 | 1494 / 1749 | 85.42% | 84% | 通过 |
| 全部 `lib/` | 11947 / 13859 | 86.20% | 82% | 通过 |
| `lib/app/responsive_layout.dart` | 167 / 179 | 93.30% | — | 参考 |
| `lib/app/foldable_capability.dart` | 201 / 249 | 80.72% | — | 参考 |
| `lib/features/countdowns/presentation/countdown_home_screen.dart` | 2489 / 2759 | 90.21% | — | 参考 |

## 3. 50,000 条事件基准复核

### 3.1 方法

- 隔离基准：`COUNTDOWN_INCLUDE_STRESS=1 COUNTDOWN_BENCH_SCALES=50000 dart tool/benchmarks/run_isolated_benchmarks.dart`，输出 `build/benchmarks/{event,widget}_stress_benchmark.json`。
- 同机控制组：`/tmp/cd_round6`（detached `cdccf35`）以相同 `COUNTDOWN_BENCH_SCALE=50000`、`COUNTDOWN_BENCH_MODE=cold|hot` 与 `--timeout 5m` 直接运行 `tool/benchmarks/widget_scale_benchmark_test.dart`。控制组每次只采 1 个样本；round9 先采 1 次隔离样本，再额外采 3 次冷/热重复样本取中位数，用来区分真实回归与共享主机噪声。
- 历史门槛：`dart tool/benchmarks/check_regression.dart --baseline tool/benchmarks/baselines/round6_baseline.json --output build/benchmarks/regression_gate_round9.md`。基线与当前不在同一台/同一负载主机上，机械通过/失败仅作回归守卫，真实增减以同机 round6 对照为准。

### 3.2 隔离基准单次结果（门槛输入）

| 组 | 指标 | 结果 |
| --- | --- | ---: |
| event50000 | JSON 编码 P50 / P95 | 756.154 / 829.856 ms |
| event50000 | JSON 解码 P50 / P95 | 876.463 / 992.200 ms |
| event50000 | 保存 P50 / P95 | 1235.235 / 1328.820 ms |
| event50000 | 加载 P50 / P95 | 1122.780 / 1170.116 ms |
| event50000 | 控制器初始化 P50 / P95 | 1139.136 / 1290.448 ms |
| event50000 | 冷排序 P50 / P95 | 78.433 / 137.198 ms |
| event50000 | 热排序 P50 / P95 | 0.012 / 0.037 ms |
| event50000 | 加载后 / 峰值 RSS | 503.0 / 505.4 MB |
| widget50000 | 冷启动首页首帧 | 1746.765 ms |
| widget50000 | 热态首页首帧 | 805.658 ms |
| widget50000 | 列表拖动 / 快速滚动 | 196.686 / 965.739 ms |
| widget50000 | 滚动帧 P50 / P95 | 189.481 / 245.827 ms |
| widget50000 | 切换到日历 / 连续切月 | 153.320 / 780.023 ms |
| widget50000 | 切回列表 / 切换排序 | 134.572 / 993.621 ms |
| widget50000 | 搜索 / 重建 Element 数 | 600.615 ms / 2033 |
| widget50000 | 计时刷新 | 348.443 ms |
| widget50000 | 编辑页开合 | 546.006 ms |
| widget50000 | 冷 / 热态首页 RSS | 330.4 / 362.4 MB |

### 3.3 当前 vs 同机 round6 控制组

| 指标 | round9 单次 | round9 三次中位数 | round6 同机 | 单次变化 | 中位数变化 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 冷启动首页首帧 (ms) | 1746.765 | 1620.252 | 1638.302 | +6.6% | -1.1% |
| 热态首页首帧 (ms) | 805.658 | 711.296 | 699.653 | +15.2% | +1.7% |
| 列表拖动 (ms) | 196.686 | — | 245.717（热） | -20.0% | — |
| 快速滚动 (ms) | 965.739 | 890.025（热） | 1162.109（热） | -16.9% | -23.4% |
| 滚动帧 P50 / P95 (ms) | 189.481 / 245.827 | — | 249.731 / 251.931（热） | -24.1% / -2.4% | — |
| 切回列表 (ms) | 134.572 | — | 156.716（热） | -14.1% | — |
| 搜索 (ms) | 600.615 | 548.261（热） | 565.799（热） | +6.2% | -3.1% |
| 搜索重建 Element 数 | 2033 | 2033 | 2056 | -1.1% | -1.1% |
| 计时刷新 (ms) | 348.443 | 330.126（热） | 329.979（热） | +5.6% | +0.04% |
| 编辑页开合 (ms) | 546.006 | 460.759（热） | 1098.974（热） | -50.3% | -58.1% |
| 冷启动首页 RSS (MB) | 330.4 | 331.6 | 347.0 | -4.8% | -4.4% |
| 热态首页 RSS (MB) | 362.4 | 357.0 | 346.2 | +4.7% | +3.1% |

三次重复的 round9 冷/热原始值（首页首帧 ms）：冷 `1619.029 / 1688.935 / 1620.252`，热 `703.219 / 758.218 / 711.296`；搜索热 `533.048 / 583.821 / 548.261`；计时刷新热 `312.471 / 330.126 / 343.117`；热 RSS `361.4 / 356.5 / 357.0`。首轮隔离冷 1746.765 与首轮搜索/刷新/热首帧处于三次样本上沿，中位数已回落到 round6 同机水平附近。

### 3.4 对历史 round6 基线的自动门槛

38 项检查中 **36 项通过、2 项超上限**（第八轮为 20 项超阈）：

- `widget50000 计时刷新`：348.443 ms，允许上限 345.908 ms（+0.73%）；三次重复中位数 330.126 ms 低于 round6 同机 329.979 ms。
- `widget50000 热态首页 RSS`：362.400 MB，允许上限 350.920 MB（+3.3%）；三次重复 356.5–361.4 MB 均高于 round6 同机 346.2 MB，不能仅用单次噪声解释。

已通过的关键项：冷启动首帧 1746.765 < 1883.179；热态首帧 805.658 < 916.169；搜索 600.615 < 689.952；搜索重建 2033 < 3184；切回列表 134.572 < 278.980；冷启动 RSS 330.4 < 343.240；其余数据层指标全部通过。

**P0 结论**：冷启动相对同机 round6 的 +24.4% 回归已收窄到单次 +6.6% / 中位数 -1.1%，搜索重建 Element 从 2601 降到 2033 且搜索耗时低于 round6 同机，切回列表、滚动、排序、编辑页均明显改善；但**机械门槛仍有 2 项未过：计时刷新边缘超 0.73%，热态首页 RSS 高约 3–5% 且重复出现**。冷启动与搜索可以在报告中写“已基本回到 round6 同机水平”，不能写“全部性能门槛通过”。

## 4. 与第八轮复核意见的逐项对照

| 第八轮要求 | 本轮结果 | 证据状态 |
| --- | --- | --- |
| P0 修复冷启动回归，不只看热态 | 移除详情按钮额外玻璃胶囊；50k 冷启动从第八轮相对 r6 +24.4% 收窄到单次 +6.6% / 三次中位数 -1.1%；跨主机门槛 1746.765 < 1883.179 通过 | 主机隔离基准；无真机帧时间 |
| P0 处理搜索与计时刷新重建 | 搜索改为 `ValueNotifier` 局部重建，新增外壳不重建回归测试；重建 Element 2033（r6 2056）；计时刷新用 `isCompletedAt` 减少 50k 状态构造，中位数 330.126 与 r6 329.979 持平 | 自动化测试 + 主机基准；热 RSS 仍未过门槛 |
| P1 真正的 HarmonyOS 编译流水线 | 公开 OpenHarmony 5.0.3 SDK + hvigor 5.16.2 真实编译出未签名 HAP；已写手动触发 CI 模板 job | **OpenHarmony 预检，不是官方 HarmonyOS SDK**；工作流模板未激活、未在 Actions 运行；无签名/安装/启动 |
| P1 鸿蒙三折叠原生适配 | 新增 `FoldableLayout` 与 `FoldableCapabilityService`，真实接入窗口尺寸、避让区、折痕区域与折叠状态回调，ArkUI 首页按计划应用 rail/详情/折痕间距 | 仅 ArkTS 编译通过；未连接键盘避让；无折叠真机/模拟器 |
| P1 补齐鸿蒙数据功能 | 新增 `.cdbak` v2 导出/导入、ZIP 安全读写、资源与 moduleRevisions/引用校验、失败回滚 | 仅 ArkTS 编译通过；未设备运行、未与 Flutter 端真机双向验证 |
| P2 ArkUI 设计 Token 映射 | 新增共享 `design-tokens.json`、ArkTS `DesignTokens.ets`、Node 对拍脚本与 Flutter 3 项契约测试 | 数值对拍通过；无 ArkUI 视觉截图验收 |
| 不继续堆功能、不破坏 Flutter 五平台 | 仅改首页 3 处性能路径与 2 个测试文件；未改 `android/ios/windows/linux/macos/` 构建、依赖、数据格式；`harmony_app/` 仍独立 | `flutter analyze` / 477 项测试 / 覆盖率门槛通过；五平台 CI 待推送后确认 |

## 5. 未完成与真实设备验收要求

| 等级 | 未完成项 | 说明 |
| --- | --- | --- |
| 高 | 官方 HarmonyOS SDK 编译与签名 HAP | 华为账号登录门控导致无法下载官方 Command Line Tools（含 `hms`）；当前仅 OpenHarmony API 15 预检副本，仓库目标仍是 HarmonyOS API 12。需要提供官方 SDK / 可登录构建机或 `harmonyos-sdk` self-hosted runner |
| 高 | HarmonyOS 手机/平板/2in1 真机启动与功能运行 | 无 HDC 设备；HAP 未签名、未安装、未启动；`.cdbak` picker/解压/回滚、AVPlayer、提醒、存储均未设备执行 |
| 高 | 三折叠/双屏/半折叠真机验证 | 折痕位置、姿态切换、连续展开状态保持、悬停布局只有代码与静态布局脚本，没有设备截图/录屏 |
| 高 | Flutter 五端真机视觉/触控/输入法/帧时间 | 沿用第七/八轮设备清单，全部未验证；主机软件渲染基准不能替代 GPU 帧时间 |
| 中 | 热态首页 RSS 回归 | 重复样本稳定高于 round6 同机约 11MB；需定位是否为 round8/9 新增结构持有，下一轮作为 P1 排查 |
| 中 | 鸿蒙软键盘避让与全部 managed 资源迁移 | `keyboardInsetVp=0`；`.cdbak` 仅打包被事件/设置引用的资源，不扫描全部受管音频 |
| 中 | CI 原生编译 job 实跑 | `tool/ci/data-contract-workflow.yml` 因缺 `workflow` scope 未激活；`harmony-openharmony-preflight` 模板未在 Actions 验证，`harmony-official-device` 以 `if: false` 占位 |

## 6. 验证命令速查

```bash
# Flutter
export PATH=/home/user/sdk/flutter/bin:$PATH
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub --coverage --timeout 5m
dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce

# 契约与 HarmonyOS 静态/对拍
python3 shared_contracts/scripts/verify_contracts.py
node harmony_app/scripts/verify_contract_logic.mjs
node harmony_app/scripts/verify_design_tokens.mjs
python3 harmony_app/scripts/verify_project_layout.py

# OpenHarmony 原生预检（需先安装 clt 5.0.11 与 5.0.3 SDK）
cd harmony_app
PATH=/opt/nodejs/22/bin:$PATH DEVECO_NODE_HOME=/opt/nodejs/22 \
DEVECO_SDK_HOME=/home/user/harmony_tools/sdk OHOS_BASE_SDK_HOME=/home/user/harmony_tools/sdk \
HVIGORW=/home/user/harmony_tools/clt-5.0.11/bin/hvigorw \
./scripts/run_openharmony_preflight.sh

# 50k 基准与门槛
COUNTDOWN_INCLUDE_STRESS=1 COUNTDOWN_BENCH_SCALES=50000 dart tool/benchmarks/run_isolated_benchmarks.dart
dart tool/benchmarks/check_regression.dart --baseline tool/benchmarks/baselines/round6_baseline.json --output build/benchmarks/regression_gate_round9.md
```

## 7. 本轮结论

第九轮没有新增产品功能，集中修了第八轮指出的问题：**Flutter 侧恢复了 50k 冷启动/搜索/计时刷新的可用基线（机械门槛仍剩 2 项，其中热 RSS 需继续查）；HarmonyOS 侧第一次让 Stage 工程通过真实 ArkTS 编译器并产出未签名 HAP，同时补齐了折叠窗口回调、`.cdbak` v2 与设计 Token 数值对拍。** 但按用户与第八轮确立的验收口径，**这些仍不是“鸿蒙已适配完成”**：官方 HarmonyOS SDK、签名、安装启动、真机三折叠和双向 `.cdbak` 迁移都还没有证据，必须留待具备工具链与设备的下一轮完成。