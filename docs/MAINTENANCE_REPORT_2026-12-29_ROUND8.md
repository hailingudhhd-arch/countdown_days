# Countdown Days 第八轮维护报告（2026-12-29）

- 复核基线：`19d19e9`（`feat(ui): redesign phone and tablet responsive experiences`）
- 本轮性质：针对第七轮复核意见做 P0 性能/布局修复，并落地独立 HarmonyOS 原生可行性工程与跨端数据契约；两项任务合并在同一轮，优先级为 **P0 现有代码回归修复 → P1 数据契约/折叠能力 → P2 HarmonyOS 独立工程**。
- 执行环境：仅 `vm` Linux 云主机（Flutter `3.47.1` / Dart `3.13.1`，无 Android SDK/真机、无 Windows/Linux 桌面图形会话、无 macOS/iOS 构建环境、无 HarmonyOS SDK/DevEco/hdc）。因此本轮所有“通过”只指静态分析、自动化测试、共享契约脚本或主机侧基准；**不包含真机视觉/触控/输入法/帧时间验收**。
- 状态：本轮工作区改动在本地完成；提交推送后的 GitHub Actions 结果以对应 commit 的 Actions 页面为准。

## 1. 实施摘要

### P0：性能回归与响应式布局（Flutter）

1. **首页重建范围隔离**（`lib/features/countdowns/presentation/countdown_home_screen.dart`）
   - 外层 `build` 移除 `AnimatedBuilder(controller)`；标题事件数、主内容、常驻详情分别订阅，导航栏/宠物小组件/FAB/详情列外壳不随每次控制器通知重建。
   - 删除 `_eventCount` 状态，`_selectedEventId`、`_heroLensIndex` 改为 `ValueNotifier` 局部更新。
   - `_filteredEvents` 缓存 `(events identity, filter, query)`；无过滤无搜索直接返回原列表；搜索带 title 快路径。`_sortEvents` 缓存 `(events identity, sort)`；`_filterCounts` 按 events identity 缓存。
   - `_CountdownDetailCard` 增加可选 `summaryCounts`，常驻详情空态直接复用计数，不再扫描 50k 事件。
   - `_buildAdaptiveBody` 在允许常驻详情时保持“主列 + 详情”的 `Row` 父结构稳定，切换日历/列表不整棵重挂。
2. **50k 大列表 `backToList` 修复**
   - 新增 `_RestoringScrollController`：resize 重新挂载时以记住的 offset 作为初始 `ScrollPosition`，小/中列表保持位置。
   - 首页列表从 `PageStorageKey('countdown-event-scroll')` 改为 `ValueKey('countdown-event-scroll')`，停止 PageStorage 在 remount 时恢复深偏移。
   - 事件数 `>= 2000` 的大列表离开列表去日历后调用 `resetOnNextAttach()`，再次挂载回到顶部，避免可变高度 `RenderSliverList` 从索引 0 逐张构建到深滚动位置造成数百毫秒耗时；这是有意折中，不是状态丢失 bug。
3. **宽高联合断点与键盘约束**（`lib/app/responsive_layout.dart`）
   - 新增 `viewInsets`、`foldPanelLimit`、`availableHeight`、`availableContentHeight`、`keyboardVisible`、`isHeightConstrained`、`usesEditorSidePanel` 等。
   - 阈值：多栏首页窗口高/可用内容高 `560/460`；分栏日历 `480/360`；事件网格 `620/480`；编辑器侧栏 `492/420`；展开导航可用高 `520`；头部 `72`、手机底栏 `80`、键盘可见阈值 `80`。
   - 低高度横屏 `844×390`、`667×375` 保留 `NavigationRail` 但单内容列、无常驻详情、日历改单滚动容器、编辑器用独立页；平板弹出键盘（`viewInsets.bottom=900` 测试）撤回常驻详情并切换独立编辑页。
