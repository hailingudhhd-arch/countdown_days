# 倒数日 · Round30 全项目 Bug 修复与稳定性治理报告

审计日期：2027-01-01  
基线提交：`0572138`（`docs: record Round29 stability debt cleanup report`）  
代码提交：`e765086`（`fix: protect unsupported schema data and correct health diagnostics`，6 files changed, 251 insertions(+), 18 deletions(-)）  
执行约束：只修复已确认、可复现的缺陷，不新增功能、不改变交互设计、不修改公共接口与共享数据格式、不删除测试、不放宽断言、不跳过失败项；不把未验证项标记为已通过。

## 1. 结论摘要

- 实际确认并修复 **3 项缺陷**（其中 D1 覆盖主文件与 `.bak` 两个可复现路径，共 4 个定向场景）。
- 新增 **4 项回归测试**，全量测试由 662 项增至 **666 项（665 通过 + 1 项 Windows-only 跳过）**，无既有测试失败或减少。
- 本地 L0 全部门槛通过：格式、静态分析、全量测试、覆盖率、共享契约、兼容向量、架构审计。
- 本环境无法运行的五平台 L2/L3/L4、Wear OS、官方 HarmonyOS SDK、正式签名与 Windows 真机分支仍明确标记为 **未验证/阻塞**，正式 RC 仍为 **No-Go**。

## 2. 已确认并修复的缺陷

| 编号 | 严重程度 | 领域 | 问题 | 处理 |
| --- | --- | --- | --- | --- |
| D1 | P1（数据保护，潜在数据丢失） | 数据健康修复 / 未来版本兼容 | 修复服务的文件探测把所有解码失败统一归为 `corrupt`，健康检查把不受支持版本（如 `schemaVersion: 99` 或非整数版本）的主文件/`.bak` 报告为可自动恢复；`buildPlan` 因此可生成用旧 `.bak` 覆盖更高版本主文件（旧主文件被归档为 `.corrupt`）、或用旧主文件重建覆盖更高版本 `.bak` 的计划，`executeRepair` 会实际执行，违背仓储层“未来版本 fail-closed、不覆盖不归档”的保护策略 | 已修复 |
| D2 | P1（备份一致性） | 完整备份 `.cdbak` 宠物模块 | 导出与解析对宠物存档 `schemaVersion` 只拒绝“整数且越界”，对非整数（如 `"99"`）漏检；而 `PetCompanion.fromJson` 忽略该字段、宠物仓储读取时明确拒绝非整数版本，导致可导出/解析出恢复后宠物无法加载的备份 | 已修复 |
| D3 | P2（诊断定位） | 数据健康检查 | 备份目录遍历发现损坏或超限快照时，`backup_file_corrupt` 与 `backup_unchecked_too_large` 的 `filePath` 写成主 `.bak` 路径，而非实际出错的快照文件路径，影响诊断报告定位 | 已修复 |

### 2.1 D1 根因、影响面与修复

