# 更新日志

本项目遵循 [语义化版本](https://semver.org/lang/zh-CN/)，重要变化记录在此文件。日期均为本地开发日期。

## [Unreleased]

### 全项目缺陷修复与稳定性治理：未来版本数据保护、备份宠物校验与健康诊断定位（Round30）

- 基线提交 `0572138`，代码提交 `e765086`（6 files changed, 251 insertions(+), 18 deletions(-)），报告见 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md`；只修已确认、可复现缺陷，不新增功能、不改共享契约与 `schemaVersion`。
- D1（P1，数据保护）：`data_health_repair.dart` 的 `_probe` 新增 `unsupportedVersion` 状态识别不受支持的数据版本，`buildPlan` 对受保护主文件拒绝生成覆盖计划/接受显式恢复源、对受保护 `.bak` 不再生成重建计划；`data_health_check.dart` 对版本兼容异常标记 `recoverable: false` 并给出升级应用提示，避免旧备份覆盖或归档更高版本数据。
- D2（P1，备份一致性）：`full_backup.dart` 宠物存档导出校验与 v2 归档解析校验对非整数 `schemaVersion` 与宠物仓储保持一致地拒绝（`null` 仍兼容旧数据）。
- D3（P2，诊断定位）：`data_health_check.dart` 备份快照 `backup_file_corrupt` 与 `backup_unchecked_too_large` 的 `filePath` 改指实际快照 `entity.path`，不再误指向主 `.bak`。
- 本地验证（Linux 主机 `vm`，L0）：`dart format lib test tool` 187 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --timeout 5m` **666 项：665 通过 + 1 项 Windows-only 跳过**（基线 662 项 + 本轮新增 4 项）；目标测试 67 项与关联回归 69 项通过；覆盖率核心 91.42%、存储 86.16%、导入导出 86.76%、整体 86.95% 均达门槛；契约 9 valid/8 invalid、兼容向量 15 checks、架构审计 75 文件/217 imports/0 违规/2 既有循环/0 新增循环。
- 未解决/未验证：Round28 O1（v1 旧日志相同事件恢复状态误报，数据无损）、P0-3 与 P1/P2 其余事项、五平台 L2/L3/L4、Wear OS/HarmonyOS 真机、正式签名与 Windows 回退分支仍保持未整改或未验证/阻塞，正式 RC 仍 **No-Go**。

### 稳定性债务清理：数据恢复复核与已确认缺陷 O2/O3 修复（Round29）

- 按“只修复已确认缺陷、不新增功能、不扩大修改范围”的约束，先复核 Round25 P0 数据恢复：Round25 唯一未收口 P0-1（恢复前独立安全快照、先删后改名窗口）已在 Round26 提交 `da51b6d` 修复，本轮在基线 `9d34eda` 复跑数据恢复专项 33 项全部通过，未对 `data_health_repair.dart` 做任何修改；报告见 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md`，代码提交 `7cc37ad`（5 files changed, 183 insertions(+), 3 deletions(-)）。
- D1（Round28 O2，P2）：`CountdownTickIndex.hasUnprocessedCompleted` 已结清缓存把台账实例绑定为结清来源，命中条件由“完成前缀数量 + 已完成 ID 数量”增加 `identical(completedIds, 来源)`；等长替换完成台账（恢复/导入/同步）不再被旧缓存掩盖而漏报未处理完成事件；新增 1 项回归测试。
- D2（Round28 O3，P2）：完整备份 v2 事务日志新增可选资源摘要 `plannedResources[].sha256`（v1 格式不变，旧 v2 日志兼容仅校验存在性）；已提交恢复分支在清理日志前校验每个受管资源存在且摘要一致，失败时不回滚已提交事件/模块、不删除日志与暂存，交由既有数据健康检查报告；`import_journal_pending` 建议文案补充资源完整性检查提示；新增 1 项回归测试（封面缺失与等长篡改两种变体）。
- 本地验证（Linux 主机 `vm`，L0）：`dart format lib test tool` 187 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --timeout 5m` **662 项：661 通过 + 1 项 Windows-only 跳过**（基线 660 项 + 本轮新增 2 项）；覆盖率核心 91.42%、存储 86.02%、导入导出 86.76%、整体 86.92% 均达门槛；契约 9 valid/8 invalid、兼容向量 15 checks、架构审计 75 文件/217 imports/0 违规/2 既有循环/0 新增循环。
- 边界与未验证：本轮提交后续已推送远端（Cross-platform CI run `53070290201` success；Data Contract and HarmonyOS Native CI run `53070290136` success）；五平台构建与 L2/L3/L4、Wear OS/HarmonyOS 真机、正式签名、Windows 回退分支仍标记未验证/阻塞；O1（v1 旧日志相同事件恢复状态误报，数据无损）与 P0-3（媒体资源与数据关联只读审计）本轮未修改，正式 RC 仍 **No-Go**。

### 全项目缺陷清理与回归治理（Round28，历史记录）

- 代码提交 `f5967ea`（23 files changed, 998 insertions(+), 42 deletions(-)），报告见 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md`：修复 F1 v2 恢复提交判定、F2/F3 媒体与导出写入回读恢复、F4 跨午夜排序缓存、F5 UTC 全天事件本地日历边界、F6 读取错误期间 Wear 同步清除风险、F7 共享 schema 字符串约束与旧空媒体字段归一化、F8 背景图缓存清除、F9 日期选择器范围、F10 引导层语义阻断；新增 13 项测试，本地全量 660 项（659 通过 + 1 跳过）；登记 O1/O2/O3 未修改观察项，其中 O2/O3 由 Round29 修复。

### 第一阶段 P0-2 存储一致性整改（Round27）

- 按用户最终 26 项收尾清单“先做完 P0 再决定 P1、不要一次改全部底层模块”的要求，本轮只推进第一阶段 **P0-2 存储一致性**，报告见 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md`，长期读写契约见 `docs/STORAGE_CONSISTENCY.md`；代码提交 `1552db5`（12 files changed, 1032 insertions(+), 29 deletions(-)）。
- JSON 契约与未知字段：`CountdownStoreCodec` 拒绝 store 顶层与 `integrity` 未知字段；`CountdownEvent` / `CountdownMilestone` 拒绝事件与里程碑未知字段（含 legacy v1 事件）；`CountdownExchange` 导入预览与 `full_backup.dart` 将上述错误映射为中文错误，不再静默丢弃未知字段后重新保存。
- 未来 schema fail-closed：事件仓库与宠物仓库在 `load` 遇到未来版本直接 rethrow、不回退 `.bak`；保存前/轮转/损坏归档前检查主文件、备份和待写 `.tmp` 的未来版本，避免覆盖或归档新版本数据；存在待处理 `.tmp` 时若主文件为未来版本，不提升、不轮转；玻璃设置写入前检查主/备/临时文件，任意未来版本拒绝写入，读取仍可回退备份或默认值但不改磁盘。
- 写入回读与失败恢复：事件仓库 `.tmp` 写后与改名后精确字符串回读并解码，改名后失败时归档损坏普通主文件并从有效备份恢复上一版，删除失败写入遗留的 `.tmp`；宠物仓库补齐同等回读/恢复与未来版本守卫；玻璃设置损坏主文件改用唯一 `.corrupt.N` 归档、写后回读；背景图片临时文件与目标文件改为逐字节校验（不再只比长度），目标回读失败从 `.bak` 恢复；完整备份导入 journal v1/v2 清理 stale `.tmp`、临时与改名后精确回读。
- 新增测试 13 项：`test/features/countdowns/data/storage_consistency_test.dart` 7 项（未知字段拒绝与导入预览、未来版本主文件拒绝且不被保存覆盖、未来版本备份/临时阻止保存、未来主文件不被有效 `.tmp` 提升、临时文件回读失败保留主/备、改名后回读失败归档并从备份恢复）；`pet_repository_test.dart` +2（未来主文件 fail-closed、未来备份/临时阻止保存）；`glass_settings_test.dart` +2（未来版本写入拒绝、连续损坏分别归档 `.corrupt`/`.corrupt.1`）；`app_background_store_test.dart` +2（同长度篡改临时文件被逐字节校验拦截、目标回读失败从备份恢复）。
- 本地验证（Linux 主机 `vm`，L0）：`dart format lib test tool` 186 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` **647 项：646 通过 + 1 项 Windows-only 跳过**（原 634 项新增 13）；覆盖率门槛通过：核心 1101/1205 **91.37%**、存储 3525/4116 **85.64%**、导入导出 1691/1953 **86.58%**、全部 `lib/` 15119/17430 **86.74%**；`verify_contracts.py` 9 valid/8 invalid、`verify_compat_vectors.py` 15 checks、架构审计 75 文件/216 imports/0 违规/2 已知循环/0 新增循环。
- 远端 CI（代码提交 `1552db5`）：Cross-platform CI run [`53006367519`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53006367519) **success（8/8 job）**，quality 日志确认 `646 passed + 1 skipped`、覆盖率门槛通过；Data Contract and HarmonyOS Native CI run [`53006367563`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53006367563) **success**。仅代表远端 L1 构建/契约检查，不等于设备运行。
- 范围与边界：P0-3 媒体资源与数据关联及 P1/P2 尚未逐项整改；Windows `.replace.bak`/rename 回退、背景 `.bak` 恢复与写后回读仅在 Linux 主机通过单元测试与注入钩子验证，未在 Windows 真机运行；跨进程并发仍无文件锁（仅单进程操作队列 + 摘要不匹配拒绝覆盖）；五平台 L2/L3/L4、Wear OS、官方 HarmonyOS SDK/签名/真机仍 blocked，正式 RC 仍 **No-Go**。

### 第一阶段 P0-1 数据恢复与事务安全整改（Round26）

- 按用户最终 26 项收尾清单“先做 P0、按依赖分批、不要一次改全部底层模块”的要求，本轮只完成第一阶段 **P0-1 数据恢复与事务安全**，报告见 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md`；基线 `160c3bf` 与远端 `origin/main` 对账一致、工作区干净。
- `lib/features/countdowns/data/data_health_repair.dart`：修复前先在 `backups/repair-snapshots/` 写入并回读校验独立安全快照（`snapshotVersion: 1`，含原目标字节与 `promoteTemporaryToPrimary` 的 `.tmp` 来源字节、大小、SHA-256、Base64；上限 10 份轮转）；快照失败不改任何数据、不写日志。
- journal v2：新增 `status/phase/commitPoint/committedAt/snapshotPath/snapshotSha256`；步骤写入后回读 SHA-256 与 `CountdownStoreCodec.decode` 校验；健康检查复验通过后**先原子持久化 committed 提交点**，再写历史/清日志/轮转快照；提交后历史或清理失败返回已提交成功并保留 committed journal 供下次启动收尾，绝不再回滚已验证数据；提交前失败回滚原文件并恢复 `.tmp` 来源，历史失败时保留 journal/快照待重启恢复。
- 原子替换：`_writeJsonAtomically` / `_atomicReplaceBytes` 统一走 `_replaceFileAtomically`，POSIX 使用同目录临时文件校验后直接 rename 覆盖目标，消除先删后改名窗口；Windows 仅当目标为普通文件且覆盖 rename 抛 `FileSystemException` 时使用 `.replace.bak` 回滚副本，恢复后清理残留。
- 启动恢复接线：`DataHealthRepairService.recoverInterruptedRepair()` 支持 v1（保留旧归档行为）与 v2；v2 committed 只归档提交并清理、不回滚；v2 inProgress 校验快照摘要/任务/计划/路径与受管目标（`countdowns.v1.json`、`.bak`、`.tmp`），预检当前内容只允许快照原摘要或本次写入后摘要，遇到未知/外部新内容或快照篡改即抛错保留现场，不覆盖任何文件；恢复后复验每个文件摘要、清理本次任务临时文件与残留 `.replace.bak`，历史写 `interrupted_rolled_back`，历史失败保留日志供幂等重试。
- 应用接线：`CountdownController` 新增可选 `dataHealthRepairService`，`_load()` 在完整备份导入恢复后、`repository.load()` 前调用 `recoverInterruptedRepair()`；恢复失败进入只读保护并提示“数据修复自动恢复失败”；`lib/app/app.dart` 传入现有服务；`data_health_check.dart` 更新 `repair_journal_pending` 建议文案。
- 新增 `test/features/countdowns/data/data_recovery_safety_test.dart` 12 项（快照失败零修改、快照内容与 SHA 校验、步骤后崩溃自动回滚、提升 `.tmp` 后崩溃恢复来源/删除新主文件、提交点后不回滚、提交后历史写入失败收尾、快照篡改拒绝、外部新内容拒绝覆盖、固定时钟 11 次修复保留 10 份快照、控制器启动未提交恢复、已提交恢复、恢复失败只读保护）。
- 本地验证：`dart format lib test tool` 185 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` **634 项：633 通过 + 1 项 Windows-only 跳过**（原 622 项新增 12）；覆盖率核心 91.33%、存储 85.36%、导入导出 85.97%、整体 86.65%；`verify_contracts.py`（9 valid/8 invalid）、`verify_compat_vectors.py`（15 checks）通过；架构审计 75 文件/216 imports/0 违规/2 已知循环/0 新增循环。
- 远端 CI（提交 `da51b6d`）：Cross-platform CI Cross-platform CI run [`52995323372`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52995323372) **success（8/8 job）**：`Format, analyze, test and coverage`（CI 日志确认 `633 passed + 1 skipped`，与本地一致）、`Dependency security audit`、`macOS release build`、`Android release APK`、`Windows release build and installer`、`iOS simulator build`、`Linux release build` 与 `CI summary` 全部 success；Data Contract and HarmonyOS Native CI run `52995323615` **success**。
- 范围与边界：P0-2 存储一致性、P0-3 媒体资源关联及 P1/P2 尚未逐项审计整改；未改事件排序/存储 50k 热路径（基准沿用 Round14）；Windows 真机、五平台 L2/L3/L4、Wear OS、官方 HarmonyOS SDK/签名/真机仍 blocked，正式 RC 仍 **No-Go**。

### 全项目 48 项工程质量审计与统一整改清单（Round25，仅审计/文档）

- 按用户给出的 12 个审计领域、48 项最终整改清单完成全仓审计，逐项输出“通过 / 部分通过 / 阻塞”状态、代码/测试证据与未完成项；报告见 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md`（原始清单第 12 领域仅列编号 48、无编号 47，本报告拆为 47 文档/代码/CI 对账与 48 实际安装包/发布候选对账，未新增功能需求）。
- 审计结论：36 项通过、11 项部分通过、1 项阻塞。唯一未收口 P0 为 **P0-1 数据恢复中心**：缺少恢复前独立安全快照（当前仅内存 `originals` + `.corrupt` 归档），`_atomicReplaceBytes` / `_writeJsonAtomically` 仍为先删后改名（`data_health_repair.dart:1055-1088`）；按用户“先审计、后按依赖分批”的要求，本轮不改业务代码与测试，列为下一轮第 1 批。
- 已确认 Round24 P0 仍成立且无新增 P0：`main` / `origin/main` 基线 `7fc74e1` 同步、90 commits、工作区干净；第二批整改祖先链与 CI #46 runner 环境结论沿用；**补齐全部 29 条历史 CI 失败结案**（21 条主线历史提交：19 条早期迭代已修复 + #46 环境 + `b403da3` README 模板占位标识字面量触发守卫并由 `3b1e6d3` 修复；8 条依赖 PR 提交均关闭/合并/被主线替代；另有 4 条 cancelled 为 PR/重复触发取消），当前主线无未结失败。
- P1 清单：P1-1 移动端导出缺系统分享入口、原生写入后完整性回读与大文件/中断专项测试；P1-2 Android 闹钟/通知缺少 JVM/仪器化测试与模拟器/真机证据；P1-3 Kotlin/ArkTS 运行时契约对拍、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机与五平台 L2/L3 验收阻塞；P1-4 缺 2,000 条归档基准、真实墙钟 30/60 分钟 soak 与真机 PSS/Dart Heap/Native Heap/帧耗时。P2 清单：AppLifecycleState Widget 生命周期回归测试、修复历史 UI 查看/导出、ENOSPC 磁盘写满故障注入、发布卫生（GitHub 私密漏洞报告与 Dependabot 安全更新未启用、展示 PDF 仍为 591 项/86.55% 历史基线）。
- 本地复验：`dart format` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` **622 项：621 通过 + 1 项 Windows-only 跳过**；覆盖率与 Round24 持平（核心 91.28%、存储 85.17%、导入导出 85.92%、整体 86.63%）；`verify_contracts.py`（9 valid/8 invalid）、`verify_compat_vectors.py`（15 checks）与架构审计（75 文件/215 imports/0 违规/2 已知循环/0 新增循环）通过。
- 远端 CI：审计提交 `b55d464` 的 Cross-platform CI run `52977821506` 第 1 次尝试仅 macOS `pod install` 因 `cdn.cocoapods.org` DNS 解析失败而失败（其余 7 job 成功，判定为托管 runner 网络环境问题）；通过 GitHub API 重跑 attempt 2 后 **8/8 success**；Data Contract and HarmonyOS Native CI run `52977821451` **success**（静态契约/设计 Token/Harmony 静态检查通过，官方设备 job 按设计 skipped）。未修改代码或 workflow。
- 发布候选结论：**No-Go**。P0-1 未修复；Android 正式 keystore/签名、Apple 签名公证、Windows 代码签名、真机安装验收、Wear/HarmonyOS 原生验收、GitHub 私密漏洞报告启用仍阻塞；当前只能表述为“主机 L0 + 五平台 L1 内部基线”，不得写成可发布或跨平台已验证。
- 同步文档：README、ROADMAP、TEST_REPORT、TEST_HISTORY、PROJECT_HISTORY 更新 Round25 审计入口与结论；测试基线保持 622 项不变；未改 `lib/`、`test/`、平台工程与 workflow。

### P0 工程质量审计：文档口径、远端对账与 CI #46 防回归（Round24）

- 按十项审计清单完成全仓库工程质量审计，报告见 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md`（包含基线、P0/P1/P2 问题清单、证据、影响范围、修改文件、本地验证、未完成事项与下一轮建议）。
- P0 远端对账：`main` 与 `origin/main` 在基线 `be7a804` 上同步且工作区干净；第二批整改提交 `ad7f963`、`a7bc459`、`aead2e3` 均已确认是 `origin/main` 祖先，不重复推送；#46（run `52442898962`，提交 `ff4e62c`）仅 macOS/iOS 两个 job 因 `macos-15-intel` 托管 runner 长时间未分配而取消，其余 6 个 job 成功、2 个 macOS/iOS job 取消，判定为环境容量问题、非代码回归；后续 #47（run `52462402239`）及本轮前 `be7a804` CI 均成功。
- P0 文档统一：README、ROADMAP、TEST_REPORT、TEST_HISTORY 当前测试基线同步为 **622 项（621 通过 + 1 项 Windows-only 跳过）**；更新 README/ROADMAP/CHANGELOG 的当前 CI 证据为 `be7a804` 的 Cross-platform run `52959063543` 8/8 success、Data Contract run `52959063597` success；明确本地、远端 CI、模拟器与真机状态分离。
- P0 回归守卫：`test/tooling_config_test.dart` 新增 2 项通过测试——(1) 断言 macOS/iOS 保持 `runs-on: macos-15-intel`、`timeout-minutes: 45`、不隐藏失败的 `continue-on-error`，summary 保持 `if: always()` 并依赖全部 7 个 job；(2) 断言 README、ROADMAP 与 TEST_REPORT 的当前测试基线一致，防止文档数字再次漂移。
- 审计发现（未在本轮修改，按用户要求先完成 P0 再决定 P1 顺序）：数据恢复中心已有只读健康检查、恢复源选择、预览、原文件 `.corrupt` 归档、回滚与修复历史日志，但缺少“恢复前独立安全快照”，且修复写入采用先删后改名存在崩溃窗口，建议列为 P1-1；移动端已有 Android/iOS 系统保存面板与位置提示，但尚无系统分享入口、原生写入后完整性回读校验及大文件/中断专项测试，建议列为 P1-2；`.cdbak` 专项审计已由 30 项 `full_backup_test.dart` 覆盖，未发现缺口；Golden、性能诊断、平台矩阵与发布检查维持既有状态，真机/签名/官方 SDK 仍 blocked。
- 远端 CI：提交 `8b83bd6` 的 Cross-platform CI run `52963378084` **8/8 success**（quality 621 通过 + 1 跳过、依赖审计、Android APK、Linux、Windows ZIP/安装包、macOS、iOS 模拟器、summary）；Data Contract and HarmonyOS Native CI run `52963378042` **success**（共享契约/设计 Token/HarmonyOS 静态检查通过，原生预检与官方设备 job 按设计 skipped）。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` **622 项：621 通过 + 1 项 Windows-only 跳过**；覆盖率门槛通过（核心 91.28%、存储 85.17%、导入导出 85.92%、整体 86.63%，14585/16835；较 Round20 记录少 1 行）；`python3 shared_contracts/scripts/verify_contracts.py` 与 `verify_compat_vectors.py` 通过；架构审计 75 文件/215 imports/0 违规/2 已知循环/0 新增循环；本轮不修改业务功能与数据格式。

### README 功能导航图与恢复源入口说明（Round23）

- README 新增“功能导航图”并加入顶部快速跳转：按“记录倒数日、查看与规划、查找与整理、备份与恢复、外观与陪伴、提醒与平台、开发与发布”七类目标，列出首页新建、编辑页、月历、数据概览、搜索筛选、数据迁移与备份、健康检查与恢复源、无用资源扫描、液态玻璃设置、团子、平台能力与开发者文档的实际入口。
- 数据健康检查说明补充“选择恢复源”：可从通过完整性校验的 `.tmp`、`.bak` 或 `backups/` 历史快照指定来源，再走“查看修复计划 → 用户确认 → 执行 → 自动复验”，避免把已完成的恢复源选择写成缺口。
- 对照外部复核意见逐项核对：第二批整改提交 `ad7f963`、`a7bc459`、`aead2e3` 均已进入 `origin/main` 并由后续远端 CI 覆盖；旧 Cross-platform CI #46 失败是 macOS/iOS 托管 runner 约 15 分钟未分配到机器而被取消，非代码失败；恢复源选择、Android/iOS 系统保存面板、`.cdbak` 极端输入测试与 16 张 Golden 基线均已完成。真实设备/模拟器点按、正式签名、Wear OS 编译与官方 HarmonyOS SDK/签名/真机仍 blocked，未写成通过。
- 本轮仅改 README 与 CHANGELOG 文档，不改代码、测试或功能；测试基线沿用 Round22 的 620 项（619 通过 + 1 项 Windows-only 跳过）。

### 彻底移除早期内置音乐曲库与全部残留（Round22）

- 彻底移除早期内置音乐曲库的最后残留：`bundled_sound_catalog.dart` 不再登记可选旧曲目，只保留自著 CC0 示例提示音 `assets/audio/library/sample_chime.wav`（显示名“示例提示音”）；`extension` 缺省回退改为 `wav`，本地音频导入（MP3/WAV/M4A/AAC/OGG，≤50 MB）保持不变。
- 跟随清理测试与工具：`bundled_sound_catalog_test.dart` 断言目录/可用路径均只有示例提示音且 `runStartupMediaCheck` 报告 `catalogCount=1`、`availableBundledCount=1`、`silentFallbackActive=false`；`app_test.dart` 选择器计数固定 1；自定义铃声测试不再引用旧曲目名；`tool/audio_playback_probe.dart` 改测 `sample_chime.wav`；`.gitignore` 删除旧 `.ogg` 排除规则。
- 文档与素材清理：README、ROADMAP、ARCHITECTURE、DEVELOPMENT、PRIVACY、TROUBLESHOOTING、PLATFORM_COMPATIBILITY、RELEASE_CHECKLIST、THIRD_PARTY_NOTICES、PROJECT_HISTORY、CONSISTENCY_AUDIT、历史审计文档、CHANGELOG 历史段落与 `assets/licenses/AUDIO-NOTICES.md` 全部移除旧曲库/旧可选曲目表述；`tool/create_user_manual.py`、`tool/release_check.dart`、`tool/showcase/build_showcase_pdf.py` 同步为仅内置 `sample_chime.wav`，并重建说明书 PDF。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` **620 项：619 通过 + 1 项 Windows-only 跳过**；覆盖率门槛通过（核心 91.28%、存储 85.17%、导入导出 85.92%、整体 86.64%，与 Round20 相同）；未改事件排序/存储/首页热路径，50k 回归沿用 38/38。
- 远端 CI：提交 `b6e7114` 推送后 Cross-platform CI run `52947521418` **8/8 success**（quality 619 通过 + 1 跳过、依赖审计、Android APK、Linux、Windows ZIP/安装包、macOS `.app` ZIP、iOS 模拟器、summary；仅代表 L1 构建）；Data Contract and HarmonyOS Native CI run `52947521358` **success**（共享契约、设计 Token、Harmony 静态检查；OpenHarmony 预检与官方设备 job 按设计 skipped）。
### 大量事件列表与键盘弹出编辑页 Golden（Round21）

- 针对外部复核意见逐项对账：ROADMAP 测试/CI 统计、`#46` 失败复盘、恢复源选择、移动端系统保存面板均已在 Round14–20 完成并记录，本轮不重复实现；仅补充复核意见中仍缺的两类视觉回归基线。
- `test/visual/device_golden_test.dart` 新增 2 项：手机大量事件列表（36 条事件、固定排序、滚动 520 px 后中段）与键盘弹出编辑页（`viewInsets.bottom=320`）；Golden 由 14 张增至 **16 张**，新增 `phone_dense_list_scrolled_390x844.png`、`phone_editor_keyboard_390x844.png`。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub` **620 项：619 通过 + 1 项 Windows-only 跳过**；未改 `lib/`，覆盖率沿用 Round20（核心 91.28%、存储 85.17%、导入导出 85.92%、整体 86.64%）；50k 回归沿用 Round14 记录 38/38。
- 远端 CI：提交 `4ed1889` 推送后 Cross-platform CI run `52913205605` **8/8 success**（quality 619 通过 + 1 跳过、依赖审计、Android APK、Linux、Windows ZIP/安装包、macOS `.app` ZIP、iOS 模拟器、summary；仅代表 L1 构建）；Data Contract and HarmonyOS Native CI run `52913205598` **success**（共享契约、兼容向量、Harmony 静态检查；官方设备 job 按设计 skipped）。
- 范围：不新增功能，不改业务逻辑；真机/模拟器、正式签名、Wear OS 编译与官方 HarmonyOS SDK/真机仍 blocked。

### `.cdbak` 预检补强、恢复源选择与 Golden 扩展（Round20）

- `.cdbak` 缺口补强：`lib/features/countdowns/data/full_backup.dart` 在中央目录/条目数预检之后、真正解压前遍历全部非目录条目，累计声明解压大小超过 `maximumFullBackupUncompressedBytes`（512 MiB）时立即拒绝，避免多个条目各自未超单文件上限但合计超限；保留逐条解压后的实际累计检查。`full_backup_test.dart` 新增 2 项：Unix 符号链接条目拒绝、11 个条目各声明 50 MiB 合计 550 MiB 在解压前拒绝；该文件 30 项通过。
- 恢复源选择：`data_health_repair.dart` 新增 `DataHealthRecoverySource` / `listRecoverySources()`，只读探测有效 `.tmp`、`.bak` 与 `backups/*.json` 历史快照（排除 `health-repair-*.json`、`full-import-journal.json`）；`buildPlan(recoverySource:)` 校验所选路径必须位于受管 workspace 内且为直接 `.tmp/.bak` 或 `backups/<file>.json`，重新探测并核对 SHA-256，文件在列后变化则抛 `DataHealthRepairStalePlanException`；计划新增“从所选恢复源恢复主事件文件”步骤，支持主文件损坏、缺失且存在备份、事件文件缺失、临时文件待提升等诊断，执行前仍预览确认，失败回滚并复验，原主文件保留为 `.corrupt`，所选历史快照不修改、不删除。
- 恢复源选择 UI：`countdown_data_health_dialog.dart` 报告页新增“选择恢复源”按钮与单选对话框，展示来源类型、文件名、事件数与 SHA-256 前缀；计划页显示已选恢复源摘要并沿用“确认执行修复”。
- Golden UI 回归扩展：`test/visual/device_golden_test.dart` 由 7 张增至 14 张，新增手机月历、独立编辑页、数据概览面板、宠物面板组件、海洋主题、落日主题与系统减少动画首页基线，图像归档于 `test/visual/goldens/`。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 `flutter test --no-pub --coverage` **618 项：617 通过 + 1 项 Windows-only 跳过**（新增 13 项：`.cdbak` 2、恢复源服务/UI 4、Golden 7）；覆盖率门槛通过（核心 91.28%、存储 85.17%、导入导出 85.92%、整体 86.64%）；架构审计 75 文件/215 import/0 违规/2 已知循环、0 新增循环；50k 回归沿用 Round14 对比 Round10 基线 38/38（本轮未改事件排序/存储/首页热路径，未重跑 50k 采样）。
- 远端 CI：提交 `4fa264d` 推送后 Cross-platform CI run `52901284953` **8/8 success**（Format/analyze/test/coverage、依赖审计、Android APK、Linux、Windows ZIP/安装包、macOS `.app` ZIP、iOS 模拟器、summary；其中 `quality` job 通过，仅代表 L1 构建）；Data Contract and HarmonyOS Native CI run `52901284954` **success**（共享契约、兼容向量、Harmony 静态检查；官方设备 job 按设计 skipped）。
- 边界：五平台真实设备/模拟器运行、Android/iOS 系统保存面板真机点按、Wear OS Gradle/模拟器、官方 HarmonyOS SDK/签名/真机、正式签名 keystore 与首次 `v*.*.*` 标签发布仍 blocked；本轮不新增用户功能，仅补可靠性测试、已有恢复流程的恢复源入口与 UI 回归基线。

### README 产品化重构与下一轮反馈核对（Round19）

- README 重构为面向新访客的结构：产品介绍 → 核心功能 → 平台支持 → 界面预览 → 下载与安装 → 数据备份与恢复 → 技术架构 → 开发文档，并把原“当前产品起点”“当前这台 Windows 主机与测试记录”两段长历史分别归档到 `docs/PROJECT_HISTORY.md` 与 `docs/TEST_HISTORY.md`，保留全部原始证据与链接。
- 对照用户新反馈复核当前 `main`：ROADMAP 已在 Round18 改为本地 605 项（604 通过 + 1 Windows-only 跳过）/ 远端 8 个 job，并注明 270 项/7 job 仅属于历史快照；第二批提交 `ad7f963`、`a7bc459`、`aead2e3` 已在 `main` 并由 Round18 提交 `ce33ab4` 的 Cross-platform CI（run `52893724014`）8/8 与 Data Contract CI（run `52893723994`）success 覆盖。
- 移动端导出已在 Round14 接入：Android `ACTION_CREATE_DOCUMENT`、iOS `UIDocumentPickerViewController(forExporting:asCopy:true)` 提供系统保存面板，旧壳才回退私有目录；已核对代码与 `mobile_file_export_test.dart` / `countdown_data_transfer_test.dart`，原生面板仍未真机点按验证。
- 恢复向导现状：健康检查 → 查看修复计划（校验指纹并预览 .tmp/.bak 恢复步骤）→ 用户确认 → 失败回滚 → 自动复验已实现；仍暂缓的是从任意历史备份/快照手动选择恢复源。README 已如实说明，不把修复计划夸大为完整恢复源选择器。
- 其余反馈边界：Golden 现有 7 张设备形态/大字体基线，月历/编辑页/宠物/主题/减少动画 Golden、里程碑手动完成与年度时间轴、长时真机压力与平台真机验收仍未完成，继续保留在 ROADMAP 或发布前阻塞项，不在本轮伪造完成。
- 本轮只改文档，不改业务代码与测试，605 项基线不变。

### 代码—测试—文档—发布产物一致性审计（Round18）

- 远端对账：`ad7f963`、`a7bc459`、`aead2e3` 已通过 `git merge-base --is-ancestor` 确认为 `origin/main` 祖先提交；`.cdbak` 流式解压/中央目录预检、玻璃设置与背景原子持久化、排序/媒体检查缓存均在当前主线并被后续测试覆盖，不再是“仅本地未推送”。历史段落补充提交哈希与确认说明。
- 测试口径：当前本地基线为 **605 项（604 通过 + 1 Windows-only 跳过）**；远端 Cross-platform CI 为 **8 个 job**（`quality`、`dependency-audit`、Android、Linux、Windows、macOS、iOS、`summary`），其中 `quality` 运行同一套测试（604 通过 + 1 跳过）。两者单位不同，不混写；当前 ROADMAP 已加入明确口径说明，历史 270 项/7 job 只出现在 README 历史快照表中。
- 音频分发核验：干净克隆与当前 CI 产物只包含 1 首可播放内置音频 `assets/audio/library/sample_chime.wav`（自著 CC0 示例提示音，66,194 字节）；旧内置曲目已不再随仓库分发（Round22 已从目录彻底移除），`resolveAvailableBundledSoundPaths()` 按 `AssetManifest` 过滤并保留静音/本地导入。已修正 `docs/ARCHITECTURE.md`、`docs/PLATFORM_COMPATIBILITY.md` 与 README 的陈旧表述，并把 `docs/DATA_INTEGRITY_REVIEW.md`、`docs/liquid-glass-open-source-audit.md` 标注为历史快照。
- 恢复入口与 Golden 状态核对：健康检查对话框已实现“查看修复计划 → 用户确认 → 执行并自动回滚/复验”的修复向导（`data_health_repair.dart`、`data_health_repair_ui_test.dart` 等），README 已如实补充；仍暂缓的只是“从任意历史备份交互式选恢复源”。ROADMAP 新增“数据健康检查与计划确认修复”和“关键页面 Golden UI 回归（7 张主机基线）”为已完成（主机），并保留真机验收限制。
- `.cdbak` 极端输入审计：已覆盖路径穿越、重复条目、CRC、单文件声明/实际超限、截断/随机字节、中央目录越界/过大/条目数不符/ZIP64、5000 条目上限、暂存清理、提交前失败回滚、提交后清理失败与损坏恢复日志；**尚缺** Unix 符号链接条目的显式自动化用例与“累计声明总解压量超 512 MiB”预检测试（代码有单文件上限与逐个解压后的总大小检查），留待下一轮 P1 补强。
- 发布流程边界复核：`release.yml`、发布清单与 SHA-256、Android 签名说明、Issue/PR 模板和 `SECURITY.md` 已存在；2026-12-31 通过 GitHub API 复核私密漏洞报告仍为 `enabled=false`，正式签名 keystore 与首次 `v*.*.*` 标签尚未执行，仍为正式 Release 阻塞项。
- 本轮只改文档，不改业务代码、不新增测试；测试数量维持 605 项。证据见 [Round18 一致性审计](docs/CONSISTENCY_AUDIT_2026-12-31.md)。

### 发布收尾审计（Round17：远端一致性、失败 CI 与依赖 PR 复核）

- 基线校正：本轮从 `origin/main` 提交 `41034c1`（Round16 文档收尾）开始，当前测试基线为 **605 项（604 通过 + 1 Windows-only 跳过）**，不是历史 CHANGELOG 段落中的 301 项；已在 CHANGELOG 历史段落、README 历史表格和 `docs/STABILITY_BASELINE.md` 顶部加注“历史快照”，避免旧阶段数字被误读为当前状态。
- 应用身份复核：README 明确列出正式标识 `io.github.hailingudhhd.countdown_days`（Android/Linux/Windows 单实例/HarmonyOS）与 `io.github.hailingudhhd.countdownDays`（iOS/macOS），受版本控制的构建配置与 README 中均无 `com.example`；`test/tooling_config_test.dart` 的占位标识断言扩展到 iOS/macOS 工程文件。未更换任何正式标识，避免破坏升级安装的数据目录与偏好。
- 历史 CI 复核：Cross-platform CI #46（run `52442898962`，提交 `ff4e62c`）失败原因是 GitHub hosted runner 在约 15 分钟后仍未分配到 macOS/iOS job（annotation：“The job was not acquired by Runner of type hosted even after multiple attempts”），质量、依赖审计、Android、Windows、Linux 与 summary 均成功；后续 #47（run `52462402239`，提交 `19d19e9`）8/8 成功，证明不是代码缺陷，无需回退或补丁。
- Dependabot 处理：#4 `actions/cache` v5.1.0 → v6.1.0 已审查确认可合并（v6 为 ESM 更新；原 PR CI 中所有使用该 action 的成功 job 证明兼容，唯一失败的 macOS job 是旧版 staging 硬编码 `countdown_days.app`，而实际产物为 `倒数日.app`，当前 main 已改为动态查找 `.app`）；审查后 Dependabot 重分组并自动关闭 #4、新开 #6（合并 `actions/cache` v6.1.0 与 `actions/setup-node` v7.2.0）。随后在维护者授权下通过 `gh pr merge 6 --squash --delete-branch` 成功合并为提交 `0487187`（2026-12-31T01:54:21Z），主线 Cross-platform CI run `52882171027` **8/8 success**、Data Contract CI run `52882171063` **success**；合并前无法由自动化凭据直接推送 workflow 文件的限制已通过 PR 合并路径绕过，Dependabot 开放 PR 已清零。#5 组合 PR 无法合并：`launch_at_startup 0.6.0` 要求 Dart SDK `^3.14.0`，而仓库固定 Dart `3.13.1`，`flutter pub get` 版本求解失败；已单独将 `crypto` 从 `3.0.7` 升级到 `3.0.8`（仍支持当前 SDK）并在 Dependabot 配置中忽略 `launch_at_startup` 的 minor/major 更新，PR #5 关闭并说明原因。Dependabot 随后新开的 #7（`archive 4.1.0 → 4.8.3` 安全更新）在原 PR CI 出现 1 项失败：4.8.x 的 `ArchiveLimitException` 替代了旧的伪造声明大小路径；本提交已同步升级 `archive` 到 `4.8.3` 并在 `full_backup.dart` 将该异常映射为“解压后超过大小限制”，本地全量 605 项通过并关闭 #7（由本提交替代）。
- 数据可靠性与生命周期复核（未改业务代码）：只读健康检查已有测试覆盖临时文件、导入日志/暂存目录、缺失媒体/孤儿文件均不删除不覆盖（`data_health_check_test.dart`）；宠物奖励批量结算 730 条仅一次保存、失败批次下次重试、删除与奖励事务并发一致性已有测试（`pet_completion_reward_batch_test.dart`、`cross_module_reward_consistency_test.dart`）；音频会话覆盖快速暂停/恢复、慢加载竞争、50 次快速切歌、dispose 后迟到流事件与资源引用释放（`countdown_audio_session_test.dart`、`audio_resource_lifecycle_test.dart`）。真机行为仍未验收。
- ROADMAP 清理：架构审计数字更新为 75 文件/215 import/0 违规/2 已知循环；补充“备份快照按 reason 最多保留 10 份”为已完成（主机，`countdown_repository_test.dart`）；交互式恢复向导、通用自动迁移框架与 Liquid Glass 实验室明确列为暂缓，不再以“进行中/计划中”误导。
- 最终验证：提交 `4ff42fb` 的 Cross-platform CI run `52865381394` **8/8 success**（质量与覆盖率、依赖审计、Android APK、Windows ZIP/安装包、Linux、iOS 模拟器、macOS、summary；仅 L1 构建），Data Contract and HarmonyOS Native CI run `52865381411` **success**；本地全量 605 项（604 通过 + 1 Windows-only 跳过）、`dart format` 184 文件 0 改动、`flutter analyze` 0 问题、`full_backup_test.dart` 28 项通过。
- 边界：本轮只处理文档、依赖与验证证据，没有新增用户功能；五平台真实运行、Android/iOS 保存面板真机、正式签名、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机无障碍与 24 小时长稳仍 blocked。

### 产品成熟度与发布质量收尾（Round16，对应用户提出的“第十二轮”候选清单）

- 首次启动体验（12-01）：新增三页可跳过的 `FirstRunOnboarding`（`lib/app/first_run_onboarding.dart`），完成状态写入 `glass-settings.v1.json` 的 `onboardingCompleted`；引导带语义标签并遵循系统减少动画（修复减少动画下 `animateToPage(Duration.zero)` 断言，改为 `jumpToPage`）。Android 通知权限请求从启动阶段延后到首次引导结束或已有完成标记后执行；默认“新年”示例事件逻辑保持。
- 删除单级撤销（12-05）：`CountdownController.deleteWithUndo` / `undoDelete` / `discardDeletionUndo` 保存事件字段与受管封面/音频字节，删除成功提示条提供“撤销”；新删除、JSON 导入、完整备份恢复或提示条关闭使令牌失效；撤销保存失败自动回滚恢复的媒体并保留重试令牌。`ManagedFileStore` / `Memory*Store` 增加受管路径 `read` 能力与 `CoverImageReader`/`AudioFileReader` 可选接口，旧 `delete` 契约与普通删除测试保持兼容。
- 统一错误反馈（12-03）：新增 `lib/app/app_error_feedback.dart`（`AppErrorCode` / `AppErrorFeedback`），首页变更失败统一映射校验失败、只读保护、不支持媒体撤销与未知可重试错误，未知错误提供“重试”SnackBar 入口；数据冲突与各页面既有业务错误文案保持。
- 产品成熟度审计（P0–P5）：新增 `docs/PRODUCT_MATURITY_AUDIT.md` 逐项核对 12-01–12-17 与 P3–P5，区分本轮新增、已有证据、部分完成与环境阻塞；未重复实现 `.cdbak`、原子写入、基础缓存、折叠屏、诊断中心与已有契约/工作流。
- 开源交付：README 增加 3 张 Round14 Windows x64 真实运行截图（未使用 AI 生成界面图）及当前状态说明；新增 `docs/UPGRADE_MIGRATION.md` 说明 schema v1→v2、旧设置/背景/宠物/媒体/旧 `.cdbak` 升级保留、升级前备份、核验与回退边界；CONTRIBUTING、Issue/PR 模板、Release SHA-256 与 `release-manifest.json` 沿用既有实现。
- 新增测试 11 项（全量 594 → **605 项：604 通过 + 1 Windows-only 跳过**）：首次启动引导（跳过、完整流程、减少动画语义、设置默认/持久化）4 项；删除撤销（媒体恢复、令牌失效、保存失败回滚重试）3 项；首页删除 SnackBar 撤销 1 项；错误反馈映射 3 项。覆盖率门槛通过（核心 91.28%、存储 85.01%、导入导出 85.92%、整体 86.58%），静态分析 0 问题；本轮未改事件排序/存储 50k 热路径，延续 Round14 50k 回归门槛 38/38 记录；提交 `bad3caa` 推送后 Cross-platform CI run `52789806046` **8/8 success**（quality 604 通过 + 1 跳过、依赖审计、Android APK、Windows ZIP/安装包、iOS 模拟器、Linux、macOS、summary；CI 测试与覆盖率产出与本地一致），Data Contract and HarmonyOS Native CI run `52789806055` **success**（`contracts` 通过；OpenHarmony 预检与官方设备 job 按设计 skipped）；真机/正式签名/Wear OS/官方 HarmonyOS/真机无障碍仍 blocked。
- 冻结口径：按用户要求完成本轮后重新进入发布准备冻结；发布阻断修复与验收证据补充仍按 `docs/RELEASE_FREEZE_CHECKLIST.md` 执行。

### 发布前工程一致性审计（Round15：身份/版本统一、ZIP 中央目录预检、发布物清单）

- 应用身份与版本统一：HarmonyOS 独立实验工程 `harmony_app/AppScope/app.json5` 的 `bundleName` 从独立命名统一为 `io.github.hailingudhhd.countdown_days`，`versionName/versionCode` 对齐根工程 `0.1.2/3`；`tool/release_check.dart --manifest-only` 与 `test/tooling_config_test.dart` 增加 Harmony 身份/版本一致性校验，`harmony_app/scripts/verify_project_layout.py` 同步断言。Android `applicationId`、Linux `APPLICATION_ID`、Windows 单实例互斥量与 Apple `io.github.hailingudhhd.countdownDays` 维持既定正式标识，不引入新的模板标识。
- `.cdbak` 可靠性补强：`full_backup.dart` 在 `ZipDirectory.read()` 之前新增 EOCD 中央目录预检 `_preflightZipCentralDirectory`，限制中央目录声明大小（4 MiB）与条目数（5000），拒绝越界/不足的中央目录偏移与大小、分卷/ZIP64 特例、EOCD 条目数与实际解析数不一致；新增“ZIP 中央目录越界、过大、声明条目不符或 ZIP64 在解析前被拒绝”故障注入测试（覆盖 7 种异常输入）。
- 发布物可追溯性：新增 `tool/release_manifest.dart`，生成 `release-manifest.json`，记录应用版本、tag、commit SHA、ref、固定工具链版本（Flutter/Dart/Xcode/OSV-Scanner）、`pubspec.lock` 与 `docs/TEST_REPORT.md` 的 SHA-256、CI run 链接、每个发布产物的文件名/平台/架构/字节数/SHA-256；`.github/workflows/release.yml` 的 `publish` job 已接入工具链并在生成合并校验前运行 `tool/release_manifest.dart`，把 `release-manifest.json` 的 SHA-256 追加进 `SHA256SUMS.txt` 后随 Release 发布；`publish` 会记录 tag、commit SHA、ref、Flutter/Dart/Xcode/OSV-Scanner 固定版本、`pubspec.lock` 与 `docs/TEST_REPORT.md` 摘要、CI run 链接及每个产物的平台/架构/字节数/SHA-256。同步启用独立工作流 `.github/workflows/data-contract.yml`（原 `tool/ci/data-contract-workflow.yml`）：push/PR 运行共享契约、兼容向量、设计 Token 与 HarmonyOS 静态检查，手动触发 OpenHarmony 原生编译预检，官方 SDK 设备 job 保持 `if: false` 占位；`setup-node`/`upload-artifact` 已固定 commit SHA，官方设备启动包名更新为统一后的 `io.github.hailingudhhd.countdown_days`。新增 2 项脚本单测。
- 文档一致性：修正 README、`docs/DEVELOPMENT.md`、`docs/ARCHITECTURE.md`、`docs/PRIVACY.md` 中“Android/iOS 仅写应用私有 exports”和旧内置音频数量的过时描述；`assets/licenses/AUDIO-NOTICES.md` 记录默认 CC0 `sample_chime.wav` 的 SHA-256；`IMPROVEMENT_ROADMAP.md`、`PROJECT_AUDIT.md`、`CROSS_PLATFORM_REVIEW.md`、`SECURITY_AND_DEPENDENCY_REVIEW.md`、`TEST_COVERAGE_REVIEW.md` 顶部标注为 2026-12-27 历史快照，避免被当作当前状态。
- 范围说明：本轮处于 Round14 功能冻结内，仅做 P0 一致性/可靠性修复与文档纠错，不新增用户功能；移动端系统保存面板、数据迁移回归、跨平台能力快照、50k 性能基线、诊断中心与 L1–L5 CI 分层已在 Round10–14 有既有实现/证据，本轮未重复扩张；真机点按、正式签名、Wear OS 编译/HarmonyOS 官方设备验收仍 blocked。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 178 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量 Flutter 测试 **594 项（593 通过 + 1 Windows-only 跳过）**；覆盖率门槛通过（本地核心 91.37%、存储 85.50%、导入导出 85.75%、整体 86.58%；CI Job Summary 整体 86.59%，相差 1 行未进一步归因，门槛均通过）；`python3 harmony_app/scripts/verify_project_layout.py` PASS；`dart tool/release_check.dart --manifest-only` PASS。代码提交 `8845cf0` 推送后 Cross-platform CI run `52761811858` **8/8 success**（质量/覆盖率、依赖审计、Android APK、Windows ZIP/安装包、iOS 模拟器、Linux、macOS 与 summary），仅代表 L1 构建，不代表真机运行；Round15 收尾提交 `09e3b48` 补齐 `workflow` scope 后，两条此前被 GitHub 拒绝的 workflow（`.github/workflows/data-contract.yml` 与 `.github/workflows/release.yml`）已推送；Cross-platform CI run `52770349901` **8/8 success**，Data Contract and HarmonyOS Native CI run `52770349788` **success**（`contracts` 成功；OpenHarmony 原生预检与官方设备 job 按设计 skipped）。
### 稳定维护（第十四轮：发布前定点整改、升级兼容与功能冻结）

- 发布准备（Round14 功能冻结后，不新增功能）：`android/app/build.gradle.kts` 增加可选 release 签名配置——存在 gitignored 的 `android/key.properties` 且 `storeFile/storePassword/keyAlias/keyPassword` 齐全时创建 release `signingConfig`，缺失属性则配置阶段失败，文件不存在时回退 debug 签名并输出警告；新增 `android/key.properties.example` 与 `docs/ANDROID_RELEASE_SIGNING.md`（含 keytool、构建、`apksigner` 校验、备份与 CI 边界）。**真实 keystore 未生成，正式签名 APK/AAB 与真机安装仍未执行，CI APK 仍为 debug 签名回退产物。** `docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 按 Round14 基线重新生成（12 页 A4 横向，全部使用从旧册提取的真实 Windows 运行截图，未使用 AI 生成界面图；591 项测试、整体覆盖率 86.55%、CI run `52727119801` 8/8、提交 `fbcd9d0`），新增可复现脚本 `tool/showcase/build_showcase_pdf.py` 与截图素材 `tool/showcase/assets/`；同步 README、ROADMAP、RELEASE_CHECKLIST、PLATFORM_ACCEPTANCE 与冻结检查单。提交 `c36bba2`（及清理误提交 `.pyc` 的 `d92b2e0`）推送后，GitHub Actions run `52748007451` 8/8 success；其中 Android Release APK 在无 `android/key.properties` 的 CI 环境中成功构建，证明签名配置可编译且 debug 回退路径可用，但该制品仍不是正式签名包。

- 真实缺陷修复：`GlassSettings` 保存时 `schemaVersion` 改为最后写入 2（旧 schemaVersion 1 不再被原有字段覆盖）；`CountdownController` 排序缓存加入时区/UTC 签名，运行中切换时区或回拨/跨日后不再复用旧顺序；`AppBackgroundStore` 新增 `recover`，主背景文件缺失或为空时从 `.bak` 恢复并清理 `.tmp`，启动时主备均失效则清除过期 `backgroundPath`，临时 I/O 异常保留路径重试。
- 移动端文件导出：新增 `lib/platform/mobile_file_export.dart`（MethodChannel `countdown_days/export`）；Android `MainActivity.kt` 接入 `ACTION_CREATE_DOCUMENT` 系统保存面板并校验回调、并发与参数，iOS `AppDelegate.swift` 接入 `UIDocumentPickerViewController(forExporting:asCopy:true)`；完整备份与 JSON 导出在 Android/iOS 使用系统保存位置，旧原生壳缺插件时回退私有 `exports` 目录；`content://`/iOS 平台标记显示友好位置文案。原生代码尚未经本机 Android SDK/Xcode 编译或真机点按，仅由 Dart 测试与待推送 CI 覆盖。
- 测试补强（新增 16 项，全量 575 → **591 项：590 通过 + 1 Windows-only 跳过**）：
  - ZIP 故障注入：截断包、随机字节、重复条目、条目数超过 5000、单文件声明解压超限。
  - 导入事务：事务日志路径被占位时写入失败不改旧数据/资源/暂存；提交后回读不一致回滚事件、资源与 v2 宠物/设置/背景。
  - 缓存一致性与恢复：时区/UTC 签名切换使排序缓存重建且热缓存仍复用；背景主文件缺失/为空恢复、主备均无返回 null 清 `.tmp`、有效主图保留且拒绝非受管路径、启动清理失效偏好。
  - 移动导出：通道参数透传、用户取消返回 null、空文件名拒绝、原生错误传播、位置文案与 `content://` 成功弹窗。
  - 升级兼容：`test/migration/legacy_upgrade_compatibility_test.dart` 覆盖旧版本 schemaVersion 1 事件/设置、背景、封面、音频与旧 v1 `.cdbak` 升级到新版本后逐项保留，导出 v2 完整备份并在干净环境恢复成功。
- 性能复测：Round14 四档基准归档 `docs/benchmarks/round14/`，`check_regression.dart` 对比 Round10 基线 **38/38 通过**（搜索重建 2033 Element；50k Widget 冷/热首帧 2929.4/1173.0 ms、冷/热首页 RSS 260.4/288.1 MB）；首次运行宿主机基础 RSS 整体偏高（50k 热态绝对 RSS 超门槛）已在报告披露，先单跑后完整重跑四档，最终结果通过；50k 完整备份导出 2.0 s / 导入 15.3 s（无媒体，复跑 17.1 s），导入耗时偏慢仍列为发布前观察/优化项，未改备份主链路、不宣称已解决。
- 文档与冻结：新增 `docs/MAINTENANCE_REPORT_2026-12-30_ROUND14.md` 与 `docs/RELEASE_FREEZE_CHECKLIST.md`；更新 `docs/TEST_REPORT.md`（591 项、核心 91.37%、存储 85.33%、导入导出 85.75%、整体 86.55%、`mobile_file_export.dart` 100%）、README、ROADMAP、RELEASE_CHECKLIST、PLATFORM_ACCEPTANCE 与自动生成 `docs/ARCHITECTURE_DEPENDENCIES.md`（73 文件 / 213 import / 0 违规 / 2 已知循环）。**功能开发冻结生效**：停止新增功能，只接受 P0 发布阻断修复、验收证据补充与文档纠错。冻结条件 1–4、6 本地通过，条件 5（五平台构建）与 7（推送后远端 CI 成功）由提交 `fbcd9d0` 的 GitHub Actions run `52727119801` 8/8 success 补齐，**7 项冻结条件全部满足，转入正式发布准备**。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 176 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量测试 591 项（590 通过 + 1 Windows-only 跳过）；覆盖率门槛通过；架构审计 0 违规；共享契约 9 valid/8 invalid、兼容向量 Python 15 / JS 16 / Dart 12、Harmony 逻辑/Token/布局、兼容实验室 4/4（Kotlin `not-run`）、运行时证据校验 `{'blocked': 5}` 全部通过。五平台真实运行、移动端导出真机点按、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机 PSS/Dart Heap/Native Heap 与无障碍验收仍 blocked。

### 稳定维护（第十三轮：工程可靠性清单审计、同步故障修复、备份不变量与四档基线）

- 架构依赖治理：新增 `tool/audit/architecture_rules.dart`、`architecture_audit.dart` 与 `test/tooling/architecture_rules_test.dart`（每次全量测试运行）；当前 72 文件/212 内部 import、0 分层违规、2 个已知循环白名单、0 新增循环、布局决策入口仅首页+引擎 3 处；`startup_media_check.dart` 从 `lib/app` 归位到 `features/countdowns/presentation`；新增 `docs/ARCHITECTURE_GOVERNANCE.md` 与自动生成 `docs/ARCHITECTURE_DEPENDENCIES.md`。
- 同步 v2 故障修复与注入：修复重复同步请求（同 revision 精确重放、旧 baseRevision）被误判为冲突的问题，现返回 `upToDate` 且 0 应用/无冲突；修复 legacy schema v1 客户端可覆盖本地 v2 墓碑的问题，现保留删除并报告冲突；新增 `test/sync/sync_fault_injection_test.dart` 6 项（重复事件/ops 请求、时钟偏差、legacy v1 墓碑、重启持久离线队列、分块中途退出恢复）。
- 跨端契约：`shared_contracts/fixtures/compat/vectors.json` 扩至 11 个规范向量（新增 store-v1、sync legacy-v1、Wear 离线队列）与 4 个日期语义；Python 15 checks、JS/ArkTS 16 checks、Dart contracts 12 项、共享契约 9 valid/8 invalid 全部通过；Kotlin 未执行，兼容实验室如实标 `not-run`。
- 备份不变量：`full_backup_test.dart` 新增“导出→清理→导入→再导出→再次导入”不变量测试（累计 24 项通过），核对 manifest 角色/资源摘要/references 归一与事件 JSON 归一、第二代归档可恢复。
- 四档性能与内存基线：`run_memory_curve.py` 增加 25,000 档并运行 1k/10k/25k/50k（`docs/benchmarks/round13/memory_curve.*`）；新增 `.cdbak` 导出/导入基准 `backup_roundtrip_benchmark_test.dart` + `run_backup_roundtrip.py`（`backup_roundtrip.*`，50k 导出约 1.6 s、导入约 12.1 s，明确列为下一轮优化项）；隔离事件/Widget 矩阵四档归档（`event_stress_benchmark.*`、`widget_stress_benchmark.*`），`check_regression.dart` 对比 Round10 基线 38/38 通过；全部为主机数据，非真机 PSS/帧时间。
- 测试与文档一致性：新增 `docs/TEST_REPORT.md` 作为当前测试数量/跳过/覆盖率唯一入口（575 项：574 通过 + 1 Windows-only 跳过；核心 91.24%、存储 85.18%、导入导出 85.25%、整体 86.37%）；清理 CONTRIBUTING/ARCHITECTURE/DEVELOPMENT/RELEASE_CHECKLIST 过期测试数字；RELEASE_CHECKLIST 增加架构/契约/运行证据/性能/文档一致性门禁；新增 `docs/MAINTENANCE_REPORT_2026-12-30_ROUND13.md`，更新 ROADMAP/README/PLATFORM_ACCEPTANCE。
- 未完成：五平台 L2/L3/L4 运行验收、Wear OS Gradle/模拟器、官方 HarmonyOS SDK/签名/真机、真机 PSS/Dart Heap/Native Heap、无障碍真机、50k 备份导入优化与 Kotlin 契约执行仍 blocked/待办，未用 CI 或主机测试替代真机验收。

### 稳定维护（第十二轮：设备能力唯一快照、诊断中心页面、无音频默认路径、HarmonyOS 键盘约束）

- 设备能力唯一入口：`DeviceCapabilitySnapshot` 新增 padding/viewInsets/keyboardInset/softwareKeyboardVisible/availableSize 与 `keyboardInset` 变更类型；`AdaptiveDisplayEngine.resolveFromSnapshot` 成为唯一布局解析路径，软键盘可见时强制单栏；`DeviceCapabilityHost` 改由实际宿主 `LayoutBuilder` 尺寸驱动快照，修复测试/嵌入窗口下 MediaQuery 尺寸过期导致布局误判。
- 诊断中心：新增 Debug/Profile 页面 `PerformanceDiagnosticsPage` 与设置入口（`--dart-define=COUNTDOWN_DIAGNOSTICS=true`，Release no-op）；诊断中心接入最近能力快照与布局决策、内存分项（缺失时标 `host-rss-only`）、首次媒体检查、同步请求/冲突计数、`load`/`save`/`importEvents`/`importFullBackup` 耗时；支持复制 JSON 报告。新增页面 2 项、集成 1 项、同步/键盘/宿主回归测试。
- 首次安装与媒体：新增自著 CC0 `assets/audio/library/sample_chime.wav`；内置音频目录登记示例提示音（旧内置曲库已在 Round22 彻底移除），运行时通过 `AssetManifest` 过滤真实可用文件；启动 `runStartupMediaCheck` 不阻塞且缺文件不报错；资源缺失/清单异常时降级静音并保留本地导入；新增 `assets/licenses/AUDIO-NOTICES.md`，更新 README、DEVELOPMENT、THIRD_PARTY_NOTICES。
- HarmonyOS 键盘适配：`FoldableCapabilityService` 接入 `keyboardHeightChange` / `TYPE_KEYBOARD` 计算 `keyboardInsetVp`（不再固定 0），`FoldableLayoutPlanner` 在键盘可见时降为单栏；OpenHarmony 5.0.3.135 公共 SDK 预检重新编译成功（未签名 HAP，非官方 HarmonyOS 或真机验收）。
- 路线图：重写 `ROADMAP.md` 为“架构收敛 → 跨端一致性 → 运行验证 → 长期稳定性”四阶段，列出已完成/进行中/阻塞/暂缓项与退出条件，旧版已完成条目归档、功能扩张暂缓。
- 文档与证据：新增 `docs/MAINTENANCE_REPORT_2026-12-30_ROUND12.md`，更新 `docs/PLATFORM_ACCEPTANCE.md`；本地 `dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题、全量 Flutter 测试 567 项（566 通过、1 项 Windows-only 跳过）；契约/兼容向量/设计 Token/布局静态检查 PASS，OpenHarmony 预检 BUILD SUCCESSFUL。五平台真实运行、Wear 编译/模拟器、HarmonyOS 官方 SDK/签名/真机仍 blocked，未以测试或预检替代验收。

### 稳定维护（第十一轮：跨平台工程收敛、能力仲裁、事件级同步、50k 内存曲线、兼容性实验室）

- 设备能力仲裁：新增 `DeviceCapabilitySnapshot`/`CapabilityArbiter`/`DeviceCapabilityTracker`/`DeviceCapabilityHost`，固定物理显示 > 系统窗口 > 窗口尺寸 > 应用策略优先级，支持运行时旋转/分屏/折叠/窗口拖动/外接显示器变化、冲突记录与 revision 历史；修复注入 tracker 不更新与 Scope 默认不订阅问题；新增 12 项仲裁单测 + 1 项旋转 Widget 测试。
- 跨端同步：sync v2 增加 per-event `eventRevisions` 与 `tombstones`；`CrossDeviceSyncEngine` 与 Wear `WearSyncEngine` 实现事件级冲突、删除 vs 编辑保护、旧 deletedEventIds 兼容、重复 opId 幂等、离线队列幂等 ack 与指数重试；schema/contract/verifier/fixture 与 Wear 模型同步更新；新增 8 项冲突测试。
- 50k 内存治理：新增事件生命周期统计与 `EventPager`（60 条分页、加载更多入口）；新增 1k/10k/50k 独立进程内存曲线基准（16 cycles，归档 `docs/benchmarks/round11/`），三档均无事件对象累积，主机 RSS 仍有 0.24–0.54 MB/cycle 慢漂移（非真机 PSS）。
- 设计 Token v2：增补 spacingScale/typographyScale/elevation/motionCurves/accessibility/deviceProfile 新字段；新增 `UnifiedDesignTokens`/`AccessibilityPolicy`（字体缩放钳制、减少动态、高对比关闭玻璃、触控目标）；HarmonyOS ArkTS 89 个数值 Token + 4 主题 + 动效曲线对拍通过。
- Debug 性能诊断中心：新增 `performance_diagnostics.dart`（帧耗时/RSS 环形缓冲、Widget 重建统计、操作耗时、图片/音频缓存统计、JSON 导出），`COUNTDOWN_DIAGNOSTICS` 编译开关 + `kDebugMode` 双重门禁，Release 完全 no-op；新增 5 项测试。
- 兼容性实验室：新增 8 个 canonical/SHA-256 向量与 4 个日期语义向量，Python/Dart/JS-ArkTS 兼容侧三方通过；Kotlin Wear 测试源码就绪但本机未执行；新增 `tool/compat/run_compat_lab.py` 与独立 CI 模板 `tool/ci/compat-lab-workflow.yml`。
- 运行时证据：新增 `tool/verification/runtime_evidence.py` 校验器、`assemble_manifest.py`、独立五平台运行时工作流模板与 `docs/evidence/runtime/host-vm-2026-12-30/manifest.json`（五平台全部 blocked，如实记录缺 clang++/GTK3、Android SDK、Xcode、Windows 主机）。
- Wear OS：新增最近事件快速切换条与 `WearQuickSwitch` 纯逻辑/测试源码；CI 模板扩展 round/square 模拟器矩阵与离线重启截图；本机无 JDK17/Android SDK，未编译、未运行。
- HarmonyOS：设计 Token 扩展后 OpenHarmony 公共 SDK 预检重新编译成功（unsigned HAP，deviceRun=not-run）；官方 HarmonyOS SDK/签名/安装/真机仍未验收。
- 文档：新增 `docs/MAINTENANCE_REPORT_2026-12-30_ROUND11.md`、`docs/benchmarks/round11/*`、`tool/verification/README.md`；更新 PLATFORM_ACCEPTANCE、DESIGN_TOKENS、ADAPTIVE_DISPLAY_ARCHITECTURE。

### 稳定维护（第十轮：统一设备能力、阔直板/大折叠/三折叠、Wear OS 独立工程与跨端同步）

- 统一设备能力架构：新增 `device_capability.dart`、`display_topology.dart`、`adaptive_display_engine.dart`；屏幕/折叠/手表/窗口能力与布局决策分离；外屏强制单栏；半折叠桌面姿态、低高度、可用宽度不足与面板不足逐级回退；折痕间距 `max(creaseGap, 12)`。
- WideSlabLayout：按逻辑尺寸、宽高比、可用窗口和多窗口状态识别阔直板；首页新增今日/最近事件/重要里程碑概览条（`wide-slab-overview-strip`），横屏双列网格、卡片最大宽 460、内容最大宽 760；不写死品牌/机型。
- 大折叠/三折叠：双面板列表+详情并行；三面板列表+详情+右侧时间线（`countdown-timeline-pane`）；折叠/展开保留编辑页输入与状态；≥2000 条事件离开列表返回顶部为主动取舍。
- 独立 Wear OS 工程：新增 `wear_app/`（Gradle 9.3.1 wrapper、AGP 9.1.0、Kotlin 2.4.0、Compose for Wear OS、独立首页/详情/复杂功能页、`WearLayoutPolicy` 圆方屏布局、表冠/触摸/实体键、双槽离线缓存、同步引擎、低打扰通知、30 分钟 Worker、JVM 单测源码与圆/方屏 instrument 截图测试源码）；声明 POST_NOTIFICATIONS/WAKE_LOCK 权限。**未在本机编译/安装/运行。**
- 手机-手表同步桥：Android `WearPhoneSyncBridge` + Dart `WearSyncBinding`，经 Wearable Data Layer 请求/响应增量 envelope；Dart 单测覆盖首次、同版本、新增/删除增量、未来 revision 防御。多块传输仅协议层，当前单块。
- 跨端同步契约：`shared_contracts` 增加 `wearos`、`deviceCapabilities`、`sync` v2 契约、`sync-envelope.schema.json` 与 3 合法/4 非法 fixture；Dart `CrossDeviceSyncEngine` 与 Wear `WearSyncEngine` 实现冲突/资源完整性/离线队列/分块恢复。Python 契约 8 valid/8 invalid 校验通过；Wear Kotlin 单测未运行。
- 性能与长跑：新增 `CountdownTickIndex` 缓存 tick 索引与已结算前缀；50k 独立 tick 基准 P50 0.003ms / P95 0.004ms / max 0.292ms；`scroll_tick` soak 通过（host RSS，非真机 PSS；calendar/search 诊断增长归因 host renderer）。50k 全量隔离基准：历史 round6 绝对门槛 18 项超限，主因当前共享主机较历史记录变慢；同一主机 round6 `cdccf35` 对照下冷启动 +0.1%、热态首帧 -6.4%、滚动 P95 -30.3%、计时刷新 -5.6%、编辑页 -41.0%、搜索重建 2033 vs 2056，热态 RSS 286.8 vs 274.8 MB（+4.4%，仍低于门槛 350.92 MB）。
- 视觉：`design-tokens.json` 增加设备形态与 Liquid Glass 降级阈值；`DeviceDesignTokens`、`GlassEffectPolicy` 三档（low 关闭 shader、模糊、阴影、动效），集成 `LiquidGlassScope.reducedEffects` 与 `MediaQuery.disableAnimations`；新增 7 张 Flutter golden 基准（普通竖/横低高、阔直板竖/横、双折叠、三折叠、文字缩放 1.3）。
- CI：新增 `tool/ci/device-wear-workflow.yml`（Flutter 设备/视觉/契约、Wear JVM 单测、手动 Wear 模拟器截图三个独立 job），不改原五平台 CI；与 `data-contract-workflow.yml` 同因缺 `workflow` scope 未激活、未实跑。
- 文档：新增 `docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md`、`docs/MAINTENANCE_REPORT_2026-12-29_ROUND10.md`、`wear_app/README.md`；更新 README、DESIGN_TOKENS、PLATFORM_ACCEPTANCE。
- 验证：`dart format` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；全量 Flutter 测试 520 项（519 通过、1 项 Windows-only 跳过）；覆盖率门槛通过（核心 93.01%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.18%）；共享契约 8 合法/8 非法 fixture 校验、Harmony 契约逻辑/设计 Token/工程静态检查 PASS。真机、模拟器与 Wear OS 编译未执行。

### 稳定维护（第九轮：冷启动/搜索/计时刷新修复、OpenHarmony 原生编译预检、折叠窗口与 `.cdbak`）

- 50k 性能：首页卡片“查看详情”按钮由 `LiquidGlassCapsule` 改为轻量 `IconButton`（保留 key/tooltip/图标），移除每个卡片额外 `LiquidGlassSurface`；冷启动 50k 首帧相对同机 round6 从 +24.4% 收窄到单次 +6.6% / 三次中位数 -1.1%，跨主机历史门槛 `1746.765 < 1883.179` 通过。搜索输入改用 `ValueNotifier<String>` + `ValueListenableBuilder` 只包工具栏与列表，新增外壳（导航 rail/宠物组件/详情列/新建按钮）不重建 Widget 回归测试，搜索重建 Element 2033（round6 同机 2056）。`CountdownEvent.isCompletedAt(now)` 避免计时刷新每 tick 为 50k 事件构造完整 `CountdownStatus`，`_queueCompletionRewards` 在队列与在途集合为空时不再构造 50k ID 集合。自动门槛 38 项中 36 项通过、2 项超上限（计时刷新 348.443 ms vs 上限 345.908 ms，三次中位数 330.126 与同机 round6 持平；热态首页 RSS 362.4 MB vs 上限 350.920 MB，三次重复 356.5–361.4 MB 持续高于同机 round6 346.2 MB）。
- HarmonyOS 原生编译预检：新增 `harmony_app/scripts/run_openharmony_preflight.sh`，在临时副本中以公开 OpenHarmony 5.0.3.135（API 15）公共 SDK + hvigor 5.16.2 真实编译 Stage 工程，产出未签名 `entry-default-unsigned.hap`，`preflight.txt` 标明 `signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false`；修复 `CountdownCalculator.ets` 既有重复规则 `indexOf` ArkTS 类型错误。**不是官方 HarmonyOS SDK 编译/签名/真机验收。**
- HarmonyOS 折叠窗口：新增 `domain/FoldableLayout.ets`（`FoldPosture`、`FoldPanelFormFactor`、`FoldableSnapshot`、`FoldableLayoutPlan`、`FoldableLayoutPlanner`，API 12/15 双轴枚举，按折痕数推导面板，不写死分辨率，折痕间距/rail/三栏/悬停单列策略）与 `services/FoldableCapabilityService.ets`（真实接入窗口尺寸、系统避让区、`display` 折叠状态与折痕区域回调，通过 `AppStorage` 发布快照）；`EntryAbility` 管理生命周期，`Index.ets` 用 `@StorageLink` 应用布局；`keyboardInsetVp` 暂为 0。
- HarmonyOS `.cdbak` v2：新增 `contract/ZipStoreCodec.ets`（确定性 stored ZIP 写入、中央目录只读解析、路径安全校验）与 `services/CdbackArchiveService.ets`（导出 v2 Manifest/事件/宠物/设置/引用封面音频背景/`moduleRevisions`；导入先检大小/条目/解压上限与成员白名单，再校验角色、大小、SHA-256、`moduleRevisions`、引用与事件存储，写沙盒前备份、失败回滚）；只打包被引用资源。折叠与归档服务同样仅通过 ArkTS 编译，未设备运行。
- ArkUI 设计 Token：新增 `shared_contracts/contracts/design-tokens.json`、`harmony_app/entry/src/main/ets/theme/DesignTokens.ets`、`harmony_app/scripts/verify_design_tokens.mjs` 与 `test/contracts/design_tokens_contract_test.dart`；35 个数值 Token + 4 套主题 + 标题字重/品牌高光对拍通过。
- CI 模板：`tool/ci/data-contract-workflow.yml` 更名 `Data Contract and HarmonyOS Native CI`，`contracts` 增加设计 Token 对拍，新增手动 `harmony-openharmony-preflight`（下载/校验公开工具链并上传 HAP）与 `if: false` 的 `harmony-official-device` 占位；因凭据缺 `workflow` scope 仍位于 `tool/ci/` 未激活，模板未在 Actions 实跑。
- 验证：`dart format` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；全量 Flutter 测试 477 项（476 通过、1 项 Windows-only 跳过）；覆盖率门槛通过（核心 92.77%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.20%）；shared_contracts、Harmony 契约逻辑、设计 Token、工程静态检查全部 PASS；50k 门槛 36/38 通过；OpenHarmony 预检 BUILD SUCCESSFUL。Windows/Android/Linux/macOS/iOS/HarmonyOS 真机与官方 SDK 验收均未执行。新增报告 `docs/MAINTENANCE_REPORT_2026-12-29_ROUND9.md`，并更新设计 Token、HarmonyOS README/FEASIBILITY、shared_contracts README、README 与验收表。

### 稳定维护（第八轮：性能回归修复、宽高联合布局、折叠能力层与跨端契约 / HarmonyOS 可行性）

- 首页重建隔离与缓存：`CountdownHomeScreen` 外层 `build` 不再 `AnimatedBuilder(controller)`；标题事件数、主内容、常驻详情分别订阅；移除 `_eventCount`，`_selectedEventId`/`_heroLensIndex` 改用 `ValueNotifier` 局部更新；`_filteredEvents`、`_sortEvents`、`_filterCounts` 按事件 identity 与筛选/搜索/排序条件缓存；常驻详情空态复用 `_filterCounts` 并保持“主列 + 详情”父结构稳定。新增 `controller time refresh leaves navigation, pet dock and create action intact` 回归测试（分钟 tick 触发 `refreshTime()` 时导航栏、宠物小组件、新建按钮不重建）。
- 50k 列表切回性能修复：新增 `_RestoringScrollController` 在 resize remount 时恢复滚动 offset；首页列表 key 改为 `ValueKey('countdown-event-scroll')`，不再由 PageStorage 恢复深偏移；事件数 `>= 2000` 的大列表离开列表去日历后，下次挂载回顶部，避免可变高度 `RenderSliverList` 从索引 0 逐张构建到目标偏移。最终 50k 隔离基准 `backToListMs=213.565ms`（round6 历史基线 191.523ms，允许上限 278.980ms，通过）；其余门槛结果与同机 round6 对照见第八轮报告。
- 宽高联合断点与键盘约束：`responsive_layout.dart` 增加 `viewInsets`、`foldPanelLimit`、`availableHeight`、`availableContentHeight`、`keyboardVisible`、`isHeightConstrained`、`usesEditorSidePanel`；多栏首页 560/460、分栏日历 480/360、事件网格 620/480、编辑器侧栏 492/420、展开导航 520 可用高、头部 72、底栏 80、键盘阈值 80（窗口高/可用内容高）。`844×390`、`667×375` 低高度横屏手机保留 `NavigationRail` 但仅单内容列、无常驻详情、日历单滚动容器、编辑器独立页；平板键盘弹出 `viewInsets.bottom=900` 时撤回常驻详情并改用独立编辑页。新增键盘 Insets Widget 测试。
- 三折叠布局能力层：新增 `lib/app/foldable_capability.dart`（`FoldPosture`、`FoldPanelFormFactor`、`FoldFeatureGeometry`、`FoldPanelRegion`、`FoldableSnapshot`、`resolveFoldableSnapshot`、`FoldableCapability`、`FoldableWindowObserver`、`FoldableCapabilityScope/Host`、`FoldableLayoutPlan`）；由 `DisplayFeature` 几何切分面板，不写死设备型号/分辨率；`App` 注入 Host，普通设备自动退化，半折叠横向铰链返回单列。新增 6 项单测与 3 个折叠 Widget 场景。
- 跨平台数据契约：新增 `shared_contracts/`（`platform-contract.json`、3 份 JSON Schema、5 个合法 / 4 个非法参考向量、`verify_contracts.py`、README）；Flutter 新增 `test/contracts/shared_data_contract_test.dart` 6 项对照常量、v2 摘要、v1 升级、坏摘要/坏 repeatRule 拒绝、时区与备份 Manifest。未修改事件 `schemaVersion=2`、`.cdbak` 或宠物字段。
- HarmonyOS 独立原生可行性工程：新增 `harmony_app/` Stage 模型工程（bundle `com.aetherimofic.countdowndays`，API 12/HarmonyOS，设备 phone/tablet/2in1），含 ArkTS 契约/规范 JSON/SHA-256、事件日期/重复计算、JSON 交换、沙箱存储、AVPlayer、提醒服务与最小 ArkUI 首页；新增 `verify_contract_logic.mjs`、`verify_project_layout.py` 与 README/FEASIBILITY。**无 HarmonyOS SDK/真机，未编译未运行**；`.cdbak` 完整备份、折叠窗口、音频焦点与通知真机行为未实现/未验证；不阻塞 Flutter 五平台发布。
- 独立 CI 模板与设计文档：新增独立 CI 工作流模板 `tool/ci/data-contract-workflow.yml`（待 `workflow` scope 激活到 `.github/workflows/data-contract.yml`）运行共享契约、Harmony 契约向量与 Stage 静态检查；新增 `docs/DESIGN_TOKENS.md`、`docs/MAINTENANCE_REPORT_2026-12-29_ROUND8.md`；更新 `docs/RESPONSIVE_UI_ARCHITECTURE.md`、`docs/ARCHITECTURE.md`、`docs/PLATFORM_ACCEPTANCE.md` 与 `README.md`。
- 验证：`dart format` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；全量 Flutter 测试 472 项（471 通过、1 项 Windows-only 在 Linux 跳过）；覆盖率门槛通过（核心 92.53%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.18%；`responsive_layout.dart` 93.30%、`foldable_capability.dart` 80.72%）；三份契约离线校验全部 PASS；50k 隔离基准与历史基线门槛 20 项超阈，同机 round6 对照见报告；Windows/Android/Linux/macOS/iOS/HarmonyOS 真机/模拟器验收均未执行。

### 稳定维护（第七轮：手机 / 平板双形态响应式 UI 改造）

- 统一响应式布局服务：新增 `lib/app/responsive_layout.dart`，提供 `AppBreakpoints`、`ResponsiveLayout`、`AdaptiveDestination`、`AdaptiveScaffold`；断点按实际窗口可用宽度统一为 `<600dp` 手机单栏、`600–839dp` 紧凑平板双栏、`840–1199dp` 平板多栏、`>=1200dp` 桌面布局，附加 `>=1360dp` 列表双列网格与 `>=1400dp` 展开导航文字；不读取设备型号或 `Platform` 判断设备形态。页面不再各自编写宽度判断。
- 手机端（`<600dp`）优先操作效率：底部 `NavigationBar` 保留首页/日历/宠物/设置四个入口；标题区只保留标题与数据概览，避免横向图标堆叠；事件卡片单列，新增显式“查看详情”按钮，打开可拖动 `DraggableScrollableSheet` 详情面板（40%–92% 可拖）；日历上下堆叠；宠物“团子”改为标题下方独立小组件，打开宠物面板时自动隐藏；新建/编辑保持 `MaterialPageRoute` 独立页面。
- 平板/桌面端（`>=600dp`）优先信息密度：使用左侧 `NavigationRail` 并取消底部导航；`>=840dp` 首页为“导航 + 事件列表 + 常驻详情”三栏，详情列顶部展示宠物小组件；`>=600dp` 日历为“完整月视图 + 事件列表”左右分栏；编辑复用同一 `CountdownEditorScreen` 并以 420–560dp 侧边面板从右侧滑入；`>=1360dp` 首页使用懒加载 `GridView` 双列（`mainAxisExtent=336`），50k 事件仍只构建视口附近卡片。
- 单一业务与状态保留：只重构 Presentation 层，`CountdownHomeScreen` 保持唯一首页 State，复用既有控制器、仓库、详情卡片、宠物组件与编辑器；Application/Data 层、事件 `schemaVersion=2`、`.cdbak` 格式、宠物字段和依赖均未修改。首页列表与日历列表拆分独立 `ScrollController` 并接入 `PageStorageKey`，切换首页/日历或动态缩放时保留各自滚动位置、选中日期与过滤状态；删除当前详情事件会清空选中项；保留 `_isOpeningEditor` 锁与编辑器保存锁防重复提交。
- 自动化尺寸矩阵：新增 `test/app/responsive_layout_test.dart`（5 项：精确宽度边界、导航/栏数/详情列/网格阈值、不按平台判断、编辑面板 clamp）与 `test/features/countdowns/presentation/countdown_responsive_matrix_test.dart`（9 项 Widget：390×844 手机竖屏、320×640/430×932 大小屏、844×390 与 667×375 手机横屏、800×1280 紧凑平板竖屏、1024×1366 平板多栏与编辑双击保存、1180×820 平板横屏、1440×900 桌面双列网格、手机 1.8/平板 1.5/桌面长内容大字体、390↔1024 动态缩放与滚动/选日状态保留）。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；`flutter test --no-pub --coverage` 450 项（449 通过、1 项仅 Windows 本地用例在 Linux 跳过）；覆盖率门槛通过（核心 92.32%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.25%；`responsive_layout.dart` 90.48%）。
- 基准与开放项：`tool/benchmarks/run_isolated_benchmarks.dart` 为 isolated 测试加 `--timeout 5m`，`widget_scale_benchmark_test.dart` 适配新导航语义；50k 压力档在当前共享慢主机完成采样，同机 round6 控制组显示数据层未退化，但对已提交 round6 基线运行 `check_regression.dart` 仍有 23 项超阈，未宣称性能门槛通过，也未生成/提交 round7 baseline；Windows/Android/Linux 真机视觉、触控与性能验收仍未执行。
- 文档：新增 `docs/RESPONSIVE_UI_ARCHITECTURE.md`、`docs/MAINTENANCE_REPORT_2026-12-29_ROUND7.md`；更新 `README.md`、`docs/ARCHITECTURE.md`。

### 稳定维护（第六轮：备份—迁移—诊断—修复生命周期闭环）

- 完整备份 v2：`.cdbak` 格式升级到 `formatVersion=2`，纳入事件、宠物存档、用户设置 + Liquid Glass 配置、背景图片、全部受管封面、全部受管音频（含未被事件引用的独立音频）及资源引用关系；`manifest.json` 独立记录应用版本、格式版本、时间、事件/资源计数、每文件 `path/role/required/byteSize/sha256`、引用关系、`moduleRevisions` 与 `snapshotAttempt`，导入时独立校验清单、字节大小、SHA-256、必需项、重复路径与引用目标；旧 `formatVersion=1` 备份继续可读可恢复，再导出升级为 v2。合并导入只新增事件与新引用资源并保留当前宠物/设置/背景；替换模式整体恢复全部模块并清理旧资源。
- 一致性快照与失败恢复：导出记录各模块摘要，读取后复核来源文件状态与内容，期间发生变化则重试（最多 5 次），持续变化拒绝生成混合备份；恢复继续采用完整暂存、提交与回滚边界，宠物控制器提供 exclusive restore 门防止后台奖励覆盖恢复后的存档；v2 恢复异常退出可识别日志并回滚全部模块/资源。
- 统一健康诊断与两阶段安全修复：`DataHealthIssue` 扩展 `diagnosticId/category/description/affectedFile/detectedAt/recoverable/recoverySource/suggestedAction` 与 `DataHealthCategory`，诊断文本/JSON 导出脱敏（不输出事件标题、备注、媒体文件名）；新增 `DataHealthRepairService`，先生成只读修复计划（展示来源、预计恢复文件、保留 `.corrupt`、可能丢失内容与失败处理），用户确认后执行，带进程内互斥 + `health-repair.lock` 文件锁、计划数据指纹防旧计划、损坏文件归档、复验后成功判定、失败回滚、外部覆盖保护、`health-repair-journal.json` 中断识别与 `health-repair-history.json` 修复历史（仅记录任务/文件摘要，不含隐私）。健康报告对话框改为预览→确认→执行→复验两阶段 UI，修复后重新加载数据并递增数据 epoch。
- 跨模块一致性与事件 ID：首页跟踪在途奖励 ID，事件在奖励计算/提交期间删除时批次仍只提交一次且账本 `completedCountdownIds` 保留发放记录，失败按规则释放重试；删除事件改为共享封面/音频引用安全删除，仅移除最后一个引用；事件 ID 加 `Random.secure()` nonce 防止删除重建/固定时钟重启复用，导入冲突跳过或替换保留原 ID，完整备份恢复保留原 ID。
- 性能基线、日历与资源：50k 事件隔离基准支持 `COUNTDOWN_BENCH_SAMPLES` 并记录 P50/P95/峰值 RSS、滚动帧 P50/P95、切月 P50/P95；新增 `tool/benchmarks/check_regression.dart` 与 `round5_baseline.json`/`round6_baseline.json`，最终 50k 回归门槛通过；优化日历月度映射按重复规则只检查候选日期，50k 连续切月 3480.2→950.7 ms、切换日历 1069.8→420.9 ms；新增 `tool/soak/soak_stability_test.dart` 加速 30/60 分钟 soak，监听器/播放器/页面/定时器回调稳定；音频资源外删/移动/同路径换内容/多事件共享路径回归补齐。
- 兼容矩阵与异常注入：新增 `test/features/countdowns/data/data_compatibility_matrix_test.dart`（schema v2/v1、旧 v1 备份、损坏数据、未知未来版本）；补充健康修复 11 项、修复 UI 3 项、ID 生命周期 4 项、音频资源 4 项、跨模块奖励 2 项、兼容矩阵 5 项、完整备份 v2 5 项等；全量测试 436 项（435 通过、1 项仅 Windows 本地用例跳过）。
- 验证：`dart format` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；覆盖率门槛通过（核心 92.32%、存储 85.15%、导入导出 85.42%、全部 lib 85.98%）；50k 隔离基准门槛通过；30/60 分钟为 fake-clock 加速模拟（真实墙钟与真机验收未执行，Windows/Android/Linux 桌面验收状态保持未验证）。未修改事件存储 `schemaVersion=2`、核心事件/宠物字段或依赖；iOS/macOS 继续暂缓。
- 文档：新增 `docs/MAINTENANCE_REPORT_2026-12-29_ROUND6.md`、`docs/DATA_LIFECYCLE_MATRIX.md`，并在 `docs/PLATFORM_ACCEPTANCE.md` 追加第六轮 Windows/Android/Linux 真实运行验收清单。

### 稳定维护（第五轮：批量业务处理、恢复边界与长期稳定性）

- 宠物完成奖励批量事务：新增 `PetController.rewardForCountdownCompletions`，批量事件奖励按首次出现顺序去重后只执行一次 `_mutate` 与 `repository.save`；每条新完成事件仍奖励 50 积分、金币上限 999999，重复 ID 或已记录 ID 不重复发奖；保存失败时内存与磁盘均不产生部分提交，可按同一批 ID 安全重试。单事件 `rewardForCountdownCompletion` 复用该批量实现。移除 `PetCompanion.completedCountdownIds` 读取时最多 500 条的截断（保留 `schemaVersion` 与字段名，读取旧文件时去空、去重并保持原顺序），避免超过 500 条完成后旧事件被再次发奖。
- 首页奖励合并结算：`CountdownHomeScreen` 对同一轮所有新完成事件只发起一次批量奖励保存，并只显示一条合并提示（单条保留事件标题，多条显示“已发放 N 条倒数日完成奖励，共获得 M 积分。”）；在途队列按 ID 去重、跳过已入队项，保存失败只释放队列而不产生部分奖励，由后续刷新重试。批量保存期间事件被删除时仍按已捕获事件 ID 发奖并保留完成记录，沿用原有“完成即享有奖励”规则。
- 损坏归档与恢复边界：`preserveDamagedRegularFile` 在 `.corrupt` 被占用时使用 `.corrupt.1`、`.corrupt.2` 等递增编号，不覆盖既有归档；复制先写入唯一 `.partial` 临时名再原子重命名，失败清理临时文件；源路径为缺失普通文件时返回成功，为目录或符号链接时拒绝归档。事件仓库补充主文件/备份重复损坏、主备同时损坏保留两份原始文件、轮转失败保留健康主备、恢复失败保留有效备份等回归测试。
- 校验缓存改为内容摘要复核：事件仓库缓存由文件签名升级为“文件签名（修改时间、变更时间、大小）+ 已验证内容 SHA-256”。仅当元数据签名未变且当前主文件字节的 SHA-256 仍等于缓存摘要时复用缓存，否则回退完整 schema/摘要解码；外部同大小改写并恢复原 mtime、冷数据、另一仓库实例修改都会触发完整校验与损坏归档。热路径每次保存轮转需读取并哈希主文件，10,000 条事件保存中位数约 225–249 ms（第四轮仅签名缓存约 175 ms），仍远低于此前 45 秒奖励积压，并明确以数据安全优先。
- 规模基准隔离与压力档：新增 `tool/benchmarks/run_isolated_benchmarks.dart`，按档位分别启动独立 `flutter test` 进程测量数据层与 Widget 冷/热态，避免冷启动混表与 RSS 跨档累积；Widget 基准新增快速滚动、连续切月、切换排序、搜索重建次数、计时刷新、编辑页开合指标；支持 `COUNTDOWN_INCLUDE_STRESS=1` 追加 20,000/50,000 条事件压力档（主机侧产物写入 `build/benchmarks/`，不入库）。
- 音频高频切换与长期资源回归：补充 50 首快速切歌、旧曲慢加载失败后新曲连续切换测试；首页反复进入退出测试扩展到 50 次并继续验证定时器、动画回调和监听释放。
- 健康检查诊断：只读健康检查识别 `.corrupt`/`.corrupt.N`/`.bak.corrupt*` 历史归档并报告 warning，不把有效主文件/备份判为不可用；`DataHealthIssue` 增加位置、状态、是否有可用备份/临时文件、影响与恢复路径字段；报告对话框提供“复制诊断”，生成不含事件标题、备注、媒体文件名的纯文本诊断；诊断 JSON 同样只包含结构化计数与异常信息。检查器仍不自动移动、删除或修复任何文件。
- 回归测试：新增 22 项（宠物控制器批量事务 6、首页批量奖励 Widget 2、原子清理 3、事件仓库恢复/篡改 7、健康检查 2、音频切换 2），全量 397 项（396 通过、1 项仅 Windows 用例在 Linux 跳过）。`dart format` 0 改动，`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题，覆盖率门槛通过（核心 92.41%、存储 85.57%、导入导出 85.37%、整体 86.03%）；隔离基准完成 100/1000/2000/5000/10000 五档及 20000/50000 压力档（主机侧，不代表真机）。
- 未修改 `schemaVersion`、核心事件/宠物数据字段、依赖或既有功能入口；iOS/macOS 签名、公证与安装配置继续暂缓，Windows/Android/Linux 真机与模拟器验收仍未执行。
- 维护报告：新增 `docs/MAINTENANCE_REPORT_2026-12-28_ROUND5.md`。

### 稳定维护（第四轮：深层稳定性、并发与规模基准）

- 损坏数据保留：事件与宠物仓库在替换/删除损坏主文件前归档为 `.corrupt`，损坏备份轮转前归档为 `.bak.corrupt`；无法归档时保守停止写入，不删除未归档数据。写入失败后的 `.bak → 主文件` 复制恢复会先校验备份摘要、复制后逐字节比对并重新解码验证。主文件/备份校验使用文件签名缓存，签名不变时避免每次保存重复解码，冷实例或外部修改仍会完整校验。
- 数据健康诊断：新增 `DataHealthStatus`（正常/警告/错误）；`.tmp` 为符号链接或目录时不再误报“有效待恢复”，改为 `temporary_unexpected_entry` 警告且不跟随、不删除；读取临时路径状态失败报 `temporary_unreadable`。报告对话框新增状态与错误/警告计数行以及“修复前预览”说明，仍保持只读、不自动修复。
- 音频生命周期：修复播放器工厂抛错会让 `_operationInFlight` 永久为真、会话无法再播放的问题；桌面 MediaKit 与 Android 播放后端增加销毁标记与幂等销毁，销毁后拒绝播放并安全忽略停止，补充工厂失败重试、连续暂停/恢复、销毁后播放回归。
- 长期资源与并发：新增首页反复进入退出、`MusicWaveform` 暂停/卸载与 `TickerMode` 关闭的资源释放 Widget 测试；补充页面销毁时在途保存仍落盘且不产生迟到通知的控制器回归。审计确认事件、宠物、背景与设置各自文件由仓库/存储层单队列写入，不存在同一文件的多队列并发写路径。
- 规模基准：数据层基准扩展到 100/1000/2000/5000/10000 条事件并记录主机进程 RSS；新增 `tool/benchmarks/widget_scale_benchmark_test.dart`，测量五档事件下首页首帧、列表拖动、日历切换与列表切回的主机软件渲染器耗时。基准不等同于真机 GPU 帧时间、滚动流畅度或移动端内存；Widget 基准使用全未来事件以隔离宠物完成奖励积压。
- 回归测试：新增 13 项（事件仓库 4、宠物仓库 1、健康检查单元 2、音频 3、控制器并发 1、长期资源 Widget 3，另扩展 Android 后端既有失败注入用例），全量 375 项（374 通过、1 项仅 Windows 用例在 Linux 跳过）。`dart format` 0 改动，`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题，覆盖率门槛通过（核心 92.10%、存储 84.69%、导入导出 84.80%、整体 85.88%）。
- 已知观察：预研中约 73% 事件已过期（1000 条）会在首页启动触发大量宠物完成奖励串行写盘与通知，45 秒内未完成；本轮未改奖励语义，列为下一轮性能优先项。未修改 `schemaVersion`、核心数据模型、依赖或既有功能。
- 维护报告：新增 `docs/MAINTENANCE_REPORT_2026-12-28_ROUND4.md`。

### 稳定维护（第三轮：异常注入与异步生命周期）

- 原子写入边界：事件/宠物仓库写入前安全移除已有临时普通文件或符号链接，避免写穿外部目标；崩溃恢复仅接受 `followLinks: false` 确认的普通 `.tmp` 文件。`deleteTemporaryArtifactQuietly` 忽略任意清理异常、只移除普通文件或链接本身，不递归删除目录，保证原始写入错误优先。
- 失败恢复：`ManagedFileStore._save` 与 `JsonFileGlassSettingsStore` 在恢复备份失败时保留原始写入错误与栈，并始终尝试清理临时路径；受管媒体提交后的备份/旧扩展名清理失败不再把成功保存报告为失败。
- 背景存储与操作队列：`FileAppBackgroundStore._save` 写临时文件前不再提前删除旧 `.bak`，替换失败时保留正式图片与备份；显式删除当前背景时清理 `.bak` 与 `.tmp`。背景重置/预设持久化失败时 App 与设置面板不再提前改写界面；回调返回成功状态，只有持久化成功后才更新，失败后队列仍可继续处理后续操作，取消与页面退出安全。
- 音频会话生命周期：播放启动期间若用户选择新曲目，仅保留最新一条待播请求并失效旧请求；旧曲目慢打开完成后只会被停止，最新曲目随后启动。`stop()`/`dispose()` 清空待播并完成其 Future，销毁后忽略迟到流事件，支持重复销毁；旧曲目打开失败不阻断新曲目，播放失败后可恢复，连续切换状态一致。
- UI 并发：首页 `_create`/`_edit` 的编辑器打开锁仅覆盖路由期间，慢保存不再吞掉下一次打开编辑器；删除后立即编辑其他事件两次写入均保留。背景重置/预设失败保持界面与磁盘一致。
- 宠物数据保护：损坏主文件在加载恢复后仍保留原始损坏字节；初始化失败后可重新加载有效存档；重叠照料按队列顺序落盘不丢更新；页面销毁时已在途的保存仍提交。
- 事件排序：补充跨午夜精确刷新、修改日期/删除失效缓存、重复事件滚动与规则修改后的派生状态回归测试。
- 回归测试：新增 27 项（含异常注入、并发时序与恢复场景），全量 362 项（361 通过、1 项仅 Windows 用例在 Linux 跳过）；`dart format` 0 改动，`flutter analyze --fatal-infos --fatal-warnings` 无问题，覆盖率门槛通过（核心 92.10%、存储 84.95%、导入导出 85.02%、整体 85.97%）；主机侧 2000/5000/10000 条事件数据基准复跑，不代表真机 UI。未修改 `schemaVersion`、核心数据模型、依赖或既有功能。
- 维护报告：新增 `docs/MAINTENANCE_REPORT_2026-12-28_ROUND3.md`。

### 稳定维护（底层稳定性修复与回归测试）

- 原子写入失败清理：新增 `lib/platform/atomic_file_cleanup.dart`，按不跟随符号链接的方式清理普通文件或链接本身，不掩盖原始写错误；`JsonFileCountdownRepository` 的主写入与备份快照、`JsonFilePetRepository`、`ManagedFileStore`、`FileAppBackgroundStore`、`JsonFileGlassSettingsStore`、完整备份日志与导出临时文件清理统一接入。修复首次 `.tmp` 写入位于 `try` 之外导致写失败残留临时文件的问题。
- 背景存储：临时写入与长度校验移入 `try`；切换背景文件扩展名时同时清理旧扩展名的 `.bak`，避免遗留永久备份文件。
- 宠物控制器：`PetController._mutate` 在尚未初始化时先执行 `initialize()` 并检查加载错误，避免用初始宠物覆盖已保存存档。
- 事件排序缓存：定时事件恰好到达目标时刻时，将不晚于当前时间的缓存边界设为 `当前时间 + 1 微秒`，保证下一微秒可转为“已过去”，不再永久缓存“就是现在”。
- 音频会话：`GlobalCountdownAudioSession` 增加销毁标记与代际保护，销毁后忽略流回调、进度发布和播放/停止/切换操作，并捕获销毁阶段播放器 `stop()/dispose()` 的异步错误；修复播放启动挂起期间销毁引发的已销毁 `ChangeNotifier` 通知问题。
- UI 稳定性：首页防重复打开编辑器、重复进入删除确认/重复弹窗按钮、重复复制/置顶、重复打开宠物面板与重复切换开机自启动；编辑页日期/时间/声音选择器与添加里程碑互斥、封面/声音选择防重入并在异步后复查 `mounted`、保存防重复返回、里程碑对话框防重复选日期和提交；设置/背景预设与自选照片操作通过队列串行执行。
- 回归测试：新增 12 项，覆盖事件/宠物/受管媒体基于 `/dev/full` 的失败清理、背景旧扩展名备份清理、宠物未初始化写入保护、精确到期排序缓存、音频会话销毁竞态，以及首页/编辑页/设置/背景 6 项 UI 稳定性测试。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 通过（0 改动）；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；`flutter test --no-pub --coverage` 335 项（334 通过、1 项仅 Windows 用例在 Linux 跳过）；覆盖率门槛全部通过（核心 92.10%、存储 84.95%、导入导出 85.00%、全部 `lib/` 85.87%）；主机侧 2000/5000/10000 条事件基准已复跑，不代表真机 UI。未修改 `schemaVersion`、核心数据模型、依赖或既有功能；Windows/Android 原生构建与真机验收仍待 CI/真机确认。
- 维护报告：新增 `docs/MAINTENANCE_REPORT_2026-12-28_ROUND2.md`。

### 稳定维护（早期内置曲库首次精简，后续已在 Round22 全部移除）

- 历史上曾把早期内置曲目目录从完整曲库缩减为单个可选条目；Round22 已把该可选条目及所有旧曲库残留彻底移除，当前仅保留自著 CC0 示例提示音 `sample_chime.wav`，自定义本地音频导入（MP3/WAV/M4A/AAC/OGG，最大 50 MB）保持不变。
- 当轮同步移除编辑器音源说明与搜索提示中的旧曲库数量硬编码，分别改为“选择内置音频”和“搜索内置音乐”，并更新选择器计数、目录断言、文档与工具口径；这些描述已在 Round22 再次统一为仅示例提示音。
- 该阶段未修改 `schemaVersion`、核心事件模型或其他数据格式。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；`flutter test --no-pub` 323 项（322 通过、1 项仅 Windows 用例在 Linux 跳过）；覆盖率门槛通过（核心 92.07%、存储 84.44%、导入导出 84.86%、全部 `lib/` 85.62%）。

### 稳定维护（数据健康检查、并发与恢复回归、五平台验收表与数据规模基准）

- 只读数据健康检查：新增 `DataHealthCheckService`（`lib/features/countdowns/data/data_health_check.dart`），检查主事件文件、`.bak`/`.tmp`、`backups/*.json`（不超过 20 MB 时逐份用 `CountdownStoreCodec.decode` 校验；超过 20 MB 报告未校验提示）、`backups/full-import-journal.json`、暂存目录、事件引用的封面/音频文件存在且非空，以及受管 `covers/` 与 `sounds/` 目录中的孤儿资源；目录提供方异常时返回 `health_check_unavailable` 报告。只报告、不修复/移动/删除任何文件；主数据读取失败时跳过资源引用扫描，避免把仍被引用资源误报为孤儿。
- 界面入口：真实运行模式在首页首帧后异步执行一次健康检查，发现异常时用 SnackBar 提示数量并提供“查看”，不阻塞首页；设置“数据迁移与备份”新增“检查数据健康”按钮，可手动重试并显示失败提示；报告对话框按“错误 / 提示”列出统计、详情与处理建议，并注明检查为只读。未改变任何既有恢复或清理路径。
- 并发与恢复回归：新增仓库并发/恢复测试（并发保存串行化与最终内容、保存与读取穿插、失败写入不破坏可恢复状态、启动恢复后再保存）与控制器并发新增测试；覆盖测试不替代真机或压力测试。
- 数据规模基准：新增 `tool/benchmarks/event_scale_benchmark_test.dart`，对 2000/5000/10000 条事件测量编码、解码、仓库保存/加载、控制器初始化、冷/热排序与状态派生耗时，输出 `build/benchmarks/event_scale_benchmark.md` 与 `.json`；仅为主机侧数据层微基准，不代表真机帧率、滚动流畅度或动画开销。参考中位数（2026-12-28 最新一次运行）：10000 条事件编码 159.34 ms、解码 199.80 ms、仓库保存 199.77 ms、仓库加载 204.13 ms、控制器初始化 224.70 ms。
- 维护报告：新增 `docs/MAINTENANCE_REPORT_2026-12-28.md`，记录本轮检查范围、基线、改动、测试、基准、五平台状态与遗留项；README 增加入口。
- 五平台验收表：新增 `docs/PLATFORM_ACCEPTANCE.md`，定义 L0–L4 验证等级，列出 Windows/Android/iOS/macOS/Linux 的验收项、操作步骤、证据要求、发布前报告模板与门禁；当前仅 L0 自动化与 CI 构建（L1）通过，模拟器/真机运行（L2/L3）与正式签名/发布（L4）均明确标记为“未验证”。
- 验证：`dart format --output=none --set-exit-if-changed lib test tool` 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；`flutter test --no-pub` 323 项（322 通过、1 项仅 Windows 用例在 Linux 跳过）；覆盖率门槛全部通过（核心 92.07%、存储 84.44%、导入导出 84.86%、全部 `lib/` 85.63%）。未修改 `schemaVersion`、核心事件模型、`.cdbak` 格式与依赖；未进行模拟器或真机验证。
### 稳定维护（Android 预览音频焦点与文档同步）

- Android 预览音频焦点：`AndroidPreviewAudioController` 在播放前申请 `AUDIOFOCUS_GAIN_TRANSIENT` 焦点，焦点被拒绝时返回 `audio_focus_denied`；收到 `AUDIOFOCUS_LOSS` / `AUDIOFOCUS_LOSS_TRANSIENT` 时停止播放并通知 Dart 侧复位播放状态，`AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK` 时降低音量，重新获得 `AUDIOFOCUS_GAIN` 时恢复原音量；停止、出错、完成、销毁时释放音频焦点。不改变 Dart 播放错误分类与既有本地音频数据。
- 文档同步：修正 README、PRIVACY、TROUBLESHOOTING、PLATFORM_COMPATIBILITY 中 macOS 沙盒权限仍写为 `files.user-selected.read-only` 的过时描述，统一为与 `macos/Runner/*.entitlements` 和 CHANGELOG 一致的 `files.user-selected.read-write`。
- 验证边界：本次未新增 Dart 行为测试（改动仅 Android 原生 Kotlin）；本地运行格式、静态分析与全量测试，Android APK 由 GitHub Actions CI 构建验证。音频焦点切换与打断行为尚未在 Android 真机/模拟器上手工验证，不标记为真机已验证。

### 全项目审计整改（第二批：`.cdbak` 解析安全、设置/背景原子持久化与热路径缓存）

> 历史阶段记录：以下“301 项测试”和“提交未推送”只代表该阶段结束时的状态；其中 `ad7f963`（`.cdbak` 流式解压与提交边界）、`a7bc459`（设置/背景原子持久化）、`aead2e3`（排序与媒体检查缓存）已确认是 `origin/main` 的祖先提交并由后续轮次测试与 CI 覆盖。当前基线与 CI 见本文件顶部 Round18/Round17 记录和 `docs/TEST_REPORT.md`。

- `.cdbak` 解析安全：不再调用会一次性整包解压的 `ZipDecoder`，改为读取 `ZipDirectory` 后逐条流式解压到有界输出流，在缓冲区写入前执行单文件上限（事件 JSON 20 MB、封面 10 MB、音频 50 MB），随后校验声明大小一致与 CRC32；拒绝加密条目、不支持的压缩方式、符号链接、重复条目与路径穿越。新增 CRC 不匹配与虚假声明大小的 ZIP 炸弹测试。
- 导入事务提交边界：`repository.save(finalEvents)` 回读验证通过后设置提交点；此后的旧资源清理、暂存目录/事务日志清理异常只记入 `cleanupWarnings` 或保留事务日志供下次启动核对，不再触发外层 JSON 回滚，避免已提交事件数据被旧快照覆盖。提交前失败仍沿用原有回滚、保留旧资源与暂存清理逻辑。
- 玻璃设置持久化：`JsonFileGlassSettingsStore` 改为写 `.tmp` 并回读校验后替换，成功保存前保留上一份有效 `.bak`；主文件损坏时回退 `.bak`，损坏主文件另存 `.corrupt` 且不覆盖有效备份；写入失败保留原有主文件。文件名和 schema 不变。
- 全局背景持久化：`maximumBackgroundBytes` 统一 10 MB 上限（文件与内存存储），保存前写 `.tmp` 并校验长度，旧文件复制为 `.bak` 后替换，失败恢复旧文件并清理临时文件；成功切换扩展名后删除旧扩展名残留文件。
- 纯 JSON 导入提示：预览对引用本机封面/音频路径的事件给出警告——路径原样保留、媒体不随 JSON 打包、跨设备可能失效，并建议使用 `.cdbak`；不改变旧版 JSON 导入导出行为。
- 性能热路径：`CountdownController.events` 将状态计算与排序改为修饰-排序并按时钟状态边界缓存不可变结果，跨过目标时间、数据变更或时钟回拨（系统时间调整）时失效；封面状态检查按受管路径缓存，避免列表重建重复执行同步 stat/header I/O。本地 2000 事件微基准：冷缓存 14 ms、热缓存 5 µs。
- 日期测试补充：百年闰年（2000 闰年 / 2100 平年）、31 日月度全天事件跨年钳制、系统时钟向前/向后改变后的状态重算。
- 文档同步：README、ARCHITECTURE、DEVELOPMENT、ROADMAP 更新测试基线、ZIP 解析/事务提交边界、设置/背景恢复策略、缓存行为与性能数据。
- 测试：新增 13 项（`.cdbak` CRC 与 ZIP 炸弹 2；玻璃设置恢复与写失败 1；背景存储 3；纯 JSON 媒体路径警告 1；排序缓存与 2000 事件性能 2；日期边界 3；封面状态缓存 1）。本地 `flutter test --no-pub` 301 项通过、1 项仅 Windows 用例在 Linux 跳过；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；`dart format` 0 改动。截至该阶段结束时，3 个代码提交尚仅保存在本地、未推送 GitHub，远端 CI 当时最新成功记录为 `18e82aa` 的 run `52189103297`（这些提交随后已推送并被后续轮次 CI 覆盖）；P0-01 内置音频分发、P0-02 Android 正式签名、P1-04 移动端导出保存入口、P1-10 `.cdbak` 是否纳入宠物/设置/背景等待人工决策，未在本轮处理。

### 全项目审计整改（第一批：宠物持久化、奖励解耦与数据层加固）

- 宠物存档修复：`PetCompanion.caredFor` 改用 `copyWith`，照料后不再丢失创建/完成奖励、签到、邀请与完成事件记录；`JsonFilePetRepository` 改为 `.tmp → 主文件 → .bak` 原子写入并校验落盘内容，主文件损坏时可回退备份，崩溃后可恢复有效 `.tmp`；继续读取 `pet-companion.v1.json` 中的旧 schemaVersion 1/2（文件名为历史兼容而保留），未知更高版本拒绝解析。
- 宠物控制器与界面：写盘失败时先在磁盘保存成功后再更新内存并通知监听者，失败保持旧状态可重试；启动加载失败进入只读保护并显示错误提示，不再静默重置为初始宠物覆盖原文件；加载与写队列统一串行；签到、邀请、改名、照料异常均转为用户提示，加载中或存储不可用时禁用桌面/移动端操作。
- 首页宠物奖励解耦：创建倒数日成功后单独领取宠物创建奖励，宠物存储失败不会再让已保存的倒数日被提示为“操作失败”；完成奖励从 `build` 副作用移到监听/时间刷新后的微任务并单次排队，失败不会成为未捕获异步异常，也不重复写盘。
- 导入时区与媒体存储：新增 `CountdownEvent.fromImportedJson`，导入预览/完整备份导入把带 `Z` 或数字时区偏移的有时间事件、创建时间、开始时间、里程碑统一转换到本地时区；全天事件保留文件写入的日历日期；普通仓库加载仍用 `fromJson` 保持旧数据往返兼容。封面临时存储 ID 与事件 ID 解耦为 `media_<时间>_cover|sound_<序号>`，导入含任意非 ASCII/斜杠 ID 的事件后仍可正常保存封面和音频。
- 资源与平台健壮性：`.cdbak` 准备阶段在创建暂存目录后若写入/引用校验失败会立即清理该暂存目录，不留下未跟踪目录且不修改现有数据；封面文件与内存存储统一限制 10 MB；macOS Debug/Release entitlement 改为 `files.user-selected.read-write`，与导出保存面板写入行为匹配。
- 新增 19 项测试（宠物控制器 4、宠物仓库 4、宠物界面错误处理 5；时区域与导入 3、媒体 ID 1、暂存清理 1、封面上限 1）；本地 `flutter test` 288 项通过、1 项仅 Windows 的测试在 Linux 跳过，`dart format` 与 `flutter analyze --no-pub --fatal-infos --fatal-warnings` 通过。尚未处理需要维护者决策的 P0-01 内置音频分发策略与 P0-02 Android 正式签名，以及 P1-04/P1-07/P1-10 等后续项。

### 数据持久化与资源管理（阶段一：错误反馈、缺失资源与并发读写）

- 统一音频播放错误语义：`CountdownAudioPlayer` 新增统一错误流，Android 原生层上报 `code/message`（区分解码失败、播放后端失败等），Dart 桥不再把 `onPlaybackError` 当正常完成；桌面端 MediaKit 在播放中途的错误也进入全局会话，由 App 统一 SnackBar 提示，并区分文件不存在/为空、音频无法解码、播放设备/后端失败三类文案；首页播放失败提示提供“重新导入”入口。
- 缺失资源反馈：首页卡片对缺失或损坏的封面显示明确占位徽标；编辑页区分“未设置封面”“封面文件丢失”“封面损坏或无法读取”，并为丢失/损坏声音给出状态提示与“重新导入声音”入口；新增 `media_file_checks.dart` 做轻量同步文件与图片头检查。
- 并发读写审查：`JsonFileCountdownRepository` 与 `MemoryCountdownRepository` 的 `load`、`save`、`createBackupSnapshot` 共用同一串行队列，消除启动加载与后续保存之间的竞争；新增并发读写回归测试。
- 文档修正：README、DEVELOPMENT、ARCHITECTURE、PRIVACY、TROUBLESHOOTING 明确 SHA-256 只覆盖事件 JSON 数组，用于完整性检查，不防有意篡改，也不覆盖媒体/设置文件；记录 `countdowns.v1.json` 为历史兼容文件名、内部 schema 当前为 2，不重命名以免影响已有数据。
- 新增 11 项测试（音频错误桥接与会话 4、并发读写 1、缺失/损坏媒体界面 4、媒体文件检查 2），测试总数 239。

### 数据持久化与资源管理（阶段二：`.cdbak` 完整备份与两阶段事务导入）

- 新增直接依赖 `archive: ^4.1.0`（MIT，已登记到 `docs/THIRD_PARTY_NOTICES.md`），用于生成和解析 ZIP 容器。
- 新增 `lib/features/countdowns/data/full_backup.dart`：`FullBackupService` 导出 `.cdbak` 完整备份包（`manifest.json`、`countdowns.json`、`checksums.json`、`assets/covers/`、`assets/audio/`），事件、封面、音频分别计算 SHA-256；`manifest` 含格式标识与独立 `formatVersion: 1`、应用名、创建时间及事件/封面/音频计数；导出时把设备绝对路径替换为包内相对资源标识，导入时映射回受管目录。
- 解析安全：ZIP 完整性、条目数/单文件/总解压大小上限、拒绝符号链接、重复条目、绝对路径、盘符、反斜杠、`.`/`..`/空段与非预期目录；事件 JSON 复用 `CountdownStoreCodec.parseEnvelope` 与 `CountdownExchange.inspect`，兼容 `schemaVersion` 1/2 并校验内层摘要、字段、严格日期与重复 ID。
- 两阶段事务导入：资源先写入 `staging/<txnId>/`，随后创建 `pre-full-import` 快照与原子事务日志 `backups/full-import-journal.json`，再经现有受管文件存储落盘并提交事件 JSON；提交后重新 `load()` 比对规范编码确认成功才清理旧引用资源与事务数据。失败自动回滚旧 JSON、删除本次新资源并保留原有封面/音频；回滚写入也失败时保留日志并提示使用导入前快照。
- 启动恢复：`CountdownController` 加载仓库前调用 `recoverInterruptedImport`，无日志清理残留 `staging/` 与日志 `.tmp`，有日志按当前数据是否已变化判断未提交回滚或已提交清理；日志损坏/越界时进入只读保护而不改数据。
- 界面：设置“数据迁移与备份”新增“导出完整备份 (.cdbak)”“导入完整备份 (.cdbak)”；导入预览展示格式版本、全资源 SHA-256 已验证徽标、事件与封面/音频资源数量、重复/合并/替换统计，确认前可取消；导出通过桌面系统保存对话框或 Android/iOS 私有 `exports/` 目录保存，字节写入复用 `.tmp → .bak` 原子替换逻辑。旧版纯 JSON 导入导出入口与行为保持不变。
- 文档同步：README、ARCHITECTURE、DEVELOPMENT、PRIVACY、TROUBLESHOOTING 补充 `.cdbak` 结构、SHA-256 完整性边界（非数字签名、不防有意篡改）、事务/恢复流程、隐私数据项与故障排查。
- 新增 21 项测试（`full_backup_test.dart` 15 项服务/事务/恢复测试；数据迁移界面测试新增完整备份预览、全重复禁用合并、导出流程、导入取消/确认、篡改备份拒绝与 `.cdbak` 解码上限共 6 项），全量 260 项通过；`dart format` 与 `flutter analyze --no-pub --fatal-infos --fatal-warnings` 通过。孤儿资源扫描与人工确认清理留待阶段三，尚未实现。

### 数据持久化与资源管理（阶段三：孤儿资源扫描与确认清理）

- `FullBackupService` 新增只读 `scanOrphanResources(events)`：遍历 `countdown_days/covers/` 与 `countdown_days/sounds/` 的直接普通文件，只识别符合 `<受管事件ID>.<受支持扩展名>` 的受管资源，按规范化路径与当前事件的封面/音频引用比对（Windows 忽略大小写），返回无引用文件列表、分类数量、文件大小/修改时间、已扫描受管文件数与被忽略非受管文件数；忽略子目录、符号链接、`.tmp`/`.bak`、未知扩展名等文件且绝不删除。
- `FullBackupService.cleanupOrphanResources(events:, orphans:)`：只接受预览得到的孤儿项，删除前重新扫描当前事件；仅删除仍为无引用受管文件且类型一致的请求项，经 `FileCoverImageStore.delete` / `FileAudioFileStore.delete` 删除并确认文件消失；预览后又被引用、已不存在或重复的项计入跳过，单文件失败记录后继续其余项，不删除重扫结果之外的任意路径。
- `CountdownController` 新增 `scanOrphanResources()` / `cleanupOrphanResources()`，与导入导出共用串行 `_mutationQueue`，只读保护状态下拒绝操作；不新增后台自动清理。
- 设置“数据迁移与备份”新增“扫描无用资源”按钮：无引用文件为空时直接提示扫描结果；非空时打开清理预览对话框，展示无引用数量、可释放空间、已扫描/已忽略文件数、前 30 个文件与不可恢复提示；取消不修改任何文件，确认后显示删除、跳过与失败摘要。临时文件、备份文件等非受管文件不会被删除。
- 文档同步：README、ARCHITECTURE、DEVELOPMENT、PRIVACY、TROUBLESHOOTING 补充孤儿扫描规则、清理安全校验、确认流程与失败排查。
- 新增 10 项测试（`orphan_resource_scanner_test.dart` 4 项：扫描与忽略统计、目录不存在、清理重扫跳过新引用/非法路径、单文件失败继续；`countdown_resource_cleanup_test.dart` 5 项：预览、空结果、取消不删除与确认删除、跳过/失败报告、不可用模式；`tooling_config_test.dart` 1 项：所有 GitHub Actions 固定完整 SHA、CI 保留五平台 job 与 pub/Gradle 缓存并依赖完整汇总），全量 270 项通过；本地全量覆盖率核心 91.29%、存储 85.54%、导入导出 84.22%、整体 84.87%，全部门槛通过；`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题。阶段提交时 CI 尚未运行，Kotlin/Android 构建与真实设备验证仍待完成。

### 正式发布准备

- 版本一致性：核验 `pubspec.yaml` 为语义化版本 `0.1.2+3`（标签应为 `v0.1.2`），`installer/countdown_days.iss` 默认版本 `0.1.2` 与 `CHANGELOG.md` 的 `[0.1.2]` 段一致；`dart tool/release_check.dart --manifest-only` 与 `--tag v0.1.2` 本地校验通过并成功生成发布说明。`[Unreleased]` 中的改动尚未升版本，正式打标签前由发布负责人决定版本号与日期。
- 漏洞报告渠道核验：通过 GitHub API 确认仓库私密漏洞报告 `enabled=false`，与 `SECURITY.md` 原先宣称的可用渠道不一致；`SECURITY.md` 现如实标注未启用状态、启用前过渡联系方式与维护者启用步骤，并在 `docs/RELEASE_CHECKLIST.md` 中列为正式发布阻塞项。本次不具备仓库管理员权限，未修改仓库设置。
- 许可证核验：对照 `flutter pub deps` 补全 `docs/THIRD_PARTY_NOTICES.md` 中 Flutter SDK / `flutter_localizations` 与 `media_kit_libs_android_audio` 本地覆盖说明，并补充 `shaders/` 上游适配许可证索引；为 `third_party/media_kit_libs_android_audio/` 补上游 MIT `LICENSE` 文本（此前目录缺失许可证文件）。
- 社区指南：`CONTRIBUTING.md` 增加“首次贡献者快速路径”，对齐当前 CI 质量命令（`--fatal-infos --fatal-warnings`、覆盖率门槛、228 项测试）与 vendored 许可证要求；`.github/PULL_REQUEST_TEMPLATE.md` 同步格式/分析/覆盖率命令、真实设备验证说明与真实截图要求；`README.md` 参考列表补充安全策略与 LICENSE 链接。

### 展示文档核验

- 核验既有 `docs/COUNTDOWN_DAYS_SHOWCASE.pdf`（提交 `ece36f9`，12 页，页面尺寸 841.9 × 595.3 pt 即 A4 横向）：封面、Liquid Glass、背景与主题、事件/月历/时间进度、团子与音乐、五平台构建、数据安全、技术架构与封底齐全，截图标注为 Windows x64 真实运行界面。按本轮“已存在不覆盖”的要求未修改该文件；其中测试数 227、CI `7 / 7 jobs`（run `51957093696`、提交 `576d877`）为第一阶段修复标识与第二阶段新增 `summary` job 之前的快照，后续发布前需由发布负责人决定是否重新生成。

### 技术文档

- 新增 `docs/ARCHITECTURE.md`：按实际目录、启动装配、状态流、导入事务时序、存储读写与恢复机制、Liquid Glass 子系统、平台原生通道与 CI 结构说明架构。
- 新增 `docs/TROUBLESHOOTING.md`：汇总 15 个有代码或运行记录依据的常见故障、真实提示文案与排查/恢复步骤。
- 新增 `docs/PLATFORM_COMPATIBILITY.md`：记录五平台标识/显示名/版本来源、构建要求、产物、权限与四类验证状态；不把 CI 构建成功写成模拟器或真机验证。
- 新增 `docs/PRIVACY.md`：依据实际本地数据目录、文件、Android 权限与无网络/无遥测实现编写隐私政策，并标注本地未加密存储与导出备份注意事项。
- 新增 `docs/RELEASE_CHECKLIST.md`：覆盖语义化版本、测试/覆盖率、八作业 CI、五平台产物、签名与分发前置条件、数据兼容、依赖与素材许可证、社区文档及发布后回滚。
- README 与 `docs/DEVELOPMENT.md` 增加上述文档索引；不覆盖既有 `docs/COUNTDOWN_DAYS_SHOWCASE.pdf`。

### CI 覆盖率展示与平台汇总

- `.github/workflows/ci.yml` 新增 `summary` job（`if: always()`），在 GitHub Actions Job Summary 汇总质量检查、依赖审计与五平台构建结果，并上传 `ci-summary` artifact；`quality` 同时继续把覆盖率表写入 Job Summary 并上传 `coverage-report` artifact（lcov、Markdown、JSON、测试日志）。
- 覆盖率展示采用 Actions 原生 Job Summary + artifact，不引入 Codecov/Coveralls 或 PR 评论机器人，避免第三方账号与令牌依赖。
- README 增加指向 `ci.yml` 的 Cross-platform CI 状态徽章，并补充覆盖率与汇总 artifact 说明；开发指南记录 8 个 CI job 与当前核心模块覆盖检查结果（核心 92.67%、存储 85.16%、导入导出 86.49%、整体 84.91%），未为覆盖率数字新增无验证价值的测试。

### 应用标识与文档一致性

- 移除五平台占位应用标识 `com.example`：Android/Linux/Windows 单实例互斥量使用 `io.github.hailingudhhd.countdown_days`，iOS/macOS Bundle ID 使用 `io.github.hailingudhhd.countdownDays`；同步 Android Kotlin 包路径与通知/闹钟 Action、Linux `APPLICATION_ID`、macOS RunnerTests 宿主路径和引导脚本 `--org`。
- `test/tooling_config_test.dart` 新增 1 项应用标识、显示名与版本来源一致性测试，测试总数 228。
- README 增加四类平台支持状态表，并按提交与日期补齐 155/163/184/209/225/227 项历史测试记录；修正“系统通知尚未接入”的过时描述，明确当前仅 Android 接入本地到期通知与闹钟。

### 工程化与发布

- 新增 `toolchain_versions.json` 固定 Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4` 与 OSV-Scanner `2.8.1`；新增复合 action `.github/actions/setup-toolchain` 与 `tool/verify_toolchain.dart`，CI 按 `.fvmrc` 安装并校验实际版本，macOS/iOS 显式选择 Xcode `16.4`。
- CI 运行器固定为 `ubuntu-24.04`、`windows-2025`、`macos-15-intel`，所有 `uses` 固定到 commit SHA（checkout `v7.0.1`、cache `v5.1.0`、upload-artifact `v7.0.2`、download-artifact `v8.0.2`、flutter-action `v2.24.0`、setup-xcode `v1.7.0`）。
- 质量作业改为带覆盖率运行 `flutter test`，并由 `tool/coverage_report.dart --enforce` 检查门槛（核心业务 90%、存储与文件读写 83%、JSON 导入导出 84%、全部 `lib/` 82%），上传 `coverage-report` artifact；当前本地基线为 92.67% / 85.16% / 86.49% / 84.91%。
- 五平台构建升级为 Release（iOS 为模拟器 Debug 验证）并归档分发产物：Android APK、Windows 便携 ZIP 与 Inno Setup 安装包、Linux `tar.gz`、macOS ZIP、iOS 模拟器 ZIP；各平台写入 `SHA256SUMS-*.txt`，构建产物保留 30 天（iOS 模拟器包 14 天）。
- 新增 `scripts/package_windows.ps1` 统一生成 Windows ZIP、安装包与校验文件；`.gitignore` 忽略 `dist/`。
- 新增 OSV-Scanner 依赖安全审计：下载后先校验 SHA-256，再扫描 `pubspec.lock`，在 CI 与每周定时工作流中运行并归档文本/JSON 报告。
- 新增 `.github/workflows/release.yml` 与 `tool/release_check.dart`：校验 `vMAJOR.MINOR.PATCH` 标签、`pubspec.yaml`、安装脚本默认版本与 `CHANGELOG.md` 日期段一致，自动生成发布说明，合并五平台资产及统一 `SHA256SUMS.txt` 后创建或更新 GitHub Release；手动 `workflow_dispatch` 仅执行校验与构建。
- `scripts/check.ps1` / `check.sh` 接入工具链校验、`tool/` 格式检查与覆盖率门槛；新增 `test/tooling_config_test.dart` 2 项配置一致性测试，测试总数 227（第三轮第一阶段新增 1 项后为 228）。

### 测试与构建

- 内置音库测试兼容不含 `.ogg` 音频的干净 Git 检出：历史阶段曾校验旧曲库元数据、唯一性与标签并验证“改用本地导入”提示；Round22 已将旧曲库彻底移除，测试现只校验示例提示音与降级路径。
- CI 的 `flutter test` 失败时输出失败用例详情注解；README、DEVELOPMENT 与第三方素材说明补充内置音频分发差异说明（旧曲库及数量描述已在 Round22 移除）。
- 全部 6 个 CI job 升级到 `actions/checkout@v7`，消除 Node.js 20 弃用警告；所有 job 增加以 `pubspec.lock` 为键的 pub 缓存，Android 额外缓存 Gradle 依赖与 wrapper，缓存动作统一使用 Node.js 24 运行时的 `actions/cache@v5`。
- Android CI 增加临时 Gradle init 脚本，将 Maven Central 请求重定向到 Google 托管的 Maven Central 镜像，规避 GitHub 共享 runner 遇到的 HTTP 429 限流；本地与其他平台构建配置不受影响。
- macOS 与 iOS 模拟器 CI 固定到 `macos-15-intel`，避免 `macos-latest` arm64 runner 容量不足导致作业在排队 15 分钟后被取消。

### JSON 批量导入 / 导出

- 新增共享 `CountdownStoreCodec`，本地仓库与导入导出共用 schemaVersion、规范 JSON 与 SHA-256 摘要逻辑，存储格式不变。
- 液态玻璃设置新增「数据迁移与备份」：支持选择本地 JSON 导入、导出全部或按分类/目标日期范围筛选的 JSON。
- 导入预览展示 schemaVersion、摘要校验状态、错误与警告、与现有数据的重复数量、合并/替换后的总数及前 12 条事件；确认前不修改任何数据。
- 合并导入按事件 ID 与“标题 + 目标时间 + 重复规则”跳过重复；完整替换会覆盖全部事件，文件为空时阻止误清空。
- 兼容旧版 schemaVersion 1 文件（无摘要时给出提示并执行结构与日期校验）；schemaVersion 2 必须通过 SHA-256 摘要校验。
- 导出固定写入 schemaVersion 2、SHA-256 摘要与完整事件字段；全量文件命名 `countdown-days-backup-YYYYMMDD-HHmmss.json`，筛选导出 `countdown-days-export-YYYYMMDD-HHmmss.json`。
- 导入前自动写入 `countdown_days/backups/pre-import-*.json` 校验快照（每个原因保留最近 10 份）；备份失败或保存失败都会回滚，不破坏现有数据。
- 新增 25 项测试，覆盖导出/筛选、正常导入、重复处理、非法 JSON、摘要不匹配、v1 旧数据、字段/日期校验、1500 条事件、预览确认、中途保存失败回滚与备份失败中止。
- 导入校验进一步收紧：拒绝 `2027-02-30` 等不存在的日期、非 ISO-8601 时间戳、越界时区偏移、首尾带空白的 ID，以及携带 `integrity` 字段的 schemaVersion 1 文件，防止通过降级绕过摘要校验。
- 导入预览新增“与现有重复”“文件内重复”统计与逐条事件标记；完整替换明确保留文件内重复内容，空文件替换在界面与控制器两层都会被拒绝；修复空文件替换提示的字符串插值错误。
- 导入保存失败时，除恢复内存事件外会再次尝试把导入前数据写回存储；若回滚写入也失败，提示改用导入前快照恢复。
- 导出改为同目录 `.tmp` + 原子替换（已有目标先轮转为 `.bak`，成功后清理），失败时清理临时文件并保留旧文件；导入文件读取集中校验大小、空文件与 UTF-8 编码。
- 本轮新增 16 项回归/异常测试（总计 225 项），覆盖失败保存临时文件清理、v1 降级拒绝、备份快照失败清理、严格日期校验、重复标记、空文件替换拒绝、回滚写入失败提示、导入文件解码与导出原子写入。

### 数据完整性

- 事件存储升级为 `schemaVersion: 2`，写入标准 JSON 的规范形式 SHA-256 校验摘要（排序对象键后计算），读取时先校验再解析。
- 继续读取 `schemaVersion: 1` 旧数据，下一次成功保存时原子升级为 v2，并保留上一版本 `.bak`。
- 校验失败时回退到 `.bak`；无可用备份时进入保护性只读状态，不覆盖原文件。
- 主文件与备份轮转纳入同一失败保护：保存过程中任何一步失败都会删除残留 `.tmp`，避免失败的保存被下次启动误恢复；`schemaVersion: 1` 文件携带 `integrity` 字段时直接拒绝，避免 v2 降级绕过 SHA-256 校验。
- 导入前备份快照写入后回读并校验摘要，重命名失败时清理 `.tmp`；快照时间源可注入以便确定性测试。
- 新增中断写入的 v2 临时文件恢复测试、篡改检测测试、键顺序无关性测试、失败轮转清理测试、v1 降级拒绝测试与 v1 升级测试。

### 日期边界测试

- 新增 `test/features/countdowns/domain/countdown_date_boundaries_test.dart`，覆盖闰年 2 月 29 日、30/31 天月份钳制、跨年周重复与年重复、全天/定时事件跨午夜、UTC 时刻与夏令时日期边界。

### 开源协作与文档

- 新增 `CONTRIBUTING.md`、`SECURITY.md`、`CHANGELOG.md`、`ROADMAP.md`。
- 新增 GitHub Issue 表单（Bug / Feature）与 Pull Request 模板。
- 新增 [开发指南](docs/DEVELOPMENT.md) 与 [第三方开源组件说明](docs/THIRD_PARTY_NOTICES.md)。
- 修复 README 中指向未随仓库发布的历史审计文档的死链。
- 新增 `docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 项目视觉与功能说明书（12 页 A4 横向，使用真实运行界面截图，覆盖 Liquid Glass、核心功能、电子宠物、多平台构建、数据安全与技术架构）。

## [0.1.2] - 2026-12-26

### 新增

- 重建音乐律动条：底部对齐的独立均衡器柱、节拍脉冲、播放进度轨道与「正在播放」标识。
- 新增无第三方依赖的交互效果库：磁吸跟随、按压粒子、卡片 3D 倾斜与跟随光斑、列表错峰入场、滑动操作、校验抖动。
- 新增里程碑规划、快速模板、复制摘要、起始日期进度、月历视图、排序菜单、数据概览。
- 新增 14 张开源背景图库并支持上传自定义背景；历史阶段曾新增一批按内嵌标题重命名的内置音频（已全部移除）。
- 新增 4 套主题、卡片色调/密度、按钮回弹与动态交互开关、Windows 高性能 GPU 开关。

### 改进

- 事件 JSON 写入串行化，保留 `.bak` 备份并恢复崩溃遗留的 `.tmp` 文件。
- 对月历与重复事件统一月末、闰日钳制规则。
- 补充静态检查、163 项单元/组件测试与五平台 Debug 构建 CI。

### 已知限制

- 仅 Android 接入本地到期通知与闹钟；其他平台系统通知、桌面/锁屏小组件与云同步尚未接入。
- 尚未完成五个平台的真实设备矩阵验证。
- Android/Linux/macOS/iOS 未做真机运行验证；Linux/macOS Release 与 iOS 模拟器 Debug 仅通过 CI 构建检查。

## [0.1.0] - 2026-12-25

- 初始版本：跨平台倒数日、全天/精确时间、每周/每月/每年重复、Emoji/颜色、置顶、备注、本地 JSON 存储、液态玻璃界面与电子宠物。