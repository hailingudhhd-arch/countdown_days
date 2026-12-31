# Countdown Days Round27 工程质量审计与 P0-2 存储一致性整改报告

审计日期：2027-01-01  
基线提交：`3fd916e`（`docs: record Round26 P0-1 remediation and CI results`，本地与远端 `origin/main` 一致、工作区干净）  
本批代码提交：`1552db5`（`fix: enforce storage consistency and schema version safety`，12 files changed, 1032 insertions(+), 29 deletions(-)）  
执行范围：按用户最终 26 项收尾清单推进第一阶段 **P0-2 存储一致性**；本轮未修改 P0-3 媒体资源与数据关联及 P1/P2 业务模块，不宣称整个 P0 或 26 项清单完成。

## 1. 结论摘要

Round26 已完成 P0-1 数据恢复与事务安全（[Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)）。本轮在基线 `3fd916e` 上复核全部本地存储路径，确认并修复以下 P0-2 缺口：

1. **未知字段被静默丢弃**：共享 JSON Schema `countdown-store.schema.json` 与 `countdown-event.schema.json` 声明 `additionalProperties: false`，但旧 `CountdownStoreCodec` / `CountdownEvent.fromJson` 忽略未知顶层、`integrity`、事件与里程碑字段，重新保存即违反契约并丢失字段。
2. **未来 schema 版本处理不一致**：旧事件仓库与宠物仓库把 `Unsupported countdown/pet schema version` 当普通损坏而回退 `.bak`，保存时甚至把未来主文件/备份当损坏归档并覆盖；有效 `.tmp` 存在时会把未来主文件当损坏删除；玻璃设置存储完全忽略 `schemaVersion`，读到未来版本后保存会强制降级写回 v2。
3. **写入后缺少精确回读**：旧事件仓库写 `.tmp` 后未回读即轮转/改名，且 `_validationForPayload` 只信任传入 payload 的摘要；改名后没有主文件精确回读；失败路径仅当主文件缺失才从备份恢复，损坏或被 hook 篡改的主文件不会恢复。宠物仓库仅回读临时文件、未回读改名后主文件。背景仓库仅检查临时文件长度，不校验字节内容（同长度损坏可漏过），改名后也无回读。
4. **完整备份导入 journal 写入缺少回读**：v1/v2 journal 写入只有 flush、删除旧文件与 rename，没有回读校验；残留 stale `.tmp` 未在写入前统一清理。

整改后 P0-2 形成可复用的统一契约：**未知字段拒绝而非静默丢弃 → 未来 schema 在所有可写入口 fail-closed → 临时文件与改名后目标双重精确回读 → 失败归档损坏普通主文件并从有效备份恢复 → 长期协议记录在 `docs/STORAGE_CONSISTENCY.md`**。本地新增 13 项测试，全量 647 项（646 通过 + 1 项 Windows-only 跳过）通过；覆盖率门槛通过；代码提交 `1552db5` 的远端 CI 双流水线成功。

**边界声明**：本轮只完成 P0-2；P0-3、P1、P2 尚未逐项整改；Windows `.replace.bak` / rename 回退、背景 `.bak` 恢复、设置/日志/事件写入回读仅在 Linux 主机通过单元测试与注入钩子验证，未在 Windows 真机运行；正式 RC 仍为 **No-Go**。

## 2. 问题定位与证据（基线 `3fd916e`）

