# Countdown Days 第十四轮维护报告：发布前定点整改、升级兼容与功能冻结

日期：2026-12-30  
基线：`main` 分支 `0977678`（第十三轮已推送，CI run `52712004041` 8/8 成功）；本轮提交 `fbcd9d0`（CI run `52727119801` 8/8 成功）。  
主题：按用户“再做一轮针对性整改，然后冻结功能”的要求，只处理 P0/P1 真实缺口与升级兼容测试；完成后执行功能冻结，不再新增功能，进入正式发布准备。

> **结论先行**：本轮修复了 2 个真实边界缺陷（旧设置 schemaVersion 1 保存时未升级、后台切时区后事件排序缓存未失效）并新增背景 `.bak` 自动恢复；新增 ZIP 故障注入、导入事务提交前/后异常、时区缓存、设置/背景恢复与旧版本整机升级兼容测试，共新增 **16 项**通过测试；全量 **591 项（590 通过 + 1 Windows-only 跳过）**，覆盖率核心 91.37%、存储 85.33%、导入导出 85.75%、整体 86.55%；50k 隔离事件/Widget 回归门槛对比 Round10 基线 **38/38 通过**；架构审计 0 违规、0 新增循环；契约/兼容向量/运行时证据检查通过；五平台及质量/汇总 8 个 CI job 全部 success（run `52727119801`，仅代表构建，不代表真机运行）。**开发冻结已生效**：此后只允许发布阻断缺陷与验收证据补充，不再新增功能；真机验收、Wear OS、官方 HarmonyOS 等 blocked 项仍须在发布准备阶段闭环，不能把本轮门禁通过当作正式发布签收。

## 1. 本轮定向整改清单与落点

| 优先级 | 用户要求 | 本轮处理 | 结果 |
|---|---|---|---|
| P0 | ZIP 解压故障注入 | 新增截断 ZIP、随机字节、重复条目、超过 5000 条目、单文件声明超限 5 类拒绝测试；既有 CRC/路径穿越/符号链接/假解压大小/中断恢复继续运行 | 主机测试通过 |
| P0 | 导入事务测试 | 新增“事务日志写入失败不修改旧数据/资源/暂存目录”与“提交后回读不一致时回滚事件、资源及 v2 模块文件”2 项；既有提交前失败、清理失败警告、异常退出恢复、损坏恢复日志继续通过 | 主机测试通过 |
| P0 | 事件缓存一致性 | 排序缓存加入时区偏移与 UTC/local 签名；时钟回拨、跨日、时区签名变化均重算；新增时区/UTC 切换测试，既有回拨/跨日/重复事件测试保留 | 修复 + 测试通过 |
| P0 | 设置和背景恢复 | 修复旧设置 `schemaVersion:1` 保存仍写 1 的问题；新增 `AppBackgroundStore.recover()`，主背景缺失/为空时从 `.bak` 恢复，否则清理失效设置；写入失败仍保留当前图与备份 | 修复 + 测试通过 |
| P1 | 移动端文件导出 | Android 用系统 `ACTION_CREATE_DOCUMENT` 保存面板、iOS 用 `UIDocumentPickerViewController` 导出；Dart 侧统一 channel、原生失败/cancel 处理与旧壳私有目录回退；`content://` 显示为友好位置 | Dart 全部测试通过；原生仅代码审查 + CI 构建，未真机验证 |
| P1 | 性能基准复测 | 完整重跑 1k/10k/25k/50k 内存、备份往返、隔离事件/Widget 矩阵；50k 回归门槛对比 Round10 基线 38/38 通过；首次宿主机 RSS 波动已在第 6 节说明 | 主机复测通过 |
| P1 | 文档同步 | 更新 README、ROADMAP、CHANGELOG、TEST_REPORT、PLATFORM_ACCEPTANCE、RELEASE_CHECKLIST；新增本报告与 `RELEASE_FREEZE_CHECKLIST.md` | 完成 |
| 额外 | 升级兼容性测试 | 新增端到端旧版本安装→新版本加载/保存→新完整备份→干净设备恢复测试：事件、设置、背景、封面、音频、旧 `.cdbak` 全部保留 | 主机测试通过 |

