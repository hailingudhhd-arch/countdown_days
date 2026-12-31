# Countdown Days 安全、依赖与许可证专项审计


> **历史快照（非当前状态）**：本文记录 2026-12-27 审计基线的当时结论，其中的测试数量、音频是否打包、移动端导出方式等可能已经过时。当前状态以 [README.md](../README.md)、[CHANGELOG.md](../CHANGELOG.md)、[ROADMAP.md](../ROADMAP.md) 与 [TEST_REPORT.md](TEST_REPORT.md) 为准。
> 审计基线：`main` @ `9f57f41`，2026-12-27。只读静态审计；未做动态渗透、真机调试、网络抓包或二进制逆向。  
> 限制：当前无 Flutter/Dart SDK；未重新触发 OSV/GitHub API（GitHub 私密漏洞报告接口本轮返回 403，无法复核当前开关，结论以仓库 `SECURITY.md` 2026-12-26 记录为据并标注）。

## 1. 安全结论摘要

**项目安全基础较好**：这是一个无自建后端、无账号体系、无遥测的离线本地应用；Android 未申请 `INTERNET` 权限；系统组件最小暴露；主数据摘要边界表述诚实；导入/备份对路径穿越、符号链接、重复条目、大小与类型做了多层校验；没有发现硬编码密钥、远端代码执行、WebView、动态脚本或任意 URL 拉取。

**但正式发布前有需要关闭的安全/信任缺口**：

1. **P0-02 Android Release APK 使用 debug 签名**（`android/app/build.gradle.kts:45-50`）并会被 `release.yml` 发布。
2. **P0-01 内置音频资产不在仓库**，发布包却宣称/展示 早期内置音乐曲库；在分发与许可证材料上都是缺口（不是传统漏洞，但属于发布合规/供应链完整性问题）。
3. **P1-07 `.cdbak` 解压大小校验过晚 + `archive 4.1.0` 的 `verify: true` 不执行 CRC**，恶意压缩包可导致内存耗尽/闪退；文档“ZIP 完整性”表述过度。
4. **P2-05 普通 JSON 导入保留任意外部媒体绝对路径**，UI 会展示/播放对应本机文件；无外传通道，但可能被恶意文件用于显示用户未预期的本地图片/音频。
5. **P2-12 GitHub 私密漏洞报告未启用**（按 SECURITY.md 记录），`SECURITY.md` 与实际渠道状态一致且诚实披露，但对外发布前应启用。
6. `SECURITY.md` 与 `RELEASE_CHECKLIST.md` 已将“未启用前不得标记正式发布完成”写清，这是正面做法。

## 2. 威胁模型与攻击面

| 资产 | 威胁 | 现有控制 | 残余风险 |
|---|---|---|---|
| 倒数事件 JSON | 意外损坏、人为改值、磁盘截断 | 规范 JSON SHA-256、独立 schemaVersion、tmp/bak 原子替换、读取失败只读保护 | 摘要非签名，有意攻击者可重算（文档已说明）；无问题 |
| 封面/音频 | 路径穿越、超限文件、符号链接、缺失/损坏 | 受管目录、事件 ID 正则（写入路径）、托管文件名限制、音频 50 MB/封面选择器 10 MB、媒体头/长度检查、errorBuilder 占位 | 封面 store 未强制 10 MB（P2-04）；普通 JSON 外部路径（P2-05） |
| `.cdbak` 备份 | 路径穿越、ZIP bomb、校验和绕过、事务中断破坏数据 | 路径规范化/拒绝越界、拒绝符号链接/重复/未知条目、条目数/大小上限、逐资源 SHA-256、两阶段事务+journal 恢复 | 解压上限时机与 `verify: true` 失效（P1-07）；暂存残留（P2-02）；提交后异常边界（P2-03） |
| 本机其他文件 | 恶意导入引用/读取 | 无通用文件读取 API 暴露；导入文件由用户通过系统选择器指定 | 普通 JSON 可带任意外部媒体路径（P2-05，图片显示/音频播放） |
| 发布产物与用户信任 | 调试签名、缺资产、供应链劫持 | Actions 固定 SHA、工具链固定版本、OSV 扫描、依赖锁文件 | debug 签名（P0-02）、缺内置音频（P0-01）、无签名/公证（P2-12）、私密漏洞报告未启用 |
| 第三方原生库 | 漏洞/许可证/仓库膨胀 | jniLibs 被 APK packaging 排除、第三方声明、OSV 只扫 Pub | 约 19 MB `.so` 存于 Git 仓库，来源/版本/更新审计弱（P2-15） |
| 隐私数据 | 未授权外传 | 无网络依赖/无 INTERNET 权限/无分析 SDK/无崩溃上报 | 无 |

