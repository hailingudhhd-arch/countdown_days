# 倒数日 · Round31 缺陷修复与回归门禁执行报告

日期：2027-01-01  
基线提交：`d46c255`（`tooling: add change impact analysis and regression verification gate`）  
修复提交：`b038990`（`fix: allow deleting events with imported local media paths`，2 files changed, 53 insertions(+), 2 deletions(-)）  
执行约束：只修复已确认、可复现的缺陷；单根因、最小修改；不新增功能、不改公共接口/schema/UI；不删除测试、不放宽断言、不跳过失败项；未实际验证的项目明确标记为未验证。

## 1. 结论摘要

- 确认并修复 **1 项缺陷（D1，P1：导入媒体路径导致事件无法在界面删除）**。
- 新增 **1 项回归测试**；全量测试由 671 项增至 **672 项（671 通过 + 1 项 Windows-only 跳过）**，回归门禁比对 `newFailures=0`。
- 修改前完成修改影响分析、`d46c255` 全量基线（671 项）和失败复现；修改后通过定向/关联测试、全量门禁（格式、静态分析、全量测试、共享契约、兼容向量、架构审计）。
- 本轮只闭合 P0-3 审计中的一个已确认缺陷，**不声称 P0-3 已全部关闭**。

## 2. D1：纯 JSON 导入保留的本机媒体路径会让界面删除失败

### 2.1 问题与复现

- 纯 JSON 导入的既定行为是原样保留事件中的本机 `coverImagePath` / `soundPath`，并在预览中警告“纯 JSON 导入会原样保留这些路径但不包含媒体文件，跨设备或文件移动后可能无法显示或播放”（`countdown_exchange.dart`、`countdown_exchange_test.dart` 已断言该行为）。
- 交互界面删除事件统一调用 `CountdownController.deleteWithUndo`（`countdown_home_screen.dart:2739`）。修复前 `deleteWithUndo` 对所有非空封面/音频路径无条件调用 `CoverImageReader.read` / `AudioFileReader.read` 制作撤销快照；`ManagedFileStore` / `ManagedMemoryStore` 对不在受管目录内的路径抛出 `ArgumentError`（`Cover path is not managed.`）。
- 结果：从 JSON 导入且保留了旧设备/外部本机路径的事件，点击删除时在生成撤销快照阶段抛出 `ArgumentError`，`_mutate` 回滚，事件无法删除且提示“保存失败，刚才的更改没有写入本地”。
- 修复前定向复现（新增测试在未修改代码上运行）：

```text
Invalid argument (path): Cover path is not managed.: "/local/covers/cover.png"
  package:countdown_days/features/countdowns/data/managed_blob_store.dart 283:7
  package:countdown_days/features/countdowns/data/cover_image_store.dart 102:50
  package:countdown_days/features/countdowns/application/countdown_controller.dart 531:59
```

### 2.2 根因与修复

- 根因：`deleteWithUndo` 把“导入事件中不可受管读取的路径”当成撤销快照失败，进而让整个删除事务失败；而已有受管路径缺失（`read` 返回 `null`）时本来就会生成不含该媒体的撤销记录并继续删除，两者语义不一致。
- 修复（`countdown_controller.dart` 的 `deleteWithUndo` 内）：仅在读取封面/音频快照时捕获 `ArgumentError`，把快照字节置为 `null`，继续删除事件；撤销时沿用既有逻辑恢复事件但不恢复无法解析的媒体路径。其他读取错误（如 `FileSystemException`）不被吞掉，仍按原流程回滚并报错；受管媒体的快照/恢复/共享引用保护逻辑不变。
- 行为对比：
  - 修复前：带 `/local/covers/cover.png`、`/local/sounds/alert.mp3` 的导入事件无法通过 `deleteWithUndo` 删除，事件仍在列表中。
  - 修复后：删除成功并持久化；撤销成功恢复事件，`coverImagePath` / `soundPath` / `soundName` 置空；受管媒体删除与撤销行为保持原样。

## 3. 修改范围与影响分析

