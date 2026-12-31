# 倒数日 · Round24 全项目工程质量审计（P0 收口）

> 审计日期：2026-12-31（UTC+8）
> 审计基线：`main` / `origin/main` 均为 `be7a804`（审计开始时工作区干净，无未提交修改）
> 审计范围：数据层、性能层、界面层、跨平台层、发布层、文档层，以及状态一致性、异步生命周期、跨平台契约三个架构级检查。
> 执行原则：只把已证实缺陷与潜在风险分开记录；不以本地结果冒充 CI，不以 CI 构建冒充模拟器/真机验收；本轮先完成 P0，不集中改动 P1/P2 底层模块。

## 1. 结论摘要

- **P0 已全部收口**：完成 Git/远端对账、第二批整改祖先核验、CI #46 证据复盘、文档测试口径统一，并新增 2 项回归守卫测试。
- **当前本地基线**：`dart format` 184 文件 0 改动；`flutter analyze --no-pub --fatal-infos --fatal-warnings` 0 问题；全量测试 **622 项：621 通过 + 1 项 Windows-only 跳过**（Round24 前为 620 项）。
- **当前覆盖率门槛通过**：核心 91.28%（1088/1192）、存储 85.17%（3037/3566）、JSON 导入导出 85.92%（1617/1882）、全部 `lib/` 86.63%（14585/16835）；较 Round20 记录的整体 86.64% 少 1 行，均为同代码口径实测。
- **契约与架构**：`shared_contracts/scripts/verify_contracts.py` 通过（Schema 对齐，9 个有效 + 8 个无效 fixture）；`verify_compat_vectors.py` 通过（15 项兼容向量）；架构审计 75 文件 / 215 imports / 0 违规 / 2 个已知循环 / 0 新增循环。
- **P1/P2 未在本轮扩大改动**：确认 `.cdbak` 专项审计已完整覆盖；数据恢复中心与移动端导出存在可定位的 P1 缺口，列入下一轮顺序建议，尚不宣称完成。
- **验证边界不变**：五平台真机/模拟器运行、Android 正式签名、Apple 签名公证、Wear OS 编译运行、官方 HarmonyOS SDK/签名/真机、GitHub 私密漏洞报告启用仍 blocked；本轮未用源码存在或 CI 构建替代运行验收。

## 2. P0 远端对账与 CI #46 复盘

### 2.1 Git / GitHub 对账（审计开始时）

| 项目 | 实测证据 |
| --- | --- |
| 本地与远端 | `git fetch origin main` 后 `HEAD = origin/main = be7a804`，ahead/behind `0/0`，工作区无修改 |
| GitHub 仓库 | `default_branch=main`，`stargazers_count=3`，`forks_count=0`，`open_issues_count=0` |
| 最新成功 CI | 提交 `be7a804`：Cross-platform CI run `52959063543` success（8/8）、Data Contract and HarmonyOS Native CI run `52959063597` success |
| 第二批整改 | `ad7f963`、`a7bc459`、`aead2e3` 三个提交逐个执行 `git merge-base --is-ancestor <sha> origin/main` 均为 yes；无需重复推送 |
| 历史旧快照 | 用户此前看到的 `19d19e9`、59 commits、2 stars、57 workflow runs 属于过期页面快照；实际 `19d19e9...main` 已前进 32 个提交（审计前） |

### 2.2 CI #46 失败复盘

- 运行：Cross-platform CI run `52442898962`，提交 `ff4e62c129ea1bb760f3d7c062c34371bdb5020e`，创建于 `2026-12-29T03:41:24Z`，更新于 `03:59:29Z`。
- 失败范围：8 个 job 中 6 个成功（Format/analyze/test、Dependency audit、Android APK、Windows ZIP/安装包、Linux tar.gz、CI summary）；仅 `macOS release build` 与 `iOS simulator build` 两个 job 为 `cancelled`。
- 证据：两个取消 job 的 `runner_name` 为空、`labels=["macos-15-intel"]`，`started_at=03:44:20Z`、`completed_at=03:59:21Z`；GitHub check-run annotation 均为 `The job was not acquired by Runner of type hosted even after multiple attempts`。
- 归因：**环境/容量问题，不是代码、依赖或测试失败**。质量 job 在 03:44:20Z 前已成功，说明该提交的格式、静态分析、测试与覆盖率门槛均通过。
- 后续验证：下一次主线提交 `19d19e9` 的 Cross-platform CI run `52462402239` 为 success；之后 `b6e7114`、`c3af30e`、`be7a804` 的推送 CI 均连续成功。
- 针对性回归守卫：本轮在 `test/tooling_config_test.dart` 新增 CI 配置测试，锁定 macOS/iOS 使用 `runs-on: macos-15-intel`、`timeout-minutes: 45`、不出现 `continue-on-error: true`，并要求 `summary` 保持 `if: always()` 且 `needs` 全部 7 个前置 job。该测试防止后续修改回退 runner 固定或隐藏失败；托管 runner 容量本身无法由仓库单测模拟，仍由 GitHub 运行状态验证。

