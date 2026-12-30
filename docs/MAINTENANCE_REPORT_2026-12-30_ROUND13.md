# Countdown Days 第十三轮维护报告：工程可靠性清单审计、缺口修复与四档基线

日期：2026-12-30  
基线：`main` 分支 `8707c57`（第十二轮已推送，CI run `52699398106` 8/8 成功）。  
主题：对应用户以 Round10 为起点命名的“第十一轮 Engineering Reliability & Cross-Platform Validation”完整 20 项清单，先审计仓库已有能力，只对真实缺口写代码/测试/文档，不重复造轮子，也不把 blocked 项包装成已完成。

> **轮次说明**：用户把 Round10 之后的完整清单称为“第十一轮”，而仓库在收到该清单前已提交 Round11（`26082ad`，工程底座）与 Round12（`8707c57`，设备能力/诊断/无音频/Harmony 键盘）。为不改写 git 历史，本轮记为 **Round13**；本文末尾给出用户 20 项与本轮/前两轮的逐项映射。用户清单是需求全集，Round11/12 是其中已落地的部分，不另造第二套平行路线图。

> **结论先行**：本轮新增架构依赖审计（0 层违规/0 新增循环）、修正同步引擎两个真实边界（重复请求被误判为冲突、旧版 v1 客户端复活墓碑）并补 6 项故障注入测试、补 1 项备份“导出→清理→导入→再导出→再次导入”不变量测试、兼容向量扩到 11 个与 4 个日期语义、把 25k 纳入四档性能/内存/备份矩阵并归档结构化报告；全量测试 575 项（574 通过 + 1 Windows-only 跳过）、覆盖率门槛通过（核心 91.24%、全部 86.37%）、50k 回归门槛对比 Round10 基线 38/38 通过。**五平台真实运行、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机 PSS/Dart Heap/Native Heap 与无障碍真机验收仍 blocked**，下文明确列出。

## 1. 架构依赖治理（用户清单第 1、3 项）

### 1.1 新增自动审计

- 新增 `tool/audit/architecture_rules.dart`：扫描 `lib/**/*.dart` 的 `package:countdown_days/` import，按 `domain / data / application / presentation / platform / sync / app / main` 分层检查允许方向；用 Tarjan 强连通分量计算文件级循环；允许仅两组已审计循环；统计 `AdaptiveDisplayEngine` 决策入口与界面层 `Platform.is*` 分支。
- 新增 `tool/audit/architecture_audit.dart`：生成 `docs/ARCHITECTURE_DEPENDENCIES.md`；存在分层违规或新增循环时退出码非 0。
- 新增 `test/tooling/architecture_rules_test.dart`：进入每次 `flutter test`；当前结果为 72 文件、212 条内部 import、**0 分层违规、2 个已知循环、0 新增循环**。
- 新增 `docs/ARCHITECTURE_GOVERNANCE.md`：记录允许依赖方向表、两个已知循环（`liquid_glass ↔ liquid_glass_sampled`、`countdown_audio_backend_io ↔ countdown_audio_player`）的原因与退出条件、设备形态决策唯一入口、平台隔离边界、公共接口、弃用策略与模块变更影响清单。
- 真实结构修正：`startup_media_check.dart` 属于倒数事件媒体启动检查，不属于 `lib/app` 共享基础设施，已移动到 `lib/features/countdowns/presentation/` 并更新 `main.dart` 与测试 import；`lib/app` 对 feature presentation 的特例删除。
- 设备决策入口：生产代码仅剩 `countdown_home_screen.dart` 的 3 处调用（首页 build 快照解析、回退 resolve 与编辑路由）；界面层 7 处 `Platform.is*` 全部进入自动审计清单，只用于音频后端/文件对话框/桌面快捷键/窗口行为，不用于判断手机/平板/折叠。`MediaQuery.sizeOf` 只用于局部弹层/编辑器尺寸约束，不承担设备形态仲裁。

### 1.2 边界

- 外接屏热插拔、自由窗口连续缩放、半折叠连续切换、真实键盘动画仍缺设备级连续事件证据；当前仅能证明快照/纯逻辑/Widget 测试与静态入口约束。
- 渲染质量三档与设计 Token v2 已在 Round10/11 落地（89 数值 Token、4 主题、Flutter/ArkTS 对拍）；Wear Kotlin 侧 Token 对拍未在本机执行，高对比/减少动画真机表现仍待验收。