- 修改影响分析命令：`dart tool/audit/change_impact.dart --base origin/main --files lib/features/countdowns/application/countdown_controller.dart`
- 结果：受影响 production 文件 7 个、关联测试文件 35 个；跨平台影响为“Flutter 五平台共享 Dart 逻辑（Android/iOS/macOS/Windows/Linux）”。
- 直接调用模块：`performance_diagnostics.dart`、`audio_file_store.dart`、`countdown_exchange.dart`、`countdown_repository.dart`、`cover_image_store.dart`、`data_health_repair.dart`、`full_backup.dart`、`countdown_event.dart`、`event_lifecycle_tracker.dart`。
- 修改文件：

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/application/countdown_controller.dart` | `deleteWithUndo` 读取封面/音频撤销快照时仅对 `ArgumentError` 降级为无快照字节，继续删除并允许撤销恢复事件但不恢复不可解析路径 |
| `test/features/countdowns/application/countdown_undo_test.dart` | 新增 1 项回归测试，覆盖导入未受管封面+音频路径的删除与撤销 |

未改动：公共接口、schema/共享契约、事件模型、UI 交互、存储层、原生工程、依赖与 CI 配置。

## 4. 测试与门禁结果

执行环境：Linux x64 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1；无 Android SDK/模拟器、无 Xcode/Windows 桌面、无官方 HarmonyOS SDK、无 Wear 设备。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 修改前基线 | `dart tool/regression_gate.dart baseline --label round31-pre-fix` | 基于 `d46c255`：format/analyze/tests/contracts/compat_vectors/architecture 全部 PASS；tests 671 项（670 通过 + 1 跳过） |
| 修复前定向复现 | `flutter test --no-pub test/features/countdowns/application/countdown_undo_test.dart` | 新增用例失败：`ArgumentError: Cover path is not managed.`；其余 3 项通过 |
| 修复后定向+关联测试 | `flutter test --no-pub`：`countdown_undo_test.dart`、`countdown_controller_import_test.dart`、`countdown_controller_test.dart`、`countdown_delete_undo_test.dart`、`audio_resource_lifecycle_test.dart` | 35 项全部通过 |
| 修改后回归门禁 | `dart tool/regression_gate.dart verify --baseline .dart_tool/regression_gate/baseline.json --base origin/main --report .dart_tool/regression_gate/round31-verify-report.json` | PASS；tests 672 项（671 通过 + 1 跳过），`newFailures=[]`、`historicalFailures=[]`、`resolvedFailures=[]` |
| 格式检查（门禁内） | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 191 files (0 changed)`，退出码 0 |
| 静态分析（门禁内） | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 共享契约（门禁内） | `python3 shared_contracts/scripts/verify_contracts.py` | PASS |
| 兼容向量（门禁内） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS |
| 架构审计（门禁内） | `dart tool/audit/architecture_audit.dart` | PASS |
| 覆盖率 | 本地本轮未单独运行 `--coverage` | 由推送后 Cross-platform CI 的 `Format, analyze, test and coverage` job 执行；本地不将未运行项记为通过 |

既有测试未删除、未降低断言、未跳过。

## 5. 提交后 CI（L1）与未验证项

- 修复提交 `b038990` 已推送 `origin/main`。
- Data Contract and HarmonyOS Native CI run `53148815124`：**success**。
- Cross-platform CI run `53148815005`：**completed / success（8 个 job 全部 success：Dependency security audit、Format/analyze/test/coverage、Linux release build、Android release APK、iOS simulator build、macOS release build、Windows release build and installer、CI summary）**。
- 本机无 Android/iOS/macOS/Windows 真机或模拟器环境：本轮仅修改共享 Dart 逻辑，由 Linux 本地测试与 CI 覆盖；**未在真机/模拟器上执行界面删除操作验证**。
- Wear OS、官方 HarmonyOS 原生工程、正式签名与发布验收：**未验证/阻塞**，状态不变；正式 RC 仍为 **No-Go**。

## 6. 未完成事项（不在本轮扩大范围）

1. **P0-3 媒体资源与数据关联审计尚未全部关闭**：本轮只完成了删除/撤销路径中已确认的一处缺陷修复；导入导出资源映射、孤儿清理并发、缺失媒体修复等其余审计点仍需继续逐项核对，不能以本轮通过推断 P0-3 整体已完成。
2. **Round25 P1/P2 其余事项**：Android 导出原生写入后回读、系统分享入口、Android 闹钟/通知原生测试、Kotlin/ArkTS 运行时对拍、Wear/HarmonyOS 编译运行、2k 基准/真实墙钟 soak、ENOSPC 注入、发布文档统一等：仍按原清单保留，其中分享入口属新增交互，与“只修已确认 Bug、不新增功能”约束冲突，不擅自实施。
3. **Round28 O1（P3 观察）**：v1 旧 journal 在“无资源且事件 JSON 完全相同”的成功恢复场景返回 `rolledBack=true`，数据无损，维持不扩展 v1 格式的决定。
