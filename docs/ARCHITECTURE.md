# 系统架构

本文档描述 `countdown_days`（应用显示名“倒数日”）当前代码的真实结构、数据流和平台边界。文中的模块名与路径均对应仓库源码；未实现的能力不会被写成已上线能力。

- 版本基线：`pubspec.yaml` 的 `0.1.2+3`（版本名 `0.1.2`，构建号 `3`）
- 工具链：Flutter `3.47.1`、Dart `3.13.1`，固定值见 `toolchain_versions.json`
- 应用标识：Android/Linux/Windows 为 `io.github.hailingudhhd.countdown_days`，iOS/macOS Bundle ID 为 `io.github.hailingudhhd.countdownDays`
- 测试基线：当前测试数量、跳过原因与覆盖率以 [测试报告](TEST_REPORT.md) 为准（本文历史数字不再作为基线）；模块依赖规则见 [依赖治理](ARCHITECTURE_GOVERNANCE.md) 与自动生成的 [依赖审计](ARCHITECTURE_DEPENDENCIES.md)

## 1. 系统上下文

应用是单代码库 Flutter 客户端，核心业务、设置与媒体都在本机处理；没有账号系统、云同步、统计 SDK 或服务端接口。Android 额外通过原生 `AlarmManager` 与本地通知提供到期提醒。

```mermaid
flowchart LR
    User[用户] --> FlutterUI[Flutter 界面层<br/>lib/app + features/*/presentation]
    FlutterUI --> Controllers[应用层<br/>CountdownController / PetController]
    Controllers --> Domain[领域层<br/>CountdownEvent / PetCompanion]
    Controllers --> Data[数据层<br/>Repository / Codec / Exchange / Blob stores]
    Data --> Files[(应用私有目录<br/>JSON + 媒体文件)]
    FlutterUI --> Glass[Liquid Glass 子系统<br/>lib/app/liquid_glass* + shader]
    FlutterUI --> Audio[音频子系统<br/>media_kit / Android MediaPlayer]
    Controllers --> Platform[平台桥接<br/>lib/platform]
    Platform --> AndroidNative[Android 原生<br/>AlarmManager / 通知 / 前台音频服务]
    FlutterUI --> WindowsNative[Windows Runner<br/>单实例 / DWM / 托盘隐藏]
    FlutterUI --> LinuxNative[Linux GTK Runner]
    FlutterUI --> AppleNative[iOS / macOS Runner]
```

## 2. 分层与目录

