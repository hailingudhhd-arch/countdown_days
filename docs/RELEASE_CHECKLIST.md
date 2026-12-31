# 发布检查清单

本清单用于 `countdown_days`（倒数日）的正式 GitHub Release 与商店分发前检查。每一项都需要有可核对的命令输出、CI 运行链接或人工验证记录；**未执行的验证不得勾选**。

当前基线：`0.1.2+3`；首次正式 `v*.*.*` 标签尚未推送；当前测试基线 **647 项（646 通过 + 1 项 Windows-only 跳过）**（以 [测试报告](TEST_REPORT.md) 为唯一入口）；最新已完成 CI 基线为 Round27 文档提交 `135de66`：Cross-platform CI run `53009843773` 8/8 success、Data Contract and HarmonyOS Native CI run `53009843743` success（同轮代码提交 `1552db5` 对应 run `53006367519` 8/8 success、`53006367563` success），仅代表 L1 构建与静态契约检查。项目仍处于发布准备冻结：只接受缺陷、安全问题、性能回归与文档错误，正式 RC 为 **No-Go**（P0-1 与 P0-2 已整改，P0-3 与 P1/P2 尚未逐项完成），冻结条件与发布前待补项见 [功能冻结检查单](RELEASE_FREEZE_CHECKLIST.md)。发布负责人应在每次发布前复制本清单到 Release PR 或 Issue 并逐项填写结果。

## 1. 版本与元数据

- [ ] `pubspec.yaml` 的 `version` 为合法语义化版本 `X.Y.Z+N`，构建号 `N` 单调递增。
- [ ] `installer/countdown_days.iss` 的默认 `#define MyAppVersion` 与 `pubspec.yaml` 版本名一致（不含 `+N`）。
- [ ] `CHANGELOG.md` 存在 `## [X.Y.Z] - YYYY-MM-DD` 段，内容覆盖新增、修复、文档、已知限制。
- [ ] `.fvmrc`、`toolchain_versions.json`、`pubspec.yaml` 的 Dart SDK 约束一致（当前 Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4`、OSV-Scanner `2.8.1`）。
- [ ] 显示名均为“倒数日”，应用标识保持 Android/Linux/Windows/HarmonyOS `io.github.hailingudhhd.countdown_days`、iOS/macOS `io.github.hailingudhhd.countdownDays`，未被改回占位标识。
- [ ] `harmony_app/AppScope/app.json5` 的 `bundleName` 与 Android/Linux 一致，`versionName/versionCode` 与 `pubspec.yaml` 的 `X.Y.Z+N` 一致（当前 `0.1.2/3`）；`dart tool/release_check.dart --manifest-only` 与 `python3 harmony_app/scripts/verify_project_layout.py` 均通过。
- [ ] `ROADMAP.md` 中已完成/计划状态与实际代码一致，不把计划功能写成已发布。
- [ ] 运行 `dart tool/release_check.dart --tag vX.Y.Z --output release-notes.md` 通过（本地无标签时先跑 `--manifest-only`）。

## 2. 代码质量与测试

- [ ] 工作区干净，基于最新 `main`，无未提交修改。
- [ ] 执行 `scripts/check.ps1`（Windows）或 `scripts/check.sh`（macOS/Linux），全部通过：
  - [ ] `dart tool/verify_toolchain.dart` 版本校验通过；
  - [ ] `dart format --output=none --set-exit-if-changed lib test tool` 0 改动；
  - [ ] `flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题；
  - [ ] `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` 全部通过（当前测试数量、跳过项与覆盖率见 [测试报告](TEST_REPORT.md)）；
  - [ ] `tool/coverage_report.dart --enforce` 达标：核心业务 ≥ 90%、存储 ≥ 83%、导入导出 ≥ 84%、全量 `lib/` ≥ 82%。