## 2. 真实缺陷与代码修复

### 2.1 旧设置升级后 schemaVersion 仍为 1

- 位置：`lib/app/glass_settings.dart` `_update()`。
- 原因：原代码为 `{'schemaVersion': 2, ...existing}`，旧文件自身的 `schemaVersion:1` 覆盖了前面的 2；每次修改设置后文件仍宣称 schemaVersion 1。读取虽然兼容，但后续版本无法依据版本号做升级分流。
- 修复：改为 `{...existing, 'schemaVersion': 2}`，保留全部旧字段并把版本升为 2。
- 证据：升级兼容测试写入 schemaVersion 1 旧设置，修改透明度后断言 `schemaVersion == 2`，且背景路径、主题、玻璃开关、GPU 开关等字段全部保留。

### 2.2 时区变化后排序缓存未失效

- 位置：`lib/features/countdowns/application/countdown_controller.dart`。
- 原因：原缓存只比较绝对时刻是否回拨、边界是否经过；设备在运行中切换时区（或 UTC/local 语义变化）不改变绝对时刻回拨判断，却会改变本地日历日与状态排序，导致复用旧顺序。
- 修复：缓存记录 `(timeZoneOffset.inMinutes, isUtc)` 签名，签名变化与回拨/跨日一样重算并写入新缓存；热路径仅一次整数比较，不改变缓存复用策略。
- 证据：`countdown_sort_cache_test.dart` 新增时区/UTC 切换缓存失效测试；既有回拨、午夜跨日、重复事件滚动测试全部通过。

### 2.3 背景主文件损坏时 `.bak` 不参与启动恢复

- 位置：`lib/app/app_background_store.dart`、`lib/app/app.dart`。
- 实现：`AppBackgroundStore` 增加 `recover(path)`；`FileAppBackgroundStore` 校验受管路径，主文件存在且非空直接返回；主文件缺失或为空而 `.bak` 可用时原子恢复并清理 `.tmp`；两者均不可用返回 `null` 并清理 `.tmp`。`MemoryAppBackgroundStore` 保持一致语义。
- 启动行为：`_resolveBackgroundPath()` 在加载设置时调用 `recover`；返回 `null` 时清除失效的 `backgroundPath` 偏好并回退默认背景；临时 I/O 异常保留路径供下次重试，不误删偏好。
- 证据：新增“缺失主图从备份恢复”“空主图从备份恢复”“主备均缺失返回 null 并清临时文件”“有效主图保留且拒绝非受管路径”4 项，以及 App 启动清除失效路径 1 项。

## 3. 新增测试与已有覆盖

- 新增 16 项测试：
  - `test/features/countdowns/data/full_backup_test.dart`：ZIP 5 类异常合并 1 项、事务日志写入失败 1 项、提交后回读不一致回滚 1 项（累计该文件 27 项）；
  - `test/migration/legacy_upgrade_compatibility_test.dart`：旧版本整机升级兼容 1 项；
  - `test/features/countdowns/application/countdown_sort_cache_test.dart`：时区/UTC 切换缓存 1 项；
  - `test/app/app_background_store_test.dart`：背景恢复 4 项；
  - `test/app_test.dart`：启动清理失效背景路径 1 项；
  - `test/platform/mobile_file_export_test.dart`：移动导出参数透传、取消、空名称、原生错误、位置文案 5 项；
  - `test/features/countdowns/presentation/countdown_data_transfer_test.dart`：移动 `content://` 友好展示 1 项。
- 既有 P0 覆盖继续保留并通过：ZIP CRC 不匹配、路径穿越、符号链接、声明解压大小虚假、导入中途异常退出恢复、损坏恢复日志、v2 异常退出回滚、资源写入失败回滚、清理失败警告等。
- 升级兼容测试覆盖：旧 `countdowns.v1.json`（schemaVersion 1）、旧 `glass-settings.v1.json`（schemaVersion 1）、背景图片、封面、音频、旧 v1 `.cdbak` 备份文件；新版本加载后逐项断言内容与字节完整，再保存升级事件存储/设置、生成 v2 完整备份并恢复到干净环境，断言全部资源与设置保留。
- 跳过项仍只有 1 项 Windows-only 内存模式用例，原因与重启用条件见 `docs/TEST_REPORT.md`；无新增跳过、无静默跳过。

