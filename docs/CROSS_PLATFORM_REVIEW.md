# Countdown Days 跨平台构建与兼容性专项审计


> **历史快照（非当前状态）**：本文记录 2026-12-27 审计基线的当时结论，其中的测试数量、音频是否打包、移动端导出方式等可能已经过时。当前状态以 [README.md](../README.md)、[CHANGELOG.md](../CHANGELOG.md)、[ROADMAP.md](../ROADMAP.md) 与 [TEST_REPORT.md](TEST_REPORT.md) 为准。
> 审计基线：`main` @ `9f57f41`，2026-12-27。只读静态审计与配置核对；未在当前环境执行任何平台构建。  
> 历史结果引用：仓库记录与此前会话核查显示 GitHub Actions run `52044665981` 的 8 个 job 全部 success（质量/覆盖率、依赖审计、Android APK、Linux、Windows、macOS、iOS 模拟器、汇总）。该结果**不代表真机运行验证**，本轮也未重新触发。

## 1. 平台支持矩阵（严格区分验证等级）

| 平台 | 应用标识 / 显示名 / 版本来源 | CI 构建配置 | 历史构建记录 | 模拟器/设备运行 | 本轮验证等级 |
|---|---|---|---|---|---|
| Windows | 可执行名 `countdown_days`；安装包显示名“倒数日”；实际安装包版本默认 `0.1.2`（`installer/countdown_days.iss:2-5`），应用版本由 `pubspec.yaml` `0.1.2+3` 提供 | `windows-2025`：pub 缓存 + `flutter build windows --release --no-pub` + `scripts/package_windows.ps1`（ZIP + Inno Setup 安装包）→ artifact `artifact-windows-x64` | CI 构建成功（历史）；本地此前有 Windows 测试与安装包记录 | 文档/截图有 Windows 真实运行记录（旧基线）；本轮未复验真机；无自动化真机测试 | **CI Release 构建通过（历史）**；无本轮真机验证 |
| Android | namespace/applicationId `io.github.hailingudhhd.countdown_days`；label “倒数日”；versionCode/Name 取自 Flutter `pubspec.yaml` | `ubuntu-24.04`：pub 缓存 + Gradle 缓存 + Maven Central 镜像 + `flutter build apk --release --no-pub` → `artifact-android-apk` | CI 构建成功（历史，但为 debug 签名） | 无设备/模拟器运行记录；Android 原生音频/闹钟仅静态检查 + 单测/README 历史本机描述 | **CI Release APK 构建通过（历史）**；设备验证缺失 |
| Linux | `BINARY_NAME countdown_days`；`APPLICATION_ID io.github.hailingudhhd.countdown_days`；版本来自 Flutter 构建 | `ubuntu-24.04`：安装 clang/cmake/ninja/pkg-config/libgtk-3-dev + pub 缓存 + `flutter build linux --release --no-pub` → x64 tar.gz `artifact-linux-x64` | CI 构建成功（历史） | 无模拟器/真机记录 | **CI Release 构建通过（历史）**；运行验证缺失 |
| macOS | Bundle ID `io.github.hailingudhhd.countdownDays`；显示名由项目配置；版本来自 `FLUTTER_BUILD_NAME` | `macos-15-intel`（仅 Intel x64）：pub 缓存 + pinned Xcode 16.4 + `flutter build macos --release --no-pub` → `artifact-macos-x64` | CI 构建成功（历史）；无 Apple Silicon 构建 | 无运行记录；沙盒 entitlement 有静态缺陷（P1-03） | **CI Release x64 构建通过（历史）**；Apple Silicon/真机验证缺失 |
| iOS | Bundle ID `io.github.hailingudhhd.countdownDays`；显示名“倒数日”；版本占位符来自 Flutter | `macos-15-intel`：pub 缓存 + Xcode 16.4 + `flutter build ios --simulator --debug --no-codesign --no-pub` → `ci-ios-simulator`（不进 Release） | CI 模拟器 Debug 构建成功（历史） | 无模拟器运行/真机记录；无 Release 签名构建 | **CI 模拟器 Debug 构建通过（历史）**；Release/设备验证缺失 |
| Web | 无 `web/` 工程目录，未配置 | 无 | 无 | 无 | **不支持**（若“六平台”说法包含 Web，则未实现，需澄清口径） |

