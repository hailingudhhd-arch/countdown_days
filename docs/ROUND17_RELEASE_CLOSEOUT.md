# Round17：发布收尾审计记录

日期：2026-12-31（Asia/Shanghai）  
对应清单：用户提出的“第十二轮收尾审计”  
起始远端基线：`origin/main` 提交 `41034c1`（Round16 文档收尾；更早已有 `bad3caa`）  
当前测试基线：**605 项（604 通过 + 1 项 Windows-only 跳过）**，覆盖率与门槛见 [测试报告](TEST_REPORT.md)。

> 口径说明：本轮是发布收尾审计，不是新增功能轮次。只处理文档与代码同步、应用标识复核、历史 CI 失败原因核对、Dependabot PR、只读数据健康检查/宠物奖励/音频生命周期验证证据复核以及 ROADMAP 清理。五平台真机/模拟器、正式签名、Wear OS 编译、官方 HarmonyOS SDK/签名仍 blocked。

## 1. 文档与代码同步（P0）

- 远端 `main` 在本次审计开始时为 `41034c1`，`CHANGELOG.md` 顶部 Round16/15 已记录 605 项测试和最新 CI；用户看到的“301 项测试、3 个代码提交仅保存在本地、远端 CI 仍为 `18e82aa`”位于 CHANGELOG 中“全项目审计整改（第二批）”的**历史阶段段落**（仍是 `[Unreleased]` 下的旧记录，容易误读）。
- 已在该历史段落增加“历史阶段记录”提示，并把“本次 3 个代码提交仅保存在本地”改为“截至该阶段结束时……”；README 测试历史表顶部增加“逐日追加的历史阶段快照”说明；`docs/STABILITY_BASELINE.md` 顶部增加“历史快照（2026-12-28），不是当前状态”提示。
- 当前唯一质量数字入口仍是 `docs/TEST_REPORT.md`；当前 605 项（604 通过 + 1 跳过）与 Round16 CI 结果保持不变。

## 2. 应用标识与版本（P0）

- 当前 README 已明确正式标识并声明不保留模板占位标识符；本轮复核时 `git grep -n "com\.example"` 在受版本控制的源码、构建配置与 README 中**零命中**（仅在未被 Git 跟踪的 Flutter `ephemeral/.plugin_symlinks/.../example` 第三方插件示例目录中出现）。
- 正式标识保持：
  - Android `applicationId` / `namespace`、HarmonyOS `bundleName`、Linux `APPLICATION_ID`、Windows 单实例互斥量、HarmonyOS：`io.github.hailingudhhd.countdown_days`
  - iOS / macOS Bundle ID：`io.github.hailingudhhd.countdownDays`（RunnerTests 为 `.RunnerTests`）
- `test/tooling_config_test.dart` 的 `com.example` 扫描列表新增 `ios/Runner.xcodeproj/project.pbxproj`、`macos/Runner/Configs/AppInfo.xcconfig`、`macos/Runner.xcodeproj/project.pbxproj`（原有 `ios/Runner/Info.plist`、`macos/Runner/Info.plist` 等断言保留），防止模板标识回流。
- 未更换正式标识；升级安装的数据目录、偏好与沙盒路径不变。

## 3. 历史 CI 失败复核（P0）

| 项目 | 结果与原因 |
| --- | --- |
| Cross-platform CI #46（run `52442898962`，提交 `ff4e62c`） | **失败原因不是代码**：`macOS release build` 与 `iOS simulator build` 两个 job 在约 15 分钟后仍未分配到 GitHub hosted runner，annotation 为 “The job was not acquired by Runner of type hosted even after multiple attempts”。质量、依赖审计、Android、Windows、Linux 与 summary job 成功 |
| Cross-platform CI #47（run `52462402239`，提交 `19d19e9`） | **8/8 success**，包含同一批代码；证明 #46 是基础设施调度失败，不需要回退或补丁 |
| 后续主线 | Round15/Round16 及文档提交的 Cross-platform CI run `52770349901`、`52761811858`、`52789806046`、`52858892462` 均 8/8 success；Data Contract CI run `52770349788`、`52789806055`、`52858892550` 均 success |

## 4. Dependabot PR 处理（P1）

### PR #4：actions/cache 5.1.0 → 6.1.0（已由 Dependabot 重分组为 PR #6）