## 3. P0 文档一致性审计与修复

审计开始时发现并修正的文档漂移：

| 问题 | 修复 |
| --- | --- |
| README 当前验证仍写 `c3af30e` CI，落后于实际最新文档提交 `be7a804` | 更新为 `be7a804` 的 run `52959063543` / `52959063597`；Round24 推送后的最终提交 CI 在本文第 8 节补记 |
| ROADMAP 最后更新停留在 Round22，未记录 Round23 导航图与 Round24 审计 | 更新为 Round24 当前状态，补充 Round23/Round24 时间线与当前 622 项基线 |
| `docs/TEST_REPORT.md` 仍以 Round22 的 620 项为当前基线 | 已统一为 622 项（621 通过 + 1 跳过），并登记 Round24 新增 2 项测试、覆盖率实测与历史基线 |
| `docs/TEST_HISTORY.md` 当前基线仍写 620 项 | 更新为 622 项，并追加 Round23/Round24 历史行 |
| 当前测试数字可能再次漂移 | 新增 `README, ROADMAP and TEST_REPORT share the current test baseline` 测试，动态比对三份文档的当前测试总数/通过数/跳过数 |
| 过期标识与音频数量 | `tooling_config_test.dart` 继续扫描关键平台配置与 README 的模板占位标识；全仓库当前文档/资源中旧内置曲库名称与旧数量表述保持清零；`assets/audio/library/` 仍只有 `.gitkeep` 与 `sample_chime.wav` |
| 本地 / 远端 / 模拟器 / 真机口径 | README、ROADMAP、TEST_REPORT、PLATFORM_ACCEPTANCE 与 RELEASE_CHECKLIST 均保留分层表述：本地 L0、远端 L1 构建、模拟器/桌面运行、真机验收分别记录，blocked 项未改成完成 |

## 4. P1 审计发现与影响（本轮不改代码，供下一轮排序）

### P1-1 数据恢复中心（部分满足，建议下一轮第一优先）

**已证实已完成**：

- 只读健康检查覆盖主文件、`.bak`/`.tmp`、`backups/` 快照、导入事务日志、暂存目录、媒体引用与孤儿资源（`data_health_check.dart` / `data_health_repair.dart`）。
- 可从通过校验的 `.tmp`、`.bak`、`backups/*.json` 历史快照中选择恢复源，路径边界、SHA-256 与计划指纹变化会拒绝旧计划（`data_health_repair.dart:217-276`、`312-376`、`1210-1269`）。
- 执行前展示修复计划与受影响文件、来源事件数/SHA-256；执行失败/复验失败会回滚并保留 `.corrupt` 归档；修复过程写事务日志与修复历史（`data_health_repair.dart:490-815`、`985-1045`）。
- 自动测试 18 项（服务 14 + UI 4），覆盖回滚、外部覆盖、锁并发、中断日志、损坏日志、越界恢复源与 UI 选源（`test/features/countdowns/data/data_health_repair_test.dart`、`test/features/countdowns/presentation/data_health_repair_ui_test.dart`）。

**缺口与证据**：

1. **缺少“恢复前独立安全快照”**：当前执行修复时，把目标原始字节保存在内存 `originals` 映射（`data_health_repair.dart:542`），并把原目标通过 `preserveDamagedRegularFile` 归档为 `.corrupt`/`.bak.corrupt`（`data_health_repair.dart:625-630`），但没有在修改前生成独立的可回滚快照文件（如 `backups/pre-repair-<taskId>.json`）并保留固定保留期。若应用在回滚前崩溃且 `.corrupt` 无法解析，用户只能依赖 `.bak` 或外部完整备份。
   **验收建议**：执行前将原主文件（无论是否损坏）写入带任务 ID 与 SHA-256 的安全快照并写入事务日志；修复成功也保留该快照（有界轮转），失败优先从快照恢复；新增“快照写入失败则拒绝修复”“修复中崩溃后可从安全快照恢复”的测试。
