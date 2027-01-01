# 测试报告与质量基线

最后更新：2027-01-01（Round30 全项目缺陷修复：修复 3 项已确认缺陷——数据恢复中心保护不受支持版本的主文件/`.bak` 不被旧备份覆盖或重建、完整备份宠物模块拒绝非整数 `schemaVersion`、健康检查备份快照诊断路径指向实际快照；新增 4 项测试，覆盖 `test/features/countdowns/data/data_health_repair_test.dart`、`data_health_check_test.dart` 与 `full_backup_test.dart`。当前基线 **666 项：665 通过 + 1 项 Windows-only 跳过**，覆盖率核心 91.42%、存储 86.16%、导入导出 86.76%、整体 86.95%；详见 [Round30 报告](ENGINEERING_AUDIT_2027-01-01_ROUND30.md)。Round29 稳定性债务清理（提交 `7cc37ad`，本地 662 项，远端 Cross-platform CI run `53070290201` 与 Data Contract CI run `53070290136` 均 success）见 [Round29 报告](ENGINEERING_AUDIT_2027-01-01_ROUND29.md)；Round28 缺陷清理（提交 `f5967ea`，本地 660 项）见 [Round28 报告](ENGINEERING_AUDIT_2027-01-01_ROUND28.md)；Round27 P0-2 见 [Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)，Round26 P0-1 见 [Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)，Round25 48 项全仓审计见 [Round25 报告](ENGINEERING_AUDIT_2026-12-31_ROUND25.md)；O1 与 P0-3/P1/P2 尚未整改，五平台真机/签名未验证，正式 RC 仍 No-Go）。
本文件是当前测试数量、跳过项、覆盖率与兼容检查的唯一汇总入口；README、CONTRIBUTING、DEVELOPMENT、RELEASE_CHECKLIST 中的当前状态以本文件为准，历史轮次报告中的数字保留为历史记录，不再当作当前基线。

## 1. 本轮实际运行结果（Linux 主机 `vm`）

环境：Linux x64 云主机，Flutter `3.47.1` / Dart `3.13.1`；无 Android SDK/adb/模拟器/JDK 17、无 Xcode/Windows、缺 `clang++`/GTK3。以下均为主机 L0 证据，不代表真机运行。Round24 提交 `8b83bd6` 的 Cross-platform CI run `52963378084` **8/8 success**、Data Contract CI run `52963378042` **success**；Round25 审计提交 `b55d464` 首次 macOS job 因 CocoaPods CDN DNS 环境失败、重跑 attempt 2 后 8/8 success，Data Contract CI run `52977821451` success（详见 [Round25 报告](ENGINEERING_AUDIT_2026-12-31_ROUND25.md)）；Round26 代码提交 `da51b6d` 的远端 CI 结果见 [Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)，Round27 代码提交 `1552db5` 的远端 CI 结果见 [Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)。这些仅代表对应提交的 L1 构建与静态契约检查，不等于设备运行验收。本表以 Round27 本地实测复验为准。

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式 | `dart format lib test tool`（本地）；CI `--output=none --set-exit-if-changed` | 通过，187 个文件 0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| 单元/组件测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | **666 项：665 通过，1 项跳过**（基线 662 项 + Round30 新增 4 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 通过 |
| 架构审计 | `dart tool/audit/architecture_audit.dart` | 75 文件、217 内部 import、0 分层违规、2 个已知循环、0 新增循环 |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS，9 合法 / 8 非法 fixture |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS，15 checks |
| 兼容向量（JS/ArkTS） | `node harmony_app/scripts/verify_compat_vectors.mjs` | PASS，16 checks |
| 兼容向量（Dart） | `flutter test --no-pub test/contracts` | 本轮全量测试中包含并通过 |
| Harmony 契约逻辑 / 设计 Token / 布局静态检查 | `node harmony_app/scripts/verify_contract_logic.mjs`、`verify_design_tokens.mjs`、`python3 harmony_app/scripts/verify_project_layout.py` | PASS（89 数值 Token、4 主题） |
| 兼容实验室 | `python3 tool/compat/run_compat_lab.py` | 4/4 语言侧 PASS；Kotlin 侧 `not-run` |
| 运行时证据校验 | `python3 tool/verification/runtime_evidence.py docs/evidence/runtime/host-vm-2026-12-30/manifest.json` | PASS，`{'blocked': 5}` |
| 50k 回归门槛 | `dart tool/benchmarks/check_regression.dart --current build/benchmarks_round14/core --baseline tool/benchmarks/baselines/round10_baseline.json --output build/benchmarks_round14/core/regression_gate.md` | 沿用 Round14 同主机基线 38/38；Round20 未改事件排序/存储/首页热路径，未重跑 50k 采样 |

