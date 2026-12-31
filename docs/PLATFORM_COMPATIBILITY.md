# 平台兼容性

本文档记录 `countdown_days`（倒数日）在 Windows、Linux、macOS、Android、iOS 五个平台上的配置、构建要求与实际验证状态。**“CI 编译通过”不等于“模拟器运行验证”或“真实设备验证”**；没有证据的项目明确标为“未验证”。

基线时间：2026-12-26 初版（2026-12-31 Round18 复核音频与 CI 说明；2027-01-01 Round27 更新当前 CI 基线）；应用版本：`0.1.2+3`；工具链：Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4`。

逐项验收步骤、L0–L4 验证等级与发布前报告模板见 [五平台验收表](PLATFORM_ACCEPTANCE.md)。

## 1. 统一身份与版本来源

| 项目 | Android | Linux | Windows | iOS | macOS |
|---|---|---|---|---|---|
| 应用显示名 | 倒数日 | 倒数日 | 倒数日 | 倒数日 | 倒数日 |
| 应用标识 | `io.github.hailingudhhd.countdown_days` | `APPLICATION_ID = io.github.hailingudhhd.countdown_days` | 单实例互斥量 `Local\io.github.hailingudhhd.countdown_days.single_instance` | `io.github.hailingudhhd.countdownDays` | `io.github.hailingudhhd.countdownDays` |
| 测试标识 | — | — | — | `io.github.hailingudhhd.countdownDays.RunnerTests` | `io.github.hailingudhhd.countdownDays.RunnerTests` |
| 版本名/构建号 | `flutter.versionName` / `flutter.versionCode`（来自 `pubspec.yaml`） | 随 Flutter 构建 | `FLUTTER_VERSION`（Runner.rc）；安装脚本默认 `0.1.2` | `$(FLUTTER_BUILD_NAME)` / `$(FLUTTER_BUILD_NUMBER)` | 随 Flutter 构建 |
| 最低系统/配置 | 沿用 Flutter `minSdkVersion`/`targetSdkVersion` | CMake 3.13+、GTK 3 开发包 | CMake 3.15+、`_WIN32_WINNT=0x0A00`（Windows 10+） | iOS 15.0+ | macOS 12.0+ |
| 标识配置位置 | `android/app/build.gradle.kts`、`AndroidManifest.xml` | `linux/CMakeLists.txt` | `windows/runner/main.cpp`、`Runner.rc` | `ios/Runner/Info.plist`、`ios/Runner.xcodeproj/project.pbxproj` | `macos/Runner/Configs/AppInfo.xcconfig`、`macos/Runner.xcodeproj/project.pbxproj` |

说明：Apple 平台使用 Flutter/Apple 约定的 camelCase Bundle ID `countdownDays`，其余平台使用 `countdown_days`；两者的反向域名主体均为 `io.github.hailingudhhd`，与 `scripts/bootstrap.*` 的 `--org io.github.hailingudhhd` 一致。`test/tooling_config_test.dart` 会断言这些标识、显示名和版本来源不被改回占位值。

## 2. 验证状态矩阵

状态只记录可追溯证据；“不适用”表示该平台没有移动端意义的模拟器，不表示已验证。

| 平台 | Debug 编译通过 | Release 构建通过 | 模拟器运行验证 | 真实设备验证 | 证据与限制 |
|---|---|---|---|---|---|
| Windows | 未单独复核 | 是（CI + 本机） | 不适用（桌面平台） | 是（本机运行） | 2026-12-26 在 Windows 本机运行 `countdown_days.exe` 并截取真实界面（0.1.2 周期）；CI 在 `windows-2025` 构建 Release ZIP 与 Inno Setup 安装包 |
| Android | 未单独复核 | 是（CI Release APK，debug 签名） | 未验证 | 未验证 | CI 在 `ubuntu-24.04` 执行 `flutter build apk --release`；未在模拟器启动，也未在真机验证；Release 签名仍使用 debug keystore |
| iOS | 是（CI 模拟器 Debug 编译） | 未验证 | 未验证（仅构建，未启动模拟器） | 未验证 | CI 在 `macos-15-intel`、Xcode `16.4` 执行 `flutter build ios --simulator --debug --no-codesign`；无签名、未运行 |
| Linux | 未单独复核 | 是（CI `tar.gz`） | 不适用（桌面平台） | 未验证 | CI 在 `ubuntu-24.04` 构建 Release `countdown-days-<版本>-linux-x64.tar.gz`；未在 Linux 桌面环境启动 |
| macOS | 未单独复核 | 是（CI ZIP，未签名/未公证） | 不适用（桌面平台） | 未验证 | CI 在 `macos-15-intel`、Xcode `16.4` 构建 x86_64 Release ZIP；未在 Mac 真机运行，未签名/未公证 |

补充说明：

- 仓库早期 0.1.2 的 CI 曾配置五平台 Debug 构建，但相关提交没有保留可追溯的 GitHub Actions 运行记录，因此这里不把“配置存在”写成“Debug 编译通过”。
- 最近的完整 CI 记录可在 [Cross-platform CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml) 查看；当前基线为 Round27 提交 `135de66`（Cross-platform CI run `53009843773` 8/8 success，Data Contract CI run `53009843743` success，647 项：646 通过 + 1 Windows-only 跳过，详见 [测试报告](TEST_REPORT.md)）。第三轮工程审查开始前的 run `51963815324`（提交 `ece36f9`，7 个 job，当时尚未加入 `summary` job）仅作历史记录，不代表当前基线。
- 当前工作流的 8 个 job 为：`quality`、`dependency-audit`、Android、Linux、Windows、macOS、iOS 与 `summary`。

## 3. 各平台构建要求

### Windows

- 本机：Windows 10/11，Visual Studio 2022 勾选 “Desktop development with C++”，并安装 Windows SDK。
- Flutter 桌面构建：

  ```powershell
  flutter pub get
  flutter build windows --release
  ```

- 生成安装包需 Inno Setup 6（`ISCC.exe`），通过 `scripts/package_windows.ps1` 调用；仅验证 ZIP 可加 `-SkipInstaller`。
- 特性：单实例互斥量、DWM 背景诊断、隐藏到托盘/最小化后后台计时、原生开机启动项（默认关闭，仅在用户开启时写入当前用户启动项）、默认低内存渲染路径，重型 GPU 路径切换后需重启。
- 产物：`countdown-days-<版本>-windows-x64.zip`、`countdown-days-<版本>-windows-x64-setup.exe`、`SHA256SUMS-windows.txt`。
- 限制：未配置代码签名与商店身份；未在纯净新系统上做安装/卸载自动化验证。

### Android

- 本机：Android Studio、Android SDK（API 36 等按 README 初始化）、Platform-Tools、JDK 17+；不要把 `JAVA_HOME` 指向 JRE。
- 构建：

  ```powershell
  flutter pub get
  flutter build apk --release
  ```

- 包标识 `io.github.hailingudhhd.countdown_days`，显示名“倒数日”，Kotlin 源码位于 `android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/`。
- 权限：`POST_NOTIFICATIONS`、`SCHEDULE_EXACT_ALARM`、`RECEIVE_BOOT_COMPLETED`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`；无 `INTERNET` 权限。
- 特性：原生 `AlarmManager` 到期闹钟、本地通知、开机/时间/时区变化重排、自定义声音前台播放服务、`MediaPlayer` 音频预览（不打包 `libmpv.so`）。
- 限制：Release 构建仍使用 debug 签名（`android/app/build.gradle.kts` 中 `signingConfig = signingConfigs.getByName("debug")`），不可直接用于应用商店；无模拟器/真机验证；厂商后台限制可能影响提醒准点率。

