# 测试报告与质量基线

最后更新：2026-12-30（第十三轮 / 用户“第十一轮完整清单”落地轮，代码基线 `8707c57` 之上）。
本文件是当前测试数量、跳过项、覆盖率与兼容检查的唯一汇总入口；README、CONTRIBUTING、DEVELOPMENT、RELEASE_CHECKLIST 中的当前状态以本文件为准，历史轮次报告中的数字保留为历史记录，不再当作当前基线。

## 1. 本轮实际运行结果（Linux 主机 `vm`）

环境：Linux x64 云主机，Flutter `3.47.1` / Dart `3.13.1`；无 Android SDK/adb/模拟器/JDK 17、无 Xcode/Windows、缺 `clang++`/GTK3。以下均为主机 L0 证据，不代表真机运行。

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式 | `dart format --output=none --set-exit-if-changed lib test tool` | 通过，173 个文件 0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| 单元/组件测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` | **575 项：574 通过，1 项跳过** |
| 覆盖率门槛 | `dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce` | 通过 |
| 架构审计 | `dart tool/audit/architecture_audit.dart` | 72 文件、212 内部 import、0 分层违规、2 个已知循环、0 新增循环 |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS，9 合法 / 8 非法 fixture |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS，15 checks（11 向量 + 4 日期语义） |
| 兼容向量（JS/ArkTS） | `node harmony_app/scripts/verify_compat_vectors.mjs` | PASS，16 checks |
| 兼容向量（Dart） | `flutter test --no-pub test/contracts` | PASS，12 项 |
| Harmony 契约逻辑 / 设计 Token / 布局静态检查 | `node harmony_app/scripts/verify_contract_logic.mjs`、`verify_design_tokens.mjs`、`python3 harmony_app/scripts/verify_project_layout.py` | PASS（89 数值 Token、4 主题） |
| 兼容实验室 | `python3 tool/compat/run_compat_lab.py` | 4/4 语言侧 PASS；Kotlin 侧未执行（标 `not-run`） |
| 运行时证据校验 | `python3 tool/verification/runtime_evidence.py docs/evidence/runtime/host-vm-2026-12-30/manifest.json` | PASS，`{'blocked': 5}` |
| 50k 回归门槛 | `dart tool/benchmarks/check_regression.dart --current build/benchmarks --baseline tool/benchmarks/baselines/round10_baseline.json --output build/benchmarks/regression_gate.md` | 通过（对比 Round10 同主机基线） |

> 覆盖率与平台运行限制：覆盖率是 Flutter 主机行覆盖率；`storage_directory.dart`、Android 闹钟桥、Windows 背景桥、Linux 启动服务等平台专用文件在 Linux 主机无法被真实执行，因而文件覆盖率低，不等于对应平台逻辑已验收。

## 2. 覆盖率明细

| 分组 | 已覆盖 / 总行数 | 行覆盖率 | 最低要求 | 结果 |
|---|---:|---:|---:|---|
| 核心业务（领域模型 + 控制器） | 1010 / 1107 | 91.24% | 90% | 通过 |
| 存储与文件读写 | 2880 / 3381 | 85.18% | 83% | 通过 |
| JSON 导入导出链路 | 1532 / 1797 | 85.25% | 84% | 通过 |
| 全部 `lib/` 代码 | 14085 / 16307 | 86.37% | 82% | 通过 |

本轮新增/修改关注文件：`lib/sync/cross_device_sync.dart` 87.80%，`lib/features/countdowns/presentation/startup_media_check.dart` 100.00%，`lib/features/pet/application/pet_controller.dart` 96.97%。完整逐文件表见 CI `coverage-report` artifact 的 `coverage-summary.md/.json`。

## 3. 跳过项清单（唯一长期跳过）

| 测试 | 位置 | 适用平台 | 原因 | 重新启用条件 |
|---|---|---|---|---|
| “Windows low-memory mode defaults on and Impeller remains a restart choice” | `test/app_test.dart`（`skip: !Platform.isWindows`） | Windows 桌面 | 用例依赖 Windows 低内存模式/Impeller 默认值分支；Linux 主机按非 Windows 分支运行会得到不同默认值 | 在 Windows runner 执行该测试文件，或在 CI 增加 Windows 测试任务；在此之前不得把它计为通过 |
| 基准脚本（`tool/benchmarks/**`） | 位于 `tool/`，不在 `test/` | 主机 | 按需性能采样，不进入常规全量测试，避免耗时与阈值波动阻断功能回归 | 由性能专项手动/独立任务执行并归档结果 |
| Kotlin / Wear JVM 单测源码 | `wear_app/app/src/test/**` | Android/JDK17 | 当前 Linux 主机无 JDK 17 / Android SDK / 模拟器，`run_compat_lab.py` 标为 `not-run` | 在带 JDK17 + Android SDK 的构建环境执行 Gradle 测试与模拟器验收 |

说明：本轮新增测试文件 `test/tooling/architecture_rules_test.dart`（1）、`test/sync/sync_fault_injection_test.dart`（6）；`test/features/countdowns/data/full_backup_test.dart` 增加 1 项不变量测试，共新增 8 项通过测试，无新增跳过。

## 4. 测试质量约定（本轮落地）

- **架构门禁**：`architecture_rules_test.dart` 每次全量测试都检查分层依赖、已知循环白名单、布局决策入口；新增反向依赖或循环会失败，不靠人工记忆。
- **跨端契约**：`vectors.json` 现含 11 个规范向量（新增 store v1、同步 legacy v1、Wear 离线队列）与 4 个日期语义向量；Python、JS/ArkTS、Dart 同源比对；Kotlin 未跑必须明确写 `not-run`。
- **故障注入优先于正常路径**：同步测试覆盖时钟偏差、旧版客户端墓碑、重复请求/队列重试与分块中途退出；备份测试覆盖导出→清理→导入→再导出→再次导入不变量。
- **性能门禁**：`check_regression.dart` 只比较同主机同环境基线并记录超限理由；1k/10k/25k/50k 内存曲线、备份往返和隔离事件/Widget 基准输出结构化 JSON + Markdown，归档于 `docs/benchmarks/round13/`。
- **不追求测试数量**：重复测试、只断言实现细节的脆弱测试、长期跳过项必须登记原因；新增测试必须对应可复现缺陷、契约或边界。

## 5. 性能与资源基线（主机侧，非真机）

- 完整 1k/10k/25k/50k 隔离事件/Widget 矩阵：`docs/benchmarks/round13/event_stress_benchmark.{md,json}`、`widget_stress_benchmark.{md,json}`。
- 50k 回归门槛（对比 Round10 基线）：`docs/benchmarks/round13/regression_gate.md`，38 项检查全部通过（不同主机绝对耗时仅作同环境对照）。
- 1k/10k/25k/50k 内存曲线：`docs/benchmarks/round13/memory_curve.{md,json}`；主机 RSS 有采样波动，不宣称零增长。
- 1k/10k/25k/50k 完整备份往返：`docs/benchmarks/round13/backup_roundtrip.{md,json}`；50k 仅事件无媒体，导出约 1.6 s、导入约 12.1 s，导入耗时作为下一轮明确优化项，不用真机续航/存储数据替代。

## 6. 未验证与阻塞范围（不得误写为通过）

1. **五平台真实运行**（Windows / Android / iOS / macOS / Linux L2/L3/L4）：当前仅 Linux 主机测试与 GitHub Actions L1 构建，`docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 五个平台均为 `blocked`。
2. **Wear OS**：只有源码与测试向量，未 Gradle 编译、未模拟器安装/运行、未表冠/触摸/配对同步实测。
3. **HarmonyOS**：只有 OpenHarmony 5.0.3.135 公共 SDK 未签名 HAP 预检；官方 SDK 编译、HAP 签名安装、Stage 生命周期、通知、AVPlayer 音频焦点、折叠与 `.cdbak` 真机执行仍阻塞。
4. **真机内存分项**：PSS / Dart Heap / Native Heap 仍需真机或 VM Service；主机诊断中心标 `host-rss-only`，不冒充分项。
5. **无障碍真机**：VoiceOver/TalkBack 读屏、系统字体 1.3 倍以上全页面、键盘全程、高对比、减少动画与低端设备帧率/功耗未执行；现有语义埋点与布局测试仅属于主机 L0。
6. **产品性能**：50k 完整备份导入耗时约 12.1 s 尚未优化；后续需定位 ZIP/校验/写盘占比并评估后台 isolate 或分阶段进度反馈，不能隐瞒为“无问题”。

## 7. 历史轮次记录索引

当前基线为 575 项（574 通过 + 1 跳过）与上述覆盖率；此前 Round10 为 520（519+1）、Round11 为 558（557+1）、Round12 为 567（566+1）。历史数字仅代表对应提交；若与旧文档冲突，以本文件和对应提交的 `git log` / CI artifact 为准。