- 根因：`data_health_repair.dart` 的 `_probe` 捕获全部 `Object`，没有区分 `FormatException('Unsupported countdown schema version ...')` 与普通 JSON/摘要损坏；`data_health_check.dart` 的 `primary_corrupt` / `backup_corrupt` 使用默认 `recoverable=true`；`buildPlan` 的恢复分支把所有非有效/非不可读状态当作可覆盖损坏，重建备份分支也把未来版本 `.bak` 当作损坏 `.bak`。
- 影响链：`DataHealthCheckService.check` → `DataHealthIssue` → `DataHealthRepairService.buildPlan`（默认来源或显式选择恢复源）→ `executeRepair`。修复前复现：主文件为 `schemaVersion: 99`、`.bak` 为旧有效版本时，报告 `primary_corrupt` 且 `recoverable=true`，计划可执行并实际把主文件替换为旧事件、未来版本原文件被归档为 `.corrupt`；主文件有效但 `.bak` 为未来版本时，计划会重建 `.bak` 并覆盖它。
- 修复：
  - `data_health_repair.dart` 新增私有探测状态 `_ProbeState.unsupportedVersion`，`_probe` 通过 `CountdownStoreCodec.isUnsupportedSchemaVersionError` 单独识别“不支持的数据版本”并保留摘要与修改时间；`buildPlan` 在主文件为该状态时即使指定 `recoverySource` 也抛出 `DataHealthRepairException`，默认计划只对 `corrupt`/`missing` 主文件生成步骤，`.bak` 重建仅限 `corrupt`；`dataFingerprint` 含状态名，计划生成后文件变为受保护版本会触发旧计划失效。
  - `data_health_check.dart` 对 `dataVersionCompatibility` 分类的主文件/备份异常改用明确的版本提示文案、`recoverable: false` 与不可自动修复说明，不再引导用户用旧备份覆盖。
  - 不改变公开恢复 API、不改变 `.corrupt` 归档与其他损坏恢复流程；未来版本文件保持原位不变。
- 行为对比：修复前，未来版本主文件可被旧 `.bak` 覆盖并归档；修复后，健康报告标记不可自动修复，`buildPlan` 返回空可执行步骤且显式恢复源被拒绝，原文件字节与路径保持不变。未来版本 `.bak` 同理不再被重建覆盖。

### 2.2 D2 根因与修复

- 根因：`full_backup.dart` 中 `_validatePetBytes`（导出）与 `_verifyV2ManifestFiles` 内联宠物校验（解析）使用 `version is int && (version < 1 || version > 2)`，`version` 为 `String`/`double` 等非整数时条件为假；`PetCompanion.fromJson` 不读取 `schemaVersion`，因此校验通过，但宠物仓储 `_decode` 的判定为 `version != null && (version is! int || version < 1 || version > 2)`，恢复写入后的宠物文件会被拒绝读取。
- 修复：两处条件改为与宠物仓储一致的 `version != null && (version is! int || version < 1 || version > 2)`；`null` 仍按旧数据兼容允许，整数 1/2 允许，越界或非整数拒绝。
- 行为对比：修复前，宠物文件 `schemaVersion: "99"` 可成功导出为 `.cdbak`，也能通过归档解析；修复后，导出抛 `FullBackupException('宠物存档无法解析…unsupported pet schema version')`，解析抛 `FullBackupException('备份包中的宠物存档无效…unsupported pet schema version')`。

### 2.3 D3 根因与修复

- 根因：`data_health_check.dart` 备份目录 `await for (final entity in backupsDirectory.list(...))` 循环内两处诊断误用循环外的 `backup.path`（主 `.bak`）作为 `filePath`，与 `detail` 中的 `$name`（实际快照名）不一致。
- 修复：两处改为 `entity.path`，诊断文本与 JSON `location` 均指向实际损坏或超限的快照文件。

