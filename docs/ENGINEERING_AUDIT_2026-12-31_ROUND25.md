# 倒数日 · Round25 全项目工程质量审计与 48 项验收表

> 审计日期：2026-12-31（UTC+8）
> 审计基线：`main` / `origin/main` = `7fc74e1`（审计开始时 ahead/behind `0/0`，工作区干净，90 个提交）
> 本轮性质：**只做全仓审计、建立统一问题清单与分批整改顺序，不新增功能、不修改业务代码和测试**。本轮只提交审计报告及与报告相关的文档对账。
> 口径原则：区分“已证实缺陷 / 潜在风险 / 验证缺口 / 环境阻塞”；本地测试、远端 CI、模拟器/桌面运行、真机验收分别记录，互不替代。

**关于 48 项编号的说明**：原始清单在前 11 个领域连续编号到 46，第十二领域只出现编号 48（原文为“48. 对 README、CHANGELOG、ROADMAP、代码、测试报告、CI 和实际安装包进行最终一致性审计”），没有编号 47。为保留原文并形成可逐项勾选的 48 行验收表，本报告将第十二领域拆为两项：**47（文档 / 代码 / 测试 / CI 对账）** 与 **48（实际安装包 / 发布候选对账）**，不新增任何功能要求。

## 1. 结论摘要

### 1.1 核心结论

- **Round24 已关闭的 P0 仍成立**：`main` 与 `origin/main` 同步；第二批整改 `ad7f963`、`a7bc459`、`aead2e3` 均在主线祖先链；CI #46 为托管 runner 容量问题；README/CHANGELOG/ROADMAP/TEST_REPORT/TEST_HISTORY 当前测试口径统一为 **622 项（621 通过 + 1 项 Windows-only 跳过）**。
- **48 项中已有 36 项通过、11 项部分通过、1 项阻塞**；另有 1 项跨领域 P0 缺口（归入第 12 项）需要在第一批整改。
- **唯一未收口的 P0（P0-1）**：数据恢复中心缺少“恢复前独立安全快照”，且修复写入 `_atomicReplaceBytes` / `_writeJsonAtomically` 仍是先删除目标再改名，存在进程崩溃窗口。其他 P0 项（数据模型、序列化、版本迁移、并发写入、恢复优先级、损坏保护、`.cdbak` 安全、媒体生命周期、状态缓存、日期语义）均有实现与自动化测试证据。
- **主要 P1 缺口**：移动端导出系统分享入口/原生回读校验/大文件与中断专项测试；Android 闹钟与通知缺少原生自动化测试和真机证据；Kotlin/ArkTS 运行时契约对拍、Wear OS 编译运行、官方 HarmonyOS SDK/真机验收阻塞；性能基准缺 2,000 条归档尺度、真实墙钟长时间 soak 与真机 PSS/Dart Heap/Native Heap。
- **当前本地基线（Round25 重新实测）**：`dart format` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量测试 **622 项：621 通过 + 1 项 Windows-only 跳过**；覆盖率门槛通过；共享契约、兼容向量与架构审计通过。
- **发布候选结论：暂不具备正式 RC 发布条件（No-Go）**。应先完成 P0-1，再按依赖顺序推进 P1；正式签名、真机验收、官方 HarmonyOS/Wear OS 环境、GitHub 私密漏洞报告启用仍未关闭。

### 1.2 48 项状态统计

| 状态 | 数量 | 含义 |
|---|---:|---|
| 通过 | 36 | 已有代码、自动化测试/契约或审计证据；平台运行限制在对应条目标注 |
| 部分通过 | 11 | 核心已实现或主机侧通过，但存在明确缺口、测试缺口或环境阻塞 |
| 阻塞 | 1 | 第 48 项：正式标签发布、签名安装包与发布候选产物验收尚未执行 |
| 合计 | 48 | — |

## 2. 远端对账与 CI 完整结果

### 2.1 Git / 审计基线

| 项目 | 实测结果 |
|---|---|
| 分支同步 | `git fetch origin main` 后 `HEAD = origin/main = 7fc74e1`，工作区干净，90 个提交 |
| 远端统计（审计时） | Public；3 stars、0 forks、0 open issues/PR；`default_branch=main` |
| Round24 验证提交 CI | `8b83bd6`：Cross-platform run `52963378084` **8/8 success**；Data Contract run `52963378042` **success** |
| Round24 文档提交 CI | `7fc74e1`：Cross-platform run `52965391517` **8/8 success**；Data Contract run `52965391522` **success** |
| 本轮审计提交 CI | 提交 `b55d464`：Cross-platform run `52977821506` 第 1 次尝试 macOS job 因 `cdn.cocoapods.org` DNS 解析失败（环境网络）失败，其余 7 job 成功；**重跑 attempt 2 后 8/8 success**；Data Contract run `52977821451` **success**；最终文档提交 CI 见交付回复补记 |

### 2.2 历史 CI 失败结案（第 44 项）

审计时通过 GitHub API 核对全部工作流运行：共 **121 次**，其中 `failure` **29 次**、`cancelled` **4 次**。29 次失败可全部归类，当前 `main` 无未结失败：

| 分类 | 数量 | 结论与证据 |
|---|---:|---|
| 早期开发迭代（已进入主线祖先后被后续提交修复） | 19 | 2026-12-25～12-26 的初版/功能/CI 搭建提交（如 `0eb39dc`、`8376e82`、`f1c3784`、`3c9deff` 等），失败步骤为 format、测试、Android 调试构建或 macOS staging；均已被后续主线提交取代，当前基线 `7fc74e1` 的 CI 连续通过 |
| Cross-platform CI #46（`ff4e62c`，run `52442898962`） | 1 | **环境/容量问题**：仅 `macOS release build` 与 `iOS simulator build` 被取消，annotation 为 `The job was not acquired by Runner of type hosted even after multiple attempts`；其余 6 个 job 成功。后续 run `52462402239` 8/8 success 证明非代码问题 |
| `b403da3`（run `52868028435`） | 1 | **文档守卫触发的真实失败**：README 第 22 行写入模板占位标识字面量，触发 `tooling_config_test.dart` 的扫描断言；`3b1e6d3` 改写该句后主线 CI 恢复通过。该结论此前未在 Round17 报告中单列，本轮补记 |
| 依赖升级 PR / 历史分支提交（非 `main` 祖先） | 8 | 包括 `crypto`、`actions/cache`、`launch_at_startup 0.6.0`、`archive 4.8.3` 等依赖 PR：`launch_at_startup 0.6.0` 要求 Dart `^3.14.0` 导致依赖求解失败（PR 关闭并忽略 minor/major）；`archive 4.8.3` 的 `ArchiveLimitException` 已由主线 `4ff42fb` 适配并关闭 PR；其余依赖 PR 已合并/关闭 |
| 依赖 PR 重新分组/关闭产生的取消（`cancelled`，不计入 failure） | 4 | `52863420341`、`52747988692`、`51945580016`、`51931790519`，对应 PR 变更/关闭时的重复触发取消 |