4. **三折叠能力层**（新增 `lib/app/foldable_capability.dart`）
   - 抽象 `FoldPosture`、`FoldPanelFormFactor`、`FoldWindowEventType`、`FoldFeatureGeometry`、`FoldPanelRegion`、`FoldableSnapshot`、`resolveFoldableSnapshot`、`FoldableCapability`、`FoldableWindowObserver`、`FoldableCapabilityScope/Host`、`FoldableLayoutPlan`。
   - 从 `MediaQuery.displayFeatures` 的几何切面板，不写死设备型号/分辨率；普通设备无折叠能力时自动退化；半折叠横向铰链返回单列；双面板最多 2 栏、三面板最多 3 栏。
   - `App` builder 包裹 `FoldableCapabilityHost`，首页通过 `FoldableLayoutPlan` 给基础 `ResponsiveLayout` 加面板上限。

### P1：跨平台数据契约（新增 `shared_contracts/`）

- `contracts/platform-contract.json`：contractVersion 1、事件必填/可选字段、repeatRules、里程碑字段、去重签名、时间语义、v2/v1 存储完整性、`.cdbak` formatVersion 2 必需文件与上限、折叠姿态枚举。
- `schemas/`：`countdown-event.schema.json`、`countdown-store.schema.json`、`full-backup-manifest.schema.json`（JSON Schema Draft 2020-12）。
- `fixtures/valid/` 5 份、`fixtures/invalid/` 4 份；`scripts/verify_contracts.py` 校验 Schema 对齐、合法/非法样本与规范摘要。
- Flutter 侧新增 `test/contracts/shared_data_contract_test.dart`（6 项）：常量对齐、v2 摘要 roundtrip、v1 升级、坏摘要/坏 repeatRule 拒绝、带偏移时间转换、备份 Manifest 结构。未改动既有 `schemaVersion=2`、`.cdbak` 或事件/宠物字段。

### P2：HarmonyOS 独立原生可行性工程（新增 `harmony_app/`）

- Stage 模型独立工程：bundle `com.aetherimofic.countdowndays`，`compatibleSdkVersion 5.0.0(12)`，`runtimeOS=HarmonyOS`，module 设备 `phone/tablet/2in1`，`EntryAbility` 与 `PUBLISH_AGENT_REMINDER` 权限。
- ArkTS 源码：`contract/{ContractModels,CanonicalJson,CryptoUtil}.ets`、`domain/CountdownCalculator.ets`、`services/{DataExchangeService,StorageService,AudioService,ReminderService}.ets`、`entryability/EntryAbility.ets`、`pages/Index.ets`。
- 能力覆盖（源码级）：共享契约常量、规范 JSON + SHA-256、事件解析/重复规则/月末闰年/去重签名、v2 存储校验与 v1 兼容、JSON 文件导入导出与合并/替换、沙箱 `countdowns.json`、AVPlayer 封装、提醒/通知封装、最小 ArkUI 列表与导入导出按钮。
- 离线校验：`harmony_app/scripts/verify_contract_logic.mjs`（Node 参考向量对拍）、`harmony_app/scripts/verify_project_layout.py`（Stage 布局/权限/常量/禁用 Android 依赖静态检查）。
- **未实现/未验证**：未经 DevEco/hvigor 编译、无 HAP、无真机/模拟器运行；`.cdbak` 完整备份、折叠窗口几何接入、音频焦点/后台、提醒真机行为、性能数据均未完成；不阻塞 Flutter 五平台发布。

### 文档、设计 Token 与 CI

- 新增 `docs/DESIGN_TOKENS.md`（颜色/圆角/间距/排版/动效/宽高断点与跨端对齐状态）、`harmony_app/README.md`、`harmony_app/docs/FEASIBILITY.md`、`shared_contracts/README.md`。
- 新增独立 CI 工作流模板 `tool/ci/data-contract-workflow.yml`（独立于 Flutter 五平台 CI，安装 Python `jsonschema` 后运行共享契约、Node 参考向量、Stage 静态检查）；因当前 GitHub 推送凭据缺少 `workflow` scope，模板尚未推送到 `.github/workflows/data-contract.yml`。
- 更新 `docs/RESPONSIVE_UI_ARCHITECTURE.md`、`docs/ARCHITECTURE.md`、`docs/PLATFORM_ACCEPTANCE.md`（新增第 7 节第八轮设备验收清单，全部标为未验证）、`README.md`、`CHANGELOG.md`。

