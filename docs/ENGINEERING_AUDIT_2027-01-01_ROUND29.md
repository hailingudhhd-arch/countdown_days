# 倒数日 · Round29 稳定性债务清理报告（Round25 P0 复核 + 已确认缺陷 O2/O3）

审计日期：2027-01-01  
基线提交：`9d34eda`（`docs: record Round28 full-project defect cleanup report`）  
代码提交：`7cc37ad`（`fix: verify committed recovery resources and tick ledger cache identity`，5 files changed, 183 insertions(+), 3 deletions(-)）  
执行约束：只修复已确认缺陷，不新增功能、不改共享数据格式与 `schemaVersion`、不改无关模块；先复核 Round25 P0 数据恢复问题，再按严重程度处理 Round28 已登记的未修复观察项；不删除测试、不放宽断言、不跳过失败项；未实际验证的项目明确标记为未验证。

## 1. Round25 P0 数据恢复问题复核

Round25 唯一未收口的 P0 为 **P0-1 数据恢复中心**（缺少恢复前独立安全快照、修复写入先删后改名窗口），已在 Round26 代码提交 `da51b6d` 修复：恢复前写入并回读校验独立安全快照（`backups/repair-snapshots/`），journal v2 提交点先落盘再清理，未提交崩溃由启动恢复从快照回滚、已提交只归档不回滚，POSIX 使用同目录临时文件 rename 覆盖，Windows 走 `.replace.bak` 回退；Round27/28 又补齐未来 `schemaVersion` fail-closed、写入回读与恢复判定（F1/F2/F3）。

本轮在基线 `9d34eda` 上复跑数据恢复专项，未发现 Round25 P0-1 重新出现或退化：

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 数据恢复专项（Round26 安全 + 数据健康修复 + Round27 存储一致性） | `flutter test --no-pub test/features/countdowns/data/data_recovery_safety_test.dart test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/data/storage_consistency_test.dart` | 33 项全部通过（含 `data_recovery_safety_test.dart` 的 12 项修复安全专项） |

结论：**Round25 P0 数据恢复主链路在本轮基线上仍未收口缺陷 0 项**；本轮不对 `data_health_repair.dart` 做任何修改，避免重复修复或无关重构。

## 2. 本轮已确认并修复的缺陷

| 编号 | 严重程度 | 来源 | 问题 | 处理 |
| --- | --- | --- | --- | --- |
| D1 | P2 | Round28 §1.2 O2 / §8 O2 | `CountdownTickIndex.hasUnprocessedCompleted` 的已结清缓存只用“完成前缀数量 + 已完成 ID 数量”判断命中；同一 index 与同一事件列表下，如果宠物完成台账被替换为**等长的另一个列表**（完整备份恢复/导入/同步等），缓存仍命中并返回“无未处理完成事件”，会漏发完成奖励 | 已修复 |
| D2 | P2 | Round28 §1.2 O3 / §8 O3 | 完整备份 v2 **已提交**恢复分支在识别提交后直接删除事务日志并清理暂存，不复核 `plannedResources` 的受管文件是否存在或内容是否仍匹配；若提交成功后、日志清理前中断且资源随后缺失/损坏，日志会被静默清除，恢复不再报告异常 | 已修复 |

### 2.1 D1 根因与修复

- 根因：`_settledCompletedIdCount` 只记录结清时的 `completedIds.length`，命中条件为 `completedCount <= _settledPrefixCount && completedIds.length >= _settledCompletedIdCount`。PetController 在恢复/导入/同步后会生成新的完成台账列表，长度可能与旧台账相同但缺少某个已完成事件 ID，数量比较无法区分，导致 `hasUnprocessedCompleted` 返回 `false`。
- 修复（`lib/features/countdowns/domain/countdown_tick_index.dart`）：
  - 新增 `List<String>? _settledCompletedIdsSource`；
  - 缓存命中条件增加 `identical(completedIds, _settledCompletedIdsSource)`，只对同一台账实例且长度不减的稳态走快路径；
  - 台账实例被替换时重新扫描，并把新实例记录为新的结清来源；
  - 不改变事件列表 identity 复用条件、不改变公开 API、不触碰事件排序与 50k 热路径结构。