## 2. 同步 v2 故障注入与两个真实缺陷修复（用户清单第 5 项）

### 2.1 修复

1. **重复同步请求被误判为冲突**：第一版 `CrossDeviceSyncEngine.apply` 在首次应用后本地 `revision=2`，同一 envelope 重放时 `baseRevision=1 != localRevision=2`，会落入“设备版本不一致”分支返回 `conflictPending`。现在在通用 base 守卫之前检测“精确重放”：当 `ready.revision == localRevision`、无未决 conflict，且全部事件/墓碑/pendingOps 均与本地同 revision 且内容一致时，返回 `upToDate`、`appliedOperations=0`、无冲突；首次应用仍按原逻辑执行。
2. **旧版 schema v1 客户端复活 v2 墓碑**：v1 只有全局 revision、没有 per-event revision 与墓碑，旧手表离线缓存或带旧事件的快照可能在全局 revision 更高时覆盖新端的删除墓碑。现在识别 `envelope.schemaVersion < 2`，只要本地存在该事件墓碑，就保留删除并报告冲突，不静默复活。
- 回退保障：既有 8 项冲突测试、同步契约测试、手机端 Wear 绑定测试全部继续通过；删除/编辑冲突、墓碑保留、幂等 ack 与退避策略未改变。

### 2.2 新增故障注入测试（`test/sync/sync_fault_injection_test.dart`，6 项）

| 场景 | 断言 |
|---|---|
| 同一事件请求重复发送 | 首次 `synced` 且仅 1 条事件；重放 `upToDate`、0 应用、无冲突 |
| 带 pendingOps 的重复请求 | 首次应用 1 次；重放 `upToDate`、仍只有 1 条记录 |
| 设备时钟偏差 | 时间戳早但 revision 更新 → 按 revision 接受；时间戳未来但 revision 较旧 → 冲突并保留本地 |
| 旧版 v1 设备同时在线 | 旧版全量快照遇到本地墓碑 → 冲突、不复活、墓碑保留 |
| 网络反复断开/进程重启 | 离线队列 JSON 持久化后恢复，失败不丢操作；重复 ack 幂等；未 ack 项跨重启保留 |
| 同步中途退出 | 分块传输恢复 JSON 后从下一块继续；重复已提交块不前进；乱序块拒绝且不推进状态 |

### 2.3 跨语言契约扩充（用户清单第 4 项）

- `shared_contracts/fixtures/compat/vectors.json` 从 8 个向量扩到 **11 个**：新增 `store-v1`（旧存储迁移输入）、`sync-envelope-legacy-v1`、`sync-envelope-wear-offline-queue`；日期语义向量仍为 4 个。
- 校验结果：Python `verify_compat_vectors.py` **15 checks**；JS/ArkTS `verify_compat_vectors.mjs` **16 checks**；Dart `test/contracts` **12 项**；`verify_contracts.py` 9 合法/8 非法 fixture；`run_compat_lab.py` 4/4 语言侧通过。
- **未完成**：Kotlin 侧 `WearCompatVectorsTest.kt` 仍未实际执行（当前无 JDK17/Android SDK），`run_compat_lab.py` 如实标 `not-run`；非法输入的跨语言拒绝仍以 Python schema+Dart 测试为主，Kotlin 同等拒绝用例待环境执行。

## 3. 存储与完整备份不变量（用户清单第 6 项）

- 在 `test/features/countdowns/data/full_backup_test.dart` 增加 1 项“导出、清理、导入、再次导出的清单与资源引用保持不变量”（该文件累计 24 项通过）：
  - 源环境含两个事件（一带封面+音频、一纯文本），首次导出后导入干净环境；
  - 干净环境再次导出，比较两代 manifest：dataFiles 角色/必需项一致、resourceFiles 的 `role/required/byteSize/sha256` 多重集一致、references 以目标资源角色与摘要归一后一致、事件数/封面数/音频数一致；
  - 事件 JSON 对托管资源路径归一（因为导入会重新生成受管文件名）后完全相等；
  - 第二代归档再导入第三个干净环境，仍恢复两个事件且封面/音频字节与 `soundName` 完整。
- 既有覆盖继续保留并全量通过：v1→v2、非法日期/坏清单/坏摘要/ZIP 路径穿越/炸弹超限/资源写入失败回滚/清理失败警告/导入中途退出恢复/损坏恢复日志/v2 宠物/设置/背景/未引用音频整体恢复与异常回滚。