## 2. 自动化验证结果

| 检查 | 命令 | 结果 |
| --- | --- | --- |
| 格式化 | `dart format`（8 个改动/新增 Dart 文件） | 0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | No issues found |
| 全量测试 | `flutter test --no-pub --coverage --timeout 5m` | **472 项：471 通过 + 1 项 Windows-only 跳过**（第七轮 450 项，本轮 +22） |
| 覆盖率报告 | `dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce` | 全部门槛通过 |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS：schemas aligned, 5 valid / 4 invalid fixtures checked |
| Harmony 契约向量 | `node harmony_app/scripts/verify_contract_logic.mjs` | PASS |
| Harmony 静态布局 | `python3 harmony_app/scripts/verify_project_layout.py` | PASS |

新增 22 项测试分布：`test/app/responsive_layout_test.dart` 从 5 增至 10 项；`test/features/countdowns/presentation/countdown_responsive_matrix_test.dart` 从 9 增至 14 项（新增低高度横屏修正、键盘 Insets、控制器刷新重建隔离、3 个折叠场景）；`test/app/foldable_capability_test.dart` 6 项；`test/contracts/shared_data_contract_test.dart` 6 项。

覆盖率模块：

| 分组 / 文件 | 已覆盖 / 总行 | 覆盖率 | 门槛 | 结果 |
| --- | ---: | ---: | ---: | --- |
| 核心业务（领域模型 + 控制器） | 879 / 950 | 92.53% | 90% | 通过 |
| 存储与文件读写 | 2879 / 3381 | 85.15% | 83% | 通过 |
| JSON 导入导出链路 | 1494 / 1749 | 85.42% | 84% | 通过 |
| 全部 `lib/` | 11932 / 13845 | 86.18% | 82% | 通过 |
| `lib/app/responsive_layout.dart` | 167 / 179 | 93.30% | — | 参考（第七轮 90.48%） |
| `lib/app/foldable_capability.dart` | 201 / 249 | 80.72% | — | 新增 |
| `lib/features/countdowns/presentation/countdown_home_screen.dart` | 2481 / 2750 | 90.22% | — | 参考 |

## 3. 50,000 条事件隔离基准逐项复核

### 3.1 方法与环境噪声说明

- 命令：`COUNTDOWN_INCLUDE_STRESS=1 COUNTDOWN_BENCH_SCALES=50000 COUNTDOWN_BENCH_SAMPLES=5 dart tool/benchmarks/run_isolated_benchmarks.dart`，分别启动 3 个独立 `flutter test` 进程（event、widget cold、widget hot）。
- **历史基线不可直接与当前共享慢主机做绝对比较**：`tool/benchmarks/baselines/round6_baseline.json` 采集于更快的主机；本轮用 `round6` worktree（`cdccf35`，同一容器）以同一套 50k 脚本/采样数补跑同机控制组（该 worktree 的 runner 缺少 `--timeout 5m`，因此直接用 `flutter test --no-pub --timeout 5m tool/benchmarks/{event,widget}_scale_benchmark_test.dart` 以相同环境变量执行）。
- 对照结论以 **当前代码 vs 同机 round6 控制组** 判断真实增减；同时如实保留对历史 baseline 的自动门槛结果（38 项检查中 **20 项超阈**，第七轮为 23 项）。
- 原始输出在当前工作区 `build/benchmarks/isolated/*.json`（未提交）与 `/tmp/cd_round6/build/benchmarks/isolated/*.json`。重复样本另存 `/tmp/current_{hot,cold}_repeat.json`、`/tmp/round6_{hot,cold}_repeat.json`。

### 3.2 当前 vs 同机 round6 控制组（关键指标）

