# 存储一致性与写入协议

最后更新：2027-01-01（Round27 P0-2 存储一致性整改，代码提交 `1552db5`）

本文记录 Countdown Days 本地持久化文件的**当前读写契约**，用于后续审计、回归和跨平台实现对照。它只描述现有实现与已验证的主机 L0 行为；Windows/Android/iOS/macOS/Linux 真机或模拟器、HarmonyOS 与 Wear OS 运行验收不在本文覆盖范围内。

## 1. 统一原则

1. **读取优先级明确**：待写临时文件只有在“常规文件、可完整解码、且不与未来 schema 冲突”时才可提升；主文件损坏才回退备份；**未来 schema 永不当成普通损坏回退旧备份**。
2. **写入先验证临时文件**：临时文件写入并 flush 后精确回读字符串/字节（事件仓库、宠物仓库、设置还解码），通过后才允许轮转主文件/备份或改名。
3. **改名后再次回读**：主文件改名成功后必须回读实际持久化内容；事件与宠物仓库还需通过完整解码，失败时归档损坏主文件并从有效备份恢复上一版，不把失败当成功返回。
4. **失败保留旧证据**：损坏文件归档使用唯一后缀（`preserveDamagedRegularFile`），不覆盖既有 `.corrupt` / `.corrupt.N`；清理失败不删除仍有效的上一版本。
5. **未来版本 fail-closed**：只要主文件、备份或待写临时文件中存在高于当前版本的 `schemaVersion`，读取拒绝回退、保存拒绝覆盖/归档，避免旧程序把新程序数据降级写回。
6. **JSON 契约闭合**：事件库、事件和里程碑对象拒绝未知字段，不再在加载后静默丢弃未知字段；导入预览把未知字段显示为可读错误。

## 2. 存储清单

| 存储 | 主文件 | 当前 schema 上限 | 读取顺序 | 未来版本策略 |
|---|---|---:|---|---|
| 倒数日事件库 | `countdown_days/countdowns.v1.json` | 2 | 有效 `.tmp` → 主文件 → 备份（主文件损坏或缺失时） | 主文件 `schemaVersion > 2` 抛 `Unsupported countdown schema version`，不回退；保存不覆盖/不归档 |
| 宠物 | `countdown_days/pet-companion.v1.json` | 2 | 有效 `.tmp` → 主文件 → 备份（主文件损坏或缺失时） | 主文件未来版本 `load` 抛错；主/备/临时含未来版本时保存拒绝 |
| 玻璃设置 | `countdown_days/glass-settings.v1.json` | 2 | 主文件 → 备份 → 默认值（单文件非法/未来版本视为不可读返回默认值） | 写入前检查主/备/临时，任意未来版本均拒绝写入，保留原文件 |
| 应用背景图 | `countdown_days/backgrounds/custom-background.<jpg\|jpeg\|png>` | 无 JSON schema | 主图 → 备份（缺失或空文件恢复） | 不适用；按字节校验与备份回退 |
| 完整备份导入事务日志 | `full-import-journal.json`（兼容旧位置） | v1/v2 | 由导入恢复流程读取 | 本轮仅补强写入回读，不改版本策略 |
| 数据修复快照/日志 | `backups/repair-snapshots/*.json`、修复 journal v2 | 快照 v1 / journal v1–v2 | 启动时先恢复修复事务再加载事件库 | 见 [Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md) |

说明：玻璃设置的“读取回退备份/默认值”与“写入全部拒绝”是两个独立动作；出现未来版本时只读回退不会写回或降级磁盘内容。

## 3. 各存储写入协议

### 3.1 倒数日事件库（`countdown_repository.dart`）

- 写前预检：先拒绝已有未来版本 `.tmp`；主文件缺失时拒绝备份中的未来版本；存在待处理 `.tmp` 时检查主文件未来版本，避免覆盖唯一恢复副本。常规保存不再额外完整解析主文件/备份，只有验证失败进入轮转/恢复路径时才做未来版本检查。
- 写入序列：写 `.tmp`（flush）→ 精确字符串回读 → `CountdownStoreCodec.decode` → 主文件有效则轮转到 `.bak`，损坏则先归档为唯一 `.corrupt.N` → `.tmp` 改名为主文件 → 可选测试钩子 → 精确回读主文件 → 解码 → 用实际持久 payload 更新验证缓存。
- 失败路径：清空验证缓存 → `_restorePrimaryFromBackupIfMissing`（未来主文件不触碰；有效主文件不覆盖；损坏普通主文件先归档再删并从有效备份恢复；目录/符号链接不替换）→ 删除 `.tmp`（避免下一次启动把失败写入当崩溃恢复提升）→ 重抛原异常。
- 临时恢复：只接受普通文件 `.tmp`；主文件为未来版本时直接返回 `null`，不提升、不轮转、不归档；主文件损坏时先归档再提升有效 `.tmp`。

