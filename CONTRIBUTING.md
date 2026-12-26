# 参与贡献

感谢愿意一起改进「倒数日」。提交代码、文档、设计或问题反馈之前，请先阅读本指南，尽量把改动控制在可验证、可回滚的范围内。

## 开始之前

- 先搜索已有 Issue 和 Pull Request，避免重复劳动。
- 较大的功能或架构改动，请先开一个 Feature Request 说明目标、跨平台影响和测试计划。
- 不要提交真实用户数据、账号密钥、签名证书或未获授权的音频/图片素材。
- 参与本项目即表示同意以仓库根目录的 [LICENSE](LICENSE) 许可发布你的贡献。

## 开发环境

项目锁定 Flutter `3.47.1` / Dart `3.13.1` / Xcode `16.4`（见 `toolchain_versions.json` 与 `.fvmrc`）。完整的环境准备、目录结构和常用命令见 [开发指南](docs/DEVELOPMENT.md)。

最小验证流程：

```powershell
flutter pub get
dart tool/verify_toolchain.dart
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub
flutter test --no-pub --coverage --coverage-path=coverage/lcov.info
dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce
```

macOS / Linux 可将 `flutter` 换成本机路径，脚本入口见 `scripts/check.ps1` 与 `scripts/check.sh`。修改全局工具链版本、`pubspec.yaml` 版本或安装脚本默认版本时，同步更新 `CHANGELOG.md` 与配置一致性测试 `test/tooling_config_test.dart`。

## 代码与设计约定

- 遵循 `analysis_options.yaml` 与 `flutter_lints`，不要通过忽略 lint 来绕过问题。
- 业务规则放在 `domain` / `application`，文件读写放在 `data`，界面放在 `presentation`。
- 日期计算必须显式区分全天事件与定时事件；修改重复规则或月末/闰日逻辑时，同时补充边界测试。
- 核心数据格式只追加可选字段；改变持久化结构时必须提升 `schemaVersion` 并保留对旧版本的读取能力。
- 新交互默认遵守系统“减少动画”与设置里的「按钮回弹与动态交互」开关。
- 不引入未经调研的第三方依赖；新增或替换依赖时同步更新 `docs/THIRD_PARTY_NOTICES.md`。
- 修改界面时，至少检查 Windows 桌面布局，并说明对其他平台的影响或未验证项。

## 提交信息

推荐使用 Conventional Commits 风格：

```text
feat: add annual timeline view
fix: keep weekly events on the same weekday after year rollover
docs: document storage schema v2
test: cover leap-day monthly occurrences
chore: update CI workflow
```

一个提交只做一件事。纯格式化、重构和功能改动尽量拆开，方便审查和回滚。

## Pull Request

- 描述改动解决的问题、实现方式和用户可见变化。
- 写明已运行的检查与测试结果；未执行的平台构建请明确标注。
- 界面改动附截图或短录屏；涉及数据格式时说明迁移与回退路径。
- 保持 PR 聚焦，及时响应审查意见，不强制推送覆盖他人的工作。

## Issue

- 缺陷请使用 Bug Report 模板，写清系统版本、复现步骤、预期结果和实际结果。
- 功能建议请使用 Feature Request 模板，说明使用场景与优先级，而不只是功能名称。
- 安全问题请勿公开提交，按 [SECURITY.md](SECURITY.md) 私下联系维护者。