# Round18：代码—测试—文档—发布产物一致性审计

日期：2026-12-31（Asia/Shanghai）  
审计起始基线：`origin/main` 提交 `5eb602e`（含 Dependabot PR #6 合并提交 `0487187`；PR #6 合并后的 Cross-platform CI run `52882171027` 8/8 success、Data Contract CI run `52882171063` success）  
当前测试基线：**605 项（604 通过 + 1 项 Windows-only 跳过）**；本轮只修订文档，未改业务代码、依赖或测试。

> 用户看到的“CHANGELOG 仍写未推送”“ROADMAP 仍写 270 项/7 job”“README 仍写 67 首内置 OGG”等内容，经逐项核对属于更早快照或历史报告段落：当前 `main` 的 `README.md` 与 `ROADMAP.md` 顶部已使用 605 项测试 / 2 项内置音频目录的描述，CHANGELOG 的 301 项段落也已标注为历史阶段。本轮仍把残留的过时表述与历史快照边界修完整。

## 1. P0：远端代码与 CHANGELOG 对账

- 用户指出的第二批审计记录“仅保存在本地、未推送”对应 CHANGELOG 中 `全项目审计整改（第二批）` 的历史阶段段落（仍位于 `[Unreleased]` 下，因此容易被误读为当前状态）。
- 已通过 `git merge-base --is-ancestor <commit> origin/main` 逐一确认以下提交都在当前主线历史中：

| 提交 | 说明 | 状态 |
| --- | --- | --- |
| `ad7f963` | Harden full backup ZIP validation and commit boundary（`.cdbak` 流式解压、提交边界与清理边界） | 在 `main` |
| `a7bc459` | Harden settings and background persistence（玻璃设置/背景原子持久化） | 在 `main` |
| `aead2e3` | Cache sorted events and media file checks（排序缓存与媒体头检查缓存） | 在 `main` |

- 这些能力在后续 Round14/Round15/Round16/Round17 持续有测试与 CI 覆盖（`full_backup_test.dart`、`countdown_repository_test.dart`、`glass_settings_test.dart`、`background_store_test.dart` 等）。
- 已在该历史段落写明上述提交哈希、确认它们已是 `origin/main` 祖先，并把“未推送”限定为“截至该阶段结束时”的历史状态；当前口径指向 `docs/TEST_REPORT.md`。

## 2. P0：ROADMAP / README 测试基线口径

- **当前本地基线**：`flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` → **605 项：604 通过，1 项仅 Windows 用例在 Linux 跳过**。
- **当前远端 CI**：Cross-platform CI 共 **8 个 job**：`Format, analyze, test and coverage`、`Dependency security audit`、`Android release APK`、`Linux release build`、`Windows release build and installer`、`macOS release build`、`iOS simulator build`、`CI summary`。其中 `quality` job 运行同一套 Flutter 测试（CI 日志为 `+604 ~1: All tests passed!`），并生成覆盖率报告。
- 结论：**测试数量与 CI job 数量不是同一计数**。当前 `ROADMAP.md` 顶部已明确“本地 605 项 / 远端 8 个 job”，并在“当前基线”增加“测试与 CI 口径”条目；历史 270 项/7 job 只保留在 README 的逐日历史快照表中，并已加“历史阶段快照”表头说明。
- 不再把远端的 8 个 job 写成“8 项测试”，也不把本地 605 项写成“远端 CI 测试数”。

## 3. P0：音频分发核验