2. **修复写入存在先删后改名崩溃窗口**：`_atomicReplaceBytes` 先写临时文件并校验，再 `target.delete()` 后 `temporary.rename(target.path)`（`data_health_repair.dart:1073-1088`）。若进程在 delete 与 rename 之间退出，目标主文件会短暂消失，只能由 `.corrupt`/`.bak` 或事务恢复路径兜底；`_writeJsonAtomically` 对日志/历史也有同样先删后改名窗口（`data_health_repair.dart:1055-1066`）。
   **验收建议**：改用各平台可用的原子替换语义（或保留目标的硬链接/重命名备份后再替换），补充故障注入测试验证任何崩溃点后重启都能保留或恢复原始文件。
3. **修复历史日志可读但不提供 UI 导出入口**：`_recordHistory` 会写入 JSON 数组并限制保留条数（`data_health_repair.dart:985-1045`），报告只展示结果与日志路径，用户无法在应用内查看/导出完整历史。可作为 P1-1 的配套项，非数据安全阻塞。

### P1-2 移动端导出体验（部分满足，建议下一轮第二优先）

**已证实已完成**：

- Android 使用 `Intent.ACTION_CREATE_DOCUMENT` 系统保存面板（`android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/MainActivity.kt:138`），iOS 使用 `UIDocumentPickerViewController(forExporting:asCopy:true)`（`ios/Runner/AppDelegate.swift:103`）；成功后展示系统选择位置/系统“文件”应用，旧原生壳缺失通道时才回退私有 `exports/` 目录。
- Dart 通道、取消、错误、空文件名与位置文案测试通过（`test/platform/mobile_file_export_test.dart`）。

**缺口与证据**：

1. **没有分享入口**：目前只有 `saveFile` 通道（`lib/platform/mobile_file_export.dart:13-33`），未实现 Android `ACTION_SEND` / iOS `UIActivityViewController` 分享流程。
2. **原生写入后未回读校验完整性**：Android 只执行 `openOutputStream(uri)` → `write(bytes)` → `flush()` 后直接返回 URI（`MainActivity.kt:182-186`），没有回读长度/SHA-256；iOS 只依赖临时文件写入与 document picker 完成回调（`AppDelegate.swift:75-123`），没有对目标文件做可验证的校验结果。
3. **大文件与中断场景缺少专项测试**：现有测试只覆盖通道参数、取消、错误与空名称；未验证大字节数组、写入中断/目标 URI 失效、原生回调丢失后的状态清理。
4. **真机/模拟器点按仍 blocked**：当前 Linux 主机无 Android SDK/adb/JDK/Xcode，不能把 CI 编译通过写成原生保存面板真机可用。

### P1-3 `.cdbak` 备份系统专项审计（已满足，无需新增改动）

- 对照要求逐项核对 `test/features/countdowns/data/full_backup_test.dart` 共 30 项：中央目录越界/过大/声明条目不符/ZIP64 预检（1 项覆盖 7 种异常）、5000 条目上限与声明大小、总解压量 512 MiB 预检、CRC 不匹配、重复条目、路径穿越、符号链接、截断/随机字节、事务日志失败回滚、提交后回读失败回滚、资源清理失败警告、中断恢复、损坏恢复日志保护、暂存失败清理、v2 模块恢复与不变量往返。
- 未发现需在本轮追加的 P1 备份安全缺口；后续只需保持测试在 `.cdbak` 解析与提交边界变更时同步扩展。

## 5. P2 与架构级检查

### 5.1 P2 状态

| 项目 | 状态与证据 |
| --- | --- |
| Golden UI 回归 | 已完成主机基线 16 张（`test/visual/goldens/`）：手机竖/横屏、宽直板横竖屏、大小折叠屏、三折屏、月历、编辑页、键盘弹出、概览、宠物、海洋/落日主题、减少动画、1.3 倍字体；真机视觉与帧时间仍 blocked |
| 性能诊断中心 | 已完成主机诊断：帧耗时环形缓冲、内存分项（主机仅 RSS）、重建/数据操作计时、JSON 导出与 Gate 测试；真机 PSS/Dart Heap/Native Heap 与长时 soak 仍 blocked（50k 备份导入约 15.3–17.1 s 仍为观察项） |
| 跨平台验收矩阵 | `docs/PLATFORM_ACCEPTANCE.md`、`docs/PLATFORM_COMPATIBILITY.md` 与 `docs/evidence/runtime/.../manifest.json` 均区分源码/CI 构建/模拟器/真机；HarmonyOS 仅公共 SDK 未签名 HAP 预检，Wear OS 源码完成但未编译运行，均未宣称完成 |
| 正式发布检查 | `docs/RELEASE_CHECKLIST.md` 保留签名、许可证、发行包、漏洞报告渠道与安装验证清单；仍阻塞 Android 正式 keystore、Apple 签名公证、Windows 签名、五平台真机验收与 GitHub 私密漏洞报告 |

