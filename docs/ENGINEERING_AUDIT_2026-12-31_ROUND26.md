# Countdown Days Round26 工程质量审计与 P0-1 整改报告

审计日期：2026-12-31  
基线提交：`160c3bf`（`docs: record Round25 audit CI results`，本地与远端 `origin/main` 一致、工作区干净）  
本批代码提交：`da51b6d`（`fix: harden data repair with safety snapshots and atomic commit`）  
执行范围：用户最终收尾清单第一阶段 **P0-1 数据恢复与事务安全**（按“先做 P0、分批整改、不一次改全部底层模块”的要求；未修改 P0-2、P0-3 及 P1/P2 业务模块）

## 1. 结论摘要

Round25 报告（[ENGINEERING_AUDIT_2026-12-31_ROUND25.md](ENGINEERING_AUDIT_2026-12-31_ROUND25.md)）将“数据恢复中心缺少恢复前独立安全快照、修复写入为先删后改名窗口”列为唯一阻塞 P0。本轮先复核当前代码，确认该缺陷仍存在，并额外发现一个同属 P0-1 的集成缺口：

1. **恢复前无独立、可验证的持久化安全快照**：旧 `executeRepair` 只在内存保存 `originals`，并把原损坏文件另存 `.corrupt` 归档；进程退出后内存快照丢失，无法在启动时自动回滚未完成事务。
2. **修复写入存在先删后改名窗口**：旧 `_atomicReplaceBytes` / `_writeJsonAtomically` 先删除目标文件再改名临时文件，POSIX 下本可单次 rename 原子覆盖；Windows 回退也没有受控的回滚副本。
3. **未完成修复的启动自动恢复未接线**：`DataHealthRepairService.recoverInterruptedRepair()` 原先只被测试调用，`CountdownController._load()` 只调用完整备份导入的 `recoverInterruptedImport()`；健康检查文案提示“重新启动应用识别”，但真实启动不会自动处理修复事务日志。
4. **v1 事务日志没有提交点与回滚语义**：旧日志只记录步骤完成状态，无法区分“已到达提交点”与“写入中途崩溃”，也没有快照摘要校验；外部新内容可能被无条件覆盖或无法恢复被清理的 `.tmp` 临时来源。

本批整改后，P0-1 的代码与自动化验证实现以下闭环：**安全快照先于日志与目标文件落盘 → journal v2 记录提交点 → 步骤写入后回读校验 → 复验通过后先持久化 committed 提交点 → 启动时按 journal 状态自动回滚或归档 → 失败保留现场且绝不覆盖外部新内容**。本地新增 12 项数据恢复专项测试，全量 634 项通过（633 通过 + 1 项 Windows-only 跳过），覆盖率门槛通过。

**边界声明**：本轮只完成第一阶段 P0-1；`P0-2 存储一致性`、`P0-3 媒体资源与数据关联` 以及 P1/P2 尚未逐项审计与整改，不宣称整个 P0 或 26 项清单完成。本轮全量测试、覆盖率、契约、架构与 CI 均为主机 L0 / 远端 L1 证据，不代表 Windows/Android/iOS/macOS/Linux 真机或模拟器运行，也不代表 HarmonyOS / Wear OS 验收。

## 2. 问题定位与证据（基线 `160c3bf`）

| 问题 | 文件与位置（基线） | 复现条件 | 影响范围 | 判定 |
|---|---|---|---|---|
| P0-1-A 无持久化恢复前安全快照 | `lib/features/countdowns/data/data_health_repair.dart` 旧 `executeRepair`、`_recordHistory`（基线约 520-700 行） | 修复步骤写入目标文件后进程退出；重启后内存 `originals` 丢失 | 修复事务中断后原文件不可自动恢复，只能依赖 `.corrupt` 归档或人工备份恢复 | 已证实缺陷（Round25 阻塞项） |
| P0-1-B 先删后改名窗口 | 旧 `_atomicReplaceBytes` / `_writeJsonAtomically`（基线约 1055-1088 行） | POSIX 上目标已删除、临时文件尚未改名时进程退出或写失败 | 主文件/备份/日志可能缺失，留下临时文件等待人工判断 | 已证实缺陷 |
| P0-1-C 启动未自动恢复修复事务 | `lib/features/countdowns/application/countdown_controller.dart` 旧 `_load()` 仅调用 `recoverInterruptedImport`；`recoverInterruptedRepair()` 除测试外无 `lib/` 调用点 | 修复中断后重启应用 | 健康检查提示“重启识别”，但启动不会自动回滚/归档，编辑继续在未完成事务上运行 | 已证实缺陷（本轮复核新发现） |
| P0-1-D v1 日志无提交点/快照绑定 | `recoverInterruptedRepair` 旧实现仅归档日志并“未自动修改当前数据文件” | 修复在步骤完成后、复验前退出 | 无法判断新数据是否已提交，也无法安全回滚；已删除的 `.tmp` 来源无法恢复 | 已证实缺陷 |
| P0-1-E Windows 覆盖 rename 回退无持久化回滚副本 | 旧 `_atomicReplaceBytes` / `_writeJsonAtomically` 直接先删目标 | Windows 上 rename 覆盖失败时删除目标后改名仍可能失败 | 目标短暂缺失或永久缺失；无受控回退副本 | 潜在风险（代码审计确认，本轮无 Windows 运行环境，以单元逻辑与 POSIX 测试覆盖，Windows 真机未验证） |