**结论**：五个目标平台均有工程配置且历史上 CI Release（iOS 为模拟器 Debug）构建通过；**没有任何平台的真实设备自动化或本轮复核运行证据**。静态通过/CI 编译不能被表述为真机验证通过。

## 2. 应用标识、名称与版本一致性

| 项目 | 值 / 证据 | 结论 |
|---|---|---|
| 版本号 | `pubspec.yaml:5` `version: 0.1.2+3`；`installer/countdown_days.iss:4` 默认 `0.1.2`；CHANGELOG 存在 `[0.1.2]` 段；`tool/release_check.dart` 与 `test/tooling_config_test.dart` 做一致性校验 | 一致，语义化版本 `0.1.2`，构建号 3；`[Unreleased]` 改动尚未升版本，正式发布前需负责人决定并更新 tag/CHANGELOG/安装包默认版本 |
| Android | `android/app/build.gradle.kts:8,20-30`；label “倒数日” | 一致 |
| Linux | `linux/CMakeLists.txt:7,10` | 一致 |
| Windows | `windows/CMakeLists.txt:7`；`installer/countdown_days.iss:2-5`；`windows/runner/Runner.rc:92` CompanyName “倒数日” | 基本一致；安装包版本默认需发布时显式传入或同步 |
| iOS/macOS | `ios/Runner.xcodeproj/project.pbxproj:386`、`macos/Runner/Configs/AppInfo.xcconfig:11`：`io.github.hailingudhhd.countdownDays`；iOS 测试 Bundle 为 `.RunnerTests` | 与 Android/Linux/Windows 下划线风格不同；README 已说明沿用 Flutter Apple 平台 camelCase 惯例，可接受；需保持长期一致 |
| iOS/macOS 版本 | `ios/Runner/Info.plist:21-25` 与 `macos/Runner/Info.plist:20-22` 使用 `$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)`；xcodeproj 中 `MARKETING_VERSION = 1.0` 为工程默认值，但未用于 Info.plist 最终键值 | 实际包版本预期取自 Flutter；**未在 Apple 平台解包核验**，发布检查表应加入 `CFBundleShortVersionString` 检查 |
| 显示名 | Android/Windows/iOS/macOS 文档与配置为“倒数日”；Linux 桌面文件名/窗口标题需在运行时确认 | 无阻断问题 |

## 3. GitHub Actions CI 工作流核对

### 3.1 Job 结构与依赖

`.github/workflows/ci.yml`（触发：PR、push main、workflow_call、workflow_dispatch；permissions `contents: read`；concurrency 取消旧 run）：

| Job | Runner | 内容 | 依赖/结果 |
|---|---|---|---|
| `quality` | ubuntu-24.04 | checkout → pub 缓存 → setup-toolchain → `flutter pub get` → dart format 检查 → `flutter analyze --fatal-infos --fatal-warnings` → `flutter test --coverage`（失败时把 `[E]` 日志写成 annotation）→ `dart tool/coverage_report.dart --enforce` → 覆盖率摘要写 `$GITHUB_STEP_SUMMARY` → 上传 `coverage-report`（lcov、md、json、test log，保留 14 天） | 质量门禁 |
| `dependency-audit` | ubuntu-24.04 | 下载 pinned OSV-Scanner 并校验 SHA-256 → 扫 `pubspec.lock` → 输出文本/JSON + step summary | 安全门禁 |
| `android` | ubuntu-24.04 | pub + Gradle 缓存、Maven Central 镜像、release APK、SHA256SUMS → `artifact-android-apk` | needs quality, dependency-audit |
| `linux` | ubuntu-24.04 | 安装 GTK/编译依赖、pub 缓存、release tarball → `artifact-linux-x64` | 同上 |
| `windows` | windows-2025 | pub 缓存、release build、`scripts/package_windows.ps1` → `artifact-windows-x64` | 同上 |
| `macos` | macos-15-intel | pub 缓存、Xcode 16.4、`flutter build macos --release` → `artifact-macos-x64` | 同上 |
| `ios` | macos-15-intel | pub 缓存、Xcode 16.4、`flutter build ios --simulator --debug --no-codesign` → `ci-ios-simulator` | 同上 |
| `summary` | ubuntu-24.04 | 汇总 7 个上游 job 结果与产物到 step summary | `if: always()`，needs 全部 |