- 行为对比：修复前，结清 `['done-1','done-2']` 后传入等长新台账 `['done-1','other']` 返回 `false`（漏报）；修复后返回 `true`，并持续返回 `true` 直到新台账包含 `done-2`。

### 2.2 D2 根因与修复

- 根因：`_ImportJournalV2.plannedResources` 只记录 `kind` 与受管 `path`，没有内容摘要；`_recoverInterruptedImportV2` 的 `currentIsNew && allModulesNew` 分支确认事件与模块已提交后直接清理日志与暂存，未检查受管资源是否完整。
- 修复（`lib/features/countdowns/data/full_backup.dart`）：
  - `_PlannedResource` 新增 `digest`（由归档内对应资源字节计算，与提交阶段同一来源）；
  - `_JournalResource` 新增可选 `sha256`；v2 写入时记录 `plannedResources[].sha256`，v1 日志格式保持不变；
  - `_parseJournalV2` 兼容旧日志：`sha256` 可缺省，存在时必须为 64 位十六进制，否则按无效日志拒绝且不修改数据；
  - v2 已提交恢复分支在清理日志前校验每个 `plannedResources` 受管文件：必须存在；有 `sha256` 时逐字节回读摘要必须一致（旧日志仅校验存在性）；
  - 校验失败时**不回滚已提交的事件/模块数据**，也不删除事务日志与暂存目录，保留现场，交由既有数据健康检查报告（`import_journal_pending` 与 `missing_cover_references` / `missing_audio_references`）；校验通过时保持原有清理与返回行为；
  - `data_health_check.dart` 中 `import_journal_pending` 建议文案补充“检查封面/音频资源是否缺失或损坏”，不新增诊断码、不新增修复能力。
- 行为对比：修复前，已提交日志残留且封面缺失/被等长改写时，恢复删除日志并返回成功，证据丢失；修复后，返回 `handled=true, rolledBack=false`，已提交数据保持不变，日志与暂存保留，健康检查可持续报告。

## 3. 修改文件与具体修改内容

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/domain/countdown_tick_index.dart` | 已结清缓存绑定完成台账列表实例，命中条件增加 `identical`，台账被替换后重新扫描并更新来源 |
| `lib/features/countdowns/data/full_backup.dart` | `_PlannedResource.digest`；`_JournalResource.sha256`（可选）；v2 journal 写入/解析资源摘要并校验格式；已提交恢复分支校验资源存在与摘要，不通过时保留日志与暂存且不回滚已提交数据 |
| `lib/features/countdowns/data/data_health_check.dart` | `import_journal_pending` 建议文案补充资源完整性检查提示（仅文案） |
| `test/features/countdowns/domain/countdown_tick_index_test.dart` | 新增 1 项：等长替换完成台账后不会命中旧缓存，持续报告未处理直到新台账包含缺失 ID |
| `test/features/countdowns/data/full_backup_test.dart` | 新增 1 项（循环两种变体）：已提交恢复在封面缺失、封面内容被等长篡改两种情况下保留日志、不回滚事件与宠物数据 |

未改动的文件：`data_health_repair.dart`、存储仓库、schema/共享契约、模型与 UI、平台工程、CI workflow、依赖。

## 4. 完整测试执行结果

执行环境：Linux x64 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1（按 `.fvmrc` 与 `toolchain_versions.json` 安装），主机时区 UTC+8；无 Android SDK/模拟器、无 Xcode/Windows/GTK 桌面环境。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 187 files (0 changed)`，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 数据恢复专项 | `flutter test --no-pub test/features/countdowns/data/data_recovery_safety_test.dart test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/data/storage_consistency_test.dart` | 33 项全部通过 |
| 完整备份与健康检查目标测试 | `flutter test --no-pub test/features/countdowns/data/full_backup_test.dart test/features/countdowns/data/data_health_check_test.dart` | 49 项全部通过 |
| 全量测试（含覆盖率） | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | `+661 ~1: All tests passed!`，共 662 项（661 通过 + 1 项 Windows-only 跳过；基线 660 项 + 本轮新增 2 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部通过：核心业务 1108/1212=91.42%（≥90%）；存储与文件读写 3588/4171=86.02%（≥83%）；JSON 导入导出 1723/1986=86.76%（≥84%）；全部 `lib/` 15230/17522=86.92%（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked` |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | `PASS compat vectors (python): 15 checks` |
| 架构依赖审计 | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`（2 个均为既有白名单循环） |