## 4. 1k/10k/25k/50k 性能、内存与备份基线（用户清单第 7、8、17 项）

### 4.1 内存曲线（每档独立 `flutter test` 进程）

产物：`docs/benchmarks/round13/memory_curve.{md,json}`（`run_memory_curve.py` 已把 25,000 加入默认四档）。数据来源为 Linux 主机 `ProcessInfo.currentRss`，**不是** Android/iOS 真机 PSS。

| 事件数 | RSS 起始 | 前半均值 | 后半均值 | 持续变化 | 线性斜率/周期 | 搜索 P95 | 排序 P95 | 过滤 P95 |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1,000 | 85.91 MB | 86.068 MB | 86.714 MB | +0.646 MB | +0.144 MB | 0.970 ms | 0.043 ms | 5.118 ms |
| 10,000 | 93.215 MB | 95.822 MB | 102.699 MB | +6.877 MB | +1.563 MB | 5.952 ms | 0.238 ms | 10.501 ms |
| 25,000 | 108.48 MB | 110.366 MB | 109.891 MB | -0.476 MB | -0.156 MB | 16.162 ms | 0.870 ms | 32.330 ms |
| 50,000 | 120.387 MB | 123.242 MB | 124.391 MB | +1.148 MB | +0.241 MB | 22.529 ms | 1.231 ms | 47.989 ms |

解读：事件对象生命周期在既有实现中保持受控；主机 RSS 仍有采样波动与 10k 档 +6.877 MB 的持续变化，不宣称“零增长”；需真机长时与 Dart Heap/Native Heap/PSS 分项确认。

### 4.2 隔离事件/Widget 全矩阵（1k/10k/25k/50k；每档独立进程，冷/热分开）

产物：`docs/benchmarks/round13/{event_stress_benchmark,widget_stress_benchmark}.{md,json}`。

| 事件数 | JSON 编码 | 解码 | 保存 | 加载 | 控制器初始化 | 加载后 RSS |
|---:|---:|---:|---:|---:|---:|---:|
| 1,000 | 13.046 ms | 15.471 ms | 26.095 ms | 20.097 ms | 21.339 ms | 112.9 MB |
| 10,000 | 156.444 ms | 174.031 ms | 248.862 ms | 254.062 ms | 267.323 ms | 146.1 MB |
| 25,000 | 394.769 ms | 488.600 ms | 698.406 ms | 609.544 ms | 633.163 ms | 261.4 MB |
| 50,000 | 790.513 ms | 960.711 ms | 1374.210 ms | 1145.599 ms | 1227.423 ms | 347.6 MB |

| 事件数 | 冷启动首帧 | 热态首帧 | 快速滚动 | 搜索 | 搜索重建数 | 计时刷新 | 编辑页开合 | 冷/热首页 RSS |
|---:|---:|---:|---:|---:|---:|---:|---:|---:|
| 1,000 | 1899.009 ms | 692.184 ms | 989.25 ms | 529.637 ms | 2070 | 327.713 ms | 582.942 ms | 222.8 / 266.4 MB |
| 10,000 | 1854.409 ms | 677.005 ms | 917.884 ms | 506.203 ms | 2033 | 308.556 ms | 604.134 ms | 229.5 / 278.4 MB |
| 25,000 | 1760.740 ms | 786.471 ms | 956.098 ms | 538.935 ms | 2033 | 327.777 ms | 541.847 ms | 239.0 / 270.5 MB |
| 50,000 | 1925.753 ms | 825.852 ms | 889.457 ms | 566.993 ms | 2033 | 311.588 ms | 613.478 ms | 259.7 / 291.0 MB |

说明：Widget 数据来自主机 `WidgetTester` 软件测试渲染器，包含测试手势/帧等待，不代表真机 GPU 帧时间；搜索重建 Element 数在 25k/50k 均保持 2033，未随数据量线性增长。

### 4.3 回归门槛（同主机对比 Round10 基线）