## 3. 实际整改内容

### 3.1 恢复前安全快照（`data_health_repair.dart`）

- 位置：`executeRepair` 在创建 journal 或改写任何目标之前，调用新版 `_writeRepairSafetySnapshot`（当前约 1733 行）；快照写入 `backups/repair-snapshots/<taskId>[-N].json`。
- 快照版本 `snapshotVersion: 1`，记录 `taskId`、`planId`、`capturedAt`、`reason: health_repair_pre_commit`、步骤元数据，以及每个受影响文件的 `{path, role, existed, size, sha256, bytesBase64}`。
- 对 `promoteTemporaryToPrimary` 额外以 `role: promoted_temporary_source` 保存原 `.tmp` 源文件字节，确保崩溃后不仅恢复主文件，也能恢复被移除的临时来源。
- 写入采用“临时文件 → flush → 回读长度与 SHA-256 → rename 到新文件名”的 `_writeNewFileAtomically`，随后再次读取并通过 `_decodeRepairSafetySnapshotBytes` 校验条目数、角色、存在性、大小与摘要。
- 快照创建失败（包括测试注入的磁盘写失败）会包装为 `DataHealthRepairException`，此时尚未写 journal、未改目标文件，不改动任何原数据。
- 快照保留上限为 10 份（`_pruneRepairSafetySnapshots` 按修改时间轮转，保留当前任务快照，清理失败不影响已提交数据）。
- 校验快照路径必须位于 `backups/repair-snapshots/` 下；恢复时校验 `snapshotSha256`、`taskId`、`planId`、目标路径必须属于受管 `countdowns.v1.json` / `.bak` / `.tmp`，`promoteTemporaryToPrimary` 来源必须为 `.tmp`；快照中的临时来源必须存在原始字节。

### 3.2 journal v2、事务提交点与失败回滚

- journal 写入 `journalVersion: 2`，新增 `status: inProgress|committed`、`phase`、`commitPoint: false|true`、`committedAt`、`snapshotPath`、`snapshotSha256` 与每步 `operations`。
- 执行顺序：安全快照落盘并校验 → 写入 `inProgress` journal → 每步执行前保留原损坏文件的 `.corrupt` 归档 → 原子替换目标 → 回读 SHA-256 与 `CountdownStoreCodec.decode` 校验 → 标记步骤并更新 journal → 删除已提升的 `.tmp` → 强制执行健康检查复验与逐文件摘要复验。
- 复验不通过：回滚已触碰步骤、恢复 `.tmp`，记录 `verification_failed` / `verification_failed_rollback_incomplete`，清理日志（失败则保留 journal 供重启恢复）。
- 复验通过：**先将 journal 以原子写入持久化为 `status: committed, commitPoint: true`**，此后才进入历史写入、日志删除、快照轮转。提交点之后任何历史写入或清理失败都返回 `success: true, verified: true, rolledBack: false`，保留 committed journal 与快照供下次启动收尾，绝不回滚已验证的数据。
- 提交前任意异常（非模拟进程退出）：回滚至内存 `originals` 并恢复 `.tmp` 来源；历史写入或日志删除失败时保留 journal 与快照，供重启按快照恢复；不会静默吞掉失败或覆盖外部新内容。

### 3.3 原子替换（`data_health_repair.dart`）