- [ ] 当前覆盖率记录与最近一次 CI Job Summary/`coverage-report` artifact 一致；没有为凑数字添加无业务断言价值的测试。
- [ ] 运行 `dart tool/audit/architecture_audit.dart`，分层违规与新增循环依赖均为 0；如改动依赖已提交更新后的 `docs/ARCHITECTURE_DEPENDENCIES.md`。
- [ ] 运行共享契约与兼容向量校验（`verify_contracts.py`、`verify_compat_vectors.py`、`harmony_app/scripts/verify_compat_vectors.mjs`、`tool/compat/run_compat_lab.py`），结果与 [测试报告](TEST_REPORT.md) 一致；未执行的 Kotlin 侧明确标注。
- [ ] 如涉及性能、内存或存储改动，附 1k/10k/25k/50k 隔离基准、内存曲线与备份往返结果；与上一基线对比时注明是否同主机/同环境，不把主机 RSS 写成真机 PSS。
- [ ] 涉及日期、重复周期、存储或导入导出的改动已补充对应边界与异常回归测试。
- [ ] 未触碰或覆盖本机真实用户数据目录；测试只使用临时目录或内存实现。

## 3. 自动化 CI 与构建产物

- [ ] 推送 `main` 后 `Cross-platform CI` 8 个 job 全部 success：`quality`、`dependency-audit`、Android、Linux、Windows、macOS、iOS、`summary`。
- [ ] Actions 运行页面可看到覆盖率 Job Summary，且 `coverage-report` artifact 包含 `lcov.info`、Markdown/JSON 摘要与 `flutter-test.log`。
- [ ] `summary` job 的 Job Summary 与 `ci-summary` artifact 显示全部作业通过，且链接对应当前提交 SHA。
- [ ] 核对以下产物均已生成且可下载：
  - [ ] `artifact-android-apk`：`countdown-days-<版本>-android.apk`
  - [ ] `artifact-windows-x64`：ZIP、`-setup.exe`、`SHA256SUMS-windows.txt`
  - [ ] `artifact-linux-x64`：`countdown-days-<版本>-linux-x64.tar.gz`
  - [ ] `artifact-macos-x64`：`countdown-days-<版本>-macos-x64.zip`
  - [ ] `ci-ios-simulator`：`countdown-days-<版本>-ios-simulator-debug.zip`