- 审查：v6.0.0 将 action 迁移到 ESM、升级依赖，v6.1.0 修复只读缓存访问；GitHub 发布说明见 <https://github.com/actions/cache/releases/tag/v6.1.0>。
- PR #4 原 CI run `51951652034` 中，使用 `actions/cache@v6.1.0` 的质量、依赖审计、Android、Windows、iOS、Linux job 均成功，说明 v6.1.0 与当前 GitHub hosted runner、锁文件缓存键兼容。
- 唯一失败的 `macOS release build` 是旧版 staging 脚本硬编码 `countdown_days.app`，实际构建产物为 `倒数日.app`（`ditto: Cannot get the real path...`）；当前 `main` 的 `ci.yml` 已改为动态查找 `*.app`，与 cache 版本无关。
- 处理：**结论为可合并，但本轮未能落地到 `main`**。当前 GitHub 推送/合并凭据只有 `repo` 等 scope、没有 `workflow` scope，GitHub 拒绝 `gh pr merge 4` 与推送 `.github/workflows/ci.yml`（`refusing to allow an OAuth App to create or update workflow ... without workflow scope`）。为避免留下未推送的 workflow 改动，本轮已还原 `ci.yml` 为 v5.1.0；随后 Dependabot 于 2026-12-30T23:38Z 自动关闭 #4，并把 github-actions 更新重分组为新 PR #6（`actions/cache` v6.1.0 + `actions/setup-node` v7.2.0）。
- PR #6 状态：**已合并**（squash merge 提交 `0487187`，2026-12-31T01:54:21Z，源分支已删除）。合并前 Data Contract 与 Format/analyze/test/coverage 检查已 success；合并后主线 Cross-platform CI run `52882171027` **8/8 success**、Data Contract CI run `52882171063` **success**，闭环完成。

### PR #5：pub-dependencies group（crypto + launch_at_startup）

- 审查发现组合 PR **不能在固定工具链下合并**：`launch_at_startup 0.6.0` 要求 Dart SDK `^3.14.0`，本项目固定 Flutter `3.47.1` / Dart `3.13.1`，PR CI 的 `flutter pub get` 版本求解失败（run `52045076721`）。
- 处理：
  - 将 `crypto` 单独从 `3.0.7` 升级到 `3.0.8`（`pubspec.yaml` 约束改为 `^3.0.8`，`pubspec.lock` 仅 crypto 一项变化；`flutter pub get` 在 Dart 3.13.1 下解析成功）。
  - `.github/dependabot.yml` 为 `launch_at_startup` 增加 `version-update:semver-minor` / `semver-major` 忽略规则，待工具链升级后再重新评估 0.6.x；`crypto` 等 patch 更新仍可正常提出。
  - 关闭 PR #5 并在评论中说明已被 crypto 单项更新替代，`launch_at_startup 0.6.0` 待 Dart SDK 升级。

### PR #7：archive 4.1.0 → 4.8.3（安全更新，已由本提交直接替代）

- Dependabot 在 2026-12-31 新开 PR #7，包含 archive 4.8.1–4.8.3 的多项 ZIP 符号链接/负 Zip64 尺寸/链接目标内存限制安全修复。
- PR #7 的 CI run `52863735367` 中 `Format, analyze, test and coverage` 失败（`+208 -1`）：只有 `full_backup_test.dart` 的“ZIP 声明解压大小虚假时在超限处中止解压”失败。archive 4.8.x 的 `ZipFile.decompress` 在伪造 `uncompressedSize` 时先抛出 `ArchiveLimitException`，旧代码只捕获自定义 `_ArchiveSizeLimitExceeded`，把该异常映射成了“完整备份压缩包已损坏，无法读取文件内容”，与预期的“解压后超过大小限制”不一致。
- 处理：主分支直接升级 `archive` 到 `4.8.3`（`pubspec.yaml` `^4.8.3`，`pubspec.lock` 仅 archive 一项变化），在 `full_backup.dart` 增加 `on ArchiveLimitException` 映射为“解压后超过大小限制”，不改变拒绝行为与大小上限；本地 `full_backup_test.dart` 28 项通过、全量 605 项通过、`dart format` 0 改动、`flutter analyze` 0 问题。PR #7 在评论中说明原因后关闭，由主分支提交替代。

## 5. P1 工程能力复核（仅验证，不改业务代码）