| 问题 | 文件与位置（基线） | 复现条件 | 影响 | 判定 |
|---|---|---|---|---|
| P0-2-A 未知 JSON 字段静默丢失 | `lib/features/countdowns/data/countdown_store_codec.dart`、`lib/features/countdowns/domain/countdown_event.dart` | 读取含未来顶层/integrity/事件/里程碑字段的 v1/v2 数据后保存 | 违反 schema `additionalProperties: false`，未知字段被丢弃且无提示 | 已证实缺陷 |
| P0-2-B 未来版本被回退/覆盖 | `countdown_repository.dart` 旧 `_load`/`_write`/`_recoverTemporary`；`pet_repository.dart` 旧 `_load`/`_write`；`glass_settings.dart` 旧 `_update` | 主文件/备份/临时文件 `schemaVersion` 高于当前版本时执行加载、保存或崩溃恢复 | 旧程序显示旧备份并用 v2 覆盖新版本数据，或把未来主文件归档/删除 | 已证实缺陷 |
| P0-2-C 事件仓库写入未精确回读 | `countdown_repository.dart` 旧 `_write` | `.tmp` 写入被截断/篡改，或改名后主文件损坏 | 不校验即轮转旧主文件/返回成功；损坏主文件无法从备份恢复上一版 | 已证实缺陷 |
| P0-2-D 宠物与背景写入回读不足 | `pet_repository.dart` 旧 `_write`；`app_background_store.dart` 旧 `_save` | 临时文件同名同长度篡改、改名后目标损坏 | 宠物主文件未回读；背景同长度损坏可漏过且无目标回读/备份恢复 | 已证实缺陷 |
| P0-2-E 备份导入 journal 无写入回读 | `full_backup.dart` 旧 `_writeJournal` / `_writeJournalV2` | journal 临时文件或改名后目标被截断/篡改 | 事务恢复依据损坏日志，可能误判/失败且无明确写入校验错误 | 已证实缺陷 |
| P0-2-F 玻璃设置损坏归档覆盖旧证据 | `glass_settings.dart` 旧损坏归档路径 | 连续两次主文件损坏后保存 | 后一次损坏覆盖前一次 `.corrupt`，丢失审计证据 | 已证实缺陷 |

## 3. 实际整改内容

### 3.1 JSON 契约闭合与导入错误映射

- `lib/features/countdowns/data/countdown_store_codec.dart`（当前约 44–58、144、172 行）：新增 `unsupportedSchemaVersionPrefix = 'Unsupported countdown schema version'` 与 `isUnsupportedSchemaVersionError`；拒绝 store 顶层未知字段（`Countdown store contains unknown field: <key>`）与 integrity 未知字段（`Countdown store integrity contains unknown field: <key>`）；schemaVersion 错误消息复用前缀常量。
- `lib/features/countdowns/domain/countdown_event.dart`（当前约 12–55、237–256 行）：新增 `_eventJsonFields`（15 个合法字段）与 `_milestoneJsonFields`（`label/targetAt`），`CountdownEvent._fromJson` 与 `CountdownMilestone.fromJson` 拒绝未知字段（`Countdown event contains unknown field: <key>` / `Countdown milestone contains unknown field: <key>`），legacy v1 事件同样拒绝。
- `lib/features/countdowns/data/countdown_exchange.dart`（当前约 300、561–600 行）：导入预览捕获事件/里程碑未知字段并映射中文错误，store/integrity 未知字段同步映射。
- `lib/features/countdowns/data/full_backup.dart`：`_friendlyCodecMessage` 同步映射 store/integrity 未知字段，备份导入校验报中文错误。

### 3.2 未来 schema 统一 fail-closed

- 事件仓库（`countdown_repository.dart`）：`load` 遇 unsupported schema 直接 rethrow，不回退 `.bak`；`_recoverTemporary` 若主文件为未来 schema 返回 null（不提升、不轮转、不归档）；`_write` 轻量预检临时文件未来版本、主文件缺失时检查备份、存在待处理 `.tmp` 时检查主文件，避免覆盖唯一恢复副本；常规路径只在验证失败进入 `_rotatePrimaryToBackup` 时检查主/备未来版本，避免每次保存额外解析大文件；另增 `afterTemporaryWritten`/`afterPrimaryReplaced` 测试钩子。
- 宠物仓库（`pet_repository.dart`）：`_load` 遇 unsupported schema 直接 rethrow；`_write` 采用同样的临时/备份/主文件未来守卫；`_rotatePrimaryToBackup` 判定无效后先检查未来版本再归档；`_restorePrimaryFromBackupIfMissing` 的未来/目录/符号链接保护与事件库一致。
- 玻璃设置（`glass_settings.dart`）：新增 `_maximumSchemaVersion = 2` 与 unsupported 前缀；`_update` 在读写前对主文件/`.bak`/`.tmp` 全部做未来版本守卫，抛 `Unsupported glass settings schema version: <n>` 且不写任何文件；`_tryReadSettingsFile` 对非 int、`< 1` 或 `> 2` 的 schemaVersion 返回 null，读取可回退备份或默认值但不改磁盘。