- [ ] 在至少一台 Windows 干净环境执行 Release 构建与 `scripts/package_windows.ps1` 冒烟（安装、启动、检查数据目录、卸载）。
- [ ] 如本次发布宣称支持某平台真机/模拟器，已附对应设备、系统版本、运行记录并运行 `python3 tool/verification/runtime_evidence.py docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 校验证据结构；否则发布说明必须保留 [PLATFORM_COMPATIBILITY.md](PLATFORM_COMPATIBILITY.md) 中的“未验证”表述。

## 4. 平台签名与分发前置条件

- [ ] Android：已准备 `android/key.properties` 可选正式签名配置、`android/key.properties.example` 与 [Android 正式签名配置说明](ANDROID_RELEASE_SIGNING.md)；**尚未生成真实 keystore 或执行正式签名构建**（无 `android/key.properties` 时 release 回退 debug 签名并输出警告），也未在真机/模拟器安装验证。
- [ ] Windows：已配置代码签名证书（如对外分发），并验证 SmartScreen/安装卸载。
- [ ] macOS：已完成 Developer ID 签名与公证，并确认沙盒下 JSON 导出保存对话框写盘正常（当前 `Release.entitlements` 仅只读用户所选文件权限，未实机验证）。
- [ ] iOS：已配置 Apple Developer Team、证书与 Provisioning Profile，并完成模拟器/真机运行验证（当前仅 `--no-codesign` 模拟器 Debug 构建）。
- [ ] 应用商店元数据（隐私政策链接、截图、年龄分级、权限说明）已按目标商店要求填写；隐私政策与 [PRIVACY.md](PRIVACY.md) 一致。
- [ ] 未将 `--dart-define` 作为密钥存储，未提交 keystore、证书、token 或 `.env`。

## 5. 数据安全与兼容性

- [ ] JSON `schemaVersion: 1` 与 `2` 兼容策略未被改动或绕过；变更时已提升版本并提供迁移/回退测试。
- [ ] SHA-256 完整性校验、`.tmp` 原子写入、`.bak` 恢复、导入前 `backups/pre-import-*.json` 快照与失败回滚均有测试通过；Round26/27 新增的修复前安全快照、journal 提交点、未提交启动回滚、未来 `schemaVersion` fail-closed、JSON 未知字段拒绝与写入后回读也需保持通过（见 [Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)、[Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md) 与 [存储一致性](STORAGE_CONSISTENCY.md)）。
- [ ] 导入预览只读、合并/替换重复判定、空文件替换保护、20 MB/空文件/UTF-8 校验均正常。
- [ ] 导出文件命名、UTF-8 JSON、原子写入与筛选规则未被破坏。
- [ ] 手动执行一次“导出 → 修改事件 → 导入预览 → 合并/替换 → 查看备份”流程，确认不损坏现有数据。
- [ ] 已知限制（媒体路径不随 JSON 迁移、macOS 沙盒导出未验证、Android/iOS/Linux/macOS 未真机验证）已写入 Release Notes。

## 6. 依赖、许可证与素材

- [ ] 运行 `flutter pub deps --style=compact --no-dev`，核对 `docs/THIRD_PARTY_NOTICES.md` 覆盖全部直接运行时依赖（`flutter`、`flutter_localizations`、`liquid_glass_widgets`、`media_kit`、`media_kit_libs_audio`、`media_kit_libs_android_audio` 本地覆盖、`file_selector`、`launch_at_startup`、`crypto`）与传递依赖说明；确认 `package:media_kit` 虽传递引入 `http` 等包，应用业务代码与初始化路径不会主动发起网络请求（2026-12-26 核验：Android 无 `INTERNET` 权限，Dart 业务层无 HTTP 调用）。
- [ ] 核对 `third_party/liquid_glass_widgets/LICENSE`、`third_party/liquid_glass/THIRD_PARTY_NOTICES.md`、`third_party/media_kit_libs_android_audio/LICENSE`（若缺失则按上游 MIT 文本补齐）及 `shaders/` 中各许可证声明存在且与上游一致。
- [ ] 核对 14 张内置壁纸逐张来源与许可证：`assets/licenses/BACKGROUNDS-NOTICES.md`、`AESTHETIC-WALLPAPERS-MIT.txt`、`NORDIC-WALLPAPERS-MIT.txt`、`ROSE-PINE-WALLPAPERS-CC0-1.0.txt`、`DRACULA-WALLPAPER-MIT.txt`，确认打包后的 `assets/licenses/` 完整。
- [ ] 确认仓库不包含未授权音频，且早期内置曲库无残留；仓库仅含自著 CC0 示例提示音 `sample_chime.wav`，核对包内 `assets/audio/library/` 只有 `.gitkeep` 与 `sample_chime.wav`，且与 `assets/licenses/AUDIO-NOTICES.md` 一致；缺失时通过静音降级与选择器隐藏测试。
- [ ] 检查 `dependency-audit` / OSV-Scanner 报告无未处理漏洞；如有，记录 CVE、影响范围、处置（升级/豁免理由）与复测结果。
- [ ] 核对依赖变更没有引入未知许可证或新增遥测/网络行为；如隐私行为变化，已同步更新 `docs/PRIVACY.md`。

## 7. 安全策略与社区文档

- [ ] `SECURITY.md` 中的漏洞报告渠道可用且与实际仓库设置一致：截至 2026-12-26 核验，GitHub 私密漏洞报告 API `private-vulnerability-reporting` 返回 `{"enabled":false}`。发布前必须由仓库管理员在 `Settings → Code security → Private vulnerability reporting` 启用，并再次调用该接口确认 `enabled=true`；未启用前保持 `SECURITY.md` 中的“未启用”说明，且不得把正式 Release 标记为已完成发布准备。
- [ ] `CONTRIBUTING.md` 的首次贡献流程、分支/PR 规范、提交前检查与代码签名要求仍准确；Issue/PR 模板中的命令与 `.github/workflows/ci.yml` 保持一致。
- [ ] Issue/PR 模板、许可证说明、行为守则（如启用）与仓库实际文件一致。
- [ ] 文档链接检查无死链：README、ARCHITECTURE、ARCHITECTURE_GOVERNANCE、ARCHITECTURE_DEPENDENCIES、TEST_REPORT、TROUBLESHOOTING、PLATFORM_COMPATIBILITY、PRIVACY、RELEASE_CHECKLIST、DEVELOPMENT、THIRD_PARTY_NOTICES、COUNTDOWN_DAYS_SHOWCASE.pdf。
- [ ] README、ROADMAP、CHANGELOG、TEST_REPORT、PLATFORM_ACCEPTANCE 的状态一致：测试数量、覆盖率、性能指标与平台验证结论没有互相矛盾的数字；历史报告中的旧数字保留为历史记录并明确标注。

## 8. 打标签与发布

- [ ] 确认 `CHANGELOG.md` 的版本段与日期已提交并推送 `main`，且 CI 对 `main` 最新提交全绿。
- [ ] （可选）手动运行 `release.yml` 的 `workflow_dispatch` 做 dry-run，确认 `validate` 与 `ci` 通过且不创建 Release。
- [ ] 创建并推送标签：

  ```bash
  git tag vX.Y.Z
  git push origin vX.Y.Z
  ```

- [ ] `release.yml` 的 `validate`、`ci`、`publish` 全部成功；`publish` 确认五类必需产物各恰好一个，生成 `release-manifest.json` 与合并 `SHA256SUMS.txt`，且清单 SHA-256 已追加进 `SHA256SUMS.txt`。
- [ ] 在 GitHub Releases 页面核对：
  - [ ] 标题 `倒数日 vX.Y.Z`、标签指向发布提交、发布说明由 `tool/release_check.dart` 生成；
  - [ ] 资产包含 Android APK、Windows ZIP 与安装包、Linux `tar.gz`、macOS ZIP、`release-manifest.json`、`SHA256SUMS.txt`（iOS 模拟器包仅 CI artifact，不进入 Release）；
  - [ ] 下载资产后 `SHA256SUMS.txt` 校验通过，且 `release-manifest.json` 中 commit/tag/版本/各资产 SHA-256 与实际下载文件一致；
  - [ ] Release 说明准确标注签名状态、支持平台与未验证项，没有把未完成功能写成已上线。

## 9. 发布后复核与回滚

- [ ] 在 1–2 台设备（至少 Windows 本机）下载 Release 产物并启动，确认首次启动示例事件、导入导出与数据目录正常。
- [ ] 检查 Release 页面链接、下载权限与 `SHA256SUMS.txt` 可访问。
- [ ] 如发现严重回归：在 GitHub Release 标记问题并撤回/替换资产，发布修订版本 `X.Y.(Z+1)` 或 `X.(Y+1).0`；不要删除用户本地数据或强制覆盖用户事件。
- [ ] 将本次发布日期、标签、CI run、覆盖率、平台验证范围与遗留风险记录到 `CHANGELOG.md` 或 Release Notes 的维护记录中。

## 10. 当前已知阻塞项（首次正式 Release 前必须处理或明确声明）

1. Android 尚未配置真实 keystore：无 `android/key.properties` 时 release 回退 debug 签名；配置入口与校验步骤已准备（见 [Android 正式签名配置说明](ANDROID_RELEASE_SIGNING.md)），缺正式签名构建、证书指纹核对与模拟器/真机安装验证。
2. iOS 无签名与模拟器/真机运行验证。
3. macOS 未签名/未公证，x86_64 以外架构与沙盒导出写盘未验证。
4. Linux 未在桌面环境运行验证。
5. 除 Windows 本机外，其他平台没有真实设备验证记录；如按预发布（pre-release）发布，必须在 Release Notes 中明确标注。
6. 仓库与发布包只包含自著 CC0 示例音 `sample_chime.wav`；早期内置曲库已彻底移除，发布包不得重新注入旧曲目。
7. GitHub 私密漏洞报告功能当前未启用（2026-12-26 首次通过 API 核验，2026-12-31 复核仍为 `enabled=false`），`SECURITY.md` 已如实标注并给出启用前过渡渠道；仓库管理员启用并复核前，此项阻塞正式 Release。
8. `docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 已于 2026-12-30 按 Round14 基线重新生成（12 页 A4 横向，全部为真实 Windows 运行截图，未使用 AI 生成界面图；591 项测试、整体覆盖率 86.55%、CI run `52727119801` 8/8、提交 `fbcd9d0`），可由 `python3 tool/showcase/build_showcase_pdf.py` 复现。**该 PDF 是 Round14 历史视觉快照，其中 591 项测试与旧 CI run 不代表当前基线**；当前测试数字、覆盖率与 CI 以 [测试报告](TEST_REPORT.md) 和最新 `main` 提交为准，发布说明不得引用 PDF 中的旧数字作为当前证据。该文档仅作视觉与功能说明，不能替代五平台 L2/L3 真机运行与 Android 正式签名验收。