```text
lib/
  main.dart                         应用入口：注册玻璃许可证、初始化光学运行时、启动 App
  app/                              应用壳与全局能力
    app.dart                        App 状态装配、生命周期、导入导出入口接线、Android 闹钟同步
    app_theme.dart                  主题与配色
    background_catalog.dart         内置 14 张壁纸元数据
    app_background_store.dart       全局自定义背景文件存储
    glass_settings.dart             液态玻璃与交互设置（glass-settings.v1.json）
    liquid_glass.dart               玻璃容器、ShaderFilter、回退路径与诊断
    liquid_glass_sampled.dart       采样光学运行时与包初始化
    liquid_glass_material.dart      玻璃材质参数与绘制
    liquid_glass_controls.dart      玻璃控件封装
    liquid_glass_design.dart        视觉效果枚举/预设
    package_glass_style.dart        开源包样式适配
    glass_environment.dart          运行环境能力探测
    glass_motion.dart               动效曲线与时长
    hover_lens.dart                 鼠标透镜
    interaction_effects.dart        磁吸、按压粒子、3D 倾斜等交互效果
    responsive_layout.dart          宽度断点 + 高度/键盘可用空间约束、自适应骨架与导航
    foldable_capability.dart        折叠姿态/面板几何抽象、窗口观察与布局限幅
    jelly_button.dart               果冻按钮
    launch_at_startup_service*.dart Windows 开机自启动（仅 Windows 实现）
    windows_background_bridge.dart  Windows 原生通道：隐藏到托盘与 DWM 诊断
    memory_safe_image.dart          图片缓存降内存策略
    platform_file_image*.dart       本地图片文件解码
  features/
    countdowns/
      domain/countdown_event.dart   事件模型、重复规则、日期状态、里程碑、进度与 JSON 编解码
      application/countdown_controller.dart 事件 CRUD、排序、筛选、导入导出事务与媒体清理
      data/
        countdown_store_codec.dart  唯一 JSON 编解码与 SHA-256 完整性校验入口
        countdown_exchange.dart     导入预览、重复检测、合并/替换计划、导出筛选与命名
        full_backup.dart            完整备份 .cdbak：ZIP 打包、全资源 SHA-256、暂存/提交事务与启动恢复
        data_health_check.dart      只读数据健康检查（事件文件/备份/临时文件/资源引用）
        countdown_repository.dart   事件 JSON 原子读写、.bak/.tmp 恢复、快照备份
        managed_blob_store.dart     封面/音频文件原子存储与路径校验
        cover_image_store.dart      10 MB 封面上限与扩展名校验
        audio_file_store.dart       50 MB 自定义音频存储
        storage_directory.dart      各平台应用数据根目录解析
      presentation/
        countdown_home_screen.dart  首页单一 State：双形态导航/分栏、列表网格、日历联动、详情与编辑面板
        countdown_editor_screen.dart 新增/编辑、封面与声音选择、里程碑编辑
        countdown_calendar.dart     月历视图
        countdown_overview_sheet.dart 倒数概览与未来 12 个月柱状图
        countdown_data_transfer_dialogs.dart JSON 导入预览、导出、保存/选择文件
        countdown_data_health_dialog.dart 只读数据健康检查报告对话框
        countdown_templates.dart    5 个快速模板
        countdown_audio_player.dart 全局音频预览会话与清理
        countdown_audio_backend_io.dart 桌面/iOS media_kit 与 Android MediaPlayer 适配
        music_waveform.dart         音乐律动条
        bundled_sound_catalog.dart  示例提示音与可选“暮春”2 项内置曲目元数据（按 AssetManifest 过滤可用项）
    pet/
      domain/pet_companion.dart     团子状态、成长阶段与交互规则
      application/pet_controller.dart 初始化、计时变化与互动动作
      data/pet_repository.dart      宠物状态 JSON（pet-companion.v1.json）
      presentation/pet_companion_sheet.dart 宠物面板
      presentation/pet_desktop_overlay.dart 桌面宠物悬浮层
  platform/
    platform_io.dart                dart:io 适配导出
    android_countdown_alarm_bridge.dart Android 闹钟 MethodChannel 封装
third_party/                        本地路径依赖
  liquid_glass_widgets/             锁定的 MIT 开源玻璃组件
  liquid_glass/                     玻璃包依赖
  media_kit_libs_android_audio/     去除构建期下载的 Android 音频依赖覆盖
shaders/liquid_glass.frag           自定义液态玻璃片元着色器
assets/                             壁纸、封面素材、内置音频目录与许可证
test/                               镜像 lib 的单元与组件测试；contracts/ 与 app/ 含跨端契约和折叠布局测试
shared_contracts/                   跨平台 JSON Schema、平台协议常量、合法/非法参考向量与校验脚本
harmony_app/                        独立 HarmonyOS Stage 原生可行性工程（未编译/未真机；不进入 Flutter 构建依赖）
tool/                               工具链校验、覆盖率报告、发布校验
tool/benchmarks/                    隔离进程数据规模基准（100–10000 常规范，可加 20000/50000 压力档，非全量测试）
scripts/                            本地引导、诊断、检查与 Windows 打包脚本
```

## 3. 启动与依赖装配

`lib/main.dart` 的启动顺序：

1. `WidgetsFlutterBinding.ensureInitialized()`，配置内存安全图片缓存并注册玻璃组件许可证。
2. 清理遗留的音频预览临时文件（`Directory.systemTemp/countdown_days/preview/preview_*`）。
3. 调用 `liquid_glass_widgets` 初始化并执行 `preparePackageGlass()`；失败时写入 `SampledGlassRuntime.failure`，界面走本地回退，不修改用户设置。
4. `runApp` 用 `LiquidGlassWidgets.wrap` 包裹 `App`。

`lib/app/app.dart` 的 `_AppState` 负责装配生产实现：

- `CountdownController` 默认使用 `JsonFileCountdownRepository`、`FileCoverImageStore`、`FileAudioFileStore`。
- 设置与宠物默认使用 `JsonFileGlassSettingsStore`、`FileAppBackgroundStore`、`JsonFilePetRepository`。
- 测试可通过 `App` 构造参数注入内存仓库、固定时钟、内存媒体存储、内存设置/宠物仓库与假音频播放器。
- 真实运行模式（`repository == null`）默认装配 `DataHealthCheckService`，并将 `DataHealthChecker` 传给首页；测试/内存模式默认不启用，可由 `App(dataHealthChecker: ...)` 显式注入。首页在 `initState` 首帧后异步调用健康检查，不阻塞首屏。
- Android 真实运行时监听事件变化，防抖 180 ms 后通过 `AndroidCountdownAlarmBridge` 同步到期闹钟；Windows 初始化 `WindowsBackgroundBridge` 接收隐藏到托盘和 DWM 渲染状态事件。

## 4. 倒数日领域与状态流

- `CountdownEvent` 是不可变值对象，包含 `id`、`title`、`targetAt`、`allDay`、`repeatRule`（`none / weekly / monthly / yearly`）、`emoji`、`colorValue`、`isPinned`、`note`、`startAt`、`coverImagePath`、`soundPath`、`soundName`、`milestones`、`createdAt`。
- 重复事件由 `CountdownEvent` 展开下一次发生时间；月度和年度重复按目标月份真实月末钳制（例如 1 月 31 日的月度事件在 2 月落在 2 月最后一天），全天事件按 UTC 日历日计算以避开夏令时导致的偏移。
- 日期展示、剩余时间、超期累计、里程碑、时间进度和月历匹配均由领域模型计算；界面不复制日期算法。
- `CountdownController` 是 `ChangeNotifier`，内部以 `_mutationQueue` 串行执行增删改、置顶、批量导入等操作；写入失败时恢复内存快照并清理本次新建的媒体文件。