### Linux

- 构建依赖：Clang、CMake ≥ 3.13、Ninja、pkg-config、GTK 3 开发包、`libstdc++-12-dev`（Debian/Ubuntu）。
- 构建：

  ```bash
  flutter pub get
  flutter build linux --release
  ```

- 输出：`countdown-days-<版本>-linux-x64.tar.gz`（含 bundle、`lib/`；仅含随仓库的自著 CC0 示例提示音 `sample_chime.wav`）。
- 应用 ID：`io.github.hailingudhhd.countdown_days`；窗口标题“倒数日”。
- 限制：未在 Linux 桌面环境启动验证；系统托盘/最小化行为、不同发行版 GTK/GPU 差异尚未实机确认。

### macOS

- 构建依赖：macOS 12+、Xcode 16.4、CocoaPods；CI 使用 `macos-15-intel` 生成 x86_64 构建。
- 构建：

  ```bash
  flutter pub get
  flutter build macos --release
  ```

- 产物：`countdown-days-<版本>-macos-x64.zip`，应用包实际名为 `倒数日.app`（Xcode 工程中产品引用与 RunnerTests 宿主均已同步为 `倒数日.app`）。
- 沙盒权限：`DebugProfile.entitlements` 含 `app-sandbox`、`files.user-selected.read-write`、`cs.allow-jit`、`network.server`（Flutter 调试需要）；`Release.entitlements` 含 `app-sandbox`、`files.user-selected.read-write`。应用代码不发起网络请求。
- 限制：未签名、未公证，未在 Mac 真机运行；JSON/完整备份导出保存对话框的写盘行为尚未在 macOS 真机验证，属于发布前需确认的风险项；arm64/通用二进制未验证。