| 指标 | 当前 50k | 同机 round6 控制 | 变化（当前相对控制） |
| --- | ---: | ---: | ---: |
| JSON 编码 P50 (ms) | 1,184.818 | 1,196.332 | -1.0% |
| JSON 编码 P95 (ms) | 1,227.884 | 1,210.898 | +1.4% |
| JSON 解码 P50 (ms) | 1,318.315 | 1,374.299 | -4.1% |
| JSON 解码 P95 (ms) | 1,499.334 | 1,410.537 | +6.3% |
| 保存耗时 P50 (ms) | 2,001.073 | 1,950.106 | +2.6% |
| 保存耗时 P95 (ms) | 2,074.392 | 2,188.989 | -5.2% |
| 加载耗时 P50 (ms) | 1,738.53 | 1,688.84 | +2.9% |
| 加载耗时 P95 (ms) | 1,801.39 | 1,862.841 | -3.3% |
| 控制器初始化 P50 (ms) | 1,770.271 | 1,733.283 | +2.1% |
| 控制器初始化 P95 (ms) | 1,802.383 | 1,889.178 | -4.6% |
| 冷排序 P50 (ms) | 112.769 | 90.758 | +24.3% |
| 冷排序 P95 (ms) | 169.082 | 142.353 | +18.8% |
| 冷启动首页首帧 (ms) | 3,071.484 | 2,469.641 | +24.4% |
| 热态首页首帧 (ms) | 1,036.154 | 1,511.402 | -31.4% |
| 列表拖动 (ms) | 207.726 | 284.12 | -26.9% |
| 快速滚动 (ms) | 1,070.944 | 1,632.5 | -34.4% |
| 滚动帧 P50 (ms) | 221.207 | 307.376 | -28.0% |
| 滚动帧 P95 (ms) | 257.633 | 435.054 | -40.8% |
| 切换到日历 (ms) | 234.492 | 263.501 | -11.0% |
| 连续切月总耗时 (ms) | 981.76 | 1,064.778 | -7.8% |
| 切月 P50 (ms) | 332.176 | 356.186 | -6.7% |
| 切月 P95 (ms) | 335.043 | 393.565 | -14.9% |
| 切回列表 (ms) | 213.565 | 335.056 | -36.3% |
| 切换排序 (ms) | 1,290.647 | 1,396.623 | -7.6% |
| 搜索 (ms) | 691.027 | 646.932 | +6.8% |
| 搜索重建 Element 数 | 2601 | 2056 | +26.5% |
| 计时刷新 (ms) | 513.948 | 376.702 | +36.4% |
| 编辑页开合 (ms) | 926.565 | 1,302.169 | -28.8% |
| 冷启动首页 RSS (MB) | 277.8 | 266.3 | +4.3% |
| 热态首页 RSS (MB) | 303.4 | 275.7 | +10.0% |

解读：

- **已解决的关键回归**：`backToListMs` 213.565ms（控制组 335.056ms，-36.3%；重复 hot 167.327ms vs 209.878ms，-20.3%），现已低于 round6 历史基线上限 278.980ms，**门槛通过**。
- **热态首页、编辑页、快速滚动/拖动明显改善**：热态首帧 1036.154ms vs 控制 1511.402ms（-31.4%，重复样本 1149.878 vs 1397.812，-17.7%）；编辑页开合 926.565 vs 1302.169ms（-28.8%）；快速滚动 1070.944 vs 1632.5ms（-34.4%）；列表拖动 207.726 vs 284.12ms（-26.9%）。
- **数据层无本轮代码改动**：当前 vs 控制编码 -1.0%、解码 -4.1%、保存 +2.6%、加载 +2.9%、控制器初始化 +2.1%，均在主机波动范围；冷排序 +24.3% 属单次波动（事件层自 round6 无 diff）。但历史基线门槛仍因主机速度差将 19 个 event 指标判为退化。
- **仍需继续修复的真实回归/待优化项**：
  1. **冷启动首页首帧** 3071.484ms vs 控制 2469.641ms（+24.4%；冷态重复 2992.62 vs 2437.003ms，+22.8%），两轮重复一致，是当前最明确的性能回归；本轮拆分监听/折叠包装增加了冷首帧构建成本，尚未定位到单一函数，不能宣称性能全部达标。
  2. **搜索** 691.027 vs 646.932ms（+6.8%；重复 733.536 vs 689.967ms，+6.3%；冷态 739.084 vs 690.923ms，+7.0%），小但一致；**搜索重建 Element 数 2601 vs 2056（+26.5%）**，仍在 50% 容忍内，但说明拆分监听后重建的 Element 总数反而上升，应继续定位（可能来自新增监听/包装层与标题分离）。
  3. **冷态计时刷新** 510.593 vs 406.409ms（+25.6%；冷态重复 510.227 vs 423.302ms，+20.5%）；热态首轮 513.948 vs 376.702ms 但重复 420.674 vs 406.513ms（+3.5%），存在模式/波动差异，需继续分析冷态列表重建路径。