`dart tool/benchmarks/check_regression.dart --current build/benchmarks --baseline tool/benchmarks/baselines/round10_baseline.json --output build/benchmarks/regression_gate.md` → **38 项检查全部通过**。归档：`docs/benchmarks/round13/regression_gate.md`。对比 Round10：编码 790.5 vs 1183.8 ms、解码 960.7 vs 1396.5 ms、保存 1374.2 vs 1950.2 ms、加载 1145.6 vs 1671.7 ms、热态首帧 825.9 vs 1313.7 ms、编辑页 613.5 vs 788.9 ms、冷/热首页 RSS 259.7/291.0 vs 261.5/286.8 MB。不同主机/软件渲染器历史绝对门槛不作跨机结论。

### 4.4 完整备份导出/导入（每档独立进程，无媒体资源）

新增 `tool/benchmarks/backup_roundtrip_benchmark_test.dart` 与 `tool/benchmarks/run_backup_roundtrip.py`；产物：`docs/benchmarks/round13/backup_roundtrip.{md,json}`。

| 事件数 | 归档大小 | 导出耗时 | 导入耗时 | 恢复数量 | 导入后 RSS |
|---:|---:|---:|---:|---:|---:|
| 1,000 | 0.0 MB | 72.9 ms | 364.9 ms | 1,000 | 109.3 MB |
| 10,000 | 0.2 MB | 355.2 ms | 2687.9 ms | 10,000 | 151.8 MB |
| 25,000 | 0.4 MB | 801.5 ms | 6046.6 ms | 25,000 | 230.2 MB |
| 50,000 | 0.8 MB | 1593.7 ms | 12112.1 ms | 50,000 | 377.7 MB |

**明确问题**：50k 完整备份导入约 12.1 s（10k 约 2.7 s），明显慢于导出（1.6 s）。该数据首次建立基线，不宣称通过某个历史上限；下一轮需拆分 ZIP 解压、摘要、JSON 解析、预导入快照与回读耗时，评估后台 isolate/进度反馈/批处理优化；不得用“无媒体资源”掩盖真实资源场景更重的成本。

### 4.5 内存分项与资源释放边界

- 诊断中心已将 `rssBytes / pssBytes / dartHeapBytes / nativeHeapBytes` 分字段，主机缺失时标 `host-rss-only`；本机无法取得真实 PSS/Dart Heap/Native Heap，未伪造。
- 既有 50 次切换音频、50 次首页进入退出、图片缓存上限等回归继续通过；真机 50k 长时资源曲线仍 blocked。

## 5. 测试治理与文档统一（用户清单第 15、16、17、20 项）

- 新增 `docs/TEST_REPORT.md` 作为当前测试数量/跳过/覆盖率/性能索引的唯一入口：
  - 当前 **575 项（574 通过 + 1 Windows-only 跳过）**，无新增跳过；
  - 唯一长期跳过项登记原因与重新启用条件；
  - 覆盖率：核心 91.24%、存储 85.18%、导入导出 85.25%、整体 86.37%，门槛通过；
  - 基准脚本、Kotlin/Wear 单测标为 `not-run` 而非隐性通过。
- 清理活跃文档中的过期数字：`CONTRIBUTING.md`（397）、`docs/ARCHITECTURE.md`（472）、`docs/DEVELOPMENT.md`（397 覆盖率段）、`docs/RELEASE_CHECKLIST.md`（270）改为引用 `TEST_REPORT.md`；README/ROADMAP/CHANGELOG 本轮新增 Round13 条目并注明历史表是历史。
- `docs/RELEASE_CHECKLIST.md` 增加架构审计、契约/兼容向量、运行证据校验、四档基准、文档数字一致性与链接检查门禁；CI 仍为原 8 个 job，未新增 workflow（缺 `workflow` scope），不虚构自动化已启用。
- 模块依赖图与变更影响清单见 `docs/ARCHITECTURE_GOVERNANCE.md` 与自动生成 `docs/ARCHITECTURE_DEPENDENCIES.md`；开源贡献入口（CONTRIBUTING、DEVELOPMENT、ARCHITECTURE、Issue/PR 模板、SECURITY、行为守则/许可证）已存在并本轮去除过时数字，不重复创建。

## 6. 用户 20 项清单逐项映射与状态

状态口径：**已完成（主机可复现）** / **部分完成（有主机证据，仍缺真机或环境）** / **阻塞（当前环境无法执行）**。本表是用户清单的实施台账，不新建第二份路线图。