**正面**：

- 外部 Action 全部固定到完整 commit SHA（checkout v7.0.1、cache v5.1.0、upload-artifact v7.0.2、download-artifact v8.0.2、setup-xcode v1.7.0、flutter-action v2.24.0），并有 `tooling_config_test.dart` 回归约束，防止供应链 tag 漂移。
- 工具链版本集中固定在 `toolchain_versions.json`（Flutter 3.47.1、Dart 3.13.1、Xcode 16.4、OSV-Scanner 2.8.1）和 `.fvmrc`，并在 setup-toolchain 中 `verify_toolchain.dart` 校验。
- 六个 job（quality + 五平台）均有 `~/.pub-cache` 缓存，key 绑定 `pubspec.lock` 哈希并带 restore-key；Android 额外缓存 `~/.gradle/caches`、`~/.gradle/wrapper`，key 绑定 gradle 配置与 wrapper 属性；`subosito/flutter-action` 启用 `cache: true`。
- 覆盖率报告写入 step summary 并上传 artifact；依赖审计独立成 job 并设限时。
- `release.yml` 在 tag push 时先跑 `tool-检查 release_check.dart`（tag/pubspec/installer/CHANGELOG），再调用完整 `ci.yml`，下载五平台 artifact，校验每类恰好 1 个文件并重新生成 `SHA256SUMS.txt`，最后用 `gh release create/upload` 发布；iOS 模拟器 Debug 包不进入 Release。

### 3.2 CI/Release 缺口与问题

| 问题 | 证据 | 影响 |
|---|---|---|
| **P0-01 产物缺少内置音频** | `.gitignore:48-49` 排除 `assets/audio/library/*.ogg`；仓库 `assets/audio/library/` 仅有 `.gitkeep`；CI 各构建 job 在干净检出后直接 `flutter build`；`scripts/package_windows.ps1` 打包的是构建产物与本仓库文件；`release.yml` 发布 `artifact-*` | 通过 GitHub CI/Release 生成的 APK、Windows 安装包/ZIP、Linux/macOS 包全部不含 早期内置 OGG 曲库；应用内 早期内置音乐曲库入口全部失败/提示改用本地导入。README 关于“本地构建与 Windows 安装包已将 早期内置曲目打包”的表述仅对具备未跟踪音库的本地构建成立，与 CI 产物事实冲突（P2-15） |
| **P0-02 Android debug 签名** | `android/app/build.gradle.kts:45-50` release 使用 `signingConfigs.getByName("debug")`；`ci.yml:160-176` 构建并上传；`release.yml` 发布 | 正式发布 APK 可被任意 debug keystore 冒充签名者？更关键是 debug 密钥非机密且不同构建机可能不同：无法安全升级、被应用商店拒收、用户信任链不成立。属于发布阻断项 |
| **无 macOS Apple Silicon 构建** | `ci.yml:249,294` 均为 `macos-15-intel`；`ci.yml:272` 命名 x64 | Apple Silicon 用户只能通过 Rosetta 或自编译；无 arm64 产物 |
| **iOS 仅模拟器 Debug 且不签名** | `ci.yml:291-325` `flutter build ios --simulator --debug --no-codesign`；`release.yml` 下载 artifact 模式不包含 iOS | 无法验证 iOS Release 构建、真机、签名/归档流程；iOS 实际发布能力未经 CI 验证 |
| **构建脚本无签名/公证步骤** | `scripts/package_windows.ps1` 与 `installer/countdown_days.iss` 未出现 SignTool/签名配置；macOS 构建无 Developer ID/notarization | Windows SmartScreen/macOS Gatekeeper 会拦截；正式分发前需提供证书与 CI secrets 流程（或明确只做源码/未签名构建） |
| **缓存策略可改进** | Gradle 缓存仅 Android job；`subosito/flutter-action cache:true` 每 job 独立缓存；pub key 不含 Flutter 版本（但 SDK 版本变化不改变 Pub 解析结果，风险低）；无 Xcode DerivedData 缓存（可接受，体积大） | 属优化项，非缺陷；`restore-keys` 可能复用旧 lock 缓存但 `flutter pub get` 会校验 lock |
| **权限/actionlint** | 历史记录称 `release.yml` 通过 actionlint；本轮无 actionlint 工具未复验；OSV 下载有 SHA 校验但 `osv-scanner` 仅 Linux amd64，CI 仅 Linux 运行 | 无阻断；建议把 actionlint 纳入自动化 job |