> 覆盖率与平台运行限制：覆盖率是 Flutter 主机行覆盖率；平台专用文件在 Linux 主机无法被真实执行，因而文件覆盖率低不等于对应平台逻辑已验收。五平台构建与真机运行不因本表主机测试通过而自动通过。

Round25 审计复验（2026-12-31）：未新增/删除测试，全量 622 项（621 通过 + 1 跳过）；`verify_contracts.py` 9 valid/8 invalid、`verify_compat_vectors.py` 15 checks、架构审计 0 违规；审计提交 `b55d464` 的 Cross-platform CI run `52977821506` 重跑 attempt 2 后 8/8 success、Data Contract CI run `52977821451` success。

Round26 P0-1 复验（2026-12-31，提交 `da51b6d`）：新增 12 项数据恢复专项测试（全量 622 → **634**：633 通过 + 1 Windows-only 跳过），既有数据健康修复 14 项与修复 UI 4 项测试无回归；格式 185 文件 0 改动、静态分析 0 问题、覆盖率四项较 Round25 均上升、契约 9 valid/8 invalid 与 15 checks 通过、架构 75 文件/216 imports/0 违规/2 已知循环/0 新增循环；逐项证据、快照/提交点/恢复流程与未完成边界见 [Round26 P0-1 整改报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)。

Round27 P0-2 复验（2027-01-01，提交 `1552db5`）：新增 13 项存储一致性测试（全量 634 → **647**：646 通过 + 1 Windows-only 跳过），定向测试 52 + 40 + 68 项等全部通过；格式 186 文件 0 改动、静态分析 0 问题、覆盖率四项较 Round26 均上升、契约 9 valid/8 invalid 与 15 checks 通过、架构 75 文件/216 imports/0 违规/2 已知循环/0 新增循环；远端 Cross-platform CI run `53006367519` 8/8 success（quality 日志 `646 passed + 1 skipped`、覆盖率门槛通过，CI 报告全部 `lib/` 15120/17430 = 86.75%，与本地差 1 行为平台条件行差异）、Data Contract CI run `53006367563` success；逐项证据见 [Round27 P0-2 整改报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md) 与 [存储一致性](STORAGE_CONSISTENCY.md)。

Round28 缺陷清理复验（2027-01-01，代码提交 `f5967ea`）：修复 F1–F10 共 10 项（v2 恢复提交判定、媒体与导出写入回读恢复、跨午夜排序缓存、UTC 全天事件本地日历边界、读取错误期间 Wear 同步、共享 schema 字符串约束与旧空媒体字段归一化、背景图缓存清除、日期选择器范围、引导层语义阻断），新增 13 项测试，本地全量 660 项（659 通过 + 1 Windows-only 跳过）；远端 Cross-platform CI run `53058801388` 8/8 success、Data Contract CI run `53058801311` success；详见 [Round28 报告](ENGINEERING_AUDIT_2027-01-01_ROUND28.md)。

Round29 稳定性债务清理复验（2027-01-01，代码提交 `7cc37ad`）：复核 Round25 P0 数据恢复（修复安全/数据健康修复/存储一致性合并专项 33 项通过）；修复 D1（tick 索引已结清缓存绑定台账实例）与 D2（v2 已提交恢复校验受管资源存在与摘要，异常时保留日志与暂存）；新增 2 项测试（全量 660 → **662**：661 通过 + 1 Windows-only 跳过）；格式 187 文件 0 改动、静态分析 0 问题、契约 9 valid/8 invalid 与 15 checks、架构 75 文件/217 imports/0 违规/2 既有循环/0 新增循环；提交后续已推送远端，Cross-platform CI run `53070290201` success、Data Contract and HarmonyOS Native CI run `53070290136` success；详见 [Round29 报告](ENGINEERING_AUDIT_2027-01-01_ROUND29.md)。

