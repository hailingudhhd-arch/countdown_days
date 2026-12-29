# Countdown Days 数据生命周期矩阵（第六轮）

> 日期：2026-12-29  
> 适用范围：事件 schema v1/v2、`.cdbak` v1/v2、健康诊断与安全修复、自动化异常注入。  
> 原则：矩阵只记录仓库中真实存在并可在当前主机运行的自动化证据；真实平台运行验收状态另见 `docs/PLATFORM_ACCEPTANCE.md`。

## 1. 数据格式兼容性矩阵

| 来源版本 | 当前版本读取 | 备份恢复/恢复读取 | 再次保存 | 损坏时的处理 | 自动化证据 |
| --- | --- | --- | --- | --- | --- |
| Schema v2（当前） | 通过 | 通过 | 通过；保持 schema v2 与 SHA-256 完整性元数据 | 主文件损坏时从有效 `.bak`/`.tmp` 恢复；证据归档为 `.corrupt`；失败安全停止 | `test/features/countdowns/data/data_compatibility_matrix_test.dart`、`countdown_repository_test.dart` |
| Schema v1（旧） | 通过 | 通过（v1 事件数据可进入完整备份导出/恢复） | 通过；下一次保存升级为 schema v2 | 按 v1 规则校验；出现非法 `integrity` 字段拒绝 | `data_compatibility_matrix_test.dart`、`full_backup_test.dart` |
| 旧版 `.cdbak`（formatVersion 1） | 通过 | 通过：inspect 后 merge/replace 均可读取事件与事件引用资源 | 通过；重新导出升级为 v2 完整备份 | 缺少条目/校验/路径非法时拒绝，不写入现有数据 | `data_compatibility_matrix_test.dart`、`full_backup_test.dart` |
| 新版 `.cdbak`（formatVersion 2） | 通过 | 通过：事件、宠物、设置、背景、封面、音频与独立音频整体校验 | 通过；再次导出为 v2 | Manifest 必需项缺失、SHA-256 不匹配、引用失效、路径穿越、CRC 错误均拒绝 | `full_backup_test.dart`、`data_compatibility_matrix_test.dart` |
| 损坏/截断 JSON、未知未来 schema | 安全失败 | 不覆盖现有数据 | 不写入 | 健康检查给出诊断；修复需先生成计划并确认；未知版本拒绝解析 | `data_compatibility_matrix_test.dart`、`data_health_check_test.dart` |

### v2 `.cdbak` 覆盖清单

| 数据内容 | 是否必需 | 归档路径/角色 | Manifest 记录 |
| --- | --- | --- | --- |
| 倒数日事件 | 必须 | `countdowns.json`（role `events`） | 字节数、SHA-256、必需标记 |
| 宠物存档 | 必须 | `pet-companion.v1.json`（role `pet`） | 字节数、SHA-256、必需标记 |
| 用户设置 + Liquid Glass 配置 | 必须 | `glass-settings.v1.json`（role `settings`） | 字节数、SHA-256、必需标记 |
| 背景图片 | 存在时必需 | `assets/backgrounds/custom-background.*`（role `background`） | 字节数、SHA-256、必需标记 |
| 事件封面 | 被引用时必需 | `assets/covers/<storageId>.*`（role `cover`） | 字节数、SHA-256、引用关系、是否被事件引用 |
| 自定义音频（含未被事件引用的独立音频） | 存在时必需 | `assets/audio/<storageId>.*`（role `audio`） | 字节数、SHA-256、引用关系（如有） |
| 资源引用关系 | 必须 | Manifest `references` | `event_cover` / `event_sound` / `background` |
| 临时缓存 | 不纳入 | — | — |

Manifest 顶层字段：`format`、`formatVersion`、`appName`、`appVersion`、`createdAt`、`eventCount`、`coverCount`、`audioCount`、`dataFiles`、`resourceFiles`、`references`、`moduleRevisions`、`snapshotAttempt`。Manifest 可独立校验文件清单、必需项、字节大小、SHA-256、重复路径、角色与路径对应关系以及引用目标存在性，不只校验事件 JSON。

> v2 合并导入的业务规则：合并只新增事件与事件引用的新资源，保留当前宠物、设置、背景；替换模式整体恢复全部模块并清理旧目标资源。v1 包保持既有事件导入语义，重新导出时写为 v2。