| 问题 | 实测证据 |
| --- | --- |
| 仓库干净克隆有哪些音频 | `assets/audio/library/` 受版本控制文件只有 `.gitkeep` 与 `sample_chime.wav`；`find assets/audio/library -type f` 无 `暮春.ogg` 或其他 `.ogg`。`sample_chime.wav` 为项目自著 CC0 示例提示音，66,194 字节，SHA-256 见 `assets/licenses/AUDIO-NOTICES.md` |
| 代码登记几项 | `bundled_sound_catalog.dart` 登记 2 项：`sample_chime.wav`（“示例提示音”）与可选 `暮春.ogg`（“暮春”）；运行时 `resolveAvailableBundledSoundPaths()` 通过 `AssetManifest` 过滤真实打包项 |
| 干净克隆实际可播放什么 | 1 首：`sample_chime.wav`；`暮春.ogg` 不在仓库构建产物中，选择器不显示该曲目；仍有静音默认路径与本地音频导入 |
| 何时会出现“暮春” | 仅当用户在本地放入有授权的 `assets/audio/library/暮春.ogg` 并重新构建/打包时才会进入该次构建产物；CI 构建从干净检出开始，不含该文件 |
| Windows 安装包 | `installer/countdown_days.iss` 打包 `build/windows/x64/runner/Release/*` 整个运行目录；因此默认包含 `sample_chime.wav`，若本地构建前提供 `暮春.ogg` 则一并包含 |
| 自动化验证 | `test/features/countdowns/presentation/bundled_sound_catalog_test.dart` 断言示例提示音存在、`rootBundle` 可读且 RIFF 头正确；`availability hides missing optional audio and uses sample in clean checkout` 在干净检出断言可用列表仅含示例提示音并验证 `runStartupMediaCheck`；`test/app_test.dart` 按文件是否存在动态断言选择器计数 |

- 已修正的过时文档：
  - `docs/ARCHITECTURE.md`：模块目录说明与第 8 节从“仅暮春 1 首”改为“示例提示音 + 可选暮春 2 项，按 AssetManifest 过滤”。
  - `docs/PLATFORM_COMPATIBILITY.md`：Linux 产物说明从“内置音频仅暮春”改为“默认含 `sample_chime.wav`，本地存在 `暮春.ogg` 且参与构建时一并打包”。
  - `README.md`：Windows 安装程序说明从“存在的内置音频暮春”改为“默认 `sample_chime.wav`，本地提供的可选 `暮春.ogg` 一并包含”。
  - `assets/licenses/AUDIO-NOTICES.md`：保持与实测一致（已为“随仓库 1 + 可选 1”口径）。
  - `docs/DATA_INTEGRITY_REVIEW.md`、`docs/liquid-glass-open-source-audit.md`：顶部增加历史快照说明，旧 67 首/270 项等只作历史记录。

## 4. P1：`.cdbak` 极端输入测试现状

已由 `test/features/countdowns/data/full_backup_test.dart`（28 项）及 `countdown_repository_test.dart` 覆盖：

- 路径穿越、重复条目、截断/随机字节、不支持格式版本、JSON/清单损坏；
- CRC32 不匹配、声明解压大小虚假、单文件声明超过上限、条目数超过 5000；
- 中央目录越界、中央目录过大（4 MiB 上限）、声明条目数与 EOCD/实际不符、分卷/ZIP64 特例在解析前拒绝；
- 事务日志写入失败、准备阶段暂存失败、提交后回读不一致回滚、资源写入成功但 JSON 提交失败回滚、JSON 提交成功但旧资源清理失败只记警告、导入中途异常退出启动回滚；
- 损坏恢复日志暂停操作且不修改任何数据、导出→清理→导入→再导出→再导入不变量。

**仍缺的自动化用例（记录为下一轮 P1 待补，不在本轮改代码）**：

1. Unix 符号链接 ZIP 条目的显式拒绝用例（`full_backup.dart` 已有 `isUnixSymlink` 检查，但测试未单独构造符号链接条目断言）；
2. “累计声明解压总大小超过 512 MiB”在解压前预检的用例（当前代码在逐个解压后累计检查 `maximumFullBackupUncompressedBytes`，尚缺一次声明总量预检及对应测试，避免多文件组合消耗解压资源）。

## 5. P1：恢复入口与真实设备矩阵

- **恢复入口已存在，不只是只读检查**：设置中的“检查数据健康”打开 `countdown_data_health_dialog.dart`：
  1. 只读报告展示健康状态、问题与建议，可复制脱敏诊断；
  2. 存在可修复问题时提供“查看修复计划”，由 `DataHealthRepairService.buildPlan` 校验当前文件指纹并列出步骤（从有效 `.bak` 恢复主文件、提升有效 `.tmp`、用有效主文件重建损坏备份）；
  3. 仅用户点击确认后执行；每步写事务日志，失败回滚并保留证据；完成后自动重新加载并复验健康状态；
  4. 测试：`data_health_repair_test.dart`（11 项：计划、过期计划拒绝、并发锁、步骤失败回滚、外部覆盖检测、中断日志归档、损坏日志安全失败等）、`data_health_repair_ui_test.dart`（3 项：预览/确认/复验、无步骤禁用、失败重试）与 `data_health_check_test.dart`（16 项只读检查）。