### 3.3 写入回读、失败恢复与损坏归档

- 事件仓库 `_write`（当前约 127–190 行）：写 `.tmp` 后精确字符串回读 + `CountdownStoreCodec.decode`；改名后经 hook 再精确回读主文件并解码，用实际持久 payload 更新验证缓存；失败时清空缓存、`_restorePrimaryFromBackupIfMissing`（未来主文件不触碰、有效普通主文件不覆盖、损坏普通主文件先 `preserveDamagedRegularFile` 归档再删并从有效备份恢复、目录/符号链接不替换），并删除失败写入遗留的 `.tmp`，防止下次启动误提升。
- 宠物仓库 `_write`（当前约 81–118 行）：补临时文件精确回读与改名后主文件精确回读/解码；失败恢复支持归档损坏普通主文件并从备份恢复，未来版本、目录、符号链接不替换。
- 玻璃设置 `_writeSettingsFile`（当前约 283–356 行）：清理 stale `.tmp` → 写临时文件 → 精确回读 → 有效主文件复制 `.bak`、损坏主文件用共享 `preserveDamagedRegularFile` 归档（唯一 `.corrupt`/`.corrupt.N` 不覆盖旧归档）→ rename（Windows 回退删除目标再改名，失败从 `.bak` 复制恢复）→ 主文件精确回读。
- 应用背景 `app_background_store.dart`（当前约 28–35、64–110 行）：新增 `afterTemporaryWritten`/`afterTargetReplaced` 钩子；临时文件改为逐字节回读（不仅长度）；rename 后逐字节回读目标，不一致时尝试从 `.bak` 恢复并抛 `背景图片写入回读校验失败。`。
- 完整备份导入 `full_backup.dart`：`_writeJournal`（v1，当前约 3827–3862 行）与 `_writeJournalV2`（v2，当前约 2250–2302 行）清理 stale `.tmp`，临时文件与 rename 后目标都做精确字符串回读，失败抛 `FileSystemException` 并清理临时文件。

## 4. 实际修改文件清单

提交 `1552db5`（12 files changed, 1032 insertions(+), 29 deletions(-)）：

| 文件 | 变更 |
|---|---|
| `lib/app/app_background_store.dart` | +36/-4：临时/目标逐字节回读、`.bak` 恢复、测试钩子 |
| `lib/app/glass_settings.dart` | +57/-10：未来版本写入拒绝、损坏唯一归档、写后回读 |
| `lib/features/countdowns/data/countdown_exchange.dart` | +26/-1：未知字段中文错误映射 |
| `lib/features/countdowns/data/countdown_repository.dart` | +108/-3：未来版本守卫、写后回读、损坏主文件恢复、测试钩子 |
| `lib/features/countdowns/data/countdown_store_codec.dart` | +36/-3：未知字段拒绝、future 前缀判定 |
| `lib/features/countdowns/data/full_backup.dart` | +28/-2：未知字段中文错误、journal v1/v2 写入回读 |
| `lib/features/countdowns/domain/countdown_event.dart` | +36/-0：事件/里程碑未知字段拒绝 |
| `lib/features/pet/data/pet_repository.dart` | +87/-6：未来版本守卫、写后回读、损坏主文件恢复 |
| `test/app/app_background_store_test.dart` | +80/-0：新增 2 项背景回读/恢复测试 |
| `test/app/glass_settings_test.dart` | +80/-0：新增 2 项设置未来版本/连续归档测试 |
| `test/features/pet/data/pet_repository_test.dart` | +74/-0：新增 2 项宠物未来版本测试 |
| `test/features/countdowns/data/storage_consistency_test.dart` | +384/-0：新增 7 项存储一致性测试 |

另新增文档（本提交之后单独提交）：`docs/STORAGE_CONSISTENCY.md` 与本报；同步更新 `README.md`、`ROADMAP.md`、`CHANGELOG.md`、`docs/TEST_REPORT.md`、`docs/TEST_HISTORY.md`、`docs/PROJECT_HISTORY.md`、`docs/PLATFORM_ACCEPTANCE.md`、`docs/RELEASE_FREEZE_CHECKLIST.md`。

## 5. 新增测试与针对性/回归验证

新增 13 项全部通过：