### 5.2 A. 状态一致性审计

- **已覆盖证据**：
  - 仓储层 25 个并发 `save` 保留最后版本且 `.bak` 为上一版本、`.tmp` 清理（`countdown_repository_concurrency_test.dart`）；交错读写不观察部分/陈旧版本；中断临时文件提升。
  - 控制器层 25 个并发新增持久化恰好一次；页面销毁时在途保存仍提交且不晚发 UI 通知；完整备份恢复后旧编辑因 epoch 变化被拒；导入排队在在途编辑之后；修复后 `reloadAfterRepair` 清理读错误并递增 epoch（`countdown_controller_concurrency_test.dart`）。
  - 删除撤销、ID 不复用、合并/替换导入回滚、排序缓存对时钟回退与 UTC/时区切换失效均有测试（`countdown_delete_undo_test.dart`、`countdown_id_lifecycle_test.dart`、`countdown_sort_cache_test.dart`）。
- **结论**：未确认控制器/缓存/持久化之间存在状态不同步缺陷。残余风险集中在 P1-1 的修复文件替换崩溃窗口，以及真机长时间运行/系统时间跳变的外部环境覆盖不足。

### 5.3 B. 异步生命周期审计

- **已覆盖证据**：在途保存与页面销毁测试；音乐波形定时器在暂停与卸载时取消（`countdown_runtime_resources_test.dart`）；50 次进页/退页资源释放与音频外部删除/移动/同名替换（`audio_resource_lifecycle_test.dart`）；图片缓存上限、单播放器会话、诊断环形缓冲有界。
- **结论**：未确认页面销毁后仍执行 UI 更新或重复订阅泄漏的缺陷。残余风险：移动端原生导出回调只在 Activity/Controller 生命周期内清理（进程被杀后无持久任务可恢复，但导出是短时同步动作，影响有限）；真机音频/图片长时内存与后台播放未验收。

### 5.4 C. 跨平台契约审计

- **已覆盖证据**：共享契约 `contracts/platform-contract.json` 固化 schemaVersion 2、重复规则、全天/定时导入时区语义、月历月末钳制、`.cdbak` formatVersion 2、限制值与同步 v2 协议；`shared_contracts/scripts/verify_contracts.py` 输出 `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked`；`verify_compat_vectors.py` 输出 `PASS compat vectors (python): 15 checks`；Dart 侧 `shared_data_contract_test.dart`、`cross_language_compat_test.dart`、`wear_sync_binding_test.dart` 与 Data Contract CI 通过。
- **残余风险**：HarmonyOS 原生 `CountdownCalculator.ets` / `CdbackArchiveService.ets` 与 Wear OS 同步实现未在真实 SDK/设备上执行同一组兼容向量；当前只证明共享 fixtures/Python/Dart 契约与静态检查一致，不能证明原生所有边界与 Flutter 运行时完全等价。列入下一轮 P2 验证，不新增功能。

## 6. 本轮实际修改文件

| 文件 | 修改内容 |
| --- | --- |
| `test/tooling_config_test.dart` | 新增 2 项测试：CI #46 配置防回归；README/ROADMAP/TEST_REPORT 当前测试基线一致性 |
| `README.md` | 当前测试基线 620 → 622；更新当前 CI 证据；保留功能导航图与恢复源说明 |
| `ROADMAP.md` | 当前基线 622；补充 Round24 审计状态、Round23/24 时间线；当前覆盖率 86.63% |
| `CHANGELOG.md` | 新增 Round24 条目：P0 对账、CI #46 证据、文档统一、新增测试与审计发现；更正 #46 成功 job 数为 6 |
| `docs/TEST_REPORT.md` | 当前基线 622、新增 2 项测试说明、当前覆盖率实测 86.63%、CI 证据更新 |
| `docs/TEST_HISTORY.md` | 当前基线 622；追加 Round23/Round24 历史行 |
| `docs/PROJECT_HISTORY.md` | 追加 Round23/Round24 阶段记录 |
| `docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md` | 本审计报告 |

