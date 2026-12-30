# 故障排查

本文档只收录本仓库开发、构建、测试和导入导出流程中真实出现过或由现有代码明确触发的问题。若问题不在列表中，请附带系统版本、`flutter doctor -v`、执行命令和完整报错提交 Issue。

> 操作任何本地数据前，请先关闭应用并复制整个应用数据目录作为额外保险。不要用空文件或未校验的 JSON 覆盖 `countdowns.v1.json`。

## 快速定位

| 现象 | 查看章节 |
|---|---|
| `Toolchain verification failed` | [1. 工具链版本不一致](#1-工具链版本不一致) |
| Android 构建提示 JDK/JAVA_HOME 错误 | [2. Android 构建使用到 JRE](#2-android-构建使用到-jre) |
| Gradle 下载依赖返回 HTTP 429 | [3. Maven Central 限流 429](#3-maven-central-限流-429) |
| Windows 安装包生成失败 | [4. Windows 安装包与 Inno Setup](#4-windows-安装包与-inno-setup) |
| Linux 缺少 GTK/Clang/Ninja | [5. Linux 桌面构建缺少依赖](#5-linux-桌面构建缺少依赖) |
| iOS 构建在签名阶段失败 | [6. iOS 模拟器构建与签名](#6-ios-模拟器构建与签名) |
| macOS 产物名或 Gatekeeper 问题 | [7. macOS 产物名称与未签名警告](#7-macos-产物名称与未签名警告) |
| 启动后提示“无法读取本地倒数日” | [8. 本地事件文件损坏或只读保护](#8-本地事件文件损坏或只读保护) |
| 导入 JSON 报摘要/版本错误 | [9. JSON 导入校验失败](#9-json-导入校验失败) |
| 导入时备份失败或回滚失败 | [10. 导入备份与回滚失败](#10-导入备份与回滚失败) |
| 跨设备导入后封面/声音不显示 | [11. 跨设备导入后媒体路径失效](#11-跨设备导入后媒体路径失效) |
| Android 到期不提醒或没有声音 | [12. Android 到期提醒权限](#12-android-到期提醒权限) |
| 玻璃效果退回、提示不支持 ShaderFilter | [13. Liquid Glass 回退](#13-liquid-glass-回退) |
| 克隆仓库后内置音乐为空 | [14. 仓库不包含内置 OGG 音频](#14-仓库不包含内置-ogg-音频) |
| 修改版本/文档后 `tooling_config_test` 失败 | [15. 版本与工具链配置测试失败](#15-版本与工具链配置测试失败) |
| 完整备份 `.cdbak` 被拒绝或校验失败 | [16. 完整备份校验失败](#16-完整备份校验失败) |
| 完整备份导入中断、启动后只读保护 | [17. 完整备份导入中断与自动恢复](#17-完整备份导入中断与自动恢复) |
| 导出完整备份提示资源缺失/为空 | [18. 完整备份导出资源缺失](#18-完整备份导出资源缺失) |
| 扫描无用资源后出现跳过或删除失败 | [19. 无用资源扫描与清理结果](#19-无用资源扫描与清理结果) |

## 1. 工具链版本不一致

**现象**

```text
Toolchain verification failed: ...
```

`scripts/check.ps1`、`scripts/check.sh` 或 `dart tool/verify_toolchain.dart` 失败，通常发生在切换了另一版 Flutter/Dart、升级了 `.fvmrc` 但未同步 `toolchain_versions.json`，或 `pubspec.yaml` 的 Dart SDK 约束与 Dart 版本不匹配时。

**处理**

1. 确认仓库根目录存在 `.fvmrc`、`toolchain_versions.json`、`pubspec.yaml`，当前固定版本为 Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4`、OSV-Scanner `2.8.1`。
2. 使用仓库脚本引导或指定本地 SDK：

   ```powershell
   dart tool/verify_toolchain.dart --flutter .\work\toolchains\flutter\bin\flutter.bat --dart .\work\toolchains\flutter\bin\dart.bat
   ```

   macOS 可追加 `--xcode` 检查 Xcode 版本。
3. 修改版本号时同步维护 `.fvmrc`、`toolchain_versions.json`、`pubspec.yaml` 的 `environment.sdk` 与 `version`，并运行 `flutter test test/tooling_config_test.dart`。

## 2. Android 构建使用到 JRE

**现象**

Windows 本机执行 `flutter build apk` 或 `flutter doctor` 时，Android Gradle 构建因 `JAVA_HOME` 指向普通 JRE 而无法编译 Kotlin/Java 17 源码（本仓库此前记录：默认 `JAVA_HOME` 为 JRE，而 Android 命令需要 JDK）。

**处理**

- 安装 Android Studio 后，将其自带 JBR 或独立 JDK 17+ 指向 `JAVA_HOME`，例如：

  ```powershell
  $env:JAVA_HOME = 'C:\Program Files\Android\Android Studio\jbr'
  $env:Path = "$env:JAVA_HOME\bin;$env:Path"
  ```

- 本项目本机验证曾使用便携 JBR SDK 25.0.2；不要修改仓库内提交的 JDK 配置。
- 验证：`flutter doctor -v` 中 Java 版本应显示为 JDK 而非 JRE，再运行 Android 构建。

## 3. Maven Central 限流 429

**现象**

GitHub Actions 的 Android job 在下载 Gradle 依赖时收到 Maven Central 返回的 HTTP 429，构建在 `Could not resolve...` 处失败。

**处理**

- CI 已在 Android job 构建前写入临时 Gradle init 脚本 `~/.gradle/init.d/00-maven-central-mirror.gradle`，把 `repo.maven.apache.org` / `repo1.maven.org` 重定向到 Google 托管的 Maven Central 镜像；脚本只存在于 runner，不写入仓库。
- 本地偶发 429 时先重试并检查网络/代理；不要在 `android/` 下提交临时镜像配置。
- 验证：重新触发 `Cross-platform CI` 的 `android` job，日志中应显示仓库 URL 被替换为 `maven-central.storage-download.googleapis.com`。

## 4. Windows 安装包与 Inno Setup

**现象**

执行 `scripts/package_windows.ps1` 时找不到 `ISCC.exe`，或只希望验证 ZIP 而不生成安装包。

**处理**

1. 先构建 Release：

   ```powershell
   .\work\toolchains\flutter\bin\flutter.bat build windows --release
   ```

2. 安装 Inno Setup 6 后执行完整打包：

   ```powershell
   .\scripts\package_windows.ps1
   ```

   默认输出为 `dist/countdown-days-<版本>-windows-x64.zip`、安装包与 `SHA256SUMS-windows.txt`；本地完整安装包脚本对应 `installer/countdown_days.iss`。
3. 只验证压缩包时使用：

   ```powershell
   .\scripts\package_windows.ps1 -SkipInstaller
   ```

4. 若安装包未包含内置音乐，请确认本地 `assets/audio/library/` 已有有授权的 `暮春.ogg`，且未混入其他 OGG 文件（仓库不提交该文件）。

## 5. Linux 桌面构建缺少依赖

**现象**

`flutter build linux` 或 `flutter run -d linux` 在 CMake 配置阶段失败，提示找不到 `gtk+-3.0`、`clang`、`ninja` 或 `pkg-config`。

**处理**

Debian/Ubuntu 安装：

```bash
sudo apt-get update
sudo apt-get install -y git clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev
```

其他发行版安装对应的 Clang、CMake、Ninja、pkg-config 与 GTK 3 开发包。之后执行 `./scripts/bootstrap.sh` 与 `./scripts/check.sh`。Windows 和 WSL 不能代替 Linux 原生 GTK 构建环境。

## 6. iOS 模拟器构建与签名

**现象**

CI 或本地执行 `flutter build ios` 在签名阶段失败，或提示没有可用的开发证书/Provisioning Profile。

**处理**

- 仓库 CI 只验证模拟器 Debug 构建：

  ```bash
  flutter build ios --simulator --debug --no-codesign --no-pub
  ```

- 真机/TestFlight/App Store 发布需要 Apple Developer Team、证书和 Provisioning Profile，当前仓库未配置；不要把签名证书或私钥提交到 Git。
- 模拟器包在 CI 中命名为 `countdown-days-<版本>-ios-simulator-debug.zip`，仅代表编译通过，不代表已在模拟器启动或真机验证。

## 7. macOS 产物名称与未签名警告

**现象**

1. 在 macOS 构建产物中找不到 `countdown_days.app`：实际应用显示名为“倒数日”，Xcode 工程的产品文件与 RunnerTests 宿主均以 `倒数日.app` 为准。
2. 从 CI 下载的 macOS ZIP 未签名/未公证，首次打开被 Gatekeeper 拦截。

**处理**

- 查找 `build/macos/Build/Products/Release/倒数日.app`（或下载 ZIP 中的 `倒数日.app`）。
- 仅在本地开发验证时可通过系统“隐私与安全性”允许打开；正式分发必须在 Apple Developer 账号下完成签名与公证。
- macOS 沙盒当前配置 `com.apple.security.files.user-selected.read-write`；JSON/完整备份导出保存对话框在 macOS 真机上的写盘行为尚未验证，如导出失败请先将事件导出到可写位置或使用其他平台，待 macOS 实机验证后再确认修复状态。

## 8. 本地事件文件损坏或只读保护

**现象**

应用启动后显示：

```text
无法读取本地倒数日。为保护原文件，当前已暂停编辑。
```

控制器进入 `hasReadError = true`，新增/编辑/导入按钮被禁用。触发条件包括 `countdowns.v1.json` 与 `.bak` 都无法通过 JSON/SHA-256 校验，或文件不可读。

**处理**

1. 立即关闭应用，复制整个数据目录备份（路径见 [ARCHITECTURE.md](ARCHITECTURE.md#51-数据根目录)）；Windows 默认为 `%LOCALAPPDATA%\countdown_days\`。
2. 若同目录存在 `countdowns.v1.json.bak`，将损坏的 `countdowns.v1.json` 改名保存后，把 `.bak` 复制为 `countdowns.v1.json`，再启动应用。`.bak` 是上一次原子保存的有效版本。
3. 若存在完整且校验通过的 `countdowns.v1.json.tmp`（异常退出遗留），应用下次启动会自动提升；无需手工重命名。
4. 若主文件丢失但存在 `backups/pre-import-*.json`，选择最近一份有效快照，确认是带 `schemaVersion: 2` 与 `integrity` 的完整文件后复制为主文件。
5. 恢复前可用文本编辑器或 `dart` 校验文件为 UTF-8 JSON；不要手工修改摘要值来“修复”文件，摘要重新计算只能由应用重新保存产生。

## 9. JSON 导入校验失败

**现象与对应原因**

| 预览/错误提示 | 原因 | 处理 |
|---|---|---|
| `JSON 顶层必须是对象，且包含 schemaVersion 与 events。` | 文件不是对象或缺少必需键 | 使用本应用导出的文件，或补齐 `schemaVersion`/`events` |
| `不支持的文件版本：...（仅支持 schemaVersion 1 和 2）。` | 版本不是 1 或 2 | 重新导出；未来版本需先升级应用并实现迁移 |
| `schemaVersion 2 文件缺少 integrity 完整性摘要。` | v2 文件缺少 `integrity` | 重新导出完整文件，勿手工删字段 |
| `Countdown store integrity check failed.` / 摘要不匹配 | 事件 JSON 内容与摘要不一致（损坏或被修改） | 重新导出；仅调整空白或键顺序不会导致失败。该摘要只覆盖事件数组，不防有意重算摘要，也不覆盖封面/音频文件 |
| `schemaVersion 1 文件不应包含 integrity 字段，文件格式或版本标记不一致。` | v1 文件带摘要（常见于把 v2 改成 v1） | 保留原 v2 文件，不要降级 |
| `所选 JSON 文件是空文件` | 选中文件 0 字节 | 重新选择非空文件 |
| `JSON 文件不能超过 20 MB` | 超过导入大小上限 | 拆分导出或筛选导出 |
| `所选文件不是有效的 UTF-8 文本` | 文件编码非 UTF-8 | 转为 UTF-8 后重试 |

导入预览阶段只读，不会修改现有数据；取消对话框不会写入任何文件。

## 10. 导入备份与回滚失败

**现象**

- 确认导入后提示“导入前自动备份失败，未修改本地数据。”：`backups/pre-import-*.json` 无法创建、回读校验失败或磁盘空间不足。
- 提示“导入失败，自动回滚写入也失败，请使用导入前备份恢复。”：主保存失败且写回旧数据也失败。

**处理**

1. 检查应用数据目录所在磁盘剩余空间与写权限；关闭只读/同步占用文件的进程后重试。
2. 不要继续编辑或导入。打开 `countdown_days/backups/`（路径见架构文档），找到时间戳最近的 `pre-import-*.json`，按第 8 节方式恢复。
3. 应用正常回滚成功时会显示“导入失败，已回滚到导入前的数据。”；此时先检查文件权限/磁盘，再重新尝试导入。

## 11. 跨设备导入后媒体路径失效

**现象**

导入 JSON 后事件文字和日期正常，但封面图片或自定义声音不显示/无法播放。

**原因**

JSON 导出只包含事件元数据与媒体文件路径字符串，不包含封面和音频二进制。把同一份 JSON 导到另一台设备后，原设备的绝对路径不存在。

**处理**

在编辑页重新选择封面或声音；应用会把新文件复制到本机 `covers/` 或 `sounds/`。不要手工编辑 JSON 里的路径；导入不会删除目标设备原有媒体文件。

## 12. Android 到期提醒权限

**现象**

Android 上事件到期没有通知/声音，或应用提示精确闹钟权限不足。

**原因与处理**

- Android 13+ 需 `POST_NOTIFICATIONS` 权限：首次启动会请求；拒绝后需在系统应用设置中手动开启通知权限。
- Android 12+ 精确闹钟需要 `SCHEDULE_EXACT_ALARM` 能力：应用检测到不可用时会提示并打开系统设置页；未授予时无法保证准点唤醒。
- 部分厂商系统会额外限制后台自启/电池优化，可能延迟通知；将应用加入不受限制列表后再测试。
- 自定义声音到期时由前台服务 `CountdownSoundService` 播放，通知上有“停止声音”操作；需允许前台服务媒体播放权限（清单中已声明 `FOREGROUND_SERVICE` 与 `FOREGROUND_SERVICE_MEDIA_PLAYBACK`）。
- 以上为代码实现的权限路径；当前仓库尚无 Android 模拟器/真机运行验证记录，若真机行为不符请附带机型与 Android 版本反馈。

## 13. Liquid Glass 回退

**现象**

界面顶部出现 ShaderFilter/GPU 不支持提示，玻璃只显示模糊与着色，没有完整折射/色散；或 Windows 切换重型 GPU 后提示需要重启。

**原因与处理**

- 回退原因见 `LiquidGlassFallbackReason`：图形后端不支持自定义 `ShaderFilter`、着色器程序加载失败或滤镜创建失败。应用会保留基础玻璃效果，不会修改保存的参数。
- Windows 可在“液态玻璃设置”中关闭/开启重型 GPU；切换后按要求完全退出并重启应用生效。
- 若同时出现“检测到内存压力”提示，它不代表 GPU 不兼容，是否关闭重型透镜由用户决定；低配设备建议保留默认低内存设置。
- 不要通过删除 `glass-settings.v1.json` 之外的系统文件来排障；设置文件损坏时应用会回退默认设置。

## 14. 克隆后缺少可选内置音频“暮春”

**现象**

从 GitHub 克隆后，选择器里只有“示例提示音”，看不到“暮春”。

**原因**

`.gitignore` 排除了 `assets/audio/library/*.ogg`。仓库自带自著 CC0 示例提示音 `sample_chime.wav`，`暮春.ogg` 是可选增强文件，默认不存在；`resolveAvailableBundledSoundPaths()` 会按 `AssetManifest` 隐藏任何未真实打包的内置曲目，启动不会失败。

**处理**

- 直接使用“示例提示音”，或保持静音运行。
- 如需“暮春”，将有权使用的 `暮春.ogg` 放入 `assets/audio/library/` 后重新构建；`bundled_sound_catalog_test.dart` 在有该文件时会额外验证非空加载。
- 或直接在事件编辑页导入本地 MP3/WAV/M4A/AAC/OGG（单文件 ≤ 50 MB），应用会复制到私有 `sounds/` 目录。
- 不要从未知来源下载音频填入仓库。

## 15. 版本与工具链配置测试失败

**现象**

`flutter test test/tooling_config_test.dart` 失败，提示版本不一致或缺少 `## [0.1.2] - YYYY-MM-DD` 段；或 `dart tool/release_check.dart` 报错 `Release check failed`。

**处理**

同步以下位置后再运行检查：

1. `pubspec.yaml` 的 `version: X.Y.Z+N`
2. `installer/countdown_days.iss` 的 `#define MyAppVersion "X.Y.Z"`
3. `CHANGELOG.md` 的 `## [X.Y.Z] - YYYY-MM-DD` 段
4. `.fvmrc`、`toolchain_versions.json`、`pubspec.yaml` 的 `environment.sdk`
5. 平台应用标识/显示名相关配置（`test/tooling_config_test.dart` 会断言 Android/Linux/Windows 与 iOS/macOS 标识及版本来源）

验证命令：

```powershell
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub test/tooling_config_test.dart
```

发布前完整校验见 [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md) 与 [DEVELOPMENT.md](DEVELOPMENT.md)。

## 16. 完整备份校验失败

**现象**

选择 `.cdbak` 导入时提示“完整备份校验未通过”或“所选文件不是有效的 `.cdbak` 完整备份压缩包或已损坏”，可能附带 SHA-256、版本、路径或 JSON 错误说明；交互式完整备份单元测试也覆盖这些情况。

**原因与处理**

- 文件不是本应用导出的 `.cdbak`、下载/传输中损坏、被解压工具重新打包、被手动修改，或 `checksums.json` 与包内事件/封面/音频不一致时，应用会在写入任何数据前拒绝导入。
- `manifest.json` 的 `format` 不是 `countdown-days-full-backup`，或 `formatVersion` 高于当前支持的 `1` 时，会提示不支持的备份版本；请升级应用后再试，不要手工修改版本号。
- 包内出现 `assets/` 以外的目录、`..`、绝对路径、盘符、反斜杠、符号链接或重复条目会被判定为非法路径并拒绝。
- 处理：重新从原设备导出完整备份；若原设备仍可用，也可改用“导出 JSON 数据”迁移文字事件（不包含封面/音频副本）。不要用重新计算摘要的方式绕过校验。

## 17. 完整备份导入中断与自动恢复

**现象**

导入 `.cdbak` 时应用崩溃、被杀进程或断电；重启后可能弹出“完整备份自动恢复失败，为保护数据已暂停编辑：…”，或首页进入只读保护状态。

**原因与处理**

- 导入确认后，应用会在 `countdown_days/staging/<txnId>/` 写暂存资源、创建 `backups/pre-full-import-*.json` 快照，并原子写入 `backups/full-import-journal.json`。
- 正常下次启动时，`recoverInterruptedImport` 会比对当前事件与日志中的导入前快照：若未提交，则删除日志列出的新资源并写回导入前事件；若已提交，则保留新事件并只清理暂存与日志。
- 如果启动提示自动恢复失败，说明回滚写入或验证失败，或 `full-import-journal.json` 已损坏/越界。应用会进入只读保护，不会覆盖主事件文件。处理步骤：
  1. 完全退出应用，将整个 `countdown_days/` 数据目录复制到安全位置。
  2. 尝试把 `backups/pre-full-import-*.json` 作为 JSON 数据导入（需先解除只读状态），或交给维护者分析。
  3. 只有在确认 `full-import-journal.json` 已损坏且已保留副本时，才把该日志文件移出 `backups/` 后重启；不要删除 `backups/`、`covers/`、`sounds/` 或主事件文件。
- 导入成功后的结果提示若附带“导入暂存目录清理失败”或“导入事务日志清理失败”，不影响已提交的事件数据；下次启动会自动核对并清理。

## 18. 完整备份导出资源缺失

**现象**

点击“导出完整备份 (.cdbak)”时提示无法导出，原因是某条事件引用的封面或音频不存在、为空或文件名不合法。

**原因与处理**

- 完整备份要求事件引用的每个封面/音频都能实际读取且非空，否则拒绝导出，避免生成“看似成功但无法恢复”的备份包。
- 在事件编辑页重新选择封面或声音，或清除已丢失的封面/声音引用后再导出；编辑页会区分“未设置”与“文件丢失/损坏”。
- 旧版纯 JSON 导出不要求媒体文件存在，只写入路径字符串；若只需要迁移事件文本，可使用“导出 JSON 数据”。

## 19. 无用资源扫描与清理结果

**现象**

点击“扫描无用资源”后没有列出 `.tmp`/`.bak` 文件，或确认清理后提示跳过若干文件、部分文件删除失败。

**原因与处理**

- 扫描只把 `covers/` 与 `sounds/` 下文件名符合 `<受管事件ID>.<受支持扩展名>` 的普通文件视为候选；临时 `.tmp`、备份 `.bak`、未知扩展名、含空格文件名与子目录会出现在“已忽略的非受管文件”计数中，设计上不自动删除。若确认它们是崩溃残留且需要释放空间，请先关闭应用并复制整个数据目录，再自行处理。
- “跳过”常见原因：预览打开后某条事件开始引用该文件、文件已不存在，或同一请求重复提交。此时文件不会删除，重新扫描可确认剩余项。
- “删除失败”会列出最多 5 个失败文件及系统错误。可能是文件被其他程序占用、权限不足或文件系统只读；关闭占用程序后重新扫描并确认即可。已成功删除的其他无用文件不会回滚。
- 如果扫描或清理按钮不可用，说明当前运行模式没有启用真实本地文件服务（例如仅使用内存仓库的测试模式），或应用因本地数据读取失败处于只读保护状态；先按第 8 节处理只读状态。