## 4. 各平台专项审查

### 4.1 Windows

- **配置**：`windows/CMakeLists.txt` 可执行名 `countdown_days`；`windows/runner/Runner.rc` CompanyName “倒数日”；Inno Setup 安装包名称/版本默认 0.1.2；`scripts/package_windows.ps1` 生成便携 ZIP 与安装包（具体包含 `.ogg` 依赖本地未跟踪文件，CI 中没有）。
- **渲染**：Windows 使用 DWM + OpenGL/采样玻璃回退（`liquid_glass_sampled.dart`），支持自动兼容 Intel HD 4000（历史记录），有“关闭并在重启后降内存”选项；本轮无法复验。
- **持久化**：`storage_directory.dart` 使用 Windows `APPDATA` 或 `LOCALAPPDATA`；主存储、玻璃设置、背景、宠物均写入 `countdown_days` 子目录；`JsonFileCountdownRepository` 在 Windows 忽略大小写路径匹配（`full_backup.dart:1890`）。
- **单实例**：README 声称 Windows/Linux 单实例互斥量；本轮未验证实现（需查 `main.cpp`/runner 或平台桥；静态配置未直接看到互斥锁代码）。此项在发布检查表应保留运行验证。
- **风险**：安装包未签名（P2-12）；封面同步 I/O（P2-08）；Windows 缓存 12 MB 图片缓存较小，可能增加重复解码（权衡内存，可 profile 后调整）。

### 4.2 Android

- **配置**：`AndroidManifest.xml` 权限为通知、精确闹钟、开机广播、WakeLock、前台服务与媒体播放类型；无 `INTERNET` 权限；`MainActivity` exported=true（launcher 必需）；闹钟接收器、停止声音接收器、系统事件接收器、声音服务均 `exported=false`（`AndroidManifest.xml:14-76`）。
- **告警/服务**：`CountdownAlarmScheduler/Receiver/Notification/CountdownSoundService` 使用原生 AlarmManager/通知/前台服务；系统事件接收器监听 BOOT_COMPLETED、TIME_SET、TIMEZONE_CHANGED、MY_PACKAGE_REPLACED、SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED，设计合理。
- **音频**：预览用 `AndroidPreviewAudioController`（MediaPlayer），播放错误已透传到 Dart 并释放状态；后台自定义声音由原生服务播放；未发现 INTERNET 网络能力。
- **打包**：`jniLibs` 目录约 19 MB（6 个 `.so`），通过 `packaging.jniLibs.excludes` 排除 `libmpv.so`、`libmediakitandroidhelper.so` 不进入 APK（`build.gradle.kts:33-43`），但二进制仍存于 Git 仓库（P2-15：仓库体积/来源/许可证审计负担）。
- **阻断项**：release 使用 debug 签名（P0-02）；无真机验证；`SCHEDULE_EXACT_ALARM` 在 Android 12+ 需用户授权，代码有提示（README），本轮未验证系统弹窗路径；预览音频未请求 AudioFocus（P3-02）。

### 4.3 iOS

- **配置**：Bundle ID `io.github.hailingudhhd.countdownDays`，显示名“倒数日”，支持方向列表；`Info.plist` **未见 `UIFileSharingEnabled` / `LSSupportsOpeningDocumentsInPlace`**，因此应用私有 `ApplicationSupport/countdown_days/exports/` 不通过系统“文件”App 暴露。
- **构建**：CI 仅 `flutter build ios --simulator --debug --no-codesign`；无 Release 签名/archive、无真机。Podfile/依赖由 Flutter 管理；本地 `third_party/media_kit_libs_android_audio` 仅覆盖 Android 依赖，iOS 使用上游 `media_kit_libs_audio`。
- **功能限制**：系统级后台通知/闹钟仅 Android 实现（README 已说明）；iOS 退后台由系统暂挂，回前台重新计算。
- **阻断/风险**：移动导出不可达（P1-04）；无 release 验证/签名（P2-12）；`Info.plist` 未声明文件共享/文档类型（若未来改导出方案需同步权限）。