Round30 全项目缺陷修复复验（2027-01-01，代码提交 `e765086`）：修复 D1（数据恢复中心保护不受支持版本的主文件/`.bak`，健康报告不可自动修复、计划为空且显式恢复源被拒绝）、D2（完整备份宠物模块拒绝非整数 `schemaVersion`）、D3（备份快照诊断 `filePath` 指向实际快照）；新增 4 项测试（全量 662 → **666**：665 通过 + 1 Windows-only 跳过）；目标测试 67 项、关联回归 69 项通过；格式 187 文件 0 改动、静态分析 0 问题、覆盖率核心 91.42%/存储 86.16%/导入导出 86.76%/整体 86.95%、契约 9 valid/8 invalid 与 15 checks、架构 75 文件/217 imports/0 违规/2 既有循环/0 新增循环；远端 Cross-platform CI run `53072354025` 8/8 success、Data Contract and HarmonyOS Native CI run `53072354097` success（L1）；详见 [Round30 报告](ENGINEERING_AUDIT_2027-01-01_ROUND30.md)。

## 2. 覆盖率明细

| 分组 | 已覆盖 / 总行数 | 行覆盖率 | 最低要求 | 结果 |
|---|---:|---:|---:|---|
| 核心业务（领域模型 + 控制器） | 1108 / 1212 | 91.42% | 90% | 通过 |
| 存储与文件读写 | 3588 / 4171 | 86.02% | 83% | 通过 |
| JSON 导入导出链路 | 1723 / 1986 | 86.76% | 84% | 通过 |
| 全部 `lib/` 代码 | 15230 / 17522 | 86.92% | 82% | 通过 |

Round30 修改/新增关注文件：`lib/features/countdowns/data/data_health_check.dart`、`lib/features/countdowns/data/data_health_repair.dart`、`lib/features/countdowns/data/full_backup.dart`，新增 `test/features/countdowns/data/data_health_repair_test.dart` 2 项、`data_health_check_test.dart` 1 项与 `full_backup_test.dart` 1 项。Round29 修改/新增关注文件：`lib/features/countdowns/domain/countdown_tick_index.dart`、`lib/features/countdowns/data/full_backup.dart`、`lib/features/countdowns/data/data_health_check.dart`（仅文案），新增 `test/features/countdowns/domain/countdown_tick_index_test.dart` 1 项与 `test/features/countdowns/data/full_backup_test.dart` 1 项。Round27 存储一致性关注文件见 [Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)，Round28 关注文件见 [Round28 报告](ENGINEERING_AUDIT_2027-01-01_ROUND28.md)。完整逐文件表由 `dart tool/coverage_report.dart` 生成。

## 3. 跳过项清单（唯一长期跳过）

| 测试 | 位置 | 适用平台 | 原因 | 重新启用条件 |
|---|---|---|---|---|
| “Windows low-memory mode defaults on and Impeller remains a restart choice” | `test/app_test.dart`（`skip: !Platform.isWindows`） | Windows 桌面 | 用例依赖 Windows 低内存模式/Impeller 默认值分支；Linux 主机按非 Windows 分支运行会得到不同默认值 | 在 Windows runner 执行该测试文件，或在 CI 增加 Windows 测试任务；在此之前不得把它计为通过 |
| 基准脚本（`tool/benchmarks/**`） | 位于 `tool/`，不在 `test/` | 主机 | 按需性能采样，不进入常规全量测试，避免耗时与阈值波动阻断功能回归 | 由性能专项手动/独立任务执行并归档结果 |
| Kotlin / Wear JVM 单测源码 | `wear_app/app/src/test/**` | Android/JDK17 | 当前 Linux 主机无 JDK 17 / Android SDK / 模拟器，`run_compat_lab.py` 标为 `not-run` | 在带 JDK17 + Android SDK 的构建环境执行 Gradle 测试与模拟器验收 |