- **审计快照之后新增的 1 次失败（已结案）**：Round25 审计提交 `b55d464` 的 Cross-platform run `52977821506` 第 1 次尝试中，仅 `macOS release build` 在 `pod install` 阶段失败：`fatal: unable to access 'https://cdn.cocoapods.org/': Could not resolve host: cdn.cocoapods.org`；其余 7 个 job 成功。该失败发生在 macOS 托管 runner 访问 CocoaPods CDN 的网络/DNS 解析，不是代码、依赖锁定或测试失败；通过 GitHub API `rerun-failed-jobs` 重跑后 attempt 2 **8/8 success**，无需修改代码或 workflow。
- 依赖安全审计与 `actions` SHA 固定继续由 CI `dependency-audit` job 和 `tooling_config_test.dart` 守护；OSV-Scanner 版本、校验和与锁文件扫描见 `.github/actions/dependency-audit/action.yml`。
- 仍存在的仓库设置项：GitHub `private-vulnerability-reporting` API 仍返回 `{"enabled":false}`；仓库 API 显示 `dependabot_security_updates.status=disabled`（版本更新 PR 与 OSV 扫描正常）。这两项列入 P2-4 发布前处理，不属于 CI 失败。

### 2.3 Round25 提交与 CI 结果

| 提交 | 内容 | Cross-platform CI | Data Contract CI |
|---|---|---|---|
| `b55d464` | Round25 审计报告与文档对账（attempt 1：macOS CocoaPods CDN DNS 失败，其余 7 job 成功；attempt 2：8/8 success） | run `52977821506`（attempt 2 **8/8 success**） | run `52977821451` **success** |
| 最终文档提交 | 记录 `b55d464` CI 结果 | 推送后由交付回复给出最终 run | 推送后由交付回复给出最终 run |

## 3. 48 项逐项验收表

> 状态说明：**通过** = 有代码 + 自动化测试/契约/实测证据；**部分通过** = 已有实现或主机侧证据，但仍有缺口/测试缺口/设备阻塞；**阻塞** = 当前环境无法完成正式验收。表中路径均相对于仓库根目录。