- `_writeJsonAtomically` 与 `_atomicReplaceBytes` 统一走 `_replaceFileAtomically`（当前约 1674 行）：同目录临时文件写入 → flush → 回读长度与 SHA-256 校验 → `temporary.rename(target.path)`。
- POSIX 上直接 rename 覆盖已有目标，不再先删除目标，消除“删除后改名失败”窗口。
- Windows 上若 rename 覆盖抛出 `FileSystemException`，仅当目标为普通文件时进入 fallback：旧字节写入 `${target}.replace.bak` 并回读校验 → 删除目标 → rename 临时文件 → 失败则 `fallback.copy(target.path)`；成功后删除回滚副本。若进程在 fallback 中退出，下一次启动的 `_restorePendingReplaceBackupIfNeeded` 会用 `.replace.bak` 恢复缺失文件并给出明确错误，损坏则保留现场。
- 所有新文件（快照、恢复的 pending journal）走 `_writeNewFileAtomically`，目标名在 rename 前不存在，写入中断只会留下可清理的临时文件。

### 3.4 启动恢复与 v1 兼容（`data_health_repair.dart`、`countdown_controller.dart`、`app.dart`）

- `recoverInterruptedRepair()`（当前约 977 行）支持 v1 与 v2：
  - **v1 旧日志**：保持旧行为，写入 `interrupted` 历史并归档日志，不自动修改数据文件（兼容旧版本，提示保留现场）。
  - **v2 committed**：不回滚数据；若历史中无同 `taskId` 的 `completed` / `completed_after_restart`，追加 `completed_after_restart`，删除 journal/lock 与残留 `.replace.bak`，轮转快照；历史写入失败保留 journal 并返回明确说明。
  - **v2 inProgress**：先校验快照路径、SHA-256、任务/计划标识、文件角色与受管目标集合；预检每个目标与临时来源当前内容：
    - 原存在目标当前摘要等于快照原摘要：跳过（已回滚或从未改写）；
    - 等于 journal 记录的本次写入后摘要：列入从快照恢复；
    - 原不存在目标被创建且摘要等于写入后摘要：列入删除；
    - `.tmp` 来源缺失：列入从快照恢复；存在但摘要不同：拒绝；
    - 其他未知/外部新内容：抛 `DataHealthRepairException`，保留 journal、快照与现场，不覆盖任何文件。
  - 预检全部通过后执行恢复、删除新建目标、恢复 `.tmp`、清理本次任务临时文件 `${basename}.repair-$taskId*.tmp` 与残留 `.replace.bak`，逐一按快照 SHA 复验；历史记 `interrupted_rolled_back`，删除 journal/lock；历史写入失败则保留 journal 供下次启动幂等重试。
  - journal 无法读取或无法解析时抛明确异常并保留现场，不删除证据。
- 控制器接线：`CountdownController` 新增可选 `dataHealthRepairService`（`countdown_controller.dart:69,80`）；`_load()` 在完整备份导入恢复之后、`repository.load()` 之前调用 `await repair.recoverInterruptedRepair()`（`:265-267`）；捕获 `DataHealthRepairException` 时清空事件缓存、设置 `_hasReadError = true` 与“数据修复自动恢复失败，为保护数据已暂停编辑：…”（`:290`）。
- `CountdownDaysApp` 将已有的 `_dataHealthRepairService` 传入 `CountdownController`（`lib/app/app.dart:185`）。
- `data_health_check.dart` 的 `repair_journal_pending` 建议文案更新为“重新启动应用会自动依据事务日志收尾；未到提交点从安全快照回滚，已提交不回滚”。

## 4. 实际修改文件清单

提交 `da51b6d`（6 files changed, 1825 insertions(+), 75 deletions(-)）：

| 文件 | 变更 |
|---|---|
| `lib/features/countdowns/data/data_health_repair.dart` | 安全快照、journal v2、提交点、原子替换、启动恢复 v1/v2、路径与快照校验、失败回滚与历史记录、测试钩子 |
| `lib/features/countdowns/application/countdown_controller.dart` | 注入 `dataHealthRepairService`，启动时先恢复修复事务再加载数据；特定错误进入只读保护 |
| `lib/app/app.dart` | 将 `_dataHealthRepairService` 传入 `CountdownController` |
| `lib/features/countdowns/data/data_health_check.dart` | `repair_journal_pending` 建议文案与新自动恢复语义对齐 |
| `test/features/countdowns/data/data_recovery_safety_test.dart` | 新增 12 项数据恢复专项测试（661 行） |
| `docs/ARCHITECTURE_DEPENDENCIES.md` | 架构审计自动更新：内部 import 215 → 216（`features/application → features/data` 6 → 7），0 违规、2 已知循环、0 新增循环 |

## 5. 新增测试与针对性/回归验证

新增 `test/features/countdowns/data/data_recovery_safety_test.dart`，12 项全部通过：

