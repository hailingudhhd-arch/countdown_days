# 功能冻结与发布准备检查单（Round14 起；Round27 更新当前基线）

最后更新：2027-01-01（Round27：完成第一阶段 P0-2 存储一致性整改，继续发布准备冻结）

**现行发布冻结规则（自候选发布版本起生效）**：进入候选发布版本之后，只允许修复缺陷、安全问题、性能回归和文档错误；新增功能必须等下一个开发周期。当前项目仍处于发布准备冻结中，P0-1 与 P0-2 已整改但 P0-3 与 P1/P2 尚未逐项完成，正式 RC 仍为 **No-Go**。当前基线见 [测试报告](TEST_REPORT.md)（本地 647 项：646 通过 + 1 项 Windows-only 跳过）与 [Round27 P0-2 整改报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)。

历史沿革：冻结日期 2026-12-30；冻结基线 `main` 分支 Round16 收尾 `bad3caa`。Round16 完成后重新进入发布准备冻结，见 [Round16 维护报告](MAINTENANCE_REPORT_2026-12-30_ROUND16.md) 与 [产品成熟度审计](PRODUCT_MATURITY_AUDIT.md)。下方第 2 节为 Round16 冻结核对的历史快照，当前状态以本页顶部、[ROADMAP](../ROADMAP.md) 与 [TEST_REPORT](TEST_REPORT.md) 为准。

## 1. 冻结规则

- 自 Round16 收尾起**停止新增功能**；进入候选发布版本后只允许修复缺陷、安全问题、性能回归和文档错误；新增功能必须等下一个开发周期。
- 新增用户功能必须先由用户明确解除冻结，不得以“顺手优化”为名绕过。
- 本清单是**开发冻结门禁**，不等同于正式发布签收；正式发布仍需补齐第 4 节平台与真机验收证据。

## 2. 冻结条件核对（Round16 历史快照，不代表当前发布门禁）

| # | 条件 | 要求 | 当时状态（Round16） | 证据位置 |
|---:|---|---|---|---|
| 1 | 静态分析无错误和警告 | `dart format --output=none --set-exit-if-changed lib test tool` 与 `flutter analyze --no-pub --fatal-infos --fatal-warnings` 通过 | 通过：Round16 格式 184 文件 0 改动，静态分析 0 问题 | `docs/TEST_REPORT.md` 第 1 节、[Round16 报告](MAINTENANCE_REPORT_2026-12-30_ROUND16.md) 第 2 节 |
| 2 | 自动化测试全部通过，平台跳过项有明确原因 | 全量 Flutter 测试无失败；唯一跳过项必须登记原因与重启用条件 | 通过：605 项（604 通过 + 1 Windows-only 跳过，Round16 本地；新增 11 项） | `docs/TEST_REPORT.md` 第 1、3 节 |
| 3 | 备份、恢复、导入和导出异常测试通过 | ZIP 损坏/超限、导入提交前后异常、恢复日志、设置/背景回退、移动导出 Dart 通道测试全部通过 | 通过；Round16 另新增撤销保存失败回滚媒体/保留重试令牌测试，既有备份恢复测试无回归 | `docs/TEST_REPORT.md` 第 1、4 节；Round14 报告第 3 节 |
| 4 | 50,000 条事件性能没有未解释的明显回归 | 同主机对比 Round10 基线回归门槛通过；任何超限/波动须有数据解释与重新测量记录 | 通过（沿用证据）：38/38；Round16 未改事件排序/存储热路径，未重新采样 50k；50k 备份导入仍慢，单列为发布前观察项 | `docs/benchmarks/round14/regression_gate.md`；Round16 报告第 2 节 |
| 5 | 五平台构建成功 | 远端 GitHub Actions 中 Android APK、iOS 模拟器、Windows、Linux、macOS 与质量/汇总 job 全部 success | 通过：Round16 提交 `bad3caa` 的 run `52789806046` 8/8 success（iOS 构建缓存恢复有 warning，但 job 最终成功）；独立 Data Contract CI run `52789806055` success | `https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52789806046` |
| 6 | README、ROADMAP、CHANGELOG 状态一致 | 三处均写明 Round16、605 项测试、重新冻结、最新基线与阻塞项 | 通过（Round16 更新） | `README.md`、`ROADMAP.md`、`CHANGELOG.md` 顶部；`docs/TEST_REPORT.md` |
| 7 | 本地修改推送后，远端 CI 成功 | 本次提交推送 `main` 后的 Actions run conclusion 为 success（8/8），Data Contract CI 同步成功 | 通过：提交 `bad3caa` 的 Cross-platform CI run `52789806046` conclusion success（8/8），Data Contract CI run `52789806055` conclusion success；后续文档补记提交仅改文档并再次核对 CI | `https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52789806046` |