| 编号 | 审计领域与检查项 | 状态 | 证据（代码 / 测试 / 命令） | 结论与未完成项 |
|---:|---|---|---|---|
| 1 | 一、数据架构：字段约束、默认值、空值与兼容性 | 通过 | `lib/features/countdowns/domain/countdown_event.dart`；`test/features/countdowns/domain/countdown_event_test.dart`（21 项）；`test/migration/legacy_upgrade_compatibility_test.dart` | 字段校验、默认值、旧数据兼容均有测试；未知字段/缺失字段按显式规则处理 |
| 2 | 一、数据架构：JSON 序列化与反序列化一致性 | 通过 | `lib/features/countdowns/data/countdown_store_codec.dart`；`countdown_event_test.dart`；`test/features/countdowns/data/countdown_repository_test.dart`（35 项） | 规范 JSON + SHA-256 摘要与往返测试通过；无效/篡改文件安全失败 |
| 3 | 一、数据架构：schemaVersion 升级、降级与旧版本迁移 | 通过 | `countdown_store_codec.dart`（强制 schemaVersion 2）；`test/features/countdowns/data/data_compatibility_matrix_test.dart`（5 项）；`legacy_upgrade_compatibility_test.dart`；`docs/UPGRADE_MIGRATION.md` | 支持 v1 读入并原位升级为 v2、v1 禁止携带 integrity、未来未知版本拒绝覆盖；不提供自动降级，策略已文档化并有测试 |
| 4 | 一、数据架构：并发写入、写入冲突与异常中断 | 通过 | `countdown_repository_test.dart`；`test/features/countdowns/data/countdown_repository_concurrency_test.dart`（4 项）；`countdown_controller_concurrency_test.dart`（5 项） | 25 个重叠保存串行保留最后版本；交错读写无部分版本；中断临时文件恢复；控制器在途保存不丢 |
| 5 | 一、数据架构：主文件、备份文件、临时文件恢复优先级 | 通过 | `countdown_repository_test.dart`（35 项）；`data_health_check_test.dart`（16 项）；`data_health_repair_test.dart`（14 项） | 主文件、`.bak`、`.tmp`、`backups/*.json` 探测顺序与恢复源选择有测试；修复前会拒绝使用不通过探测的源 |
| 6 | 一、数据架构：损坏文件保护，避免错误恢复覆盖有效数据 | 通过 | `countdown_repository_test.dart`；`data_health_repair_test.dart`；`data_health_repair_ui_test.dart`（4 项）；`test/platform/atomic_file_cleanup_test.dart` | 保留 `.corrupt.N` 归档、主备同损坏处理、同大小/mtime 篡改检测、外部覆盖拒绝均通过 |
| 7 | 二、备份恢复：`.cdbak` ZIP 结构与中央目录解析 | 通过 | `lib/features/countdowns/data/full_backup.dart`（EOCD/中央目录/ZIP64/分卷预检）；`test/features/countdowns/data/full_backup_test.dart`（30 项）；`docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md` P1-3 | 中央目录越界/过大/声明条目不符/分卷/ZIP64/截断/随机字节均明确拒绝 |
| 8 | 二、备份恢复：文件数量、单文件大小与总解压大小限制 | 通过 | `full_backup.dart:22-29`（5000 条目、中央目录 4 MiB、总解压 512 MiB、单 JSON 20 MiB、封面/背景 10 MiB）；`full_backup_test.dart` | 声明条目与解压后累计双检查；重复条目、多条目累计超限、假声明大小均有测试 |
| 9 | 二、备份恢复：CRC32、SHA-256、文件长度与实际内容一致性 | 通过 | `full_backup.dart`（CRC/条目校验/清单摘要）；`full_backup_test.dart`；`countdown_repository_test.dart` | CRC 不匹配、长度/内容不一致拒绝；导入后回读与回滚测试通过 |
| 10 | 二、备份恢复：重复条目、路径穿越、符号链接与压缩方式 | 通过 | `full_backup.dart`（路径边界、条目类型、compression method 校验）；`full_backup_test.dart` | 重复条目、`..`/绝对路径/符号链接/不支持的压缩方式全部拒绝 |
| 11 | 二、备份恢复：导入失败、恢复失败与磁盘空间不足时的事务回滚 | 通过（异常注入） | `full_backup_test.dart`：事务日志写失败、提交后回读失败、资源写成功但 JSON 提交失败、清理失败警告、暂存失败清理、异常退出恢复；`data_health_repair_test.dart` | 失败路径均验证不破坏旧数据；**直接 ENOSPC/磁盘写满注入未单列**，见 P2-3（建议补故障注入，不把异常注入冒充真实磁盘满） |
| 12 | 二、备份恢复：统一数据恢复中心（健康状态、恢复预览、恢复前快照、恢复日志） | 部分通过 | 已实现：`lib/features/countdowns/presentation/countdown_data_health_dialog.dart:255-351`、`data_health_repair.dart:217-376,490-815,985-1045`、`data_health_check.dart`；测试 18 项（14 服务 + 4 UI） | **P0-1**：缺少恢复前独立安全快照（当前仅内存 `originals:542` + `.corrupt` 归档 `:625-630`）；`_atomicReplaceBytes` / `_writeJsonAtomically` 先删后改名（`:1055-1088`）；修复历史无 UI 查看/导出入口（P2-2） |
| 13 | 三、媒体资源：封面/音频/背景资源引用生命周期 | 通过 | `test/features/countdowns/data/audio_resource_lifecycle_test.dart`（4 项）；`cover_image_store_test.dart`（9 项）；`audio_file_store_test.dart`（5 项）；`media_file_checks_test.dart`（3 项） | 共享音频/封面的引用保持、外部删除/移动/同名替换有测试；资源 ID 路径安全、原子覆盖与 10 MiB 限制通过 |
| 14 | 三、媒体资源：事件删除后媒体文件清理 | 通过 | `audio_resource_lifecycle_test.dart`；`countdown_resource_cleanup_test.dart`（5 项）；`orphan_resource_scanner_test.dart`（4 项）；`countdown_delete_undo_test.dart` | 删除后孤儿音频/封面清理、撤销恢复字节与提示条失效令牌均有测试 |
| 15 | 三、媒体资源：导入备份后媒体引用仍有效 | 通过 | `full_backup_test.dart`（v2 模块恢复与资源往返）；`legacy_upgrade_compatibility_test.dart`；`audio_resource_lifecycle_test.dart` | 完整备份恢复后引用与旧文件清理测试通过 |
| 16 | 三、媒体资源：缺失/损坏/格式不支持时的降级 | 通过 | `media_file_checks_test.dart`（missing/empty/corrupt/valid 魔数与缓存）；`audio_resource_lifecycle_test.dart`；`startup_media_check` 相关测试；`bundled_sound_catalog_test.dart` | 启动扫描不阻塞；缺失/损坏音频可回退静音或本地导入；旧曲库已清零，仅保留 `sample_chime.wav` |
| 17 | 四、状态与并发：CountdownController 通知与缓存失效 | 通过 | `test/features/countdowns/application/countdown_sort_cache_test.dart`（7 项）；`countdown_controller_test.dart`；`event_lifecycle_test.dart` | 时钟回退、跨日、UTC/时区签名变化均触发重算；状态缓存有 7 项测试 |
| 18 | 四、状态与并发：排序、搜索、筛选与计时刷新一致性 | 通过 | `countdown_sort_cache_test.dart`；`test/features/countdowns/domain/countdown_tick_index_test.dart`（4 项，含 50k 二分查找）；`countdown_milestones_test.dart`、`countdown_notes_and_duplicate_test.dart` | 排序/搜索/筛选/计时索引一致性与 2000 条排序预算通过 |
| 19 | 四、状态与并发：页面销毁后异步任务生命周期 | 通过 | `countdown_controller_concurrency_test.dart`（5 项）；`test/features/countdowns/presentation/countdown_runtime_resources_test.dart`（50 次进页/退页释放）；`countdown_audio_session_test.dart`（50 次快速切歌） | 销毁时在途保存仍提交且无晚到 UI 通知；页面资源、音频会话与定时器释放测试通过（主机） |
| 20 | 四、状态与并发：重复订阅、监听器释放与并发写覆盖 | 通过 | `countdown_controller_concurrency_test.dart`；`countdown_repository_concurrency_test.dart`；`countdown_runtime_resources_test.dart`；`countdown_audio_session_test.dart` | 25 个并发保存/新增、重复订阅释放与导入 epoch 拒绝旧编辑均通过 |
| 21 | 四、状态与并发：系统时间、时区、前后台切换后的状态更新 | 部分通过 | 时间/时区/时钟回退：`countdown_sort_cache_test.dart`、`countdown_date_boundaries_test.dart`；生命周期回调：`lib/app/app.dart:403`、`countdown_home_screen.dart:312`；`test/` 未检出 `AppLifecycleState`/`handleAppLifecycleStateChanged` 直接测试 | **P2-1**：恢复前台重新对时、Android 后台停 tick、回到前台补计时/音频检查缺少直接 Widget 生命周期回归测试 |
| 22 | 五、日期时间：闰年、月末、跨年与夏令时边界 | 通过 | `test/features/countdowns/domain/countdown_date_boundaries_test.dart`（17 项）；`countdown_progress_calendar_test.dart`（8 项） | 2000/2100 闰年、月末钳制、2 月 29 日年重复、跨年周/年重复、23/25 小时 DST 全天事件均通过 |
| 23 | 五、日期时间：全天事件与定时事件区别 | 通过 | `countdown_date_boundaries_test.dart`；`countdown_tick_index_test.dart`；`countdown_event_test.dart` | 全天与定时事件的午夜边界、isCompletedAt 与计时索引一致 |
| 24 | 五、日期时间：重复规则跨平台解析一致性 | 部分通过 | `shared_contracts/scripts/verify_contracts.py`（9 valid / 8 invalid）、`verify_compat_vectors.py`（15 checks）、`harmony_app/scripts/verify_compat_vectors.mjs`（16 checks）；`test/contracts/` 12 项；ROADMAP 第二阶段 | Dart/Python/JS-ArkTS 向量一致；**Kotlin 侧 `run_compat_lab.py` 为 `not-run`**，Kotlin/ArkTS 运行时对拍需 JDK 17/Android SDK/设备（P1-3） |
| 25 | 五、日期时间：日期精度、时间戳精度与时区转换 | 通过 | `countdown_event_test.dart`（时区偏移导入归一化）；`countdown_store_codec.dart`；`countdown_sort_cache_test.dart`；`shared_contracts/schemas` 与兼容向量 | Dart 侧时区/UTC/精度与 JSON 往返通过；原生平台执行边界归入第 43 项 |
| 26 | 六、性能与内存：2,000 / 10,000 / 50,000 条统一基准 | 部分通过 | `docs/benchmarks/round14/{event_stress_benchmark,memory_curve,widget_stress_benchmark,backup_roundtrip}.*`（1k/10k/25k/50k）；`countdown_sort_cache_test.dart` 含 2,000 条预算；`tool/benchmarks/run_isolated_benchmarks.dart` 默认尺度含 2000 | **缺口**：归档矩阵为 1k/10k/25k/50k，**2,000 条没有同口径归档报告**；建议补 2k 独立进程采样（P1-4） |
| 27 | 六、性能与内存：冷/热启动、搜索、排序、滚动、编辑 | 通过（主机） | `docs/benchmarks/round14/widget_stress_benchmark.md`；`event_stress_benchmark.md`；`docs/benchmarks/round14/regression_gate.md`（对比 Round10 38/38 通过） | 主机隔离进程覆盖首帧、滚动、切月、排序、搜索、编辑开合与重建次数；Widget 为软件测试渲染器，不代表真机 GPU/帧率 |
| 28 | 六、性能与内存：长时间运行后内存增长 | 部分通过 | `docs/benchmarks/round14/memory_curve.md`（1k/10k/25k/50k RSS 曲线）；`tool/soak/memory_growth_soak_test.dart`；`docs/MAINTENANCE_REPORT_2026-12-29_ROUND6.md`（30/60 分钟 fake-clock 加速 soak） | 主机侧曲线与加速 soak 通过；**真实墙钟 30/60 分钟主机/真机与 24 小时真机 PSS/Dart Heap/Native Heap 未执行**（P1-4） |
| 29 | 六、性能与内存：图片解码、音频播放、缓存清理与资源释放 | 通过（主机） | `countdown_runtime_resources_test.dart`（50 次）；`countdown_audio_session_test.dart`（50 次切歌）；`cover_image_store_test.dart`；`audio_file_store_test.dart`；`test/app/extreme_transparency_regression_test.dart` | 缓存上限、单播放器会话、页面释放与旧音频慢加载不阻塞新曲通过；真机长时释放仍归第 28 项 |
| 30 | 六、性能与内存：动画密集页面帧耗时与重复构建 | 部分通过 | `test/app/performance_diagnostics_test.dart`（5 项）、`performance_diagnostics_integration_test.dart`、`performance_diagnostics_page_test.dart`；诊断中心环形帧缓冲/重建计数/JSON 导出 | 主机诊断与重建计数测试通过；**无 GPU 软件渲染器，真机动画帧耗时/P95 未验证**（P1-4） |
| 31 | 七、UI 与交互：关键页面 Golden 测试 | 通过 | `test/visual/device_golden_test.dart`（16 项）；`test/visual/goldens/` 16 张 PNG；`countdown_ui_stability_test.dart` | 手机、平板/宽直板、双折/三折、低高度横屏、月历、编辑、键盘、概览、宠物、主题、减少动画、密集列表、1.3 倍字体均有基线 |
| 32 | 七、UI 与交互：手机、平板、折叠屏、三面板与低高度横屏 | 通过（主机） | `device_golden_test.dart` 16 项；`test/app/responsive_layout_test.dart`；`foldable_capability_test.dart`；`adaptive_device_platform_test.dart`；`device_capability_arbiter_test.dart` | 主机布局决策与 Golden 通过；真实折叠铰链/多窗口设备验收仍 blocked（第 43 项） |
| 33 | 七、UI 与交互：键盘弹出、窗口缩放与横竖屏切换 | 通过（主机） | `device_golden_test.dart`（`phone_editor_keyboard_390x844`、手机横竖、宽直板横竖、大折叠/三折）；`device_capability_keyboard_test.dart`；`responsive_layout_test.dart` | 键盘 inset 与形态切换有 Golden/单测；真机输入法、自由窗口缩放未实测 |
| 34 | 七、UI 与交互：减少动画、无障碍语义、字体缩放与触控反馈 | 部分通过 | `device_golden_test.dart`（`reduced_motion_home`、`accessibility_text_scale_1_3`）；`test/app/glass_motion_test.dart`；`first_run_onboarding_test.dart`（语义）；`interaction_effects_test.dart`；`unified_design_tokens_test.dart` | 自动化覆盖减少动画、首启/时钟语义、1.3 倍字体与触控动效；**VoiceOver/TalkBack、键盘全程、高对比与 1.3 倍以上全页面真机验收 blocked** |
| 35 | 八、宠物系统：成长数据与倒数日事件数据解耦 | 通过 | `test/features/pet/application/pet_controller_test.dart`（16 项）；`test/features/pet/presentation/cross_module_reward_consistency_test.dart`（2 项）；`pet_repository_test.dart`（8 项） | 独立宠物文件/模块；跨模块删除与奖励一致性测试通过 |
| 36 | 八、宠物系统：奖励重复触发、状态恢复与离线时间变化 | 通过 | `pet_controller_test.dart`；`pet_completion_reward_batch_test.dart`（2 项）；`cross_module_reward_consistency_test.dart` | 奖励幂等、批量奖励单次保存、失败不部分提交、重复/启动并发、恢复备份排空队列均有测试 |
| 37 | 八、宠物系统：宠物状态损坏时不影响核心事件数据 | 通过 | `pet_error_handling_test.dart`（5 项）；`pet_repository_test.dart`；`data_health_repair_test.dart`；`full_backup_test.dart` v2 异常恢复 | 宠物损坏/保存失败不阻塞倒数日读写；完整备份恢复失败回滚测试通过 |
| 38 | 九、提醒与后台：Android AlarmManager、通知权限、前台服务与重启恢复 | 部分通过 | `android/app/src/main/kotlin/.../CountdownAlarmScheduler.kt`（`setExactAndAllowWhileIdle`/回退、持久 registry、`canScheduleExactAlarms`）；`CountdownAlarmReceiver.kt`；`CountdownNotification.kt`；`CountdownSoundService.kt`；`AndroidManifest.xml`（POST_NOTIFICATIONS、SCHEDULE_EXACT_ALARM、RECEIVE_BOOT_COMPLETED、WAKE_LOCK、前台服务、BOOT/TIME_SET/TIMEZONE/MY_PACKAGE_REPLACED receiver）；`lib/platform/android_countdown_alarm_bridge.dart`；`docs/PLATFORM_ACCEPTANCE.md` AND-02/AND6-05 | 实现齐全但**无 Android JVM/Robolectric/仪器化测试，无模拟器/真机**；`android_countdown_alarm_bridge.dart` 行覆盖率仅 4.65%；真机权限/重启/厂商省电验收 blocked（P1-2） |
| 39 | 九、提醒与后台：通知重复/过期/取消/时区变化与平台边界 | 部分通过 | `CountdownAlarmPayload.kt`（notificationId）；`CountdownAlarmReceiver.kt`（取消全部活动通知）；`CountdownSystemEventReceiver` 处理 TIME_SET/TIMEZONE_CHANGED/BOOT；`docs/PLATFORM_COMPATIBILITY.md`（Android 权限与限制）；README/平台验收说明其他平台无系统级后台通知 | 设备无关副作用无法在 Linux 主机验证；iOS/桌面/HarmonyOS 未声明系统级后台通知的边界已文档化；Android 重复/过期/取消/时区需真机证据（P1-2） |
| 40 | 十、跨平台架构：Flutter/HarmonyOS/Wear OS 共享数据契约 | 通过 | `shared_contracts/scripts/verify_contracts.py`（PASS：Schema 对齐，9 valid/8 invalid）；`verify_compat_vectors.py`（15 checks）；`verify_compat_vectors.mjs`（16 checks）；`test/contracts/`（shared_data_contract、cross_language_compat、design_tokens_contract）；`shared_contracts/contracts/platform-contract.json` | 共享契约静态与跨语言向量一致；原生运行时执行缺口见第 24/43 项 |
| 41 | 十、跨平台架构：平台专属代码隔离与依赖 | 通过 | `dart tool/audit/architecture_audit.dart`：75 文件 / 215 imports / **0 违规** / 2 已知循环 / 0 新增循环；`docs/ARCHITECTURE_DEPENDENCIES.md`；`test/tooling/architecture_rules_test.dart` | 分层依赖审计通过；平台桥接由条件导入/平台包隔离 |
| 42 | 十、跨平台架构：五平台包标识、存储目录、权限与资源路径 | 通过（静态） | `test/tooling_config_test.dart`（Android/iOS/macOS/Linux/Windows/Harmony 标识守卫）；`android/app/build.gradle.kts`；`ios/Runner.xcodeproj/project.pbxproj`；`macos/Runner/Configs/AppInfo.xcconfig`；`linux/CMakeLists.txt`；`windows/runner/Runner.rc`；`docs/PLATFORM_COMPATIBILITY.md` | 正式标识统一：`io.github.hailingudhhd.countdown_days`（Android/Linux/Windows/Harmony）与 `io.github.hailingudhhd.countdownDays`（iOS/macOS）；旧模板标识在受版本控制扫描范围清零；实际权限弹窗/存储路径仍随真机验收 |
| 43 | 十、跨平台架构：源码/编译/模拟器/真机四级验收矩阵 | 部分通过 | `ROADMAP.md` 第三阶段矩阵；`docs/PLATFORM_ACCEPTANCE.md`；`docs/evidence/runtime/host-vm-2026-12-30/manifest.json`（5 平台 blocked）；`.github/workflows/ci.yml` 五平台 L1 | Flutter 五平台 L1 CI 构建通过；**L2/L3 模拟器/真机验收全部 blocked**；Wear OS 编译/模拟器 blocked；HarmonyOS 仅 OpenHarmony 公共 SDK 未签名 HAP 预检（P1-3） |
| 44 | 十一、CI 与供应链：CI #46 及全部历史失败结论 | 通过 | GitHub API 审计：121 次运行、29 failure、4 cancelled；`docs/ROUND17_RELEASE_CLOSEOUT.md`；`docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md` §2.2；本报告 §2.2 | #46 为 runner 未分配（环境）；`b403da3` 为 README 字面量触发守卫并由 `3b1e6d3` 修复；依赖 PR 与早期开发失败均已关闭/取代；当前 main 无未结失败 |
| 45 | 十一、CI 与供应链：依赖锁定、漏洞扫描、Action 固定与可复现构建 | 通过 | `pubspec.lock` 已跟踪；`toolchain_versions.json`；`.github/actions/setup-toolchain`；`.github/actions/dependency-audit/action.yml`（OSV-Scanner 固定版本 + SHA256 校验 + `pubspec.lock` 扫描）；`.github/workflows/ci.yml`/`data-contract.yml` 所有 `uses:` 40 位 SHA 固定；`test/tooling_config_test.dart` | 锁文件、工具链固定、OSV 审计与 Action SHA 固定通过；仓库设置中 `dependabot_security_updates=disabled`，建议启用（P2-4），但 OSV 常规审计已覆盖 |
| 46 | 十一、CI 与供应链：Release 签名、安装包完整性、许可证与漏洞报告渠道 | 部分通过 | `LICENSE`、`SECURITY.md`、`THIRD_PARTY_NOTICES`、`assets/licenses/AUDIO-NOTICES.md`；`tool/release_check.dart`、`tool/release_manifest.dart`；`.github/workflows/release.yml`（版本/清单/SHA256SUMS）；`docs/RELEASE_CHECKLIST.md`；`docs/ANDROID_RELEASE_SIGNING.md` | 发布流程与清单工具已就绪；**Android 无 key 时回退 debug 签名、iOS/macOS 未签名未公证、Windows 代码签名缺失、GitHub 私密漏洞报告 disabled、semantic tag/Release 未触发**；正式发布阻塞 |
| 47 | 十二、文档与发布：README/CHANGELOG/ROADMAP/代码/测试/CI 对账 | 通过 | `README.md`、`CHANGELOG.md`、`ROADMAP.md`、`docs/TEST_REPORT.md`、`docs/TEST_HISTORY.md`、`docs/PROJECT_HISTORY.md`、本报告；`test/tooling_config_test.dart` 文档基线守卫 | 测试基线 622 项、覆盖率、当前 CI 与 Round25 审计入口已统一；`dart format`/`analyze`/全量测试/契约/架构审计通过；旧内置曲库与占位包标识仍在文档/配置扫描中保持清零 |
| 48 | 十二、文档与发布：实际安装包与发布候选产物对账 | 阻塞 | `docs/RELEASE_CHECKLIST.md` §4/§10；`gh release list` 为空；CI 仅产 L1 临时 artifacts；`docs/PLATFORM_ACCEPTANCE.md`；`docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 仍记录 Round14 的 591 项/86.55% 历史基线 | **没有正式签名安装包、标签 Release 或真机安装验证**；展示 PDF 基线过期（P2-4）；正式 RC 发布判定 **No-Go** |

## 4. P0 / P1 / P2 统一问题清单与分批顺序

### 4.1 P0（必须先完成）

| 编号 | 对应项 | 性质 | 问题与证据 | 影响范围 | 整改验收标准 |
|---|---|---|---|---|---|
| P0-1 | #12（关联 #4/#5/#6/#11） | 已证实功能缺口 + 潜在数据风险 | ① 数据恢复执行前没有独立安全快照：当前只把原目标字节放在内存 `originals`（`data_health_repair.dart:542`）并归档 `.corrupt`（`:625-630`），没有 `backups/pre-repair-<taskId>.json` 一类落盘快照；若修复中崩溃且原文件本身损坏，只能依赖 `.bak` 或外部备份。② `_atomicReplaceBytes` 与 `_writeJsonAtomically` 先 `target.delete()` 再 `temporary.rename()`（`:1055-1088`），存在删后改名失败/掉电窗口 | 主数据、备份、修复日志/历史 | 修改前落盘安全快照（含任务 ID、SHA-256、来源路径）并写事务日志；快照写入失败必须拒绝修复；修复成功也保留快照并按有界轮转；把先删后改名改为不产生“目标缺失窗口”的替换语义；新增“快照失败拒绝修复”“崩溃点注入后可恢复原数据”“回滚/成功均保留快照”的自动化测试；本地全量 + 远端 CI 通过 |

> 除 P0-1 外，本轮未发现新的 P0 代码缺陷；Round24 已确认的第二批整改、CI #46 复盘与文档口径收口继续成立。

### 4.2 P1（P0 完成后再按顺序推进，每批独立提交）

| 编号 | 对应项 | 性质 | 问题与证据 | 验收标准 |
|---|---|---|---|---|
| P1-1 | 前轮清单“移动端导出体验”（Round24 P1-2；本表 #43 平台体验相关） | 已证实缺口 + 真机阻塞 | `lib/platform/mobile_file_export.dart:13-33` 只有 `saveFile`，无系统分享入口；`MainActivity.kt:182-186` 写入/`flush` 后无回读长度/SHA-256；`AppDelegate.swift:119-123` 仅依赖回调成功标记；`test/platform/mobile_file_export_test.dart` 只覆盖通道/取消/错误/名称/文案，缺大文件与中断测试 | 增加 Android `ACTION_SEND`/iOS `UIActivityViewController` 分享入口与明确导出位置；原生写入后回读完整性校验并返回可核验结果；新增 10 MiB 级大文件、空/中断/URI 失效/回调丢失测试；Dart 测试 + CI 通过；真机点按另列 blocked 证据 |
| P1-2 | #38、#39 | 测试缺口 + 真机阻塞 | Android 闹钟/通知/前台服务/重启重排代码齐全，但 `test/` 无 `AlarmManager`/通知相关测试（`android_countdown_alarm_bridge.dart` 覆盖率 4.65%）；`PLATFORM_ACCEPTANCE.md` AND-02/AND6-05 为未验证 | 增加 Android JVM/Robolectric 或仪器化测试覆盖调度/回退、取消、重启/时间/时区重排、通知 ID 去重、权限拒绝降级；在带 Android SDK 的模拟器完成 AND-02/AND6-05 并归档证据；在此之前不写成已适配完成 |
| P1-3 | #24、#40、#43 | 环境阻塞 | `run_compat_lab.py` Kotlin 为 `not-run`；Wear OS 无 JDK 17/Android SDK 未编译未运行；HarmonyOS 仅 OpenHarmony 公共 SDK 未签名 HAP 预检，官方 SDK/签名/Stage/通知/AVPlayer/`.cdbak` 未执行；五平台 L2/L3 全部 blocked | 在具备 JDK17/Android SDK、Xcode/macOS、Windows、GTK3 主机、官方 HarmonyOS SDK 的环境依次补：Kotlin/ArkTS 运行时向量 → Wear 编译/模拟器 → HarmonyOS 官方编译/签名/真机 → Flutter 五平台四级矩阵逐项签名证据；缺环境项保持 blocked |
| P1-4 | #26、#28、#30 | 测试/基线缺口 | 归档基准缺 2,000 条；真实墙钟 30/60 分钟 soak 与 24 小时真机 PSS/Dart Heap/Native Heap 未执行；动画帧耗时只有主机软件渲染器诊断 | 补 2k 独立进程事件/内存/P95 采样并归档；提供 2k/10k/50k 对照表和回归阈值；在目标设备执行真实墙钟 soak/内存分项/帧耗时并归档；不修改热路径时同步说明沿用哪些基线 |

### 4.3 P2（长期质量与发布整理）

| 编号 | 对应项 | 性质 | 问题与证据 | 验收标准 |
|---|---|---|---|---|
| P2-1 | #21 | 测试缺口 | `lib/app/app.dart:403`、`countdown_home_screen.dart:312` 实现 `didChangeAppLifecycleState`（resumed 重新对时/补计时/Android 同步提醒，后台释放图片缓存/停音频或停 ticker），但 `test/` 未直接引用 `AppLifecycleState`/`handleAppLifecycleStateChanged` | 新增 Widget 生命周期测试：resumed 刷新时间并重排刷新、Android paused 停 ticker、后台释放缓存/停音频、非 Android 不被误跳过；全量回归通过 |
| P2-2 | #12 配套 | 可用性缺口 | `_recordHistory` 写 JSON 历史并限制条数（`data_health_repair.dart:985-1045`），修复结果仅展示日志路径，应用内不能查看/导出完整恢复历史 | 提供只读历史查看与导出入口（JSON/可读摘要），并补 UI 测试；不替代 P0-1 的落盘安全快照 |
| P2-3 | #11 | 测试缺口 | `full_backup_test.dart` 用异常注入覆盖事务日志失败、提交后回读失败、资源写失败、清理/暂存失败与中断恢复，但没有直接模拟 ENOSPC/磁盘写满 | 增加可注入的 ENOSPC/写满失败点测试导入/恢复/备份轮转路径，断言旧数据与资源不变、`.tmp` 清理且错误可读 |
| P2-4 | #46、#48 | 发布/文档债务 | GitHub `private-vulnerability-reporting.enabled=false`、`dependabot_security_updates=disabled`；`docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 仍引用 Round14 的 591 项 / 86.55% / CI `52727119801`；`docs/ROUND17_RELEASE_CLOSEOUT.md` 未单列 `b403da3` 失败结论（本报告 §2.2 已补） | 启用私密漏洞报告与 Dependabot 安全更新并复核 API；RC 前用当前 622 项/86.63% 基线重生成展示 PDF 并核对文本；更新 RELEASE_CHECKLIST 备注与链接 |