## 2. 自动化异常注入矩阵

| 注入类别 | 覆盖场景 | 自动化证据（测试文件） |
| --- | --- | --- |
| 文件写入失败 | 仓库主写入/备份轮转失败、资源提交失败回滚、修复步骤写入失败回滚 | `countdown_repository_test.dart`、`full_backup_test.dart`、`data_health_repair_test.dart` |
| 文件读取失败 | 主文件/备份/临时文件读取失败分类、修复来源读取失败、健康诊断权限分类 | `data_health_check_test.dart`、`data_health_repair_test.dart` |
| 权限不足/目录不可用 | 目录 provider 抛错、扫描失败、不可读状态诊断 | `data_health_check_test.dart`、`data_health_repair_test.dart` |
| 磁盘空间不足/写入中断 | `/dev/full` 写入失败清理、写一半退出留下的 `.tmp`/恢复日志、manifest 写入中途异常 | `countdown_repository_test.dart`、`full_backup_test.dart`、`data_health_repair_test.dart` |
| 文件被外部删除 | 自定义音频播放中外部删除、事件引用资源缺失、备份时缺失资源拒绝导出 | `audio_resource_lifecycle_test.dart`、`full_backup_test.dart`、`data_health_check_test.dart` |
| 文件被外部替换/篡改 | 同大小并恢复 mtime 的篡改、SHA-256 不匹配、修复计划生成后的外部覆盖检测 | `countdown_repository_test.dart`、`data_health_repair_test.dart`、`full_backup_test.dart` |
| 异步任务延迟/乱序 | 阻塞保存队列顺序、旧音频慢加载后被新曲替换、恢复期间事件编辑 epoch 失效 | `countdown_controller_concurrency_test.dart`、`countdown_audio_player_test.dart`、`full_backup_test.dart` |
| 异步任务重复执行 | 连续点击修复按钮、重复奖励触发、文件级修复锁、完整备份导入幂等/重复 ID | `data_health_repair_test.dart`、`countdown_id_lifecycle_test.dart`、`cross_module_reward_consistency_test.dart`、`pet_controller_test.dart` |
| 应用退出时仍有写入任务 | 页面销毁时在途保存仍落盘且无迟到通知；异常退出后恢复日志回滚资源 | `countdown_controller_concurrency_test.dart`、`full_backup_test.dart` |
| 备份/恢复期间异常 | 宠物/背景/设置/音频缺失或损坏拒绝生成、恢复事务中途失败回滚、恢复日志损坏安全暂停、备份期间文件变更重试 | `full_backup_test.dart` |
| 修复过程异常退出 | `health-repair-journal.json` 中断识别归档、损坏日志安全失败、复验失败回滚 | `data_health_repair_test.dart` |
| 并发导入/恢复与 UI | 导入排在编辑保存之后、恢复中旧编辑器 epoch 拒绝保存、恢复后重新加载 | `countdown_controller_concurrency_test.dart`、`full_backup_test.dart` |

## 3. 第六轮问题追踪登记