Round27 新增 13 项通过测试（全量 634 → **647**；646 通过 + 1 Windows-only 跳过）：`storage_consistency_test.dart` 7 项（未知字段拒绝与导入预览、未来版本主文件 fail-closed、未来备份/临时阻止保存、未来主文件不被有效 `.tmp` 提升、临时回读失败保留主/备、改名后回读失败归档并恢复上一版）、宠物仓库 +2 项（未来主文件 fail-closed、未来备份/临时阻止保存）、玻璃设置 +2 项（未来版本写入拒绝、连续损坏分别归档 `.corrupt`/`.corrupt.1`）、背景仓库 +2 项（同长度篡改临时文件被逐字节校验拦截、目标回读失败从备份恢复）。Round26 新增 12 项通过测试（全量 622 → **634**；633 通过 + 1 Windows-only 跳过）：独立数据恢复安全专项测试，覆盖快照失败零修改、快照内容/SHA 校验、步骤后崩溃回滚、临时来源恢复、提交点后不回滚、历史写入失败收尾、快照篡改/外部新内容拒绝覆盖、固定时钟快照轮转与控制器启动自动恢复/只读保护。Round24 新增 2 项通过测试（全量 620 → **622**；621 通过 + 1 Windows-only 跳过）：`test/tooling_config_test.dart` 新增 CI #46 配置守卫（macOS/iOS 固定 `macos-15-intel`、45 分钟超时、禁止 `continue-on-error`、summary `if: always()` 且 needs 全部 7 个 job）与文档测试基线守卫（README/ROADMAP/TEST_REPORT 当前基线互相一致）。Round23 为纯文档更新，测试数量保持 620 项；Round22 未新增或跳过测试，测试数量保持 620 项；删除了针对旧可选曲目的动态分支，选择器目录断言固定为 1 项示例提示音。Round21 新增 2 项通过测试（全量 618 → **620**；619 通过 + 1 Windows-only 跳过）：手机 36 条事件列表滚动中段、键盘 `viewInsets.bottom=320` 的编辑页 Golden。Round20 新增 13 项通过测试（全量 605 → **618**；617 通过 + 1 Windows-only 跳过），无新增跳过：`.cdbak` 符号链接拒绝与多条目累计声明解压大小超限 2 项；恢复源选择服务集成测试 2 项（历史快照选源恢复且快照只读、越界路径拒绝）、选源文件变更后拒绝旧计划 1 项、恢复源选择对话框 UI 1 项；Golden 基线新增 7 张（月历、编辑页、数据概览、宠物面板、海洋主题、落日主题、减少动画首页）。Round16 新增 11 项（594 → 605）、第十五轮 3 项（591 → 594）与第十四轮 16 项（575 → 591）保留记录。

## 4. 本轮测试质量落点