- **仍暂缓**：从任意历史备份交互式选择恢复源（ROADMAP 已改为精确表述，不再把整个恢复向导标为计划中）；本轮 README 第 82 行已补充“查看修复计划 → 确认 → 自动回滚/复验”的真实行为。
- **真实设备矩阵**：`docs/PLATFORM_COMPATIBILITY.md` 与 `docs/PLATFORM_ACCEPTANCE.md` 已把 Debug/Release 编译、模拟器运行、真实设备运行分列。当前证据：
  - Windows：仅本机真实运行截图（0.1.2 周期）与 CI Release 构建；
  - Android：CI Release APK（debug 签名回退），无模拟器/真机启动记录；
  - iOS：CI 模拟器 Debug 编译，无模拟器启动与真机记录；
  - Linux：CI `tar.gz` 构建，无桌面环境启动记录；
  - macOS：CI x86_64 ZIP，无真机运行、未签名/未公证；
  - Wear OS：仅有源码，未 Gradle 编译/未模拟器运行；
  - HarmonyOS：仅 OpenHarmony 公共 SDK 未签名 HAP 预检，无官方 HarmonyOS SDK/签名/真机验证。
- 这些设备验收缺口不是文档修改可以补齐的，仍需对应 macOS/Xcode、Android SDK/模拟器、Wear 工具链、官方 HarmonyOS 环境和真机；本轮没有把 CI 构建改写成真机完成。

## 6. P2：Golden、性能诊断与正式发布流程现状

- **Golden UI 回归**：`test/visual/device_golden_test.dart` 已用 `matchesGoldenFile` 校验 7 张 PNG 基线（`test/visual/goldens/`）：普通手机竖屏、手机低高度横屏、阔直板竖屏/横屏、双折叠双面板、三折叠三面板、1.3 倍字体大折叠。覆盖 Liquid Glass 卡片、响应式布局与减少/大字体场景；ROADMAP 已新增该行并标为已完成（主机），真机视觉/帧率仍待设备验收。
- **性能诊断基线**：主机侧已有 1k/10k/25k/50k 事件/Widget/内存/备份往返四档基线（`docs/benchmarks/round14/`）、50k 回归门槛 38/38（对比 Round10 同主机）、Debug/Profile 诊断中心（帧耗时、重建、内存分项、环形缓冲、复制 JSON）。真机 PSS/Dart Heap/Native Heap、动画帧耗时与 24 小时 soak 仍为 blocked，未宣称通过。
- **正式发布流程**：`.github/workflows/release.yml` 已含 validate/ci/publish 与 `release-manifest.json`、合并 `SHA256SUMS.txt`；`docs/ANDROID_RELEASE_SIGNING.md`、`docs/RELEASE_CHECKLIST.md`、`SECURITY.md`、Issue/PR 模板与许可证说明已存在。未完成项：真实 Android keystore 与正式签名 APK/AAB、Apple 签名/公证、首次语义化 `v*.*.*` 标签与 Release 产物校验、私密漏洞报告启用（2026-12-31 通过 GitHub API 复核仍为 `{"enabled":false}`）。`SECURITY.md` 与发布检查单已如实标注该阻塞，待仓库管理员在 Settings 中启用后更新。

## 7. 结论与下一步

- 本轮（Round18）为**纯文档一致性修订**：测试数量保持 605 项，不新增功能，不改业务代码与依赖，不触碰已通过的冻结条件。
- 建议下一轮（若用户确认）只做 P1 两项：补齐 `.cdbak` 符号链接与累计声明解压上限的代码/测试，并继续在具备真机/官方 SDK 的环境补平台验收证据；P2 的正式签名、私密漏洞报告、首次 Release 仍需维护者授权/环境。
