# Countdown Days 稳定性基线

> **历史快照（2026-12-28）**：本文记录的是当时基线（301 项通过 + 1 跳过、最新提交 `5858f5c`），不是当前状态。当前质量基线为 2026-12-31 的 605 项（604 通过 + 1 Windows-only 跳过），见 [测试报告](TEST_REPORT.md) 与 [Round17 发布收尾审计](ROUND17_RELEASE_CLOSEOUT.md)。

> 记录时间：2026-12-28 09:38–09:44（CST，UTC+8）  
> 基线性质：首次稳定维护阶段实际检查结果。本文档中的质量数据均来自本次在本机与 GitHub Actions 上的实际执行，不使用历史报告中的旧数据替代。

## 1. 仓库与工具链基线

| 项目 | 实际检查结果 |
| --- | --- |
| 仓库 | `https://github.com/hailingudhhd-arch/countdown_days` |
| 当前分支 | `main` |
| 最新提交 | `5858f5c610dc9ce6f8fb2350e53d24dbb85017fa`（`Add audit reports and improvement roadmap`） |
| 远端同步 | `main` 与 `origin/main` 一致，无本地未提交修改 |
| Flutter | `3.47.1`（stable，framework revision `6655482ec0`） |
| Dart | `3.13.1`（stable，linux_x64） |
| 工具链清单 | `toolchain_versions.json` 固定 Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4`、OSV-Scanner `2.8.1` |
| 应用版本 | `0.1.2+3` |
| 本次检查平台 | 云主机 Linux（用于格式、分析、测试、覆盖率）；五平台构建来自 GitHub Actions |

## 2. 依赖基线

### 直接依赖（`pubspec.lock` 实际解析版本）

| 依赖 | 版本 | 来源/类型 |
| --- | --- | --- |
| `archive` | `4.1.0` | hosted，正式依赖 |
| `crypto` | `3.0.7` | hosted，正式依赖 |
| `file_selector` | `1.1.0` | hosted，正式依赖 |
| `launch_at_startup` | `0.5.1` | hosted，正式依赖 |
| `liquid_glass_widgets` | `1.8.1` | 本地路径 `third_party/liquid_glass_widgets` |
| `media_kit` | `1.2.6` | hosted，正式依赖 |
| `media_kit_libs_audio` | `1.0.7` | hosted，正式依赖 |
| `media_kit_libs_android_audio` | `1.3.8` | 本地路径覆盖 `third_party/media_kit_libs_android_audio` |
| `flutter_lints` | `6.0.0` | hosted，开发依赖 |

### 更新检查

`flutter pub outdated --no-dev-dependencies` 实际结果：19 个可升级依赖被 `pubspec.lock` 锁定在较早版本，其中直接依赖可升级项为：

- `archive`：当前 `4.1.0`，可解析 `4.8.3`
- `crypto`：当前 `3.0.7`，可解析 `3.0.8`
- `launch_at_startup`：当前 `0.5.1`，最新 `0.6.0`（当前约束下不可直接解析）

本轮不执行依赖升级；后续升级前需逐项分析兼容性并跑完整回归。CI 的 Dependency security audit（OSV-Scanner）当前通过。

## 3. 本地质量检查结果

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | 102 个文件，0 改动，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 全量测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --reporter expanded` | 301 项通过，1 项跳过（仅 Windows 用例在 Linux 跳过），0 失败，退出码 0 |
| 覆盖率门槛 | `dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce` | 全部门槛通过，退出码 0 |

### 测试规模

- 测试文件：42 个（其中 16 个包含 `testWidgets` 组件测试）。
- 运行时用例总数：302 项（301 通过 + 1 跳过）。
- 覆盖范围包含：数据存储与仓库、JSON 导入导出、`.cdbak` 完整备份与回滚、媒体文件检查与孤儿资源扫描、日期边界、控制器并发与排序缓存、宠物持久化、Liquid Glass 与界面回归测试。

### 覆盖率明细

| 分组 | 已覆盖 / 总行数 | 行覆盖率 | 最低要求 | 结果 |
| --- | ---: | ---: | ---: | --- |
| 核心业务（领域模型 + 控制器） | 813 / 883 | 92.07% | 90% | 通过 |
| 存储与文件读写 | 1381 / 1637 | 84.36% | 83% | 通过 |
| JSON 导入导出链路 | 1388 / 1638 | 84.74% | 84% | 通过 |
| 全部 `lib/` 代码 | 9059 / 10593 | 85.52% | 82% | 通过 |

覆盖率最低的平台/IO 文件（仅作后续改进参考，当前不阻断门槛）：`lib/features/countdowns/data/storage_directory.dart` 0.00%（0/28）、`lib/platform/android_countdown_alarm_bridge.dart` 4.65%（2/43）、`lib/app/windows_background_bridge.dart` 6.45%（2/31）、`lib/app/launch_at_startup_service_io.dart` 11.76%（2/17）、`lib/features/countdowns/presentation/countdown_audio_backend_io.dart` 36.52%（42/115）。