### 3.2 宠物仓库（`pet_repository.dart`）

- `_load` 先尝试有效 `.tmp` 提升；主文件未来版本直接 rethrow，不回退 `.bak`。
- `_write` 与事件库采用同一套未来版本守卫与写后回读；失败时归档损坏主文件并从有效备份恢复，仍然不覆盖目录/符号链接/未来版本文件。
- 临时提升与损坏主/备归档规则与事件库一致；本轮新增 `future pet schema fails closed...` 与 `future pet schema in backup or temporary blocks save intact` 覆盖。

### 3.3 玻璃设置（`glass_settings.dart`）

- 每次 `_update` 在读取与写入之前检查主文件、`.bak`、`.tmp`，任意 `schemaVersion > 2` 抛出 `Unsupported glass settings schema version: <n>`，不写任何文件。
- `_tryReadSettingsFile` 对非整数、`< 1` 或 `> 2` 的 `schemaVersion` 返回 `null`，读取路径可回退 `.bak` 或默认值，不修改磁盘。
- 写入：清理 stale `.tmp` → 写 `.tmp` → 精确字符串回读 → 主文件有效则复制到 `.bak`，损坏则 `preserveDamagedRegularFile` 归档 → POSIX rename；Windows rename 覆盖失败时删除目标后重试并由 `.bak` 恢复 → 主文件写入后精确回读。
- 损坏归档连续发生时保留 `.corrupt` 与 `.corrupt.1`，不覆盖旧证据。

### 3.4 应用背景图（`app_background_store.dart`）

- 写入序列：清理 stale `.tmp` → 写字节（flush）→ 逐字节回读临时文件（不再只比长度）→ 原目标存在时复制为 `.bak` → rename（Windows 回退删除目标再改名，失败从 `.bak` 复制恢复）→ 测试钩子 → 逐字节回读目标；不一致时尝试从 `.bak` 恢复并抛 `背景图片写入回读校验失败。`。
- 成功后清理其它扩展名旧文件及其 `.tmp`/`.bak`；失败只清理临时文件，保留旧主图与备份。

### 3.5 完整备份导入事务日志（`full_backup.dart`）

- `_writeJournal`（v1）与 `_writeJournalV2`（v2）都先清理 stale `.tmp`，写临时文件后精确字符串回读；删除旧 journal 并 rename 后再次精确回读目标，不匹配则抛明确 `FileSystemException` 并清理临时文件。
- 日志结构与导入回滚语义保持不变，本轮不改变 `.cdbak` 解析和模块恢复顺序。

## 4. JSON 往返与未知字段

- `CountdownStoreCodec`：`countdown-store.schema.json` 声明 `additionalProperties: false`。解码现在拒绝 store 顶层未知字段（`Countdown store contains unknown field: <key>`）与 `integrity` 未知字段（`Countdown store integrity contains unknown field: <key>`）。
- `CountdownEvent` / `CountdownMilestone`：`countdown-event.schema.json` 声明 `additionalProperties: false`。解码拒绝事件与里程碑未知字段（`Countdown event contains unknown field: <key>` / `Countdown milestone contains unknown field: <key>`），包含 legacy v1 事件。
- `CountdownExchange`：导入预览将上述未知字段映射为中文错误（`文件包含当前版本不支持的未知字段` / `integrity 包含...` / `事件包含...` / `里程碑包含...`），不再静默丢弃字段。
- `FullBackup`：完整备份校验错误映射同步覆盖上述未知字段错误。

## 5. 验证与边界

- 主机 L0：`storage_consistency_test.dart` 7 项、`pet_repository_test.dart` 新增 2 项、`glass_settings_test.dart` 新增 2 项、`app_background_store_test.dart` 新增 2 项，合计 13 项；全量 647 项（646 通过 + 1 项 Windows-only 跳过），覆盖率门槛通过。
- 共享契约：`verify_contracts.py` 9 合法 / 8 非法 fixture、`verify_compat_vectors.py` 15 checks 通过。
- Windows rename 回退、背景 `.bak` 恢复、设置/日志/事件写入回读均只在 Linux 主机通过单元测试与注入钩子验证；Windows 真机/runner 运行验证仍需在对应环境补充。
- 不覆盖并发跨进程锁：当前通过单进程内操作队列串行化；外部进程同时改写的处理策略仍是“摘要不匹配即拒绝自动恢复并保留现场”。