### 4.4 分批执行顺序（禁止一次性改全部底层模块）

1. **第 1 批（P0-1）**：只改数据恢复安全快照 + 原子替换窗口，新增故障注入测试，单独 commit/diff，跑目标测试与全量回归，推远端核验 CI。
2. **第 2 批（P1-1）**：移动端导出分享与回读校验；如无真机环境，只完成代码/Dart 测试/CI，真机项保持 blocked。
3. **第 3 批（P1-2）**：Android 提醒原生测试；需要 Android SDK 环境，避免在无 SDK 主机上伪装通过。
4. **第 4 批（P1-3）**：跨平台契约与平台验收矩阵；按环境逐项补证，不改业务语义。
5. **第 5 批（P1-4）**：2k 基准、真实墙钟 soak、真机诊断；性能结果单独归档，不与功能提交混.
6. **第 6 批（P2）**：生命周期测试、恢复历史 UI、ENOSPC 注入、发布卫生与展示 PDF 更新。

## 5. 三个架构级检查

| 检查 | 结论 | 证据 | 残余风险 |
|---|---|---|---|
| A. 状态一致性（CountdownController / 缓存 / 持久化） | 通过（主机测试） | 25 个并发新增/保存、销毁时在途保存、恢复备份 epoch 拒绝旧编辑、导入排队、修复后 `reloadAfterRepair` 清错并 bump epoch（`countdown_controller_concurrency_test.dart`、`countdown_repository_concurrency_test.dart`）；排序缓存 7 项覆盖时钟/时区/UTC 切换 | 修复层写入窗口与恢复前快照缺口即 P0-1；不改变控制器主链路 |
| B. 异步生命周期（页面销毁、订阅释放、资源回收、并发写） | 通过（主机测试，缺生命周期 Widget 回归） | 50 次首页进入退出资源释放、50 次快速切歌、单播放器会话、重复订阅释放、控制器晚到通知抑制、并发保存串行；`countdown_runtime_resources_test.dart`、`countdown_audio_session_test.dart`、`countdown_controller_concurrency_test.dart` | P2-1：`AppLifecycleState` 回调无直接测试；Android 原生提醒生命周期需 P1-2 真机 |
| C. 跨平台契约（日期、时区、重复规则、毫秒精度、空值、版本迁移） | 通过（静态/跨语言向量；原生运行时阻塞） | `verify_contracts.py` 9 valid/8 invalid；`verify_compat_vectors.py` 15 checks；`verify_compat_vectors.mjs` 16 checks；`test/contracts` 12 项；`platform-contract.json` 固化 schemaVersion 2、重复规则、全天/定时时区、月末钳制、备份 formatVersion 2 限制；Kotlin `not-run` | P1-3：Kotlin/ArkTS 运行时与 Wear/HarmonyOS 真机未执行；文档与测试未写成已完成 |