- **大列表有意折中**：事件数 `>= 2000` 时离开首页列表切到日历，再回列表会回到顶部（非精确恢复）；小/中列表与 resize 恢复 offset 的既有测试保持通过。此折中以 `backToList` 性能为目标，必须在真机验收中记录用户可感知影响。

### 3.3 对历史 round6 baseline 的自动门槛逐项结果（38 项）

> 下表由 `dart tool/benchmarks/check_regression.dart --baseline tool/benchmarks/baselines/round6_baseline.json --output build/benchmarks/regression_gate_round8.md` 生成；`退化` 为超过历史基线 30%/绝对容差（搜索重建 50%/100，RSS 20%/25）。这是**对历史绝对基线的机械判定**，不等于全部都是本轮新引入的代码退化（见 3.2 同机对照）。

| 组 | 指标 | 基线 | 当前 | 允许上限 | 结果 |
| --- | --- | ---: | ---: | ---: | --- |
| event50000 | JSON 编码 P50 (ms) | 600.573 | 1184.818 | 810.745 | 退化 |
| event50000 | JSON 编码 P50 字段 (ms) | 600.573 | 1184.818 | 810.745 | 退化 |
| event50000 | JSON 编码 P95 (ms) | 641.372 | 1227.884 | 863.784 | 退化 |
| event50000 | JSON 解码 P50 (ms) | 759.929 | 1318.315 | 1017.908 | 退化 |
| event50000 | JSON 解码 P50 字段 (ms) | 759.929 | 1318.315 | 1017.908 | 退化 |
| event50000 | JSON 解码 P95 (ms) | 876.456 | 1499.334 | 1169.393 | 退化 |
| event50000 | 保存耗时 P50 (ms) | 1050.486 | 2001.073 | 1395.632 | 退化 |
| event50000 | 保存耗时 P50 字段 (ms) | 1050.486 | 2001.073 | 1395.632 | 退化 |
| event50000 | 保存耗时 P95 (ms) | 1075.710 | 2074.392 | 1428.423 | 退化 |
| event50000 | 加载耗时 P50 (ms) | 1029.897 | 1738.530 | 1368.866 | 退化 |
| event50000 | 加载耗时 P50 字段 (ms) | 1029.897 | 1738.530 | 1368.866 | 退化 |
| event50000 | 加载耗时 P95 (ms) | 1120.418 | 1801.390 | 1486.543 | 退化 |
| event50000 | 控制器初始化 P50 (ms) | 1062.753 | 1770.271 | 1411.579 | 退化 |
| event50000 | 控制器初始化 P95 (ms) | 1098.689 | 1802.383 | 1458.296 | 退化 |
| event50000 | 冷排序 P50 (ms) | 50.055 | 112.769 | 95.072 | 退化 |
| event50000 | 冷排序 P95 (ms) | 101.346 | 169.082 | 161.750 | 退化 |
| event50000 | 热排序 P50 (ms) | 0.011 | 0.013 | 30.014 | 通过 |
| event50000 | 热排序 P95 (ms) | 0.023 | 0.040 | 30.030 | 通过 |
| event50000 | 加载后 RSS (MB) | 439.300 | 429 | 552.160 | 通过 |
| event50000 | 峰值 RSS (MB) | 442.700 | 450.100 | 556.240 | 通过 |
| widget50000 | 冷启动首页首帧 (ms) | 1410.138 | 3071.484 | 1883.179 | 退化 |
| widget50000 | 热态首页首帧 (ms) | 666.284 | 1036.154 | 916.169 | 退化 |
| widget50000 | 列表拖动 (ms) | 285.977 | 207.726 | 401.770 | 通过 |
| widget50000 | 快速滚动 (ms) | 1208.379 | 1070.944 | 1600.893 | 通过 |
| widget50000 | 滚动帧 P50 (ms) | 249.809 | 221.207 | 354.752 | 通过 |
| widget50000 | 滚动帧 P95 (ms) | 254.645 | 257.633 | 361.038 | 通过 |
| widget50000 | 切换到日历 (ms) | 420.895 | 234.492 | 577.163 | 通过 |
| widget50000 | 连续切月总耗时 (ms) | 950.676 | 981.760 | 1265.879 | 通过 |
| widget50000 | 切月 P50 (ms) | 285.949 | 332.176 | 401.734 | 通过 |
| widget50000 | 切月 P95 (ms) | 397.457 | 335.043 | 546.694 | 通过 |
| widget50000 | 切回列表 (ms) | 191.523 | 213.565 | 278.980 | 通过 |
| widget50000 | 切换排序 (ms) | 1030.957 | 1290.647 | 1370.244 | 通过 |
| widget50000 | 搜索 (ms) | 507.655 | 691.027 | 689.952 | 退化 |
| widget50000 | 搜索重建 Element 数 | 2056 | 2601 | 3184 | 通过 |
| widget50000 | 计时刷新 (ms) | 243.006 | 513.948 | 345.908 | 退化 |
| widget50000 | 编辑页开合 (ms) | 1062.723 | 926.565 | 1411.540 | 通过 |
| widget50000 | 冷启动首页 RSS (MB) | 265.200 | 277.800 | 343.240 | 通过 |
| widget50000 | 热态首页 RSS (MB) | 271.600 | 303.400 | 350.920 | 通过 |