## 3. 代码与平台安全核对

### 3.1 正面控制（附证据）

- **Android 权限最小化**：`android/app/src/main/AndroidManifest.xml:4-9` 仅 `POST_NOTIFICATIONS`、`SCHEDULE_EXACT_ALARM`、`RECEIVE_BOOT_COMPLETED`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`，没有 `INTERNET`、`ACCESS_NETWORK_STATE`、外部存储读写权限。
- **组件暴露最小化**：`MainActivity` 为 launcher 入口（exported=true 必需）；`CountdownAlarmReceiver`、`CountdownStopSoundReceiver`、`CountdownSystemEventReceiver`、`CountdownSoundService` 均显式 `android:exported="false"`（`AndroidManifest.xml:44-64`）。
- **PendingIntent 不可变**：`CountdownAlarmScheduler.kt:336-362`、`CountdownNotification.kt:62-105` 全部使用 `FLAG_IMMUTABLE`，避免第三方篡改 Intent。
- **无网络代码/依赖**：`pubspec.yaml` 无 HTTP/socket/webview/analytics 依赖；`lib/` 检索未发现 `HttpClient`、`package:http`、`WebSocket`、`url_launcher` 等远端访问调用；`AndroidPreviewAudioController` 仅本地 MediaPlayer。
- **路径与标识验证**：`ManagedBlobStore._validatedEventId` 正则 `^[A-Za-z0-9_-]+$` 且 ≤128（`managed_blob_store.dart:235-249`）；`full_backup.dart` ZIP 路径校验拒绝绝对路径、盘符、反斜杠、`..`/`.`/空路径段、符号链接、重复文件名、意外条目（`456-609, 1588-1660`）；`CountdownExchange` 对 `schemaVersion`/摘要/事件字段进行独立校验。
- **无外部命令/动态代码**：未发现 `Process.run` 执行用户输入、`Isolate.spawnUri` 远端加载或原生反射调用未受信类；Flutter `MethodChannel` 参数经原生侧解析/校验（如闹钟 payload 校验）。
- **隐私**：`docs/PRIVACY.md` 与实际行为基本一致（本地存储、无联网、导出由用户主动触发）；本轮未发现网络权限或隐式上传。
- **漏洞披露文档诚实**：`SECURITY.md:14` 明确记录 GitHub Private vulnerability reporting 当时 `enabled:false`，给临时私下联系与安全 Issue 规则，并在第 43 行声明启用前不应标记发布完成。
- **供应链固定**：GitHub Actions 全部固定完整 SHA；工具链版本固定在 `toolchain_versions.json`/`.fvmrc`；`pubspec.lock` 锁定解析版本；OSV-Scanner 下载校验 SHA-256。
- **数据完整性说明诚实**：未把 SHA-256 宣传为防篡改/数字签名；`README`/`docs/ARCHITECTURE.md` 明确其覆盖事件 JSON 且可被有意修改者重算。

### 3.2 安全缺陷与加固项

#### P0-02 Android Release 使用 debug 签名

- 证据：`android/app/build.gradle.kts:45-50`（`signingConfig = signingConfigs.getByName("debug")` + TODO）。
- 影响：debug keystore 是公开/机器本地生成的通用调试凭据，不具备发布者身份保证；不同机器签名证书可能不一致导致无法升级覆盖；应用商店/企业分发会拒绝；用户无法依赖签名判断来源。
- 修复建议：CI secrets 注入 keystore + 密码，配置独立的 `release` signingConfig；缺少 secrets 时令 release job 失败或仅产出未签名/内部测试标记产物；`release.yml` 增加 `apksigner verify --print-certs` 校验；在 README 说明签名策略。切勿把 keystore 提交仓库。

#### P1-07 `.cdbak` 解析资源耗尽与误导性完整性声明

- 证据与上游核对见 `DATA_INTEGRITY_REVIEW.md` 3.2 节：`full_backup.dart:466-467` `decodeBytes(bytes, verify: true)`；实际长度检查在 `Uint8List.fromList(entry.content)`（505-507）之后；`archive 4.1.0` `ZipDecoder.decodeStream` 中 `verify` 对应的 CRC 校验代码被注释，不执行校验。
- 攻击模型：恶意 `.cdbak`（用户通过文件选择器打开/导入）以 256 MB 以内高压缩比条目使解压输出数 GB，在移动端/低内存桌面触发 OOM/被杀；只影响本地可用性，不导致代码执行或外传数据。符号链接条目在解码阶段读取 link 内容也可能提前解压（`decodeBytes` 构造条目时）。
- 完整性影响：虽然 SHA-256 校验会拒绝被篡改内容，但：
  - `checksums.json` 本身不含签名，故意修改者可同时替换内容与校验和（文档已说明不防有意篡改）；
  - `verify: true` 并未做 CRC，文档/注释若宣称“ZIP CRC 校验”需删除或修正；损坏文件通常会被 SHA-256 或解压异常拦截，但不能说 CRC 已验证。
- 修复：流式解压计数、header 声明大小复核、限制累计实际字节再物化；显式 CRC 验证或删除 `verify: true` 并修正文档；导入前对文件大小做上限检查（目前 `readAsBytes` 读完后才比较，见 3.3）；为大文件解析提供进度/后台 isolate。

#### P1-09 事件 ID 校验不一致（完整性/可用性安全边界）

- 证据：`countdown_exchange.dart:423-449` 允许任意非空且无首尾空白 ID；`managed_blob_store.dart:235-249` 要求 `[A-Za-z0-9_-]{1,128}`。
- 安全影响：受管资源写入有正则兜底，**不构成路径穿越**；但导入异常 ID 后编辑媒体会失败，或产生无法被孤儿扫描识别的遗留命名；恶意文件可制造“导入成功但无法维护”的事件。属输入校验一致性问题，修复见 `DATA_INTEGRITY_REVIEW.md` 5.1。

#### P2-05 外部媒体路径引用

- `CountdownExchange.validateEventFields` 不检查 `coverImagePath`/`soundPath` 是否位于应用受管目录；`CountdownEvent.fromJson` 原样保存（`countdown_event.dart:154-180`）；首页 `_CustomCoverGlassImage` 与编辑页直接用 `File(path)` 展示/播放。
- 风险：恶意 JSON 可以指定 `C:\Users\<user>\Pictures\...` 或 `/storage/emulated/0/...` 常见路径，使应用在用户导入后展示其图片缩略图/播放其音频（无法读取文本、无法上传，因无网络权限）。同时跨设备恢复会静默显示占位缺失。
- 建议：普通 JSON 导入预览检测“受管目录之外的媒体路径”，默认清除并警告（或提供“保留本机路径（仅同一设备）”显式选项）；`.cdbak` 已做包内路径强校验，保持。

#### 其他安全/隐私观察

- **导入文件先读后查大小**：`countdown_data_transfer_dialogs.dart:86, 139` 先 `selected.readAsBytes()`，再调用带 `maximumBytes` 校验的函数（94、114 行）；超大文件在拒绝前已全量读入内存。建议在选择后先查文件长度（`XFile.length()`）再读，或流式限量读；属于 P1-07/P2-10 同族的本地 DoS 加固。
- **Android `SCHEDULE_EXACT_ALARM`**：属敏感权限但符合倒计时提醒核心功能，需在 UI 中说明并处理未授权降级（代码有相关引导，未实机验证）；非阻塞。
- **桌面单实例/开机启动**：`launch_at_startup` 仅 Windows（`launch_at_startup_service_io.dart:12`），注册表写入是明确用户设置；无安全风险。单实例实现本轮未定位到具体 runner 代码，需真机验证避免多实例并发写同一 JSON（主仓库队列只在进程内有效——若单实例约束不生效，两实例会绕过队列，风险中等，应在发布检查表验证）。
- **`SECURITY.md` 渠道状态**：文档与实际“未启用”一致且给出临时流程；但 GitHub API 本轮 403 未复核当前是否已启用，发布前需维护者重新核验并更新日期。P2-12。
- **日志/崩溃**：没有 Crashlytics/Sentry 等上传；本地 `debugPrint` 可能输出路径/错误到日志，未见敏感内容（用户事件文本通常不打印）。低风险。
- **剪贴板**：邀请文案复制由用户点击触发，内容仅宠物/说明文本，不含倒计时隐私。合理。
- **随机性**：无安全随机数/加密密钥需求（备份无加密），不适用。

## 4. 依赖与供应链审计

### 4.1 依赖清单与版本策略

直接依赖（`pubspec.yaml:9-28`）：

- 运行：`archive ^4.1.0`、`crypto ^3.0.7`、`file_selector ^1.1.0`、`flutter`、`flutter_localizations`、`launch_at_startup ^0.5.1`、`liquid_glass_widgets`（path: `third_party/liquid_glass_widgets`）、`media_kit ^1.2.6`、`media_kit_libs_audio ^1.0.7`；override `media_kit_libs_android_audio` 为本地 path `third_party/media_kit_libs_android_audio`（切断 Android 干净构建下载原生 jar）。
- 开发：`flutter_lints ^6.0.0`、`flutter_test`。
- SDK 约束：Dart `^3.13.1`；工具链固定 Flutter 3.47.1 / Dart 3.13.1 / Xcode 16.4 / OSV-Scanner 2.8.1。

`pubspec.lock` 共解析 **65** 个 package。

### 4.2 漏洞扫描结果

- **本轮实际查询**：2026-12-27 对 `pubspec.lock` 全量 65 个 package 调用 OSV `https://api.osv.dev/v1/querybatch`（ecosystem `Pub`，逐包精确版本）→ **返回 0 个已知漏洞**。
- **局限**：OSV 的 Pub 生态覆盖依赖社区公告与 GHSA，可能滞后或缺失；查询时点之外的新公告不在结论内；该查询不等同于 `flutter pub outdated`/许可证扫描/SBOM。
- **CI 持续检查**：`dependency-audit.yml` 每周 + PR 变更 `pubspec.lock`/workflow 时运行 OSV-Scanner（用 pinned `osv-scanner 2.8.1` 并校验 SHA-256）；Dependabot 每周检查 `github-actions` 与 `pub`（分组 PR，限制并发）。供应链自动化配置完整，除：
  - 不扫描本地 path 包（`third_party/*`）与其原生 `.so`；
  - 未生成 SBOM/许可证清单自动检查（`docs/THIRD_PARTY_NOTICES.md` 人工维护）；
  - 未启用 GitHub 私密漏洞报告。