| 能力 | 现有实现/测试证据 | 结论 |
| --- | --- | --- |
| 只读数据健康检查 | `test/features/countdowns/data/data_health_check_test.dart`：`detects valid and corrupt temporary files without touching them`、`reports pending import journal and staging leftovers without deleting them`、`reports missing media references and orphan managed files read-only`、`reports preserved corrupt archives as warnings without hiding valid data` 等；健康报告 UI 测试 `startup health findings surface a report without auto repair` | 只读检查不删除/不覆盖临时文件、导入日志、暂存目录、损坏归档与孤儿媒体；不自动修复 |
| 宠物奖励一致性 | `test/features/pet/presentation/pet_completion_reward_batch_test.dart`：730 条逾期事件在一次保存中结算并只出一条汇总；失败批次后续 tick 可干净重试。`cross_module_reward_consistency_test.dart`：删除与奖励事务并发时已记账奖励保持可追溯、删除可重试 | 批量完成、重复触发边界和异常中断恢复已覆盖 |
| 音频生命周期 | `test/features/countdowns/presentation/countdown_audio_session_test.dart`：dispose 后不再通知、进行中异步错误、慢加载不覆盖更新请求、50 次快速切歌收敛到最后请求；`test/features/countdowns/data/audio_resource_lifecycle_test.dart`：多引用共享文件保留到最后引用删除、外部删除/移动/同名替换、完整备份恢复重定位并清理旧文件 | 暂停/切换/退出/临时资源清理逻辑已覆盖；真机音频焦点与后台行为仍待验收 |

## 6. ROADMAP 清理（P2）

- 架构审计当前数字更新为 **75 文件 / 215 内部 import / 0 违规 / 2 个已知循环**。
- 新增“备份快照轮转与保留上限”为已完成（主机）：同一 reason 最多保留 10 份快照（`countdown_repository.dart`，`countdown_repository_test.dart` 的 `retains only the ten newest snapshots for the same reason`）；清理失败不影响已提交导入。
- 新增“通用自动迁移框架与回退工具”为暂缓：当前仅做旧数据向后兼容读取、下一次保存原位升级与升级前备份，不自动改写旧文件（详见 [升级与数据迁移说明](UPGRADE_MIGRATION.md)）。
- 暂缓列表补充通用自动迁移框架/跨版本一键回退/交互式迁移向导；数据恢复向导仍为暂缓，Liquid Glass 实验室仍为暂缓，不标为进行中。
- 折叠、外接屏、内存分项、无障碍、移动端保存面板等待设备验证的项目保持“进行中/阻塞”，不因 CI 绿色改成已完成。

## 7. 最终提交与 CI 记录

- 文档/依赖/测试收尾提交：`7ea01b2`（crypto 3.0.8、Dependabot ignore、历史快照标注、标识测试扩展与 Round17 文档）。
- 代码/依赖审计收尾提交：`4ff42fb`（archive 4.8.3 安全升级、`ArchiveLimitException` 映射）；其后 `b403da3`、`3b1e6d3` 为文档修订。
- Dependabot PR #6 合并提交：`0487187`（actions/cache v6.1.0 + actions/setup-node v7.2.0；2026-12-31T01:54:21Z）。
- Cross-platform CI run `52865381394`（提交 `4ff42fb`）：**8/8 success**（质量与覆盖率、依赖审计、Android APK、Windows ZIP/安装包、Linux、iOS 模拟器、macOS、summary；仅代表 L1 构建，不代表真机运行）。
- Data Contract and HarmonyOS Native CI run `52865381411`（提交 `4ff42fb`）：**success**（共享契约/设计 Token/静态 HarmonyOS 检查通过；OpenHarmony 预检与官方设备 job 按设计 skipped）。
- PR 状态：**全部 Dependabot PR 已关闭/合并，开放 PR 清零**。PR #4、#5 由 Dependabot 重分组自动关闭并已记录原因；PR #7 由 `4ff42fb` 替代关闭；PR #6 已通过 squash merge 成为提交 `0487187`，其主线 Cross-platform CI run `52882171027` **8/8 success**、Data Contract CI run `52882171063` **success**。

## 8. 发布验证边界（P2，未变化）

正式 keystore、APK/AAB 正式签名、App Store/macOS 公证、Windows 安装升级、Android/iOS 真机保存面板点按、五平台真实运行、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机无障碍与 24 小时长稳测试仍为 blocked；CI 构建和主机测试不替代这些验收。