## 6. 测试覆盖率与性能基准对比

### 6.1 本地验证结果（Round25 重新实测，Linux 主机 `vm`）

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式 | `dart format --output=none --set-exit-if-changed lib test tool` | 通过：184 文件 0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过：0 问题 |
| 全量测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | **622 项：621 通过 + 1 项 Windows-only 跳过**（耗时约 2 分 19 秒） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部门槛通过 |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS（9 valid / 8 invalid） |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS（15 checks） |
| 架构审计 | `dart tool/audit/architecture_audit.dart` | 75 文件 / 215 imports / 0 违规 / 2 已知循环 / 0 新增循环 |

### 6.2 覆盖率对比（Round24 → Round25）

| 分组 | 已覆盖 / 总行数 | 行覆盖率 | 最低要求 | Round24 | 结果 |
|---|---:|---:|---:|---:|---|
| 核心业务（领域模型 + 控制器） | 1088 / 1192 | 91.28% | 90% | 91.28% | 通过（持平） |
| 存储与文件读写 | 3037 / 3566 | 85.17% | 83% | 85.17% | 通过（持平） |
| JSON 导入导出链路 | 1617 / 1882 | 85.92% | 84% | 85.92% | 通过（持平） |
| 全部 `lib/` 代码 | 14585 / 16835 | 86.63% | 82% | 86.63% | 通过（持平） |