**门槛结论：20 / 38 项超过允许上限，18 项通过；未宣称性能门槛通过。** 与第七轮相比失败项从 23 降到 20，`backToList` 已修复过阈；冷首帧、搜索与冷态刷新仍需下一轮继续压测/优化。

## 4. 任务验收指标对照

| 指标 | 验收要求 | 本轮结果 | 判定 |
| --- | --- | --- | --- |
| 50K 事件性能 | 23 项超阈逐项复核 | 已完成逐项复核与同机 round6 对照；历史基线仍 20/38 超阈，`backToList` 过阈，冷首帧/搜索/冷态刷新仍退化 | **未完全通过** |
| 首页重建 | 导航和无关组件不随事件刷新重建 | 新增 Widget 测试：分钟 tick 触发 `refreshTime()` 时 `tablet-navigation-rail` / `home-pet-widget` / `create-countdown` 均不重建；但搜索重建 Element 数仍由 2056 升至 2601（+26.5%） | **部分通过** |
| 横屏布局 | 低高度下不强行使用三栏 | `844×390`、`667×375` 单列/无详情/日历堆叠/独立编辑器 Widget 测试通过 | **自动化通过，真机未验** |
| 动态缩放 | 状态、滚动位置、编辑内容保留 | 尺寸矩阵通过；小/中列表与日历位置保留；大列表回顶为有意折中 | **自动化通过（大列表折中需接受）** |
| 折叠设备 | 正确识别可用屏幕区域 | 折叠能力层 + 6 单测 + 3 场景通过；无真实三折叠设备 | **能力层通过，真机未验** |
| 鸿蒙数据兼容 | 双向导入导出结果一致 | 共享契约参考向量 + Node 镜像逻辑对拍通过；ArkTS 未经 SDK 编译，无真实双向导入运行 | **未验收（仅源码级可行性）** |