1. `codec rejects unknown store, integrity, event and milestone fields`：store 顶层、integrity、事件与里程碑以及 legacy v1 事件的未知字段都抛明确错误。
2. `import preview reports unknown fields instead of dropping them`：导入预览对未知字段报中文错误且 `events` 为空。
3. `future-schema primary fails closed and is never overwritten by save`：v99 主文件加载拒绝，备份存在也不回退；保存拒绝且主/备字节保持不变、无 `.corrupt` 归档。
4. `future-schema backup or temporary file blocks save and stays intact`：未来备份/临时文件阻止保存，字节不变。
5. `future-schema primary is not replaced by a valid pending temporary file`：未来主文件 + 有效当前 `.tmp` 不被提升/轮转。
6. `temporary read-back failure keeps primary and backup untouched`：hook 写坏临时文件导致回读失败，主/备保持原样且清理 `.tmp`。
7. `persisted read-back failure archives corrupt bytes and restores previous version`：改名后主文件被 hook 写坏，回读失败后归档损坏字节并从备份恢复上一版。
8. 宠物 `future pet schema fails closed and is not overwritten by save`。
9. 宠物 `future pet schema in backup or temporary blocks save intact`。
10. 玻璃设置 `future settings schema fails closed and is not overwritten`：未来 v99 读取回退旧备份但所有写入拒绝、文件不变。
11. 玻璃设置 `repeated corrupt settings archive every damaged copy`：连续两次损坏分别归档 `.corrupt` 与 `.corrupt.1`，不覆盖旧证据。
12. 背景 `temporary read-back verifies content, not just length, and keeps old image`：同长度内容篡改的临时文件被逐字节校验拦截，旧图保留。
13. 背景 `target read-back failure restores the previous image from backup`：目标改名后被篡改，报错并从 `.bak` 恢复上一张图。

既有回归：`countdown_repository_test.dart`、`pet_repository_test.dart`、`app_background_store_test.dart`、`full_backup_test.dart`、`glass_settings_test.dart`、`countdown_repository_concurrency_test.dart`、`shared_data_contract_test.dart` 等定向组全部通过；全量结果见第 6 节。

## 6. 本地验证结果（Linux 主机 `vm`，主机 L0）

环境：Flutter 3.47.1 / Dart 3.13.1，Linux x64；无 Android SDK/adb/模拟器/JDK 17、无 Xcode/Windows 环境。

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式 | `dart format lib test tool` 与 `--set-exit-if-changed` | 186 个文件，0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| 新增存储一致性专项 | `flutter test --no-pub test/features/countdowns/data/storage_consistency_test.dart` | 7/7 通过 |
| 定向回归 | `flutter test --no-pub`（事件库/宠物/备份/设置/背景/并发/契约定向组） | 52 + 40 + 68 项通过 |
| 全量测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | **647 项：646 通过 + 1 项 Windows-only 跳过**（原 634 → 新增 13） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 通过：核心 1101/1205 **91.37%**（≥90%）、存储 3525/4116 **85.64%**（≥83%）、导入导出 1691/1953 **86.58%**（≥84%）、全部 `lib/` 15119/17430 **86.74%**（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS：9 合法 + 8 非法 fixture |
| 兼容向量 | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS：15 checks |
| 架构审计 | `dart tool/audit/architecture_audit.dart` | 75 文件、216 imports、0 违规、2 个已知循环、0 新增循环（与 Round26 一致，`docs/ARCHITECTURE_DEPENDENCIES.md` 无变更） |

### 6.1 覆盖率对比（Round26 → Round27）

| 分组 | Round26 | Round27 | 变化 |
|---|---:|---:|---:|
| 核心业务（领域模型 + 控制器） | 91.33%（1095/1199） | 91.37%（1101/1205） | +0.04pp |
| 存储与文件读写 | 85.36%（3417/4003） | 85.64%（3525/4116） | +0.28pp |
| JSON 导入导出链路 | 85.97%（1624/1889） | 86.58%（1691/1953） | +0.61pp |
| 全部 `lib/` 代码 | 86.65%（14973/17280） | 86.74%（15119/17430） | +0.09pp |

## 7. 远端 CI 结果（Round27 代码提交 `1552db5`）