- **Round27 P0-2 存储一致性**：事件库/事件/里程碑拒绝 JSON Schema 未声明的未知字段，导入预览与完整备份校验给出中文错误；事件/宠物/设置存储未来 `schemaVersion` 统一 fail-closed（不回退旧备份、不覆盖/不归档、不提升 `.tmp`）；事件与宠物写后精确回读、改名后失败归档损坏主文件并从备份恢复；背景图临时/目标逐字节校验及备份恢复；完整备份导入 journal v1/v2 清理 stale `.tmp` 并回读；玻璃设置损坏连续归档使用 `.corrupt`/`.corrupt.1`；新增 13 项测试。
- **Round26 P0-1 数据恢复与事务安全**：恢复前独立安全快照（`backups/repair-snapshots/`，含原主文件与提升 `.tmp` 来源字节，写入后回读校验 SHA-256）；journal v2 提交点（验证通过后先持久化 committed，再写历史/清日志）；未提交中断启动自动回滚、已提交中断只归档不回滚；快照或日志损坏让恢复抛错并保留现场且暂停编辑；POSIX rename 原子覆盖不再先删后改名，Windows fallback 使用 `.replace.bak`；新增 `data_recovery_safety_test.dart` 12 项。
- **Round22 早期内置曲库彻底清理**：`bundled_sound_catalog.dart` 仅保留自著 CC0 `sample_chime.wav`；移除最后一个可选旧曲目条目、`.gitignore` 旧 `.ogg` 规则及全仓库文档/脚本/PDF 中旧曲库数量与曲目名引用；资源目录仅 `.gitkeep` 与 `sample_chime.wav`，本地音频导入与静音降级路径保留。
- **Round21 Golden 补充**：新增手机大量事件列表（36 条事件、固定排序、滚动 520 px 后中段）与键盘弹出编辑页（`viewInsets.bottom=320`）两张主机测试渲染器基线，覆盖列表密度、滚动截断与键盘约束布局；不代表真机输入法与软键盘像素。
- **Round20 `.cdbak` 预检补强**：`ZipDirectory.read()` 之后、真正解压前遍历全部非目录条目累加声明解压大小，超过 512 MiB 立即拒绝；显式拒绝 Unix 符号链接条目；原有逐条解压后累计检查、中央目录越界/过大/条目数不符/ZIP64、5000 条目上限、截断/随机字节/重复条目、CRC、路径穿越继续通过。
- **Round20 恢复源选择**：健康检查报告新增“选择恢复源”，只读罗列有效 `.tmp`、`.bak` 与 `backups/*.json` 历史快照（排除事务/修复日志）；选源后生成 `restore-primary-from-selected-source` 计划，要求在 workspace 内且仅匹配受管路径，执行前重新探测并校验 SHA-256，变化则报 `DataHealthRepairStalePlanException`；执行后归档 `.corrupt`、不修改或删除所选快照，失败回滚并自动复验。
- **Round20 Golden 扩展**：由 7 张扩展到 14 张，新增手机月历、独立编辑页、数据概览面板、宠物面板、海洋主题、落日主题与系统减少动画首页；均为主机测试渲染器基线，不代表真机像素或帧率。

- **Round16 首次启动与删除撤销**：三页引导可跳过、带语义标签与减少动画跳页；完成状态写入 `glass-settings.v1.json`，Android 通知权限延后到引导完成后；删除撤销保存受管媒体字节，提示条关闭/新删除/导入/完整恢复使令牌失效，撤销保存失败回滚恢复媒体并保留重试。
- **Round16 错误反馈**：`AppErrorFeedback` 将校验失败、只读保护、不支持媒体撤销与未知错误映射为稳定错误码与文案，首页变更失败未知错误提供“重试”入口。
- **Round15 ZIP 中央目录预检**：在解析中央目录前读取 EOCD 并校验中央目录大小/偏移/条目数上限、分卷与 ZIP64 特例；越界、过大、声明条目不符或 ZIP64 包在 `ZipDirectory.read()` 前即被拒绝，不进入全量条目对象分配。
- **Round15 发布物清单**：`buildReleaseManifest` 生成 release-manifest.json，校验 tag/commit/版本/工具链/锁文件摘要/测试报告摘要/CI run 链接与五类资产平台/架构/字节数/SHA-256，忽略 `SHA256SUMS.txt` 与清单自身；`.github/workflows/release.yml` 已接入发布清单生成与 `SHA256SUMS.txt` 摘要追加；`.github/workflows/data-contract.yml` 已启用，`test/tooling_config_test.dart` 同时断言两条 workflow 的关键步骤、固定 action SHA 与官方设备包名；实际标签发布尚未触发。
- **Round15 身份与版本一致性**：HarmonyOS `bundleName/versionName/versionCode` 纳入 `release_check.dart`、项目静态检查与 `tooling_config_test.dart`，与根 `pubspec.yaml` 的 `0.1.2+3` 对齐；README/DEVELOPMENT/ARCHITECTURE/PRIVACY 清除过时的移动端导出与内置音频描述，旧审计文档标注历史快照。
- **ZIP 解压故障注入**：截断包、随机字节、重复条目、超过 5000 条目、单文件声明超限全部明确拒绝；既有 CRC、路径穿越、符号链接、假解压大小、导入中断恢复继续通过。
- **导入事务**：事务日志写入失败不改旧数据/资源/暂存；提交后回读不一致会回滚事件、资源与 v2 宠物/设置/背景；既有提交前失败、清理失败警告与异常退出恢复继续通过。
- **事件缓存一致性**：时钟回拨、跨日、时区/UTC 签名变化均触发重算；热缓存复用仍保留。
- **设置与背景恢复**：schemaVersion 1 旧设置保存升级为 2 且保留字段；背景主文件缺失/为空从 `.bak` 恢复；主备均缺失时启动清除失效偏好；写入失败保留当前图与备份。
- **升级兼容性**：旧版本安装（事件 schema v1、设置 schema v1、背景/封面/音频、旧 v1 `.cdbak`）升级到新版本后逐项保留；升级后导出 v2 完整备份并在干净环境恢复成功。
- **移动端导出**：Android 系统保存面板（`ACTION_CREATE_DOCUMENT`）与 iOS `UIDocumentPickerViewController` 通道已实现；Dart 参数/取消/错误/文案通过测试，旧原生壳回退私有目录；真机与模拟器尚未验证。
- **性能门禁**：Round14 四档基准归档 `docs/benchmarks/round14/`，50k 回归对比 Round10 基线 38/38 通过；首次运行宿主机基础 RSS 漂移与重跑通过在报告第 6 节披露，不隐藏；50k 备份导入约 15 s 仍为发布前观察项。