### 4.4 macOS

- **配置**：Bundle ID `io.github.hailingudhhd.countdownDays`；`macos/Runner/Configs/AppInfo.xcconfig` 设置显示名/标识；沙盒启用。
- **Entitlements**：
  - `DebugProfile.entitlements`：`app-sandbox=true`、`allow-jit=true`、`network.server=true`、`files.user-selected.read-only=true`；
  - `Release.entitlements`：`app-sandbox=true`、`files.user-selected.read-only=true`。
  - **缺少 `com.apple.security.files.user-selected.read-write`**。`countdown_data_transfer_dialogs.dart:162-207` 用 `file_selector.getSaveLocation` 取得用户选择路径后直接 `File(path).writeAsBytes`；App Sandbox 下只有 read-only entitlement 时写用户选中位置会失败（`writeCountdownExportFile` 抛文件系统异常）。→ **P1-03**（静态结论，需 macOS 实机/沙盒运行复现确认；若 file_selector 内部使用安全作用域书签/临时例外也可能行为不同，但官方沙盒要求在 entitlements 声明 read-write）。
- **构建**：CI `macos-15-intel` 仅 x64 release，无 arm64/universal、无签名/公证；语音预览使用 media_kit；`launch_at_startup` 不支持 macOS（`launch_at_startup_service_io.dart:12` 仅 Windows）。
- **其他**：`DebugProfile` 的 `network.server` 是 Flutter 调试需要，Release 已移除，正确；窗口隐藏后保留 timer。

### 4.5 Linux

- **配置**：`linux/CMakeLists.txt` `BINARY_NAME=countdown_days`、`APPLICATION_ID=io.github.hailingudhhd.countdown_days`；CI 安装 clang/cmake/ninja/pkg-config/libgtk-3-dev/libstdc++-12-dev。
- **存储**：`storage_directory.dart:29` 使用 Linux 应用数据目录（通常 `~/.local/share` 或 XDG）；主仓库对大小写不敏感仅 Windows；Linux 路径区分大小写，导入导出/孤儿扫描使用正斜杠规范。
- **构建**：仅 x64 压缩包，未打包 `.deb`/AppImage；依赖发行版 GTK 库；`media_kit` 音频库随构建打包（具体依赖需运行验证）；无桌面通知/开机启动？`launch_at_startup` 仅 Windows；README 说明开机自启动开关是 Windows 功能，若在 Linux 设置中显示需确认隐藏/禁用（未发现明显问题，但跨平台 UI 文案应准确）。
- **验证缺口**：无 Linux 运行/音频播放/玻璃渲染实测；CI 仅证明编译/链接通过。

## 5. 跨平台一致性与平台习惯

| 维度 | 观察 | 结论 |
|---|---|---|
| 视觉 | 同一套 Flutter UI，平台差异通过 `Platform.isWindows/Linux/MacOS/Android/IOS` 分支处理（如桌面浮层、移动 sheet、桌面键盘快捷键） | 方向正确；未发现把 iOS 强加给桌面，但无跨平台 golden/截图对比 |
| 存储路径 | 统一由 `storage_directory.dart` 按平台选择；目录名 `countdown_days`；全平台同一 JSON/`.cdbak` 格式 | 好；备份跨设备格式一致 |
| 文件选择 | `file_selector` 桌面支持打开/保存；Android/iOS 仅支持 openFile 后走私有 exports（P1-04） | 移动端与桌面行为不一致且移动端不可用 |
| 音频后端 | 桌面/iOS media_kit；Android 预览原生 MediaPlayer、后台原生服务；错误语义已统一到 Dart 错误码 | 设计合理；Android AudioFocus 缺失，iOS 后台播放能力未验证 |
| 通知/闹钟 | 仅 Android 系统级闹钟/通知；其他桌面平台前台运行播放完成音效；iOS 仅前台 | 文档已说明，但产品上跨平台体验差异大，应在 README/商店说明清晰标注 |
| 单实例/开机启动 | README 称 Windows/Linux 单实例、Windows 开机启动；代码中 `launch_at_startup_service_io.dart:12` 仅 Windows；单实例实现未在本轮静态定位到具体 runner 代码 | 需在对应平台运行验证；非本轮阻断项 |
| 平台 ID | Android/Linux `countdown_days` 与 Apple `countdownDays` 不同但 README 说明 Flutter 默认惯例 | 记录为可接受差异 |