1. 安全快照写入失败：抛 `DataHealthRepairException`，主文件/备份字节不变、无 journal/lock、无最终快照文件。
2. 正常修复：校验快照 JSON 的版本、taskId、planId、reason、步骤、文件角色、大小、SHA-256、Base64 字节等于修复前原损坏主文件；历史记录包含 `snapshotPath` 与匹配的 `snapshotSha256`。
3. 步骤写入后模拟进程退出：journal 与快照保留；重启 `recoverInterruptedRepair()` 从快照回滚主文件原字节、清 journal/lock、保留快照、历史记 `interrupted_rolled_back`、健康检查不再报 `repair_journal_pending`；重复恢复返回 `handled=false`。
4. 提升 `.tmp` 并删除后模拟退出：重启恢复缺失主文件为“不存在”、恢复 `.tmp` 原始字节、清理日志；快照同时包含 `target`（existed=false）与 `promoted_temporary_source`。
5. 到达提交点后模拟退出：journal 为 committed；重启不回滚修复后的数据，历史补记 `completed_after_restart`，清 journal/lock，保留快照。
6. 提交点后历史写入失败（历史路径被目录占用）：返回 `success=true, verified=true`，保留 committed journal、清 lock；恢复历史路径后重启补记历史并清 journal。
7. 崩溃后篡改快照：恢复抛 `DataHealthRepairException`，主文件保持崩溃后状态，journal 与篡改后的快照均保留。
8. 崩溃后外部写入合法新数据：恢复拒绝覆盖，抛“检测到非本次事务写入的新内容”，外部内容与 journal/快照保留。
9. 固定时钟连续 11 次修复：全部成功，快照最终保留 10 份，历史 11 条且结果均为 `completed`。
10. 控制器启动集成（未提交崩溃）：`initialize()` 自动回滚并清理日志后再加载，`hasReadError=false`，事件从有效备份回退加载，原主文件恢复原字节。
11. 控制器启动集成（已提交崩溃）：`initialize()` 归档提交日志并加载修复后的数据，`hasReadError=false`，历史记 `completed_after_restart`。
12. 控制器启动集成（恢复证据无效）：篡改快照后启动进入只读保护，`hasReadError=true`，事件为空，提示“数据修复自动恢复失败”，journal 与快照保留。

既有修复相关测试（`test/features/countdowns/data/data_health_repair_test.dart` 14 项、`test/features/countdowns/presentation/data_health_repair_ui_test.dart` 4 项）全部通过；全量回归结果见第 6 节。

## 6. 本地验证结果（Linux 主机 `vm`，主机 L0）

环境：Flutter 3.47.1 / Dart 3.13.1，Linux x64；无 Android SDK/adb/模拟器/JDK 17、无 Xcode/Windows 环境。

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式 | `dart format lib test tool` | 185 个文件，0 改动（本地实际运行；CI 使用 `--output=none --set-exit-if-changed`） |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| 新增专项测试 | `flutter test --no-pub test/features/countdowns/data/data_recovery_safety_test.dart` | 12/12 通过 |
| 既有修复测试 | `flutter test --no-pub test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/presentation/data_health_repair_ui_test.dart` | 18/18 通过 |
| 全量测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | **634 项：633 通过 + 1 项 Windows-only 跳过**（原 622 → 新增 12） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 通过：核心 1095/1199 **91.33%**（≥90%）、存储 3417/4003 **85.36%**（≥83%）、导入导出 1624/1889 **85.97%**（≥84%）、全部 `lib/` 14973/17280 **86.65%**（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS：9 合法 + 8 非法 fixture |
| 兼容向量 | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS：15 checks |
| 架构审计 | `dart tool/audit/architecture_audit.dart` | 75 文件、216 imports、0 违规、2 个已知循环、0 新增循环 |

### 6.1 覆盖率对比（Round25 → Round26）

| 分组 | Round25 | Round26 | 变化 |
|---|---:|---:|---:|
| 核心业务（领域模型 + 控制器） | 91.28%（1088/1192） | 91.33%（1095/1199） | +0.05pp |
| 存储与文件读写 | 85.17%（3037/3566） | 85.36%（3417/4003） | +0.19pp |
| JSON 导入导出链路 | 85.92%（1617/1882） | 85.97%（1624/1889） | +0.05pp |
| 全部 `lib/` 代码 | 86.63%（14585/16835） | 86.65%（14973/17280） | +0.02pp |

## 7. 远端 CI 结果（Round26 代码提交 `da51b6d`）