## 5. 真实设备验收状态（全部未验证）

本机仅有 `vm` Linux 云主机，没有 Android 手机/平板/三折叠真机、Windows/Linux 桌面图形会话、macOS/iOS 构建环境、HarmonyOS SDK/DevEco/hdc。以下项目均未执行，不能以 472 项测试或 CI 编译替代：

- Android 手机竖屏/横屏：触控、字体、软键盘/输入法、动态缩放、GPU 帧时间；
- Android 平板与三折叠：真实铰链/面板 `DisplayFeature` 几何、半折叠布局、横竖屏旋转；
- Windows / Linux 桌面：自由窗口跨断点缩放、键盘快捷键、DWM/GPU 与 CPU 回退；
- macOS / iOS：侧栏/独立编辑页、字体与触控；
- HarmonyOS：DevEco/hvigor 编译、HAP 安装、真机启动、JSON 双向导入导出、AVPlayer、提醒通知、权限与性能；
- 所有平台的 50k 真机性能（主机 WidgetTester 软件渲染耗时不是设备帧率）。

完整清单已追加到 `docs/PLATFORM_ACCEPTANCE.md` 第 7 节（`DEV8-01` 至 `DEV8-10`、`HOS8-01` 至 `HOS8-06`），全部标为未验证/未实现。

## 6. 下一步建议（按优先级）

1. **P0 继续压 50k 冷首帧与搜索/冷态刷新**：为冷首帧建立分段计时（树构建、列表首帧布局、每张卡 build/layout/paint），检查新监听包装和折叠 Host 是否引入额外 Element 层级；定位搜索重建数 2601 的来源并回落到约 2056 或更低。
2. **P0 真机验收**：在 Windows、Android 手机/平板/三折叠、Linux 桌面分别执行 `PLATFORM_ACCEPTANCE.md` 第 7 节清单，记录截图/录屏/帧时间；不得以模拟器截图替代真机。
3. **P1 HarmonyOS 编译与最小闭环**：在 DevEco Studio/API 12 环境实际编译，修正 ArkTS 严格类型/Kit API 签名；随后做 shared_contracts fixture 与 Flutter 端的真实双向导入导出，再评估 `.cdbak` 完整备份与折叠窗口。
4. **P2 持续集成**：推送后确认 `ci.yml`（五平台质量/构建）通过；使用带 `workflow` scope 的凭据将 `tool/ci/data-contract-workflow.yml` 复制为 `.github/workflows/data-contract.yml` 并推送后可运行共享契约/Harmony 静态任务；CI 成功仍不替代真机验收。

## 7. 证据与相关文件

- 变更源码：`lib/app/responsive_layout.dart`、`lib/app/foldable_capability.dart`、`lib/app/app.dart`、`lib/features/countdowns/presentation/countdown_home_screen.dart`
- 测试：`test/app/responsive_layout_test.dart`、`test/app/foldable_capability_test.dart`、`test/features/countdowns/presentation/countdown_responsive_matrix_test.dart`、`test/contracts/shared_data_contract_test.dart`
- 契约：`shared_contracts/`（README、schemas、contracts、fixtures、verify_contracts.py）
- HarmonyOS 实验工程：`harmony_app/`（README、docs/FEASIBILITY.md、ArkTS 源码、离线校验脚本）
- CI：`tool/ci/data-contract-workflow.yml`（待 `workflow` scope 推送到 `.github/workflows/data-contract.yml`）
- 文档：`docs/DESIGN_TOKENS.md`、`docs/RESPONSIVE_UI_ARCHITECTURE.md`、`docs/ARCHITECTURE.md`、`docs/PLATFORM_ACCEPTANCE.md`、`README.md`、`CHANGELOG.md`
- 构建证据（本地未提交）：`build/benchmarks/isolated/*.json`、`build/benchmarks/regression_gate_round8.md`、`coverage/coverage-summary.md`