## 3. 修改文件与具体内容

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/data/data_health_check.dart` | 主文件/备份版本不受支持时输出专用标题/说明/建议，设置 `recoverable: false` 与不可自动修复来源；备份快照 `backup_unchecked_too_large`、`backup_file_corrupt` 的 `filePath` 改指实际 `entity.path` |
| `lib/features/countdowns/data/data_health_repair.dart` | 新增 `_ProbeState.unsupportedVersion`；`_probe` 识别 `isUnsupportedSchemaVersionError`；`buildPlan` 拒绝覆盖受保护主文件与重建受保护 `.bak`，仅对 `corrupt`/`missing` 主文件生成恢复步骤 |
| `lib/features/countdowns/data/full_backup.dart` | `_validatePetBytes` 与归档解析内联宠物校验对非整数 `schemaVersion` 与仓储判定对齐 |
| `test/features/countdowns/data/data_health_repair_test.dart` | 新增 2 项回归测试：未来版本主文件不被修复覆盖/归档且显式恢复源被拒绝；未来版本 `.bak` 不被重建覆盖 |
| `test/features/countdowns/data/data_health_check_test.dart` | 新增 1 项回归测试：损坏/超限快照诊断 `filePath` 与 JSON `location` 指向实际快照文件而非主 `.bak` |
| `test/features/countdowns/data/full_backup_test.dart` | 新增 1 项回归测试：宠物非整数 `schemaVersion` 在导出与归档解析时都被拒绝 |

未改动：公共接口、schema/共享契约、事件模型与业务日期逻辑、UI 交互、Pet 仓储、平台原生工程、依赖与 CI 配置。

## 4. 新增回归测试

| 测试文件 | 测试内容 | 覆盖缺陷 |
| --- | --- | --- |
| `data_health_repair_test.dart` | `future schema primary is protected from repair and never overwritten or archived`：断言分类、不可恢复、计划为空、显式恢复源异常、主文件与 `.bak` 字节不变、无 `.corrupt` 生成 | D1 |
| `data_health_repair_test.dart` | `future schema backup is protected from rebuild plan`：断言备份版本异常不可恢复、计划为空且不重建、主文件与备份不变、无 `.bak.corrupt` | D1 |
| `data_health_check_test.dart` | `backup snapshot diagnostics point at the failing snapshot file`：断言损坏与超限快照的 `filePath` 及 JSON `location` 均指向实际快照文件 | D3 |
| `full_backup_test.dart` | `宠物存档的非整数 schemaVersion 在导出与解析时都被拒绝`：断言导出与解析均抛出含 `unsupported pet schema version` 的错误 | D2 |

既有测试未删除、未降低断言、未跳过。

## 5. 完整测试执行结果

执行环境：Linux x64 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1，主机时区 UTC+8；无 Android SDK/模拟器、无 Xcode/Windows/GTK 桌面、无官方 HarmonyOS SDK、无 Wear 设备。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 187 files (0 changed)`，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 目标回归测试 | `flutter test --no-pub test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/data/data_health_check_test.dart test/features/countdowns/data/full_backup_test.dart` | 67 项全部通过 |
| 关联回归测试 | `data_recovery_safety_test.dart`、`storage_consistency_test.dart`、`data_compatibility_matrix_test.dart`、`countdown_data_health_test.dart`、`data_health_repair_ui_test.dart`、`test/features/pet/` | 69 项全部通过 |
| 全量测试（含覆盖率） | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | `+665 ~1: All tests passed!`，共 666 项（665 通过 + 1 项 Windows-only 跳过；基线 662 项 + 本轮新增 4 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部通过：核心业务 1108/1212=91.42%（≥90%）；存储与文件读写 3604/4183=86.16%（≥83%）；JSON 导入导出 1723/1986=86.76%（≥84%）；全部 `lib/` 15246/17534=86.95%（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked` |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | `PASS compat vectors (python): 15 checks` |
| 架构依赖审计 | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`（2 个均为既有白名单循环） |

## 6. 跨平台构建与验证结果

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 本地 L0（格式/分析/测试/覆盖率/契约/架构） | 通过 | 见第 5 节 |
| Round30 代码提交远端 CI（L1） | 通过 | 代码提交 `e765086` 已推送 `origin/main`：Cross-platform CI run `53072354025` `completed / success`（8 个 job 全部 success：质量与覆盖率、依赖安全审计、Linux、Windows、Android、iOS、macOS、summary）；Data Contract and HarmonyOS Native CI run `53072354097` `completed / success` |
| 上一轮 Round29 远端 CI | 通过（历史提交 `0572138`） | Cross-platform CI run `53070290201` success；Data Contract and HarmonyOS Native CI run `53070290136` success |
| Android / iOS / macOS / Windows / Linux 构建 | L1 CI 通过（见上）；本地真机/模拟器运行 **未验证** | 本机无对应工具链/环境；不使用 CI 构建或静态分析代替真机或模拟器验证 |
| Wear OS / 官方 HarmonyOS 工程运行 | **未验证 / 阻塞** | 无 JDK 17/Android SDK、无官方 HarmonyOS SDK/设备；仅保持既有共享契约静态检查 |
| Windows `.replace.bak` 与文件锁/杀毒占用场景 | **未验证** | 仅在 Linux 主机通过单测注入验证逻辑 |
| 正式签名与发布验收（L4） | **未验证 / 阻塞** | 无签名密钥与平台环境，正式 RC 仍 **No-Go** |