- **版本更新状况**：未运行 `flutter pub outdated`（无 SDK），不能判断是否有可升级的次版本；lockfile 存在且已固定，风险可控。

### 4.3 许可证核对

| 资产/依赖 | 仓库材料 | 结论 |
|---|---|---|
| 14 张内置背景图 | `assets/images/backgrounds/` 14 张 JPEG（约 1.9 MB）；`assets/licenses/BACKGROUNDS-NOTICES.md` 与 8 个许可文件（`AESTHETIC-WALLPAPERS-MIT.txt`、`ANUERO-MIT.txt`、`DRACULA-WALLPAPER-MIT.txt`、`HAZE-APACHE-2.0.txt`、`LIQUID-GLASS-EASY-MIT.txt`、`LIQUID-GLASS-WIDGETS-MIT.txt`、`NORDIC-WALLPAPERS-MIT.txt`、`ROSE-PINE-WALLPAPERS-CC0-1.0.txt`） | 文件齐备，可追溯（需发布前由维护者确认 NOTICES 与原仓版本一致） |
| `third_party/liquid_glass_widgets` | 本地 path 包，包内 `LICENSE` 存在；`assets/licenses/LIQUID-GLASS-WIDGETS-NOTICES.txt` 与 `LIQUID-GLASS-WIDGETS-MIT.txt`；上游 MIT | 有声明；该包含大量上游控件，发布时确认包内 LICENSE 随分发保留 |
| `media_kit` / `media_kit_libs_audio` / `media_kit_libs_android_audio` | `docs/THIRD_PARTY_NOTICES.md` 列明；原生库来自 pub 依赖；Android 本地 override 包 | 需在发布文档保留第三方 notices；`jniLibs` 的 `.so`（libmpv、libmediakitandroidhelper）不在 APK 内但存于仓库，需记录来源/版本/许可证（P2-15） |
| 早期内置 OGG 曲库 | **不在 Git 仓库**；仅 `assets/audio/library/.gitkeep`，无逐曲许可证/来源清单文件 | **发布合规缺口**：若随安装包分发，需在仓库/发布包中保留授权证明与许可证；`THIRD_PARTY_NOTICES.md` 目前仅以维护者确认/自有曲库口径说明（以现有文档为准），无法从仓库独立核实。结合 P0-01，这是“内置音频到底是否分发、以何授权分发”的决策项 |
| Dart/Flutter 依赖 | `docs/THIRD_PARTY_NOTICES.md` 人工清单；各依赖自身 LICENSE 随包 | 基本覆盖；建议用自动化许可证扫描（如 `flutter pub deps` + license 收集）作为发布 CI 检查（非阻塞） |
| shaders / 字体 | 无自定义字体文件；`shaders/liquid_glass.frag` 项目自带/上游来源见 notices | 未发现需额外交付的字体许可证；shader 来源记录维持 |