**状态口径（仅适用于 Round16 历史节点）**：上表 7 项当时全部为“通过”，可声明当时“达到冻结条件并转入正式发布准备”；这不等于正式发布签收。当前 Round27 基线、P0-3 与 P1/P2 未完成项、平台与真机证据缺口以本页顶部、[ROADMAP](../ROADMAP.md)、[TEST_REPORT](TEST_REPORT.md) 与 [PLATFORM_ACCEPTANCE](PLATFORM_ACCEPTANCE.md) 为准，正式 RC 仍为 **No-Go**。

## 3. 冻结后允许/禁止清单

| 允许 | 禁止 |
|---|---|
| 修复导致无法发布、数据损坏或构建失败的 P0 缺陷；Round16 用户明确指定的产品成熟度收尾项（首次启动引导、删除单级撤销、统一错误反馈、截图与迁移文档） | 新页面、新功能、新同步能力、新主题/视觉特性（Round16 收尾后不再新增） |
| 补测已存在的发布阻断路径，且不改变功能语义 | 以“提高覆盖率”为由无限扩写测试或重构 |
| 补齐真机/模拟器证据、截图、运行日志与发布说明 | 用主机测试、CI 构建或公共 SDK 预检冒充真机验收 |
| 纠正文档数字、链接、错别字 | 改写 git 历史、隐藏 known issue 或回退用户数据兼容 |

## 4. 发布准备阶段必须补齐（不改变冻结条件）

1. **移动端导出真机验证**：Android（API 24+ 与较新版本）和 iOS 15+ 至少各一台真机/模拟器点按系统保存面板，验证 `content://` / “文件”应用导出、取消、写入失败与旧壳回退。
2. **五平台真实运行证据**：按 `docs/PLATFORM_ACCEPTANCE.md` 补齐 Windows、Android、iOS、macOS、Linux L2/L3/L4 证据，更新运行 manifest。
3. **平台构建与安装**：Wear OS Gradle/模拟器/配对同步；官方 HarmonyOS SDK、HAP 签名安装与真机；Kotlin 契约向量 `not-run` 清零。
4. **真机资源与无障碍**：PSS/Dart Heap/Native Heap、VoiceOver/TalkBack、系统字体 1.3 倍以上、高对比、减少动画、键盘全程。
5. **已知性能项**：明确是否接受 50k 完整备份导入约 15 s 的发布风险；若需要优化，应作为独立发布阻断修复实施并复测，不混入新功能。
6. **发布签收**：完成 `docs/RELEASE_CHECKLIST.md` 全部条目，确定版本号/标签与发布说明后再正式发布。
7. **发布材料与签名配置（2026-12-30 更新）**：展示 PDF 已按 Round14 基线重新生成（`tool/showcase/build_showcase_pdf.py`，真实 Windows 截图）；Android 正式签名配置入口、示例文件与说明文档已准备，真实 keystore、正式签名 APK/AAB 构建与真机安装仍待发布负责人执行（见 [Android 正式签名配置说明](ANDROID_RELEASE_SIGNING.md)）。