本轮改动仅涉及 Dart 逻辑与测试；未用静态检查或 CI 构建替代真机/模拟器运行验收。

## 7. 未解决问题与原因

1. **Round28 O1（P3 观察）**：v1 旧格式 journal 在“无资源且事件 JSON 与恢复前完全相同”的成功恢复残留日志场景会走回滚分支并返回 `rolledBack=true`。数据写入相同字节、语义无损；精确判定需扩展 v1 journal 字段，与保持 v1 旧格式兼容的既定约束冲突，本轮不修改。
2. **Round25 P0-3 与 P1/P2 其余事项**：包括媒体资源与数据关联的系统性只读审计、Android 导出写入后原生回读与系统分享入口、Android 闹钟/通知测试与真机验收、Kotlin/ArkTS 运行时对拍、Wear/HarmonyOS 原生编译运行、2k 基准/真实墙钟 soak/帧耗时、生命周期直接 Widget 回归、修复历史 UI、ENOSPC 注入、发布文档债务等：属于未完成审计/测试缺口、环境阻塞或产品功能范围，非本轮已确认可复现代码缺陷；按“只修已确认 Bug、不新增功能”约束不扩大修改，继续保留为待办。
3. **平台消失/安装包签名**：Formal RC No-Go，需真实设备与签名环境补齐，原因同第 6 节。

### 7.1 已排查但未判定为缺陷的候选

- `JsonFileGlassSettingsStore` 读取未来版本设置时会回退 `.bak`/默认值：现有 `test/app/glass_settings_test.dart` 明确将该行为作为“接近 fail-closed、主文件保持不被覆盖”的既有设计断言，且写路径 `_ensureNoFutureSchemaVersion` 阻止覆盖；不属于本轮新缺陷，不改动。
- 封面状态路径缓存 `checkCoverFileStatusCached` 无生产清理入口：核查控制器/导入/恢复路径确认受管封面与音频均使用新生成的存储 ID 路径（常规编辑、撤销删除、完整备份恢复均生成新路径），旧缺失路径不会被新文件复用；既有测试也明确断言缓存按路径稳定，不构成可复现页面错误，仅作为内存条目累积观察记录，不扩大改动。

## 8. 可能风险

1. D1 只保护事件主文件与 `.bak` 的不支持版本；`backups/` 目录中的未来版本快照在 `listRecoverySources` 中因探测状态非 `valid` 不会被列为恢复源，但用户手动恢复仍应升级应用处理。
2. D2 仅对齐宠物模块的版本校验；其他模块（事件、设置、背景）已有独立版本检查，仍建议未来版本变更时统一共享校验函数，避免重复逻辑漂移。
3. D3 仅修正健康诊断路径；备份快照损坏内容本身仍需用户保留现场或使用其他备份恢复，不由健康检查自动修复。

## 9. 最终验收声明

- 本轮确认的 3 项缺陷均有复现证据、最小源码修复、定向回归测试、关联回归与全量测试通过记录；既有测试全部保留且断言未放宽。
- 全量 666 项（665 通过 + 1 项 Windows-only 跳过）通过，覆盖率门槛、共享契约、兼容向量、架构审计通过；未新增产品功能、未修改共享契约与 `schemaVersion`。
- 未实际运行的五平台 L2/L3/L4、Wear OS、官方 HarmonyOS、正式签名与 Windows 真机场景均如实列为未验证/阻塞，正式 RC 仍为 **No-Go**。
