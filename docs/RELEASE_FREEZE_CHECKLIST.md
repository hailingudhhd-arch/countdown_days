# 功能冻结与发布准备检查单（Round14 起，Round15 冻结内补丁）

冻结日期：2026-12-30  
冻结基线：`main` 分支 Round14 提交（报告见 [第十四轮维护报告](MAINTENANCE_REPORT_2026-12-30_ROUND14.md)）；2026-12-30 Round15 在冻结内完成 P0 工程一致性补丁（提交 `8845cf0`：身份/版本统一、ZIP 中央目录预检、发布物清单工具与文档纠错，不新增用户功能）；随后补齐 GitHub `workflow` scope，启用此前被拒的两条 workflow：`.github/workflows/data-contract.yml` 与 `.github/workflows/release.yml` 发布清单接线。

## 1. 冻结规则

- 自本清单生效起**停止新增功能**；只允许 P0 发布阻断缺陷修复、验收证据补充与文档纠错。
- 新增用户功能必须先由用户明确解除冻结，不得以“顺手优化”为名绕过。
- 本清单是**开发冻结门禁**，不等同于正式发布签收；正式发布仍需补齐第 4 节平台与真机验收证据。

## 2. 冻结条件核对

| # | 条件 | 要求 | 当前状态 | 证据位置 |
|---:|---|---|---|---|
| 1 | 静态分析无错误和警告 | `dart format --output=none --set-exit-if-changed lib test tool` 与 `flutter analyze --no-pub --fatal-infos --fatal-warnings` 通过 | 通过 | `docs/TEST_REPORT.md` 第 1 节、Round14 报告第 5 节 |
| 2 | 自动化测试全部通过，平台跳过项有明确原因 | 全量 Flutter 测试无失败；唯一跳过项必须登记原因与重启用条件 | 通过：594 项（593 通过 + 1 Windows-only 跳过，Round15 本地） | `docs/TEST_REPORT.md` 第 1、3 节 |
| 3 | 备份、恢复、导入和导出异常测试通过 | ZIP 损坏/超限、导入提交前后异常、恢复日志、设置/背景回退、移动导出 Dart 通道测试全部通过 | 通过 | `docs/TEST_REPORT.md` 第 1、4 节；Round14 报告第 3 节 |
| 4 | 50,000 条事件性能没有未解释的明显回归 | 同主机对比 Round10 基线回归门槛通过；任何超限/波动须有数据解释与重新测量记录 | 通过：38/38；首次 RSS 基线漂移与重跑记录见 Round14 报告第 6 节；50k 备份导入仍慢，单列为发布前观察项 | `docs/benchmarks/round14/regression_gate.md` |
| 5 | 五平台构建成功 | 远端 GitHub Actions 中 Android APK、iOS 模拟器、Windows、Linux、macOS 与质量/汇总 job 全部 success | 通过：Round15 收尾提交 `09e3b48` 的 run `52770349901` 8/8 success；独立 Data Contract CI run `52770349788` success | `https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52770349901` |
| 6 | README、ROADMAP、CHANGELOG 状态一致 | 三处均写明 Round15、594 项测试、冻结状态、最新基线与阻塞项 | 通过（Round15 更新） | `README.md`、`ROADMAP.md`、`CHANGELOG.md` 顶部 |
| 7 | 本地修改推送后，远端 CI 成功 | 本次提交推送 `main` 后的 Actions run conclusion 为 success（8/8） | 通过：Round15 收尾提交 `09e3b48` 的 Cross-platform CI run `52770349901` conclusion success（8/8），Data Contract CI run `52770349788` conclusion success；后续文档记录提交同样等待 CI 通过 | `https://github.com/hailingudhhd-arch/countdown_days/actions/runs/52770349901` |

**状态口径**：上表 7 项已全部为“通过”，可声明“达到冻结条件并转入正式发布准备”；这不等于正式发布签收，第 4 节平台与真机证据仍须补齐。

## 3. 冻结后允许/禁止清单

| 允许 | 禁止 |
|---|---|
| 修复导致无法发布、数据损坏或构建失败的 P0 缺陷（Round15 的身份/版本、中央目录预检与发布清单属于此类） | 新页面、新功能、新同步能力、新主题/视觉特性 |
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