## 4. 移动端文件导出说明

- Dart：新增 `lib/platform/mobile_file_export.dart`，channel `countdown_days/export`，参数 `suggestedName/bytes/mimeType`；返回目标 URI/平台标记，取消返回 `null`；原生异常原样抛出；缺少 channel 的旧原生壳回退到私有 `exports` 目录，不阻塞导出。
- Android：`MainActivity` 使用 `Intent.ACTION_CREATE_DOCUMENT` 调起系统保存面板，`onActivityResult` 写入用户选定 URI；校验空字节/非法文件名；并发导出拒绝；Activity 销毁回报 `activity_destroyed`；无需存储权限。
- iOS：`AppDelegate` 注册同一 channel，将字节写入临时目录后用 `UIDocumentPickerViewController(forExporting:asCopy:true)` 打开系统“文件”保存面板；成功/取消经 delegate 回调，完成后清理临时目录；iPad/Scene 通过 key window 顶视图呈现。
- 展示：`describeCountdownExportLocation()` 把 Android `content://` 与 iOS 平台标记转为“系统文件选择器所选位置”/“系统“文件”应用所选位置”，不把不可读 URI 直接展示给用户。
- 限制：当前 Linux 主机无 Android SDK/Xcode，只完成 Dart 测试、代码审查与远端五平台 CI 编译验证；**尚未在 Android/iOS 真机或模拟器实际点按系统保存面板**，不能记作真机通过。

## 5. 架构与契约检查