说明：本轮只改文档，未改 `lib/` 与 `test/`，所以行覆盖与 Round24 完全一致；`android_countdown_alarm_bridge.dart` 4.65%、`storage_directory.dart` 0/28 等平台/环境不可执行文件低覆盖，不代表对应平台已验收。

### 6.3 主机性能基准对比（Round14 归档，对比 Round10 基线 38/38 通过）

| 50,000 事件指标（主机） | Round10 基线 | Round14 当前 | 允许上限 | 结果 |
|---|---:|---:|---:|---|
| JSON 编码 P50 (ms) | 1183.811 | 1149.918 | 1568.954 | 通过 |
| JSON 解码 P50 (ms) | 1396.546 | 1357.187 | 1845.510 | 通过 |
| 仓库保存 P50 (ms) | 1950.194 | 1984.729 | 2565.252 | 通过 |
| 仓库加载 P50 (ms) | 1671.707 | 1671.216 | 2203.219 | 通过 |
| 控制器初始化 P50 (ms) | 1646.288 | 1665.193 | 2170.174 | 通过 |
| 冷排序 P50 (ms) | 80.799 | 115.538 | 135.039 | 通过 |
| 热排序 P50 (ms) | 0.014 | 0.012 | 30.018 | 通过 |
| 加载后 RSS (MB) | 351.800 | 304.800 | 447.160 | 通过 |
| Widget 冷启动首帧 (ms) | 2870.453 | 2929.425 | 3781.589 | 通过 |
| Widget 热态首帧 (ms) | 1313.682 | 1173.049 | 1757.787 | 通过 |
| 快速滚动 (ms) | 965.668 | 1116.376 | 1285.368 | 通过 |
| 滚动帧 P95 (ms) | 226.622 | 288.518 | 324.609 | 通过 |
| 搜索 (ms) / 重建 Element 数 | 677.556 / 2033 | 745.574 / 2033 | 910.823 / 3149.5 | 通过 |
| 编辑页开合 (ms) | 788.891 | 866.537 | 1055.558 | 通过 |
| 热态首页 RSS (MB) | 286.800 | 288.100 | 369.160 | 通过 |