```mermaid
flowchart TD
    UI[首页 / 编辑页 / 月历 / 概览] -->|用户意图| C[CountdownController]
    C -->|校验与排序| D[CountdownEvent 领域模型]
    C -->|串行写入| R[JsonFileCountdownRepository]
    R -->|encode| K[CountdownStoreCodec]
    K -->|SHA-256| F[(countdowns.v1.json)]
    R -->|轮转| B[(countdowns.v1.json.bak)]
    R -->|临时写入| T[(countdowns.v1.json.tmp)]
    C -->|封面/音频| M[ManagedFileStore]
    M --> CF[(covers/)]
    M --> SF[(sounds/)]
```

## 5. 本地存储与恢复机制

### 5.1 数据根目录

`storage_directory.dart` 先解析系统应用数据根，再由各 Store 追加 `countdown_days/`：

| 平台 | 应用数据根 | 最终目录 |
|---|---|---|
| Windows | `%LOCALAPPDATA%`（缺失时 `%APPDATA%`） | `%LOCALAPPDATA%\countdown_days\` |
| Linux | `$XDG_DATA_HOME` 或 `~/.local/share` | `~/.local/share/countdown_days/` |
| macOS | `$HOME/Library/Application Support` | `~/Library/Application Support/countdown_days/` |
| iOS | 应用容器 `$HOME/Library/Application Support` | `<容器>/Library/Application Support/countdown_days/` |
| Android | `MainActivity` 的 `filesDir` | `/data/user/0/io.github.hailingudhhd.countdown_days/files/countdown_days/` |

目录内文件：

```text
countdown_days/
  countdowns.v1.json             主事件文件（schemaVersion 2）
  countdowns.v1.json.bak         上一次有效主文件
  countdowns.v1.json.tmp         写入中的临时文件（仅写入/崩溃恢复期间存在）
  countdowns.v1.json.corrupt    损坏主文件归档（重复时 .corrupt.1/.2…；备份为 .bak.corrupt*）
  glass-settings.v1.json         玻璃、主题、背景选择与交互设置（原子写入）
  glass-settings.v1.json.bak     上一份有效玻璃设置
  glass-settings.v1.json.corrupt 无法解析且已被替换的损坏设置副本（仅恢复写入时存在）
  pet-companion.v1.json          电子宠物团子状态
  pet-companion.v1.json.bak      上一份有效宠物状态
  pet-companion.v1.json.tmp      宠物写入/崩溃恢复临时文件
  backups/pre-import-<UTC时间戳>.json  导入前快照（最多保留最新 10 份）
  backups/pre-full-import-<UTC时间戳>.json  完整备份导入前快照
  backups/full-import-journal.json  完整备份导入事务日志（仅导入进行中或崩溃待恢复时存在）
  staging/<transactionId>/        完整备份导入暂存区（正常完成后删除）
  covers/<eventId>.<ext>         用户选择的封面副本
  sounds/<eventId>.<ext>         用户导入的音频副本
  backgrounds/custom-background.<ext> 全局自定义背景（10 MB 上限，临时文件回读后原子替换并保留 .bak）
  exports/countdown-days-*.json  Android/iOS 导出的 JSON
  exports/countdown-days-full-backup-*.cdbak  Android/iOS 导出的完整备份