| 检查 | 本轮结果 |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool` | 176 个文件 0 改动 |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 0 问题 |
| `dart tool/audit/architecture_audit.dart` | 73 文件、213 条内部 import、0 层级违规、2 个已知循环、0 新增循环 |
| 契约 `verify_contracts.py` | PASS，9 valid / 8 invalid |
| 兼容向量 Python / JS-ArkTS / Dart | PASS（15 / 16 / 12） |
| Harmony 契约逻辑 / Token / 布局静态 | PASS（89 数值 Token、4 主题） |
| `run_compat_lab.py` | 4/4 语言侧 PASS；Kotlin 仍 `not-run` |
| `runtime_evidence.py` | PASS，`{'blocked': 5}` |

## 6. 性能基准复测与门槛

归档：`docs/benchmarks/round14/`（`memory_curve.*`、`backup_roundtrip.*`、`event_stress_benchmark.*`、`widget_stress_benchmark.*`、`regression_gate.md`）。

### 6.1 50k 回归门槛

- `check_regression.dart --current build/benchmarks_round14/core --baseline tool/benchmarks/baselines/round10_baseline.json` → **38/38 通过，exit 0**。
- 关键值：JSON 编码 P50 1149.9 ms、解码 1357.2 ms、保存 1984.7 ms、加载 1671.2 ms、控制器初始化 1665.2 ms、冷排序 115.5 ms、热排序 0.012 ms；事件加载后 RSS 304.8 MB、峰值 412.0 MB；Widget 冷/热首帧 2929.4/1173.0 ms、搜索 745.6 ms（重建 2033 Element）、冷/热首页 RSS 260.4/288.1 MB。
- 波动说明：第一次四档完整运行出现宿主机进程基础 RSS 整体抬高（widget 50k 冷/热 337.1/381.7 MB，其中热态超过绝对 RSS 门槛 369.16 MB，但冷/热增量 106.7/43.0 MB 与基线一致），判断为宿主机瞬时基线漂移而非代码回归；随后完整重跑四档得到 260.4/288.1 MB 并通过 38/38。该波动保留记录，不把单次通过写成“绝对无波动”；正式发布前仍按同主机复测。

### 6.2 其他复测值（主机，非真机）

| 领域 | 本轮值 | 说明 |
|---|---|---|
| 内存曲线 50k | 起始 168.1 MB，持续变化 +1.44 MB，线性斜率 +0.326 MB/周期，搜索 P95 29.28 ms | 与 Round13 的生命周期趋势一致；宿主机起始 RSS 本身高于 Round13，不比较跨时绝对起始值 |
| 事件 50k | 见 6.1；搜索重建元素不适用；排序热缓存 0.012 ms | 时区签名检查未破坏热缓存复用 |
| 备份往返 50k | 导出 2026.9 ms，导入 15329.2 ms，归档 0.8 MB，恢复 50000，导入后 RSS 364.6 MB | 复测仍明显慢于 Round13 的 12.1 s；本轮未改备份导入主链路，已列为发布前待优化/持续观察项，不宣称已解决 |
| 备份往返 10k/25k | 导出 460.7/1054.9 ms，导入 3021.9/7615.7 ms | 仅主机无媒体数据，不能替代真机存储基线 |

## 7. 功能冻结条件与当前状态

冻结基线：本报告对应提交 `main` 分支（Round14）。冻结后不再新增功能，只接受 P0 发布阻断修复与验收证据补充；任何新功能需用户明确解除冻结。

| # | 冻结条件 | 当前状态与证据 |
|---:|---|---|
| 1 | 静态分析无错误和警告 | 通过：`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；格式 0 改动 |
| 2 | 自动化测试全部通过，平台跳过项有明确原因 | 通过：591 项（590 通过 + 1 Windows-only 跳过）；原因与重启用条件见 `TEST_REPORT.md` |
| 3 | 备份、恢复、导入和导出异常测试通过 | 通过：ZIP 故障注入、事务提交前/后回滚、恢复日志、设置/背景恢复、移动导出 Dart 测试全部通过 |
| 4 | 50,000 条事件性能没有未解释的明显回归 | 通过：Round10 基线回归门槛 38/38；首次宿主机 RSS 波动与理由已记录；50k 备份导入仍慢作为发布前持续优化项单独披露 |
| 5 | 五平台构建成功 | 通过：提交 `fbcd9d0` 的 GitHub Actions run `52727119801` 中 Android APK、iOS 模拟器、Windows、Linux、macOS 与质量/汇总 8 个 job 全部 success |
| 6 | README、ROADMAP、CHANGELOG 状态一致 | 通过：统一指向 Round14、591 项、覆盖率与冻结状态，见三份文件顶部 |
| 7 | 本地修改推送后，远端 CI 成功 | 通过：`main` 推送 `fbcd9d0` 后 run `52727119801` conclusion success（8/8） |

详细发布前核对项见 `docs/RELEASE_FREEZE_CHECKLIST.md`。7 项冻结条件已全部满足，开发冻结生效并转入正式发布准备；正式发布仍需补齐第 8 节平台真机证据与发布签收。

## 8. 未完成/阻塞与发布准备阶段

以下均不属于本轮功能开发范围，但必须在正式发布前由对应环境补齐，不能因本轮主机门禁通过而标为完成：

1. Android/iOS 真机或模拟器实际验证系统保存面板（本轮只有 Dart 测试与 CI 编译）。
2. 五平台真实运行证据（Windows / Android / iOS / macOS / Linux L2/L3/L4），当前 `manifest.json` 五平台 `blocked`。
3. Wear OS Gradle 编译、模拟器与真实配对同步；官方 HarmonyOS SDK/签名/真机；Kotlin 契约向量实跑。
4. 真机 PSS / Dart Heap / Native Heap 与无障碍、系统字体、高对比、减少动画验收。
5. 50k 完整备份导入约 15 s 的优化与复测（不阻塞冻结，但在正式发布前需明确接受或优化）。

## 9. 最终判断

本轮补上了用户点名的 P0/P1 缺口和升级兼容闭环，修复的是可复现的真实边界，不是堆测试数量。功能开发到此冻结：项目下一阶段的目标是补齐平台真机证据、完成发布前检查并签收，而不是继续增加功能或无限延长测试轮次。