| 编号 | 来源 | 问题 | 状态 | 关闭证据/说明 |
| --- | --- | --- | --- | --- |
| R5-01 | 第五轮遗留 | `.cdbak` 仅覆盖事件及事件引用封面/音频，缺宠物、设置、Liquid Glass、背景、独立音频 | 已关闭 | v2 Manifest/整体恢复测试（`full_backup_test.dart`、`data_compatibility_matrix_test.dart`） |
| R5-02 | 第五轮遗留 | 健康检查只读，缺修复预览/确认/执行/复验与事务日志 | 已关闭 | `data_health_repair.dart`、两阶段 UI 与 14 项定向测试 |
| R5-03 | 第五轮遗留 | 缺 30/60 分钟长期运行资源测试 | 部分关闭 | 新增加速模拟 30/60 分钟 soak 通过；真实墙钟 30/60 分钟主机/真机 soak 仍开放（R6-OPEN-01） |
| R5-04 | 第五轮遗留 | Windows/Android/Linux 真实运行验收未执行 | 未关闭 | 当前云主机无 Android SDK/GTK/clang，需在真实环境按验收表执行（R6-OPEN-02） |
| R6-P0-01 | 本轮 P0 | 统一 Manifest、完整备份范围、独立校验 | 已关闭 | `full_backup.dart` + `full_backup_test.dart`（Manifest 清单/必需项/引用/SHA-256） |
| R6-P0-02 | 本轮 P0 | 跨模块一致性快照、变更重试与完整失败回滚 | 已关闭 | `moduleRevisions`、`snapshotAttempt`（最多 5 次）、v2 恢复事务回滚测试 |
| R6-P0-03 | 本轮 P0 | 旧版 `.cdbak` 读取与损坏/缺失资源异常注入 | 已关闭 | `data_compatibility_matrix_test.dart`、`full_backup_test.dart` |
| R6-P1-01 | 本轮 P1 | 统一诊断结果模型与分类，导出脱敏 | 已关闭 | `DataHealthIssue` 结构化字段/`DataHealthCategory`/`toDiagnosticJson`；修复了 `description` 泄漏标题与媒体名的回归（R6-NEW-01） |
| R6-P1-02 | 本轮 P1 | 两阶段修复预览、确认、执行、复验与中断事务识别 | 已关闭 | `data_health_repair_test.dart`（11 项）、`data_health_repair_ui_test.dart`（3 项） |
| R6-P1-03 | 本轮 P1 | 事件删除/奖励跨模块一致性、导入与恢复并发、事件 ID 生命周期 | 已关闭 | `cross_module_reward_consistency_test.dart`、`countdown_id_lifecycle_test.dart`、`countdown_controller_concurrency_test.dart` |
| R6-P2-01 | 本轮 P2 | 50,000 条性能基线与回归门槛、内存/日历映射优化 | 已关闭 | `tool/benchmarks/check_regression.dart`、`baselines/round5_baseline.json`、`round6_baseline.json`；50k 门槛通过 |
| R6-P2-02 | 本轮 P2 | 音频资源外部删除/移动/同路径换内容/多事件共享引用 | 已关闭 | `audio_resource_lifecycle_test.dart`（4 项） |
| R6-NEW-01 | 本轮发现 | 统一诊断导出 `description` 带入事件标题/媒体文件名，旧隐私回归测试失败 | 已关闭 | `diagnosticDescription` 脱敏；`data_health_check_test.dart` 隐私导出用例通过 |
| R6-NEW-02 | 本轮发现 | 日历每次重建对每个事件遍历整月并分配临时 `DateTime`（50k 时约 155 万次/次切月） | 已关闭 | 候选日期映射优化；50k 连续切月 3480.2→950.7 ms |
| R6-NEW-03 | 本轮发现 | 删除事件按路径直接删媒体，可能破坏其他事件共享的封面/音频 | 已关闭 | 引用计数安全删除；`audio_resource_lifecycle_test.dart` |
| R6-NEW-04 | 本轮发现 | 事件删除/奖励提交竞态与固定时钟重启复用旧事件 ID | 已关闭 | in-flight 奖励跟踪 + `completedCountdownIds` 账本；ID 加入安全随机 nonce；对应回归通过 |
| R6-NEW-05 | 本轮发现 | 首次 50k 基准单次列表拖动 361.6ms 超过基线阈值；连续复测 238.5/247.3/251.2ms | 已关闭（判定单次测量噪声） | 最终隔离基准门槛全通过；在第六轮报告说明原因，不隐瞒首轮超阈 |
| R6-OPEN-01 | 本轮未关闭 | 真实墙钟 30/60 分钟长跑（尤其真机 GPU/内存）未执行；仅完成 fake-clock 加速模拟 | 开放 | 记录 RSS 高水位与对象级资源计数，真实设备复核仍为发布前事项 |
| R6-OPEN-02 | 本轮未关闭 | Windows/Android/Linux 桌面真实运行验收未执行 | 开放 | 当前环境无法启动桌面/真机；见 `docs/PLATFORM_ACCEPTANCE.md` 第六轮清单 |
| R6-OPEN-03 | 本轮关闭 | 本轮提交后的实际 CI run 结果 | 已关闭 | 提交 `cdccf35`，GitHub Actions run `52441057753` 8 个 job 全部 success（详见第六轮报告第 8 节） |
| R6-OPEN-04 | 本轮未关闭 | iOS/macOS 按用户要求继续暂缓 | 开放（范围外） | 不纳入第六轮验收 |