- Cross-platform CI：`Cross-platform CI run [`52995323372`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52995323372) **success（8/8 job）**：`Format, analyze, test and coverage`（CI 日志确认 `633 passed + 1 skipped`，与本地一致）、`Dependency security audit`、`macOS release build`、`Android release APK`、`Windows release build and installer`、`iOS simulator build`、`Linux release build` 与 `CI summary` 全部 success`
- Data Contract and HarmonyOS Native CI：run [`52995323615`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52995323615) **success**（共享契约；HarmonyOS official SDK/OpenHarmony 预检按设计 skipped）。
- 仅代表远端 L1 构建/契约检查，不等于设备运行。

## 8. 未完成事项与明确验证限制

### 8.1 用户 26 项收尾清单中尚未执行/复核的事项

- **P0-2 存储一致性**：主文件/备份/临时文件/事务日志恢复优先级统一、并发写入、schema 迁移、JSON 语义一致、未知字段/未来版本策略——本轮未改，下一批先做基线审计与缺口定位。
- **P0-3 媒体资源与数据关联**：引用校验、删除事件共享引用、孤儿清理、导入回滚、缺失媒体修复、导入导出版本路径变化——本轮未改，下一批审计。
- **P1 #4 `.cdbak`**、**#5 日期与时间**、**#6 状态与并发**、**#7 性能内存**、**#8 UI 交互**、**#9–#15 各平台专项验收**、**#16 跨平台契约**、**#17 云同步**、**#18 宠物**、**#19 音频/背景**、**#20 通知/后台**、**#21 数据健康中心扩展**、**#22 自动化测试扩展**、**#23 CI/CD**、**#24 依赖供应链**、**#25 文档版本**、**#26 社区维护**：均未按新 26 项清单逐项出具新证据，保留为后续分批任务；Round25 48 项报告与历史平台证据仅作参考，不冒充本轮验证。
- 用户要求的三项长期交付：数据恢复专项测试集已以 `test/features/countdowns/data/data_recovery_safety_test.dart` 落地并纳入全量测试；真实设备验收矩阵与发布冻结规则沿用现有 `docs/PLATFORM_ACCEPTANCE.md` 与 `docs/RELEASE_FREEZE_CHECKLIST.md`，本轮未新增任何真机/模拟器证据。

### 8.2 平台与发布阻塞（未因本轮改变）

1. **Windows**：本轮实现 Windows rename fallback 与 `.replace.bak` 恢复逻辑，但 Linux 主机无法运行 Windows 真机/runner 行为测试；Windows L2/L3/L4 仍未验证。
2. **Android / iOS / macOS / Linux 桌面**：无真机/模拟器点按与安装升级证据；CI 五平台构建只代表 L1。iOS/macOS 签名与公证、Android 正式 keystore、Windows 代码签名未完成。
3. **HarmonyOS / Wear OS**：官方 HarmonyOS SDK 编译、签名安装与真机、Wear OS Gradle/模拟器/真机仍阻塞；源码与共享契约不等同于运行验收。
4. **性能**：未重跑 2,000/10,000/50,000 条事件基准与真机 PSS/帧耗时；50k 完整备份导入约 15 s 仍为既有发布前观察项。
5. **安全与发布卫生**：GitHub 私密漏洞报告与 Dependabot 安全更新仍待启用；正式 RC 仍为 **No-Go**。
6. **P0-1 的子限制**：快照为完整 JSON+Base64 文件，单文件大小上限沿用存储上限 64 MiB；恢复时要求目标当前摘要精确等于快照原摘要或本次写入后摘要，若其他版本/外部进程改写了目标会拒绝自动恢复并要求人工处理（安全优先，不自动覆盖）；v1 旧日志仍只归档不自动改数据。

## 9. 下一轮建议与执行顺序

1. **第二批（P0-2）**：先做存储一致性只读审计（`countdown_repository.dart`、`countdown_store_codec.dart`、设置/背景/宠物存储、`full_backup.dart`），列出主/备/临时/事务日志优先级与并发/迁移缺口，再按证据分批改动。
2. **第三批（P0-3）**：审计媒体引用生命周期（封面/音频/背景）、删除共享引用、导入回滚与孤儿清理，不改变用户数据语义。
3. **第四批起**：按用户清单依赖顺序推进 P1 #4 备份格式、#5 日期时间、#6 状态并发、#7 性能、#8 UI；每批保持“独立 commit + 针对性与回归测试 + 本地结果 + 远端 CI 链接 + 文档同步”。
4. **平台验收**：当前环境无法补齐真机证据，必须在有 Android SDK/Xcode/Windows/官方 HarmonyOS SDK 的环境按 `docs/PLATFORM_ACCEPTANCE.md` 逐设备记录构建、启动、功能、性能与异常恢复；在此之前保持 No-Go 与发布准备冻结。