- Cross-platform CI：[run `53006367519`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53006367519) **success（8/8 job）**：`Format, analyze, test and coverage`、`Dependency security audit`、`macOS release build`、`Android release APK`、`Windows release build and installer`、`iOS simulator build`、`Linux release build` 与 `CI summary` 全部 success；quality 日志确认 `+646 ~1: All tests passed!`（646 通过 + 1 跳过，与本地一致），覆盖率门槛通过（CI 报告全部 `lib/` 15120/17430 = 86.75%，与本地 15119/17430 差 1 行，为平台条件编译行计数差异）。
- Data Contract and HarmonyOS Native CI：[run `53006367563`](https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53006367563) **success**（共享契约；HarmonyOS 官方 SDK/OpenHarmony 预检按设计 skipped）。
- 仅代表远端 L1 构建与契约检查，不等于设备运行。

## 8. 未完成事项与明确验证限制

### 8.1 用户 26 项收尾清单中尚未执行/复核的事项

- **P0-3 媒体资源与数据关联**：引用校验、删除事件共享引用、孤儿清理、导入回滚、缺失媒体修复、导入导出版本路径变化——本轮未改，下一批先做只读基线审计。
- **P1 #4–#15**（`.cdbak` 补充、日期与时间、状态与并发、性能与内存、UI 交互、Android/iOS/Windows/Linux/macOS/HarmonyOS/Wear OS 专项验收）与 **P2 #16–#26**（跨平台契约、云同步、宠物、音频与背景、通知与后台、健康中心、自动化测试扩展、CI/CD、依赖供应链、文档版本、社区维护）：未按新 26 项清单逐项出具新证据，保留为后续分批任务；Round25 48 项报告与历史平台证据仅作参考。
- 三项长期交付：数据恢复专项测试集已由 P0-1 落地，本轮新增测试归入存储一致性专项与既有仓库测试；真实设备验收矩阵与发布冻结规则沿用 `docs/PLATFORM_ACCEPTANCE.md` 与 `docs/RELEASE_FREEZE_CHECKLIST.md`，本轮未新增真机/模拟器证据。

### 8.2 平台与发布阻塞（未因本轮改变）

1. **Windows**：`rename` 覆盖回退、`.replace.bak` 与写后回读逻辑仅在 Linux 主机通过单元测试/注入钩子覆盖，未在 Windows 真机或 Windows runner 上执行场景测试；Windows L2/L3/L4 未验证。
2. **Android / iOS / macOS / Linux 桌面**：无真机/模拟器安装、升级与点按证据；CI 五平台构建只代表 L1；正式签名、公证与 keystore 未完成。
3. **HarmonyOS / Wear OS**：官方 HarmonyOS SDK 编译、签名安装与真机、Wear OS Gradle/模拟器/真机仍阻塞。
4. **并发边界**：当前由单进程内操作队列串行化，并配合摘要校验拒绝覆盖外部新内容；未实现跨进程文件锁。外部进程并发写入同一文件时仍可能产生最后一次写入胜出或恢复拒绝，需在后续并发专项评估。
5. **性能**：本轮未重跑 2,000/10,000/50,000 条事件基准与真机 PSS/帧耗时；事件仓库常规保存只做轻量临时文件检查，未在热路径增加主/备全量解析；50k 完整备份导入约 15 s 仍为既有观察项。
6. **安全与发布卫生**：GitHub 私密漏洞报告与 Dependabot 安全更新仍待启用；正式 RC 仍为 **No-Go**。

## 9. 下一轮建议与执行顺序

1. **第三批（P0-3）**：先做媒体资源与数据关联只读审计（封面/音频/背景引用、删除共享引用、孤儿清理、导入回滚与缺失媒体修复），列出复现条件与影响后，再按证据分批改动。
2. **后续 P1**：按依赖从 `.cdbak` 补充、日期时间、状态并发、性能内存、UI 交互到各平台专项逐项出具“复现 → 源码 → diff → 专项/回归测试 → 本地 L0 → 远端 L1 → 平台证据”的独立 commit；真机/模拟器项必须在对应环境补证据后再改状态。
3. **发布门禁**：在 P0-3 与阻塞项未收口前保持发布准备冻结与 No-Go；所有文档测试基线继续由 `test/tooling_config_test.dart` 守卫，避免基线再次漂移。