## 4. CI 与五平台构建基线

最新 Cross-platform CI：run `52202948419`（head `5858f5c610dc9ce6f8fb2350e53d24dbb85017fa`），状态 `completed`，结论 `success`。

地址：https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52202948419

| 工作流作业 | 结果 | 验证等级 |
| --- | --- | --- |
| Format, analyze, test and coverage | success | 静态检查 + 测试 + 覆盖率门槛 |
| Dependency security audit | success | OSV-Scanner 依赖漏洞审计 |
| Linux release build | success | CI Release 构建（tar.gz 产物） |
| Android release APK | success | CI Release APK 构建（当前使用 debug 签名） |
| Windows release build and installer | success | CI Release 构建 + ZIP/安装包 |
| macOS release build | success | CI Release 构建（`.app` ZIP） |
| iOS simulator build | success | CI 模拟器 Debug 构建（不签名） |
| CI summary | success | 汇总全部作业通过 |

验证边界：上述五平台结果均为 GitHub Actions 构建/模拟器验证，不等同于真机运行验证；本轮未在 Windows、Android、iOS、macOS 真机或模拟器上执行交互测试，也未验证 Windows/macOS 正式签名与公证、Android 正式发布签名。

## 5. 本次发现的问题与风险

1. **内置音频资源未随 Git 仓库跟踪（发布阻断）**：`git ls-files assets/audio/library` 仅有 1 个 `.gitkeep`，干净克隆/CI 构建不包含内置 OGG 曲目。需项目负责人确认随包分发方案或调整相关 UI/文档与发布策略。
2. **Android Release 构建使用 debug 签名**：`android/app/build.gradle*` 中 release 构建配置为 `signingConfigs.getByName("debug")`，当前 APK 只能作为内部测试构建，不能作为正式发布签名产物。
3. **跨平台真机验证缺口**：CI 已覆盖五平台构建和 iOS 模拟器编译，但尚无真机/模拟器运行、窗口缩放、系统权限、音频会话、应用生命周期等实机验证记录；Windows/macOS 尚无正式签名与公证验证。
4. **部分平台/IO 文件覆盖率偏低**：见第 3 节最低文件清单；属于后续测试完善项，当前不降低门槛。
5. **依赖可升级项较多**：19 项依赖存在可升级版本；未发现 CI 依赖安全审计失败，本轮不做无意义全量升级。
6. **待人工确认的既有产品决策**：`.cdbak` 是否纳入宠物/玻璃设置/背景、移动端导出是否需要系统保存或分享入口等，仍需负责人确认后再实施；本轮未改动数据格式、schemaVersion 或备份容器版本。

## 6. 数据完整性保护基线（只读确认）

当前代码与文档保持以下机制，未在本轮做结构性修改：

- 事件 JSON：`schemaVersion` 1/2 兼容、Canonical JSON、SHA-256 摘要校验、临时文件恢复、主文件与 `.bak` 恢复、原子写入与失败回滚。
- JSON 导入导出：导入前校验、预览、重复识别、合并/替换、导入前快照、失败回滚。
- `.cdbak` 完整备份：ZIP 目录有界流式解析、单文件/解压总量上限、声明大小与 CRC32 校验、路径/符号链接/重复条目/加密条目拒绝、暂存与提交两阶段事务、失败回滚和中断恢复。
- 资源配置：受管封面/音频路径校验、引用关系判断、只读孤儿资源扫描与人工确认清理；不自动删除无法确认的文件。

以上能力对应的自动化测试在本次 301 项通过用例范围内继续通过；本轮未新增或修改业务代码。

## 7. 后续维护节奏

- **日常开发**：小规模缺陷修复、文档更新；每次改动单独提交，检查 `git diff`/`git status`，不覆盖用户数据、不改 `schemaVersion`、不删除已有功能。
- **每次功能迭代结束**：执行格式检查、静态分析、全量测试（含数据层、日期边界、备份恢复、资源完整性、Widget 测试）与相关平台构建检查；失败须定位并修复，不得删除测试或放宽断言。
- **每月维护检查**：复查数据完整性、依赖安全、性能基准、测试/覆盖率、五平台 CI、文档一致性和 Git 状态，并更新基线。
- **重大版本发布前**：完整回归、正式签名/公证、真机验证与发布检查清单核对。
- **Git 规则**：小步提交；不强制推送、不改写历史；未经批准不推送 GitHub。

## 8. 结论与建议

- 当前质量基线健康：格式、静态分析、301 项通过测试、覆盖率门槛、依赖安全审计以及五平台 CI 构建全部通过。
- 建议继续保持稳定维护节奏，**暂不启动新的大规模功能迭代**；优先由项目负责人确认内置音频发布策略和 Android 正式签名材料，并安排真机/签名验证。
- 普通低风险缺陷修复、测试补充和文档同步可以在稳定维护阶段继续推进，但涉及核心数据格式、备份格式版本、批量删除或架构调整须先人工确认。