- 内存曲线归档：`docs/benchmarks/round14/memory_curve.md`（1k/10k/25k/50k；搜索 P95 1.35/6.325/20.509/29.276 ms）；50k RSS 168–172 MB 量级为单进程曲线值，与事件基准进程口径不同，不直接横比。
- 完整备份往返（不含媒体）：1k 导出 101.1 ms / 导入 454.5 ms；10k 460.7 / 3021.9 ms；25k 1054.9 / 7615.7 ms；50k 2026.9 / **15329.2 ms**（复跑 17.1 s 为发布前观察项）。
- 缺口：2,000 条无归档尺度；所有数据为主机测试渲染器/主机进程，不是真机 PSS/帧耗时。

## 7. 验证矩阵（Flutter 五平台 + HarmonyOS + Wear OS）

| 目标 | 源码/静态 | 编译/L1 | 模拟器/桌面 L2 | 真机 L3/L4 | 备注 |
|---|---|---|---|---|---|
| Flutter（共享/主机） | 通过 | L0 测试/覆盖率通过 | — | — | Flutter 3.47.1 / Dart 3.13.1；L0 不等于平台运行 |
| Windows | 通过 | 通过（CI Release ZIP + installer） | 不适用（桌面） | 阻塞 | 历史 0.1.2 曾本机运行截图；当前 RC 的安装/升级/卸载/托盘/音频/权限未验收 |
| Android | 通过 | 通过（CI Release APK，无 key 回退 debug 签名） | 阻塞 | 阻塞 | 正式 keystore/签名校验、权限、闹钟/通知、后台与音频焦点未真机实测 |
| iOS | 通过 | 通过（CI simulator Debug 编译） | 阻塞（未启动模拟器） | 阻塞 | 无 Apple 签名/Provisioning Profile；未签名发布 |
| macOS | 通过 | 通过（CI Release `.app` ZIP） | 不适用（桌面） | 阻塞 | 未签名/未公证；沙盒保存对话框、原生通信未实测 |
| Linux | 通过 | 通过（CI Release `tar.gz`） | 阻塞（无 GTK3/clang++ 桌面环境） | 阻塞 | 当前主机缺桌面依赖，未在原生桌面启动 |
| Wear OS | 源码/向量存在 | 阻塞（无 JDK 17 / Android SDK） | 阻塞 | 阻塞 | 仅源码与契约；Gradle 编译、圆/方屏模拟器、表冠/离线缓存/配对同步未执行 |
| HarmonyOS | 源码/静态检查通过 | 仅 OpenHarmony 公共 SDK 未签名 HAP 预检 | 阻塞 | 阻塞 | 官方 HarmonyOS SDK 编译、HAP 签名安装、Stage 生命周期、通知、AVPlayer、折叠与 `.cdbak` 未执行 |