### iOS

- 构建依赖：macOS、Xcode 16.4、CocoaPods；部署目标 iOS 15.0；Bundle ID `io.github.hailingudhhd.countdownDays`。
- CI 只验证模拟器 Debug：

  ```bash
  flutter build ios --simulator --debug --no-codesign --no-pub
  ```

- 产物：`countdown-days-<版本>-ios-simulator-debug.zip`（保留 14 天）。
- 限制：没有 Apple 签名证书/Provisioning Profile；未在模拟器启动，未做真机验证；没有声明系统通知、桌面/锁屏组件、后台音频或相册/相机权限（文件选择使用系统文档选择器）。

## 4. 共享运行时与验证边界

- 所有平台共享 Dart 业务层、JSON 存储格式（`schemaVersion` 1/2 兼容）与导入导出校验规则；存储根路径不同但都落在应用私有目录（见 [ARCHITECTURE.md](ARCHITECTURE.md#51-数据根目录)）。
- Liquid Glass 依赖 GPU/图形后端对自定义 `ShaderFilter` 的支持；不支持时会回退到基础模糊/着色。当前只在 Windows 本机做过完整界面截图验证，其他平台仅有 CI 编译结果，不能推断光学效果一致。
- 仓库仅包含自著 CC0 示例提示音 `assets/audio/library/sample_chime.wav`，会随所有平台构建打包；早期内置曲库已彻底移除。启动时按 `AssetManifest` 过滤真实可用内置音频，缺失时降级静音并保留本地导入。
- 平台原生代码（Android Kotlin、Windows C++ Win32/DWM、Linux GTK、Apple Runner）不在 `flutter test` 覆盖率统计范围内；它们当前没有自动化原生测试，改动后必须通过对应平台构建与人工验证。

## 5. 未解决问题清单（截至 2026-12-26）

1. Android 真机/模拟器运行验证缺失；Release 签名未配置。
2. iOS 无模拟器启动与真机验证；无签名发布配置。
3. Linux/macOS 无真实设备运行验证；macOS 未签名/未公证，x86_64 以外架构未验证。
4. macOS 沙盒只读文件权限与 JSON 导出保存对话框的写盘兼容性待实机确认。
5. 除 Windows 外，其余平台尚未建立真实设备验证矩阵；README 与本文档均不将其标记为完成。
6. Liquid Glass 在不同 GPU/驱动上的表现只在 Windows 本机与 CI 编译层面有记录，跨平台光学一致性待真机验证。