| # | 清单项 | 本轮/前轮落点 | 状态 |
|---:|---|---|---|
| 1 | 统一设备能力仲裁层 P0 | Round12 快照/键盘/宿主尺寸/单栏；Round13 入口审计仅首页+引擎 3 处调用 | 已完成（主机）；真机连续折叠/自由窗口/外接屏 **阻塞** |
| 2 | 统一设计 Token P1 | Round10/11 Token v2、89 数值 Token、4 主题、Flutter/ArkTS 对拍；README 记录 | 部分完成；Wear Kotlin Token 对拍未执行，真机字体/高对比 **阻塞** |
| 3 | 模块依赖治理 P1 | 本轮 `architecture_rules/audit` 脚本+测试、治理文档、0 违规/0 新增循环、`startup_media_check` 归位 | 已完成（静态） |
| 4 | Dart/ArkTS/Kotlin 契约对拍 P0 | 本轮向量扩 11 个+4 日期；Python/JS/Dart 通过、9/8 fixture；Kotlin 源码在但 `not-run` | 部分完成；Kotlin 实跑 **阻塞** |
| 5 | Sync v2 冲突与故障注入 P0 | 本轮修重复请求幂等与 v1 墓碑复活，新增 6 项故障注入；既有冲突/队列/分块测试全过 | 已完成（逻辑层）；真实双设备 **阻塞** |
| 6 | 存储与备份恢复专项 P0 | 本轮导出→清理→导入→再导出→再导入不变量；既有 24 项备份测试全过 | 已完成（主机） |
| 7 | 1k/10k/25k/50k 完整性能矩阵 P0 | 本轮补 25k，内存/事件/Widget/备份四档归档；50k 回归 38/38 通过 Round10 基线；备份导入 12.1 s 列为待优化 | 已完成（主机）；真机性能 **阻塞** |
| 8 | 内存与资源生命周期治理 P0 | 四档 RSS 曲线；既有 50 次资源释放回归；诊断中心分项契约 | 部分完成；PSS/Dart Heap/Native Heap 真机 **阻塞** |
| 9 | 渲染质量分级 P1 | Round10 已有完整/轻量/基础三档 `GlassEffectPolicy` 与低端降级测试；README 记录 | 部分完成；低端真机帧率/功耗 **阻塞** |
| 10 | Android 五类设备形态验证 P0 | 设备形态纯逻辑/Widget 测试既有；本机无 SDK/adb/模拟器/JDK17 | **阻塞** |
| 11 | Wear OS 编译与模拟器运行 P0 | 独立工程、Kotlin 测试源码、模拟器模板既有；本机未 Gradle 编译/未运行 | **阻塞** |
| 12 | HarmonyOS 官方环境验证 P0 | Round12 键盘 inset 接入+OpenHarmony 公共 SDK 未签名预检；官方 SDK/签名/真机未执行 | **阻塞**（仅有预检） |
| 13 | 五平台真实运行矩阵 P0 | 仅有 CI L1 构建；`manifest.json` 五平台 `blocked`，`runtime_evidence.py` 校验 PASS | **阻塞** |
| 14 | Golden 视觉回归扩展 P1 | Round10 已有 7 张（普通竖/低高横、阔直板竖/横、双折叠、三折叠、字体 1.3）；本轮未新增 golden 场景 | 部分完成；键盘/高对比/多密度/Liquid 质量档 golden 未补齐 |
| 15 | 测试质量治理 P1 | 本轮 TEST_REPORT、跳过项登记、新增架构门禁测试；无长期静默 skip | 部分完成；重复/脆弱测试自动扫描与覆盖率趋势未自动化 |
| 16 | 发布门禁 P1 | 本轮 RELEASE_CHECKLIST 增加架构/契约/运行证据/基准/文档一致性检查；CI 仍 8 job、无新 workflow | 部分完成；门禁尚未全自动脚本化 |
| 17 | 自动化性能回归报告 P1 | 本轮四档 JSON+Markdown 归档、50k 回归脚本对 Round10 通过；`run_memory_curve.py`/`run_backup_roundtrip.py` 可复现 | 部分完成；跨轮全指标自动比较与报告发布未自动化 |
| 18 | 无障碍与易用性 P2 | 既有语义标签、键盘控件测试、字体 1.3 golden、减少动画/高对比 Token；本轮审查 | 部分完成；VoiceOver/TalkBack、键盘全程、真机字体矩阵 **阻塞** |
| 19 | 首次安装体验 P2 | Round12 自著 CC0 `sample_chime.wav`、启动媒体检查不阻塞、可选音频缺失降级、编辑页空状态；本轮全量测试通过 | 已完成（主机）；安装包真机未验证 |
| 20 | 开源贡献体验 P2 | 已有 CONTRIBUTING/DEVELOPMENT/ARCHITECTURE/Issue/PR 模板；本轮新增治理/测试报告并清理过期数字 | 已完成（文档）；GitHub 远端模板效果未以真实贡献 PR 验证 |