### 4.4 供应链改动建议

1. 在 CI 增加发布前断言：构建产物包含预期内置音频（若产品决定分发）、APK 非 debug 证书、许可证 notices 存在于打包目录。
2. 对 `third_party/` 与 `android/app/src/main/jniLibs/` 记录上游版本/commit/SHA-256 与许可证文本；评估迁移到 Git LFS 或发布期下载校验，减小仓库体积。
3. 启用 GitHub 私密漏洞报告，更新 `SECURITY.md` 核验日期；如维护者公开联系方式变更同步更新。
4. 可选：发布时生成 SBOM（CycloneDX Dart 插件或自定义 `pubspec.lock` 清单）与 SHA256SUMS（`release.yml` 已有重新生成 SHA256SUMS，良好）。

## 5. 隐私政策与实际行为一致性（安全视角）

- 应用仅在本地读写：事件 JSON、封面/音频、玻璃设置、背景、宠物、导出、快照；无网络权限/网络库；无遥测/账号。
- 导出动作全部由用户主动触发；没有后台自动上传；`docs/PRIVACY.md` 关于数据本地处理、备份文件包含事件与媒体、SHA-256 非防篡改的描述与代码一致。
- 唯一需补强的是移动端导出文件位于私有目录（用户不可见、也无法正常分享）与普通 JSON 外部路径引用；两者更偏可用性/输入校验，已在其他报告列为 P1-04/P2-05。隐私文档本身未发现虚假陈述。

## 6. 安全验收建议

在关闭 P0/P1 后，发布前至少执行：

- `flutter pub deps`/锁文件复核 + OSV-Scanner（CI 已自动）；
- `apksigner verify --print-certs` 验证 release APK 非 debug 证书；
- 构造路径穿越/重复条目/符号链接/高压缩比 `.cdbak`、超大 JSON、非法 ID 样本的负向测试全部通过且不崩溃；
- 在 macOS 沙盒 Release 中验证导出可写、在 Android/iOS 验证导出可被用户取用；
- 检查 GitHub Private vulnerability reporting 实际启用并更新 `SECURITY.md`；
- 复核发布包内 `LICENSE`/`THIRD_PARTY_NOTICES`/背景/音频许可材料完整性。

本轮未执行上述发布阻断项修复或任何代码改动。