统一证据入口：`docs/PLATFORM_ACCEPTANCE.md`、`docs/PLATFORM_COMPATIBILITY.md`、`tool/verification/runtime_evidence.py`、`docs/evidence/runtime/host-vm-2026-12-30/manifest.json`（五平台 `blocked`）。

## 8. 实际修改文件、提交与 CI 记录

### 8.1 本轮实际修改的文件（仅文档，无业务代码/测试）

- `docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md`（本报告）
- `CHANGELOG.md`（追加 Round25 审计摘要）
- `ROADMAP.md`（最后更新与审计入口同步）
- `README.md`（当前验证/审计入口同步，保留 622 基线与旧曲库清零口径）
- `docs/TEST_REPORT.md`（当前更新说明与 Round25 报告链接；测试基线保持 622）
- `docs/TEST_HISTORY.md`（追加 Round25 审计行）
- `docs/PROJECT_HISTORY.md`（追加 Round25 条目）

未修改：`lib/**`、`test/**`、`android/**`、`ios/**`、`macos/**`、`linux/**`、`windows/**`、`harmony_app/**`、`wear_app/**`、`shared_contracts/**`、`.github/workflows/**`。

### 8.2 提交与 CI（推送后回填）

| 提交 | 说明 | Cross-platform CI | Data Contract CI |
|---|---|---|---|
| `b55d464` | Round25 审计报告与文档对账（首次 macOS job 因 CocoaPods CDN DNS 失败，其余 7 job 成功；重跑 attempt 2 全部成功） | run `52977821506`（attempt 2 **8/8 success**） | run `52977821451` **success** |
| 最终文档提交 | 记录 `b55d464` CI 结果 | 推送后由交付回复给出最终 run | 推送后由交付回复给出最终 run |

> 本轮审计结论不绑定未提交的本地修改；推送后以远端 CI 链接与最终 HEAD 为准。`b55d464` 的 attempt 1 macOS 失败属于 CocoaPods CDN DNS 解析环境问题，已由重跑 attempt 2 8/8 success 证实非代码缺陷，不修改 workflow 或代码。之前的 Round24 本地/远端证据仍见 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md`。

## 9. 未完成事项、验证限制与最终发布候选结论

### 9.1 未完成事项

- P0-1：恢复前独立安全快照、原子替换窗口（本轮按要求只审计，未改代码；下一轮第 1 批）。
- P1-1：移动端导出分享入口、原生回读校验、大文件/中断测试。
- P1-2：Android 闹钟/通知原生自动化测试与模拟器/真机验收。
- P1-3：Kotlin/ArkTS 运行时对拍、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、五平台 L2/L3/L4 矩阵。
- P1-4：2k 基线、真实墙钟 soak、真机 PSS/Dart Heap/Native Heap 与帧耗时。
- P2-1～P2-4：生命周期 Widget 回归、恢复历史 UI、ENOSPC 故障注入、发布卫生与展示 PDF 基线更新。

### 9.2 验证限制（不得误写为通过）

1. 本轮所有本地测试/覆盖率/主机基准均在 Linux 云主机 `vm`；不是 Android/iOS/Windows/macOS 真机或模拟器运行。
2. `flutter test` 的 1 项跳过是 Windows-only 低内存/Impeller 用例；未计为通过。
3. 覆盖率是 Flutter 主机行覆盖率；平台原生文件覆盖低只表示主机未执行，原生验收归第 38/39/43 项。
4. 远端 CI L1 构建只证明对应提交能编译/归档；不等于安装、启动、权限、音频、输入法或真机运行通过。
5. 50k 基准为共享主机隔离进程数据，Widget 为软件测试渲染器，不是真机帧时间/内存分项。
6. GitHub 私密漏洞报告当前 `enabled=false`，正式 Release 前必须由仓库管理员启用。

### 9.3 最终发布候选版本（RC）结论

**No-Go：当前 `7fc74e1` 及 Round25 审计文档提交不能标记为正式发布候选可发布版本。**

理由：P0-1 恢复安全快照与原子替换窗口未修复；Android 正式签名、Apple 签名/公证、Windows 代码签名未完成；五平台 L2/L3 真机/模拟器与 Wear/HarmonyOS 原生验收全部 blocked；真机性能/无障碍/内存分项未验收；GitHub 私密漏洞报告未启用；不存在已签名、可安装、可追溯的 RC 产物。可以对外表述为“通过主机 L0 工程质量审计与五平台 L1 构建的内部测试基线”，不得表述为“可发布、跨平台行为一致已验证”。

### 9.4 下一轮执行建议（直接交给代码模型）

- **先做第 1 批 P0-1**：只改 `data_health_repair.dart` 及其测试，新增安全快照文件、事务日志字段、原子替换实现，写 4 类测试（快照失败拒绝修复、修复中崩溃可从快照恢复、成功保留快照轮转、日志/历史原子写不丢目标）；跑定向 + 全量 `flutter test` / `analyze` / `format`，单独 commit + push 并附远端 CI 链接。
- P0-1 合并并 CI 通过后再依次做 P1-1 → P1-2 → P1-3 → P1-4；每批必须留下 commit、diff、针对性测试、回归测试、静态分析、覆盖率与 CI 链接；无真机环境时只标记 blocked，不降低验收标准。
- 发布候选前最后执行 `docs/RELEASE_CHECKLIST.md`、`docs/PLATFORM_ACCEPTANCE.md`、`tool/release_check.dart`、`tool/release_manifest.dart`，统一更新 README/CHANGELOG/ROADMAP/TEST_REPORT/TEST_HISTORY 与展示 PDF 后，再判定 Go/No-Go。

## 10. 交付物索引

| 交付要求 | 所在位置 |
|---|---|
| 全项目架构审计报告 | 本报告 §1–§5 |
| 48 项逐项验收表 | §3 |
| P0/P1/P2 问题清单 | §4（含证据、影响与验收标准） |
| 实际修改文件与提交记录 | §8（业务代码/测试未改，仅文档） |
| 测试覆盖率与性能基准对比 | §6 |
| 五平台 + HarmonyOS + Wear OS 验证矩阵 | §7 |
| CI 完整结果与历史失败结案 | §2 |
| README/CHANGELOG/ROADMAP 对账 | §8 与对应文档文件 |
| 未完成事项及原因 | §9.1–§9.2 |
| 最终发布候选版本报告 | §9.3 |