未修改任何 `lib/` 业务代码、原生平台代码、数据格式或 `.github/workflows` 文件。

## 7. 新增与修改测试

- `test/tooling_config_test.dart`
  - `CI keeps Apple builds on pinned Intel runners and summary covers all jobs`：断言 macOS/iOS 任务使用 `macos-15-intel`、45 分钟超时、无 `continue-on-error: true`；summary 具有 `if: always()` 与完整 `needs`。
  - `README, ROADMAP and TEST_REPORT share the current test baseline`：从 TEST_REPORT 提取当前基线 `622 项 / 621 通过 / 1 跳过`，校验 README 与 ROADMAP 文案一致。
- 总数变化：620 → **622 项（621 通过 + 1 项 Windows-only 跳过）**；原有测试未删减，未放宽断言，未新增跳过。

## 8. 本地与远端验证

### 本地（Linux x64 云主机）

- `dart format --output=none --set-exit-if-changed lib test tool`：184 文件 0 改动。
- `flutter analyze --no-pub --fatal-infos --fatal-warnings`：0 问题。
- `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m`：**622 项：621 通过 + 1 项 Windows-only 跳过**。
- 覆盖率：核心 91.28%（1088/1192）、存储 85.17%（3037/3566）、导入导出 85.92%（1617/1882）、全部 `lib/` 86.63%（14585/16835），全部门槛通过。
- `python3 shared_contracts/scripts/verify_contracts.py`：通过。
- `python3 shared_contracts/scripts/verify_compat_vectors.py`：15 项通过。
- `dart tool/audit/architecture_audit.dart`：75 文件 / 215 imports / 0 违规 / 2 已知循环 / 0 新增循环。

### 远端 CI（提交 `8b83bd6`）

- Cross-platform CI run `52963378084`：**success**，8/8 job 全部成功（quality 621 通过 + 1 跳过、dependency audit、Android APK、Linux、Windows ZIP/安装包、macOS、iOS 模拟器、summary）。
- Data Contract and HarmonyOS Native CI run `52963378042`：**success**（共享契约、设计 Token 与 HarmonyOS 静态检查通过；OpenHarmony 预检与官方设备 job 按设计 skipped）。
- 链接：`https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52963378084` 与 `https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52963378042`。

## 9. 未完成事项与验证限制

- 五平台真机/模拟器运行与移动端导出点按：当前 Linux 主机无 Android SDK/adb/JDK 17、无 Xcode/Windows，保持 blocked。
- Android 正式签名、Apple 签名/公证、Windows 代码签名、Wear OS 编译/模拟器/配对、官方 HarmonyOS SDK/签名/真机仍 blocked。
- P1-1（恢复前独立安全快照 + 原子替换崩溃窗口）、P1-2（移动端分享、导出回读校验、大文件/中断测试）本轮只审计定位，未修改代码。
- P1-3 `.cdbak` 专项审计未发现缺口；P2 真机视觉、帧时间、内存分项与跨平台原生契约向量运行仍待设备/官方 SDK。
- GitHub 私密漏洞报告渠道仍为未启用状态（`enabled=false`），属于发布前人工配置项。

## 10. 下一轮建议（按顺序，不一次改所有底层模块）

1. **P1-1 数据恢复中心补强（第一优先）**：实现恢复前独立安全快照与有界保留；修复 `_atomicReplaceBytes` / `_writeJsonAtomically` 的先删后改名崩溃窗口；新增快照失败拒绝、崩溃点恢复与历史日志测试；完成后跑全量回归与 CI。
2. **P1-2 移动端导出闭环（第二优先）**：增加 Android/iOS 系统分享入口；导出后回读/长度/摘要校验并以结果展示；补大文件与中断/取消专项测试；真机点按仍需设备验收，若设备仍不可用继续标 blocked。
3. **P1 其它**：`.cdbak` 已审计通过，保持回归；不因追求测试数量新增低价值测试。
4. **P2 长期项**：优先补 HarmonyOS/Wear OS 原生契约向量执行与设备矩阵证据；正式发布签名/漏洞报告渠道在具备环境后按 RELEASE_CHECKLIST 逐项关闭。

**最终验收判断**：本轮 P0 范围内，代码、测试、文档与当前远端 CI 记录已对齐；P1/P2 未完成项保持明确 blocked/待办标记，没有把源码存在、CI 构建或本地测试写成真机/全平台完成。