## 5. 平台构建与验证结果（诚实标注）

后续状态（推送后核验）：Round29 代码提交 `7cc37ad` 与文档提交 `0572138` 已推送 `origin/main`；远端 Cross-platform CI run `53070290201` 为 `completed / success`，Data Contract and HarmonyOS Native CI run `53070290136` 为 `completed / success`。以下表格保留提交完成时的本地验证记录，并更新远端 CI 状态；CI 仅属 L1 构建与契约检查，不代表真机/模拟器验收：

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 本地 L0（format/analyze/test/coverage/契约/架构） | 通过 | 见第 4 节实际输出 |
| 远端 CI（Cross-platform / Data Contract） | 通过（L1，后续推送核验） | Cross-platform CI run `53070290201` success；Data Contract and HarmonyOS Native CI run `53070290136` success |
| Android / iOS / macOS / Windows / Linux 构建 | 通过（L1，后续推送核验） | Cross-platform CI run `53070290201` 包含五平台构建 job 且全部 success；仍不等于 L2/L3/L4 真机验收 |
| 五平台 L2/L3/L4 与 Wear OS / HarmonyOS 真机、正式签名 | **未验证 / 阻塞** | 当前 Linux 主机无 Android SDK/模拟器、Xcode、Windows、GTK、官方 HarmonyOS SDK、Wear 设备与签名密钥 |
| Windows `.replace.bak` / rename 回退分支 | **未验证** | 仅在 Linux 主机通过单测与注入钩子验证逻辑，未在 Windows 真机运行 |

## 6. 未修改事项及原因

1. **O1（Round28，P3 观察）**：v1 旧格式 journal 在“无资源且事件 JSON 与恢复前完全相同”的成功恢复残留日志场景仍走回滚分支并返回 `rolledBack=true`。数据写入相同字节、语义无损；精确判定需为 v1 journal 新增目标摘要字段，与 Round28“保持 v1 旧日志格式兼容”的决定冲突，本轮不修改。
2. **O4（发布阻断）**：五平台 L2/L3/L4、Wear OS/HarmonyOS 真机与正式签名未执行，保持未验证；远端 CI 已在后续推送后核验通过（见第 5 节）。
3. **P0-3（媒体资源与数据关联）**：Round27 计划的第三批只读审计尚未执行；本轮不把未审计内容当作已确认缺陷修改，保持原计划待办。

## 7. 剩余风险

1. D1 的缓存快路径依赖“完成台账列表实例不可变、增长时生成新实例”的既有约定（`PetCompanion` 复制/恢复均生成新列表）；若未来出现原地改写同一列表且长度不变的路径，仍需改为内容指纹。
2. D2 只覆盖 v2 journal 且仅对带 `sha256` 的新日志做摘要校验；旧日志仅校验存在性。校验失败时保留日志，应用每次启动都会重复校验并保留现场，需要用户根据数据健康检查提示处理资源或使用完整备份恢复，本轮未新增自动修复资源能力。
3. 本轮只跑了 Linux 主机 L0；Windows 真机文件锁/杀毒占用、断电元数据丢失等场景仍无法在本环境复现。

## 8. 最终验收声明

- D1、D2 均有源码修改、定向测试与全量回归证据；D1 修复前可复现“等长台账替换被旧缓存掩盖”，D2 修复前可复现“已提交日志残留时资源缺失被静默清理日志”。
- 全量 662 项（661 通过 + 1 项 Windows-only 跳过）通过，覆盖率门槛、共享契约、兼容向量、架构审计通过；既有测试未删除、未放宽断言、未跳过。
- 本轮未新增产品功能，未改共享数据格式与 `schemaVersion`，未将以环境阻塞的真机/签名项目标记为通过；远端 CI 在后续推送后实际通过（见第 5 节）；正式 RC 仍为 **No-Go**。