## 6. 跨平台修复与验证建议

### 优先级

1. **P0-01**：明确内置音频分发策略。
   - 若必须随发布包分发：需解决仓库不含文件的问题——将授权音频作为发布流水线的受控 artifact/私有存储注入 CI，或在仓库中包含（仅在版权允许时）；同步更新许可证/来源证明、CI 的 `bundled_sound_catalog_test` 严格模式（干净检出缺音库应失败或由构建前校验拦截），防止发布空音库。
   - 若不分发：从 UI/README/安装包文案移除“早期内置音频曲库已打包”的承诺，改为仅“支持用户导入本地音频”，并在无音库时隐藏内置音乐库条目，避免 大量失败入口。
2. **P0-02**：Android 正式签名：在 CI secrets 注入 keystore + `key.properties`，按 release buildType 配置 signingConfig；本地/无 secrets 时只允许 debug 构建，release 签名缺失应失败而不是回退 debug；发布流程校验 APK 签名证书。
3. **P1-03**：macOS Release/DebugProfile 添加 `com.apple.security.files.user-selected.read-write`（若用安全作用域书签需同时正确配置 `file_selector_macos`），在 macOS 沙盒构建中实测 JSON 与 `.cdbak` 导出。
4. **P1-04**：Android 用 Storage Access Framework（`ACTION_CREATE_DOCUMENT`）或分享面板；iOS 用 `UIDocumentPickerViewController` 导出或 `UIActivityViewController` 分享；保留私有目录仅作回退并明确告知路径。需要平台原生 channel 或 `file_selector` 新能力（当前版本无 save dialog on mobile）；不要仅显示不可达路径。
5. **P2-12**：Windows 代码签名（如具备证书）+ Inno Setup 签名；macOS universal/arm64 构建 + Developer ID 签名/公证；增加 iOS Release 无签名 archive 编译验证（至少 `flutter build ios --release --no-codesign`）与真机手工清单；启用 GitHub 私密漏洞报告。
6. **P2-15**：评估从 Git 仓库移除 `jniLibs/*.so` 或通过 Git LFS/构建期下载+校验哈希管理，减小仓库体积并清晰记录上游版本/许可证；更新 `docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 与 README 测试记录到发布时最新基线。

### 每平台发布前验证命令/清单

```bash
# 通用质量门禁（在具备 Flutter 3.47.1 / Dart 3.13.1 的机器或 CI）
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --fatal-infos --fatal-warnings
flutter test --coverage --coverage-path=coverage/lcov.info
dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce

# 各平台构建（与 CI 对齐；本轮未执行）
flutter build windows --release --no-pub   # + scripts/package_windows.ps1
flutter build linux --release --no-pub
flutter build apk --release --no-pub       # 需正式签名配置
flutter build macos --release --no-pub     # 需在 Intel + Apple Silicon 各验证/生成 universal
flutter build ios --simulator --debug --no-codesign --no-pub
flutter build ios --release --no-codesign  # 建议加入 CI 仅编译检查
```

**运行验证（必须由具备设备的负责人执行并记录）：** 启动/首帧、新建/编辑/删除/重复/月历、封面与音频导入播放、权限弹窗（Android 通知/精确闹钟）、锁屏/后台闹钟、导出 JSON 与 `.cdbak` 到用户可见位置（Windows/macOS/Android/iOS）、导入恢复、宠物数据保存/损坏恢复、深色/浅色与不同 DPI/字体缩放。未执行上述验证前，任何“全平台可用”的结论都不成立。