```

### 5.2 原子写入与完整性校验

- `CountdownStoreCodec` 写入 `schemaVersion: 2`、`integrity: {algorithm: "sha256", digest}` 与 `events`。摘要针对 `events` 的规范 JSON（对象键递归排序、无多余空白），因此键顺序或缩进变化不影响校验。
- 兼容 `schemaVersion: 1`：无 `integrity` 字段可读；携带 `integrity` 的 v1 文件被拒绝，避免通过降级字段绕过校验。下一次成功保存时自动升级为 v2。
- `JsonFileCountdownRepository` 的 `load()`、`save()` 与 `createBackupSnapshot()` 共用同一条串行队列：先写 `.tmp`，将现有主文件轮转为 `.bak`，再把 `.tmp` 重命名为正式文件；失败时从 `.bak` 恢复主文件并删除残留 `.tmp`。读取会等待此前排队的写入完成，后续写入也会等待当前读取结束，避免启动加载与保存竞争。
- 损坏文件在替换/删除前先归档：主文件为 `<path>.corrupt`（重复损坏递增 `.corrupt.1`、`.corrupt.2`…），备份为 `.bak.corrupt*`；归档先复制到唯一 `.partial` 临时名再重命名，拒绝符号链接/目录，归档失败时保守停止写入。
- 校验缓存保存“文件签名（修改时间、变更时间、大小）+ 已验证内容 SHA-256”；仅在签名一致且重读当前字节的 SHA-256 与缓存摘要一致时复用缓存，否则完整解码校验。同大小且恢复 mtime 的外部改写也会被识别并归档。
- SHA-256 摘要只覆盖 `events` 规范 JSON，用于发现损坏或普通改动，不防有意篡改，也不覆盖封面/音频等其他文件；`schemaVersion` 单独校验。
- 启动加载：完整且校验证通过的 `.tmp` 会被提升为主文件；否则读取主文件；主文件 `FormatException` 或摘要不匹配时回退 `.bak` 并标记 `_primaryNeedsRecovery`。主文件和备份都不可用时，控制器进入只读保护状态（`hasReadError = true`），拒绝编辑覆盖原文件。
- `createBackupSnapshot` 用于破坏性导入前备份：写入 `backups/pre-import-*.json.tmp`，回读并再次 decode 校验后重命名为正式快照，再按原因只保留最新 10 份。
- JSON 导入预览对引用本机封面/音频路径的事件发出警告：路径原样保留、媒体不随 JSON 打包，跨设备可能失效，应改用 `.cdbak`。
- 事件排序与封面检查缓存：`CountdownController.events` 在状态窗口内复用不可变排序结果，跨过目标时间、数据修改或时钟回拨时重建；封面状态按受管路径缓存，避免每帧重复 stat。

### 5.3 数据健康检查（只读）

`lib/features/countdowns/data/data_health_check.dart` 定义 `DataHealthChecker`、`DataHealthReport`、`DataHealthIssue` 与只读实现 `DataHealthCheckService`；`countdown_data_health_dialog.dart` 只负责展示报告。

- 检查范围：主事件文件 `countdowns.v1.json`（解析与 SHA-256 校验）、同目录 `.bak`/`.tmp`、历史损坏归档 `.corrupt*`/`.bak.corrupt*`、`backups/*.json`（单份不超过 20 MB 时逐份调用 `CountdownStoreCodec.decode`；超限给出“未校验”提示）、`backups/full-import-journal.json`、`staging/` 子目录，以及当前事件引用的封面/音频是否存在且非空和受管 `covers/`、`sounds/` 中无引用的资源。
- 只报告不修复：不写文件、不恢复 `.tmp`/`.bak`、不修改事务日志、不移动或删除任何资源；修复与清理必须走既有仓库恢复、完整备份恢复或用户确认的孤儿清理路径。
- 避免误导：目录提供方不可用时返回 `health_check_unavailable` 报告；事件文件读取失败（`hasReadError = true`）时跳过资源引用扫描并给出提示，避免将仍被引用的资源误报为孤儿。
- 报告模型：`DataHealthIssue` 可携带位置、状态、是否有可用备份/临时文件、影响与恢复路径；损坏归档仅作为 warning 并计入 `preservedArchiveCount`，不把有效主文件/备份误判为不可用。
- 入口：真实模式首页首帧后异步检查一次，存在问题时 SnackBar 提示数量并可打开报告；设置“数据迁移与备份”中的“检查数据健康”按钮可手动重试。报告按错误/提示展示统计、问题详情与处理建议，并声明只读；提供“复制诊断”，文本/JSON 诊断不含事件标题、备注或媒体文件名。

## 6. JSON 导入导出与事务

`CountdownExchange` 复用 `CountdownStoreCodec`，不在仓库外另写一套格式。

```mermaid
sequenceDiagram
    participant U as 用户
    participant D as 数据迁移对话框
    participant E as CountdownExchange
    participant C as CountdownController
    participant R as JsonFileCountdownRepository
    U->>D: 选择本地 JSON
    D->>D: 20 MB / 空文件 / UTF-8 检查
    D->>E: inspect(source, existing)
    E->>E: schemaVersion 1/2 + SHA-256 + 字段/日期/重复校验
    E-->>D: 导入预览（错误/警告/重复/合并/替换统计）
    U->>D: 确认合并或完整替换
    D->>C: importEvents(events, mode)
    C->>C: validateEventFields + buildPlan
    C->>R: createBackupSnapshot(previous, reason: pre-import)
    R-->>C: backups/pre-import-*.json
    C->>R: save(next)
    alt 保存失败
        C->>R: save(previous) 回滚
        C-->>D: 回滚结果提示
    else 保存成功
        C-->>D: 导入完成（含备份路径）
    end
```

- 合并模式按 `id` 或“标题（忽略大小写与首尾空白）+ 目标时间 + 全天标记 + 重复规则”跳过重复项；替换模式在现有数据非空且文件为空时拒绝清空。
- 导出使用 `countdown-days-backup-YYYYMMDD-HHmmss.json`（全量）或 `countdown-days-export-YYYYMMDD-HHmmss.json`（筛选），支持分类（全部/置顶/重复/单次）与 `targetAt` 本地日期闭区间。
- 桌面端通过 `file_selector` 保存对话框写入并走 `.tmp` → `.bak` → 原子替换；Android 通过 `ACTION_CREATE_DOCUMENT`、iOS 通过 `UIDocumentPickerViewController` 系统保存面板写入用户所选位置，仅缺少通道的旧壳回退到 `exports/` 私有目录。
- JSON 只包含事件元数据与媒体路径字符串，不包含封面/音频二进制；跨设备导入后媒体路径可能失效，需要重新选择，且导入不会删除目标设备已有媒体文件。

## 6.1 完整备份（`.cdbak`）与两阶段事务

`FullBackupService`（`lib/features/countdowns/data/full_backup.dart`）负责 `.cdbak` 的导出、校验、暂存导入和崩溃恢复，旧版纯 JSON 导入导出仍由 `CountdownExchange` 独立处理，二者互不替代。

```text
countdown-days-full-backup-<YYYYMMDD-HHmmss>.cdbak (ZIP)
  manifest.json
  countdowns.json
  checksums.json
  assets/covers/<file>
  assets/audio/<file>
```

- `manifest.json`：`format: "countdown-days-full-backup"`、`formatVersion`（当前为 `1`，独立于事件 `schemaVersion`）、`appName`、`createdAt`、`eventCount`、`coverCount`、`audioCount`。
- `countdowns.json`：由 `CountdownStoreCodec.encode` 生成的 `schemaVersion: 2` 事件数据（含事件数组内层 SHA-256），保留现有字段语义；导出时仅把设备专属绝对路径替换为包内相对标识 `assets/covers/<name>`、`assets/audio/<name>`。导入时由现有 `CountdownStoreCodec.parseEnvelope` 兼容 `schemaVersion: 1/2` 并校验事件数据，再经 `CountdownExchange.inspect` 做字段、日期与重复校验。
- `checksums.json`：`algorithm: "sha256"`，分别记录事件 JSON、每个封面、每个音频原始字节的 SHA-256；导入时逐项验证，文件列表必须与包内资产一一对应且与 manifest 计数一致。该摘要用于完整性校验，不是数字签名，不防有意篡改。
- 解析限制：不使用一次性整包解压；逐条读取 ZIP 目录并对每个文件在流式解压时执行单文件上限，超限立即中止，随后校验声明大小一致与 CRC32；条目数 ≤ 5000、归档 ≤ 256 MB、解压总量 ≤ 512 MB、单文件上限（事件 JSON 20 MB、封面 10 MB、音频 50 MB）；拒绝加密条目、不支持的压缩方式、符号链接、重复条目、绝对路径、盘符、反斜杠、`..`/`.`/空段及非预期目录，防止 ZIP 路径穿越与解压炸弹。

```mermaid
sequenceDiagram
    participant U as 用户
    participant D as 数据迁移对话框
    participant S as FullBackupService
    participant R as CountdownRepository
    participant M as 资源存储与工作区
    U->>D: 选择 .cdbak
    D->>S: inspectBackup(bytes, existing)
    S->>S: ZIP 结构 / 路径 / manifest / 全资源 SHA-256 / schemaVersion 1-2
    S-->>D: 预览（事件、封面/音频数量、错误/重复/合并替换统计）
    U->>D: 确认合并或完整替换
    D->>S: importArchive(repository, bytes, existing, mode)
    S->>M: 写入 staging/<txnId>/ 暂存资源并映射新相对引用
    S->>R: createBackupSnapshot(previous, pre-full-import)
    S->>M: 原子写 backups/full-import-journal.json
    S->>M: 从暂存保存受管封面/音频
    S->>R: save(finalEvents) 后 load() 回读并比对编码
    alt 提交或验证失败
        S->>R: save(previous) 并回读验证
        S->>M: 删除本次新资源、清理 staging 与日志
        S-->>D: 抛出 FullBackupException(failureState=rolledBack/rollbackFailed)
    else 提交成功
        S->>M: 清理旧事件不再引用的受管资源（失败仅记 cleanupWarnings）
        S->>M: 清理 staging 与日志
        S-->>D: FullBackupImportOutcome
    end
```

- 合并模式只保存新增事件引用的资源；全部重复时不创建快照、不写存储。空备份替换非空现有数据会被拒绝。
- 失败语义：暂存/快照/日志/资源写入失败时事件 JSON 不变并清理本次新资源；JSON 提交或回读验证失败时先写回 `previous`，确认成功后再删除新资源；若回滚写入也失败则保留新资源与事务日志，等待下次启动恢复，并提示使用导入前快照。
- 启动恢复：`CountdownController._load()` 在 `repository.load()` 前调用 `FullBackupService.recoverInterruptedImport`。无日志时清理残留 `staging/` 子目录与日志 `.tmp`；存在有效日志时比对当前仓库数据与日志中的 `previousCountdowns`——相同视为未提交，删除日志列出的受管新资源并写回 `previous` 后回读验证；不同视为已提交，仅清理暂存与日志。日志损坏或越界时抛出 `FullBackupException`，控制器进入只读保护状态而不改数据。
- 导入成功后的旧资源清理仅覆盖 `previous` 事件曾引用、且导入后不再被引用的受管资源；其他历史遗留的无引用文件不会被自动删除。

### 6.1.1 孤儿资源扫描与确认清理

`FullBackupService.scanOrphanResources(events)` 与 `cleanupOrphanResources(events:, orphans:)` 复用同一 `directoryProvider` 和受管存储，只处理 `countdown_days/covers/` 与 `countdown_days/sounds/`：

- 扫描（只读）：跳过子目录/符号链接；只统计直接位于目录下、文件名符合 `<受管事件ID>.<受支持扩展名>` 的普通文件（事件 ID 仅 `[A-Za-z0-9_-]`、1–128 字符；封面扩展名 `jpg/jpeg/png/webp/gif/bmp`，音频扩展名 `mp3/wav/m4a/aac/ogg`，大小写不敏感）。`.tmp`、`.bak`、未知扩展名、含空格文件名等非受管文件计入 `ignoredFileCount` 并保持不动。引用路径按与存储层一致的规范化路径比较（Windows 忽略大小写），返回按封面→音频、路径排序的 `OrphanResource` 列表，以及 `scannedFileCount`、`ignoredFileCount`、各类型数量与 `totalBytes`。
- 清理（仅用户确认后）：接收预览时的 `orphans` 与当前事件，先重新执行一次扫描；仅删除“本次请求中、重扫后仍是无引用受管文件且类型一致”的交集，去重后逐项调用 `coverImageStore.delete` / `audioFileStore.delete`（由存储层再次校验目录与文件名），删除后检查文件确已消失。若预览后文件被某条事件引用、已被移动/删除或重复提交，则计入 `skipped` 不删除；单个文件删除异常写入 `failures` 并继续处理其余文件，不回滚已成功删除的其他无用文件。任意伪造路径不在重扫结果中，永远不会被删除。
- `CountdownController.scanOrphanResources()` / `cleanupOrphanResources()` 与导入导出共用 `_mutationQueue` 串行执行；存储只读保护状态下拒绝操作。界面“扫描无用资源”在 `supportsFullBackup` 时显示：空结果显示“没有发现无用资源”；否则打开清理预览（计数、空间、前 30 个文件与忽略说明），取消不写任何数据，确认后才调用清理并报告删除/跳过/失败数量。不存在后台或自动清理路径。

## 7. Liquid Glass 渲染子系统

- 入口与降级判断在 `lib/app/liquid_glass.dart`：通过 `liquid_glass_widgets` 与自定义 `shaders/liquid_glass.frag` 实现背景模糊、折射、RGB 色散、Fresnel 和动态高光；运行时根据 `ImageFilter.isShaderFilterSupported`、着色器程序加载和滤镜创建结果选择完整 ShaderFilter 或低成本回退。
- `liquid_glass_sampled.dart` 是本地采样光学运行时；`preparePackageGlass()` 初始化失败时记录 `SampledGlassRuntime.failure`，界面仍可用但不声称具备完整折射。
- 参数与主题由 `glass_settings.dart` 管理并持久化到 `glass-settings.v1.json`，包括透明度、透镜强度、4 套视觉主题、卡片色调/密度、按钮回弹、动态交互、背景图库/自定义背景、音乐律动条、重型 GPU 开关（Windows 需重启生效）等。设置写入采用 `.tmp` 回读后替换并保留 `.bak`，主文件损坏时回退 `.bak`，损坏主文件另存 `.corrupt`；全局背景保存同样使用 `.tmp`/`.bak` 原子替换并限制 10 MB。
- 列表性能：`CountdownController.events` 按当前状态窗口缓存已排序列表和最早状态边界，跨过目标时间、数据变更或系统时间回拨时失效重算；封面文件检查按受管路径缓存状态，避免每次重建重复执行同步文件 stat/header 读取。
- `third_party/liquid_glass_widgets` 是锁定的 MIT 开源组件（上游 commit 记录在 `docs/THIRD_PARTY_NOTICES.md`）；`liquid_glass/` 为其本地依赖。
- 交互效果集中在 `interaction_effects.dart`、`hover_lens.dart`、`jelly_button.dart`，均接入“减少动画”和动态交互开关。

## 8. 电子宠物与音频

- `PetCompanion` 保存名字、等级/成长值、积分、心情/精力、喂食/玩耍/休息/签到统计、完成事件 ID 记录与时间戳；`completedCountdownIds` 不截断条数（旧文件读取时去空、去重并保序）。`PetController` 按真实时间推进状态并通过 `JsonFilePetRepository` 写入 `pet-companion.v1.json`。
- 完成奖励由 `PetController.rewardForCountdownCompletions` 批量处理：一次 `_mutate` 与一次 `repository.save`，按首次出现顺序去重，每条新完成事件 50 积分、金币上限 999999，保存失败不部分提交；首页 `CountdownHomeScreen` 每轮刷新只提交一批并只显示一条合并通知，失败由下一轮刷新重试。
- 宠物面板 `pet_companion_sheet.dart` 提供喂食（8 积分）、玩耍（3 积分）、休息（免费）、每日签到与改名；`pet_desktop_overlay.dart` 提供桌面悬浮层（由首页设置控制）。
- 内置音乐目录 `bundled_sound_catalog.dart` 登记 2 项：随仓库分发的自著 CC0 示例提示音 `assets/audio/library/sample_chime.wav`（显示为“示例提示音”）与可选曲目 `assets/audio/library/暮春.ogg`（显示为“暮春”）。`resolveAvailableBundledSoundPaths()` 按 `AssetManifest` 过滤真实打包项：干净克隆与 CI 产物默认只含示例提示音，可选“暮春.ogg”仅在本地提供并打入构建后出现；任何一项缺失都不会阻止启动，选择器只展示可用项并保留静音与本地导入。
- `GlobalCountdownAudioSession` 统一管理预览播放器生命周期；桌面/iOS 使用 `media_kit`，Android 使用原生 `MediaPlayer` 桥接以避开打包 `libmpv.so`（见 `android/app/build.gradle.kts` 的 packaging 排除项与 `third_party/media_kit_libs_android_audio`）。

## 9. 平台原生集成

| 通道/组件 | Dart 侧 | 原生侧 | 作用 |
|---|---|---|---|
| `countdown_days/storage` | `storage_directory.dart` | `android/.../MainActivity.kt` | Android 返回 `filesDir`，其他平台由 Dart 读取环境变量 |
| `countdown_days/android_alarm` | `lib/platform/android_countdown_alarm_bridge.dart` | `MainActivity.kt`、`CountdownAlarmScheduler.kt`、`CountdownAlarmReceiver.kt`、`CountdownSystemEventReceiver.kt`、`CountdownNotification.kt`、`CountdownSoundService.kt` | 同步/重建 Android `AlarmManager` 闹钟、本地通知、开机/时区变化重排、自定义声音前台服务 |
| `countdown_days/window` | `windows_background_bridge.dart` | `windows/runner/flutter_window.cpp`、`win32_window.cpp` | 隐藏到托盘通知与 DWM 能力诊断 |
| 单实例互斥量 | — | `windows/runner/main.cpp`、`linux/runner/my_application.cc` | 防止两个实例用旧快照互相覆盖 |
| 文件选择 | `file_selector` | 各平台插件 | 封面、音频、JSON 导入与桌面保存对话框 |
| 开机启动 | `launch_at_startup_service_io.dart` | `launch_at_startup` 插件 | 仅 Windows 支持，用户手动开关 |
| 播放器 | `countdown_audio_backend_io.dart` | `media_kit` / Android `MediaPlayer` | 本地音频预览、倒数卡片播放与到期铃声 |

Android 权限仅围绕到期提醒与本地媒体：`POST_NOTIFICATIONS`、`SCHEDULE_EXACT_ALARM`、`RECEIVE_BOOT_COMPLETED`、`WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`；没有声明 `INTERNET` 权限。应用不请求位置、相机、麦克风或通讯录。

## 10. 测试与交付流水线

- `test/` 按领域、数据、应用、界面拆分，存储与组件测试使用 `Memory*` 实现和临时目录，避免触碰真实用户数据。
- 数据规模基准位于 `tool/benchmarks/`，不放在 `test/` 下，不随常规全量测试执行；推荐运行 `dart tool/benchmarks/run_isolated_benchmarks.dart`（设置 `COUNTDOWN_INCLUDE_STRESS=1` 追加 20000/50000 压力档），按档位分别启动独立进程，Widget 冷/热态也各自独立进程；输出 `build/benchmarks/*.md/.json` 与 `isolated/*.json`。
- 五平台验收等级、逐项清单与发布门禁见 `docs/PLATFORM_ACCEPTANCE.md`；测试/CI 通过不能替代平台运行验证。
- 覆盖率由 `tool/coverage_report.dart` 从 `coverage/lcov.info` 统计并强制门槛：核心业务 ≥ 90%、存储 ≥ 83%、导入导出 ≥ 84%、全量 `lib/` ≥ 82%。
- `.github/workflows/ci.yml` 包含 `quality`、`dependency-audit`、Android/Linux/Windows/macOS/iOS 五个平台构建以及 `summary` 汇总 job；工具链版本固定，外部 action 固定 commit SHA。
- `.github/workflows/release.yml` 在 `v*.*.*` 标签触发，依次执行 `validate`、复用 CI 的 `ci` 与 `publish`。当前尚未推送正式版本标签，Android/macOS/Windows 分发签名仍需在正式商店发布前配置。

## 10.1 跨端数据契约与响应式/折叠架构（第八轮）

- **恢复与共享契约**：`shared_contracts/contracts/platform-contract.json` 固化事件字段、v1/v2 存储语义、SHA-256 规范 JSON、时区与重复规则、`.cdbak` 格式/上限与折叠姿态枚举；`shared_contracts/schemas/` 提供三份 JSON Schema，`fixtures/valid` 5 个、`fixtures/invalid` 4 个参考向量。`test/contracts/shared_data_contract_test.dart` 将 Dart 实现与契约常量/fixture 对照；`python3 shared_contracts/scripts/verify_contracts.py` 验证 Schema 与摘要。契约文档见 `shared_contracts/README.md`。
- **宽高联合响应式**：`ResponsiveLayout` 在宽度断点之上计算安全区与键盘后的 `availableHeight` / `availableContentHeight`；低高度窗口取消三栏首页、分栏日历、常驻详情和编辑器侧栏，`844×390`、`667×375` 横屏手机只保留单内容列。阈值与令牌见 `docs/RESPONSIVE_UI_ARCHITECTURE.md`、`docs/DESIGN_TOKENS.md`。
- **重建隔离与列表性能**：首页外层不订阅控制器，标题计数、主内容、常驻详情各自订阅；筛选/排序/筛选计数缓存；常驻详情空态复用筛选计数；列表滚动控制器在 resize remount 时恢复 offset，`>= 2000` 条大列表离开首页列表后回顶部以避免可变高度 SliverList 深偏移重建。尺寸与重建隔离测试位于 `test/features/countdowns/presentation/countdown_responsive_matrix_test.dart`。
- **折叠能力层**：`foldable_capability.dart` 定义 `FoldPosture`、`FoldPanelFormFactor`、`FoldFeatureGeometry`、`FoldPanelRegion`、`FoldableSnapshot`、`FoldableCapability`、`FoldableWindowObserver`、`FoldableCapabilityScope/Host` 与 `FoldableLayoutPlan`。`resolveFoldableSnapshot` 只依赖 `DisplayFeature` 几何切分面板，不写死设备分辨率；`App` 通过 `FoldableCapabilityHost` 注入，普通设备无折叠能力时自动退化；半折叠横向铰链首页退回单列。三折叠/双屏真机验收尚未执行。
- **HarmonyOS 原生可行性工程**：`harmony_app/` 为独立 Stage 模型 ArkTS/ArkUI 工程（`phone/tablet/2in1`，`compatibleSdkVersion 5.0.0(12)`，`runtimeOS=HarmonyOS`），实现契约模型/规范 JSON/SHA-256、事件计算、JSON 导入导出、沙箱存储、AVPlayer 与提醒服务源码；不含 Android 兼容层/APK/AOSP 依赖，不修改 Flutter 五端工程。`harmony_app/scripts/verify_contract_logic.mjs`、`verify_project_layout.py` 为无 SDK 离线校验。**当前没有 HarmonyOS SDK/真机，未编译、未运行，不能宣称已适配**；详见 `harmony_app/README.md`、`harmony_app/docs/FEASIBILITY.md`。
- **独立契约 CI**：`.github/workflows/data-contract.yml` 独立运行共享契约 Schema/参考向量、兼容向量、设计 Token 与 HarmonyOS Stage 静态检查，不启动 Flutter 五平台构建；OpenHarmony 原生预检手动触发，官方 HarmonyOS SDK 设备 job 保持 `if: false`。现有 `ci.yml` 五平台质量/构建流程不因 Harmony 实验工程改变。

## 11. 架构约束

1. 不绕过 `CountdownStoreCodec` 直接读写事件 JSON；修改格式必须提升 `schemaVersion` 并提供 v1/v2 兼容测试。
2. 不在 Widget 内重复日期、重复规则或进度计算；统一使用 `CountdownEvent`。
3. 媒体文件必须通过 `ManagedFileStore` / `FileAppBackgroundStore` 保存，删除前必须校验路径位于受管目录。
4. 导入前必须先完成只读预览与校验，确认后先创建 `pre-import` 快照；失败必须回滚且不得覆盖现有数据。
5. 新增平台能力时同步更新 `docs/PLATFORM_COMPATIBILITY.md` 的验证状态，不能把“CI 构建通过”写成“真机验证通过”。
6. 数据健康检查必须保持只读：不得自动修复、移动、删除或覆盖任何事件、备份、临时文件与资源；发现异常只报告并引导用户走既有恢复或确认清理流程。
7. 响应式决策必须使用 `AppBreakpoints` / `ResponsiveLayout` 的宽高、键盘与折叠限幅，不得在页面内只凭宽度或平台判断设备形态；折叠几何不得写死具体设备型号或分辨率。
8. 跨端数据字段、摘要、备份与时间语义只能从 `shared_contracts/contracts/platform-contract.json` 对齐；HarmonyOS 原生工程不得反向修改 Flutter 五端存储或依赖，且在未完成 SDK 编译与真机验收前不得写成“已支持 HarmonyOS”。