## 7. 本轮实际验证记录（Linux 主机）

| 检查 | 结果 |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool` | 通过，173 文件 0 改动 |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` | 575 项：574 通过 + 1 Windows-only 跳过 |
| `dart tool/coverage_report.dart ... --enforce` | 通过：核心 91.24%、存储 85.18%、导入导出 85.25%、全部 86.37% |
| `dart tool/audit/architecture_audit.dart` | 72 文件、212 import、0 违规、2 已知循环、0 新增循环 |
| `python3 shared_contracts/scripts/verify_contracts.py` | PASS，9 valid / 8 invalid |
| `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS，15 checks（11 向量 + 4 日期） |
| `node harmony_app/scripts/verify_compat_vectors.mjs` | PASS，16 checks |
| `flutter test --no-pub test/contracts` | PASS，12 项 |
| `node harmony_app/scripts/verify_contract_logic.mjs`、`verify_design_tokens.mjs`、`python3 verify_project_layout.py` | PASS（89 Token、4 主题） |
| `python3 tool/compat/run_compat_lab.py` | 4/4 语言侧 PASS；Kotlin `not-run` |
| `python3 tool/verification/runtime_evidence.py .../manifest.json` | PASS，五平台 `blocked` |
| `python3 tool/benchmarks/run_memory_curve.py` | 四档完成，归档 `docs/benchmarks/round13/memory_curve.*` |
| `python3 tool/benchmarks/run_backup_roundtrip.py` | 四档完成，归档 `docs/benchmarks/round13/backup_roundtrip.*` |
| `COUNTDOWN_BENCH_SCALES=1000,10000,25000,50000 COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart` | 四档事件/Widget 冷热完成，归档 `event_stress_benchmark.*`、`widget_stress_benchmark.*` |
| `dart tool/benchmarks/check_regression.dart --current build/benchmarks --baseline tool/benchmarks/baselines/round10_baseline.json` | PASS，38/38 检查通过 |

本轮没有修改 HarmonyOS 源码或原生平台构建，未重跑 OpenHarmony 预检；Round12 的未签名 HAP 预检结果（sha256 `9fbf066da61205786388e8be8e44b6b6ba69aaac1d88046707cca6b3f0add950`、`signed=false`、`deviceRun=not-run`）仅为历史编译级证据，不是本轮官方 HarmonyOS 验收。

## 8. 未完成项与下一步（不堆新功能）

1. **平台运行**：在 Windows、Android 模拟器/真机、iOS 模拟器、macOS 沙盒、Linux 桌面补齐 L2/L3 证据，并按 `runtime_evidence.py` 归档截图/日志/设备信息；完成前保持 `blocked`。
2. **Wear OS**：在 JDK17 + Android SDK 环境执行 Gradle 编译、Kotlin 契约向量/同步测试、圆方屏模拟器、表冠/触摸与手机-手表真实配对同步。
3. **HarmonyOS 官方环境**：官方 SDK 编译、HAP 签名安装、Stage 生命周期、通知/音频焦点、折叠与 `.cdbak` 双向执行；公开 OpenHarmony 预检不能替代。
4. **备份导入性能**：针对 50k 12.1 s 拆分阶段耗时并优化（后台 isolate/进度反馈/减少重复回读），以同一四档基准复测并对比 Round13 基线。
5. **真机内存与无障碍**：接入 PSS/Dart Heap/Native Heap 实测；完成 VoiceOver/TalkBack、键盘全程、1.3 倍以上字体全页面、高对比/减少动画与低端设备帧率/功耗验收。
6. **自动化门禁**：在具备 `workflow` 权限后将契约/架构/性能/运行证据检查纳入 CI，并增加重复/脆弱测试扫描与跨轮性能自动对比报告。

最终判断保持不变：项目已经不缺功能，最需要的是把每项已有能力用可复现的门禁与真实设备证据闭环。本轮把能在当前 Linux 主机完成的审计、故障注入、备份不变量与四档基线补齐，并把无法验证的部分继续如实标 blocked。