## 5. 性能与资源基线（主机侧，非真机）

- 四档完整矩阵：`docs/benchmarks/round14/{memory_curve,backup_roundtrip,event_stress_benchmark,widget_stress_benchmark}.{md,json}`。
- 50k 回归门槛：`docs/benchmarks/round14/regression_gate.md`，38 项检查全部通过（对比 Round10 基线；不同主机绝对耗时仅作同环境对照）。
- 50k 关键值：事件编码 1149.9 ms、解码 1357.2 ms、保存 1984.7 ms、加载 1671.2 ms、控制器初始化 1665.2 ms；Widget 冷/热首帧 2929.4/1173.0 ms、搜索 745.6 ms（重建 2033 Element）、冷/热首页 RSS 260.4/288.1 MB。
- 50k 完整备份往返：导出 2026.9 ms、导入 15329.2 ms（无媒体），导入耗时较 Round13 复测值上升，未改主链路，列发布前持续观察/优化项，不宣称通过历史目标。

## 6. 未验证与阻塞范围（不得误写为通过）

1. **移动端导出真机/模拟器**：Android 系统保存面板与 iOS 文件保存面板未实机点按；只完成 Dart 测试与远端 CI 构建。
2. **五平台真实运行**（Windows / Android / iOS / macOS / Linux L2/L3/L4）：当前仅 Linux 主机测试与 GitHub Actions L1 构建，`docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 五个平台均 `blocked`。
3. **Wear OS**：只有源码与测试向量，未 Gradle 编译、未模拟器安装/运行、未表冠/触摸/配对同步实测。
4. **HarmonyOS**：只有 OpenHarmony 5.0.3.135 公共 SDK 未签名 HAP 预检；官方 SDK 编译、HAP 签名安装、Stage 生命周期、通知、AVPlayer 音频焦点、折叠与 `.cdbak` 真机执行仍阻塞。
5. **真机内存分项**：PSS / Dart Heap / Native Heap 仍需真机或 VM Service；主机诊断中心标 `host-rss-only`，不冒充分项。
6. **无障碍真机**：VoiceOver/TalkBack 读屏、系统字体 1.3 倍以上全页面、键盘全程、高对比、减少动画与低端设备帧率/功耗未执行；现有语义埋点与布局测试仅属于主机 L0。
7. **产品性能**：50k 完整备份导入仍明显慢；Round14 复测约 15.3 s，后续需定位 ZIP/校验/写盘占比并评估后台 isolate/分阶段进度反馈。

## 7. 历史轮次记录索引

当前基线为 **666 项（665 通过 + 1 跳过）** 与上述覆盖率；此前 Round29 为 662（661+1）、Round28 为 660（659+1）、Round27 为 647（646+1）、Round26 为 634（633+1）、Round25 为 622（621+1）、Round22–23 为 620（619+1）、Round20 为 618（617+1）、Round16–19 为 605（604+1）、Round15 为 594（593+1）、Round14 为 591（590+1）、Round13 为 575（574+1）、Round12 为 567（566+1）、Round11 为 558（557+1）、Round10 为 520（519+1）。历史数字仅代表对应提交；若与旧文档冲突，以本文件和对应提交的 `git log` / CI artifact 为准。
