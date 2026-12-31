# Countdown Days 全项目工程审计总报告


> **历史快照（非当前状态）**：本文记录 2026-12-27 审计基线的当时结论，其中的测试数量、音频是否打包、移动端导出方式等可能已经过时。当前状态以 [README.md](../README.md)、[CHANGELOG.md](../CHANGELOG.md)、[ROADMAP.md](../ROADMAP.md) 与 [TEST_REPORT.md](TEST_REPORT.md) 为准。
> 审计日期：2026-12-27  
> 审计基线：`main` 分支 `9f57f41ee55665888c8f55625905886e9e76fd5c`（工作区干净）  
> 仓库：<https://github.com/hailingudhhd-arch/countdown_days>  
> 审计性质：只读审计。未修改业务代码、数据结构、依赖或 Git 历史，未提交/推送 GitHub。  
> 配套报告：`ARCHITECTURE_REVIEW.md`、`DATA_INTEGRITY_REVIEW.md`、`PERFORMANCE_REVIEW.md`、`CROSS_PLATFORM_REVIEW.md`、`TEST_COVERAGE_REVIEW.md`、`SECURITY_AND_DEPENDENCY_REVIEW.md`、`IMPROVEMENT_ROADMAP.md`

## 1. 执行摘要

Countdown Days 已经具备一个成熟离线工具应用的骨架：事件模型、重复周期与月历计算、`schemaVersion 1/2` 兼容、规范 JSON + SHA-256 完整性检查、串行化读写队列、`.bak`/`.tmp` 恢复、`.cdbak` 全资源备份、两阶段事务导入、孤儿资源扫描确认清理以及 8 个 job 的 GitHub Actions CI 都已落地，且主数据层（倒数事件 JSON）设计与测试明显优于一般个人开源项目。

但本轮审计确认了 **3 项 P0、10 项 P1、15 项 P2** 问题。最严重的风险不在主倒数数据层，而在发布完整性和电子宠物模块：

1. **发布产物缺少全部 早期内置音频曲库**：`assets/audio/library/*.ogg` 被 `.gitignore` 排除，GitHub 仓库只有 `.gitkeep` 和 早期内置条目元数据；CI 与 `release.yml` 从干净检出构建并直接发布产物，因此通过这些流程生成的安装包/压缩包不会包含 README 所称的 早期内置音乐曲库，而界面仍展示 早期内置曲目可选项，播放时只能提示“内置音频加载失败”。
2. **Android Release APK 仍使用 debug 签名**（`android/app/build.gradle.kts:45-50`），`release.yml` 会直接发布该 APK。它不能作为正式升级链的发布产物。
3. **电子宠物 `PetCompanion.caredFor` 丢弃签到、邀请、创建/完成奖励字段**（`lib/features/pet/domain/pet_companion.dart:145-170`），每次喂食、玩耍或休息都会清空这些记录，导致邀请奖励可重复领取、完成奖励记录丢失；同时宠物保存失败不回滚、写盘非原子、损坏文件静默重置。

主倒数数据本身未发现会直接损坏已有事件的 P0 缺陷；但存在若干需要尽快修复的健壮性与一致性问题：导入时区偏移时间后显示偏移、导入事件 ID 与受管资源存储规则不一致、`.cdbak` 解压大小限制生效过晚、`archive 4.1.0` 的 `verify: true` 并未实际执行 CRC 校验、macOS 沙盒缺少导出写权限、移动端导出文件留在应用私有目录无法取出等。

### 1.1 总体评估

| 维度 | 评价 | 说明 |
|---|---|---|
| 架构 | 中上 | 清晰分 `app / features / platform` 与 `domain / application / data / presentation` 四层；但若干 UI/数据文件过大（最大单个 5046 行），宠物模块和主业务存在耦合。 |
| 功能完整度 | 高（有发布缺口） | 倒数、重复、月历、里程碑、进度、搜索筛选排序、封面/音频、备份导入导出、宠物均已有实现；发布包缺少内置音频、移动导出不可达、Android debug 签名拉低交付完整度。 |
| 稳定性 | 中上 | 主事件 JSON 具备原子写、`.bak`、`.tmp` 恢复、读失败只读保护和事务导入；宠物与设置持久化没有同等保护。 |
| 数据安全 | 中上 | SHA-256 边界说明准确，完整备份逐资源校验，路径穿越/符号链接防护较完整；ZIP 解压内存限制时机、外部媒体路径与暂存清理存在改进空间。 |
| 性能 | 中等（未实测） | 已有图片解码上限、共享玻璃透镜、定时器去抖等优化；封面同步文件检查、全局排序、完整备份主线程编码与 256 MB 内存放大是主要风险。未在真机/低端 GPU 上做 profile。 |
| 跨平台 | 中等 | 五平台均有工程配置与 CI 构建 job；macOS 仅 x64、iOS 仅模拟器 Debug、无真机验证、无正式代码签名/公证，macOS 导出权限存在静态缺陷。 |
| 可维护性 | 中上 | 文档丰富、命名总体清晰、静态检查严格；但文档与实际发布行为、测试基线、文件命名仍有漂移风险。 |
| 测试体系 | 中上（结构缺口） | 共 270 项测试（180 `test` + 90 `testWidgets`），覆盖率门槛已强制；缺集成测试、golden 测试、性能测试、真机测试和多个现存缺陷的回归测试。 |

### 1.2 本轮检查方法与环境限制

**实际执行：**

- 完整浏览仓库结构、`lib/`、`test/`、五平台工程配置、`assets/`、`scripts/`、`tool/`、`.github/`、`pubspec.yaml`、`analysis_options.yaml`、README/ROADMAP/CHANGELOG/文档。
- 用 Python 解析 `lib/**/*.dart` 的 `package:countdown_days/...` import，生成模块依赖图与跨层依赖检查。
- 用脚本清点 `lib/`、`test/` 文件与行数，并统计各测试文件的 `test`/`testWidgets`/`skip` 数量。
- 对 `pubspec.lock` 中 65 个 Pub 依赖直接查询 OSV `querybatch` API（2026-12-27，返回 0 个已知漏洞）；通过 pub.dev 拉取 `archive 4.1.0` 源码核对 `ZipDecoder` 行为。
- 核对 `docs/`、README、CHANGELOG、ROADMAP、SECURITY、RELEASE_CHECKLIST 与实际配置/源码的一致性。

**未能执行（不得视为已通过）：**

- 当前云主机没有 Flutter/Dart SDK 与平台工具链，**无法在本轮重新运行** `dart format`、`flutter analyze`、`flutter test --coverage`、五平台 `flutter build` 或真机/模拟器运行。
- 文中的 270 项测试、覆盖率（核心 91.29% / 存储 85.54% / 导入导出 84.22% / 整体 84.87%）与 CI run `52044665981` 8/8 success 来自仓库既有记录/此前会话核查，是**历史验证结果**，本轮未重新执行。
- 没有真实设备验证材料；所有平台运行结论均为静态审查或历史构建记录，不能冒充真机测试。
- 未执行完整 `dart analyze` 的未使用代码检查；静态 import 扫描显示 `lib/` 所有 Dart 文件均被内部引用，但未检查未使用的类/方法/字段。

## 2. 仓库结构与模块依赖

### 2.1 规模清点

| 范围 | 数值 |
|---|---:|
| `lib/` Dart 文件 | 51 个，25,233 行 |
| `test/` Dart 文件 | 39 个，270 项测试（180 `test` + 90 `testWidgets`） |
| `android/app/src/main` Kotlin | 约 1,220 行 |
| `docs/` | 架构、开发、隐私、排障、平台兼容、发布检查、第三方声明、展示 PDF 及历史调研文档 |
| `integration_test/` | 不存在 |
| golden / benchmark / 真机自动化 | 不存在 |

最大文件（行数）如下，反映主要维护热点：

| 文件 | 行数 | 职责 |
|---|---:|---|
| `lib/features/countdowns/presentation/countdown_home_screen.dart` | 5,046 | 首页、筛选、排序、月历入口、卡片、封面、音效、玻璃设置入口、宠物触发、导出入口 |
| `lib/features/countdowns/presentation/countdown_editor_screen.dart` | 2,551 | 新建/编辑表单、封面/音频选择与试听、里程碑 |
| `lib/features/countdowns/presentation/countdown_data_transfer_dialogs.dart` | 2,055 | 导入导出对话框、平台文件保存/选择、孤儿清理 UI、备份预览 |
| `lib/features/countdowns/data/full_backup.dart` | 1,953 | `.cdbak` 打包/解析、事务导入、启动恢复、孤儿扫描与清理 |
| `lib/app/liquid_glass.dart` | 1,476 | Liquid Glass 运行时与滤镜 |
| `lib/app/liquid_glass_sampled.dart` | 990 | Windows/Skia 采样回退渲染 |
| `lib/app/app.dart` | 903 | 应用装配、生命周期、平台桥、音频会话 |
| `lib/features/countdowns/application/countdown_controller.dart` | 709 | 倒数状态、串行 mutation queue、导入导出/孤儿操作协调 |
| `lib/features/countdowns/domain/countdown_event.dart` | 690 | 事件模型、状态、重复周期、月历、里程碑、进度 |
| `lib/features/countdowns/data/countdown_exchange.dart` | 569 | JSON 导出编码、导入校验、重复识别、合并/替换计划 |

### 2.2 模块依赖关系图（根据实际 import 生成）

```mermaid
flowchart TD
  MAIN["main.dart"] --> APP["lib/app<br/>应用装配 / 主题 / Liquid Glass / 图片缓存"]
  MAIN --> CD_PRES["features/countdowns/presentation"]
  APP --> CD_APP["features/countdowns/application"]
  APP --> CD_DATA["features/countdowns/data"]
  APP --> CD_PRES
  APP --> PET_APP["features/pet/application"]
  APP --> PET_DATA["features/pet/data"]
  APP --> PLATFORM["lib/platform<br/>platform_io / Android 闹钟桥"]

  CD_PRES --> APP
  CD_PRES --> CD_APP
  CD_PRES --> CD_DATA
  CD_PRES --> CD_DOMAIN["features/countdowns/domain"]
  CD_PRES --> PET_APP
  CD_PRES --> PET_PRES["features/pet/presentation"]
  CD_PRES --> PLATFORM

  CD_APP --> CD_DATA
  CD_APP --> CD_DOMAIN

  CD_DATA --> CD_DATA
  CD_DATA --> CD_DOMAIN
  CD_DATA --> PLATFORM

  PET_APP --> PET_DATA
  PET_APP --> PET_DOMAIN["features/pet/domain"]

  PET_DATA --> PET_DOMAIN
  PET_DATA --> CD_DATA
  PET_DATA --> PLATFORM

  PET_PRES --> APP
  PET_PRES --> PET_APP
  PET_PRES --> PET_DOMAIN

  PLATFORM --> CD_DOMAIN
```

**文字边清单（与 import 扫描一致）：**

- `main → app, features/countdowns/presentation`（`main.dart` 直接调用 `liquid_glass_sampled`、`memory_safe_image`、`countdown_audio_player`，同属 app/countdowns 层）
- `app → app, countdowns/application, countdowns/data, countdowns/presentation, pet/application, pet/data, platform`
- `countdowns/application → countdowns/data, countdowns/domain`
- `countdowns/data → countdowns/data, countdowns/domain, platform`
- `countdowns/presentation → app, countdowns/application, countdowns/data, countdowns/domain, pet/application, pet/presentation, platform`
- `pet/application → pet/data, pet/domain`
- `pet/data → pet/domain, countdowns/data, platform`
- `pet/presentation → app, pet/application, pet/domain`
- `platform → countdowns/domain`

### 2.3 结构评价

**做得好的地方：**

- `countdowns/domain/countdown_event.dart` 与 `pet/domain/pet_companion.dart` **没有任何 package 外部 import**，是纯领域模型，便于单测。
- 数据层通过抽象接口（`CountdownRepository`、`CoverImageStore`、`AudioFileStore`、`PetRepository`、`GlassSettingsStore`）隔离文件系统，测试可注入内存实现。
- `CountdownController` 用一条 `_mutationQueue` 串行化业务写操作、导入导出和孤儿清理，避免多数并发写入竞争。
- 主事件 JSON 存储的原子写、备份和恢复最完整，`JsonFileCountdownRepository` 的 `_enqueue` 将 `load`/`save`/`createBackupSnapshot` 放在同一串行队列（`lib/features/countdowns/data/countdown_repository.dart:96-105`）。

**结构性问题（不要求现在大规模重构）：**

1. **巨型 Widget 文件**：`countdown_home_screen.dart` 5,046 行同时承担业务、布局、媒体检查、动画、玻璃入口和宠物奖励副作用；`countdown_data_transfer_dialogs.dart` 2,055 行同时处理平台文件对话框、持久化、导入导出与清理 UI。修改回归面大、难以单测，是本项目最高维护成本点。
2. **Pet UI 与主业务双向耦合**：`countdown_home_screen.dart` 直接调用 `PetController.rewardForCountdownCreated/Completion`（`1452-1470`、`1476-1497`），`pet/data/pet_repository.dart` 又复用 `countdowns/data/storage_directory.dart`。前者造成保存失败时跨模块错误归因（P1-05/P2-01），后者是合理的目录复用但应在后续抽成共享 storage 基础设施。
3. **Liquid Glass 两套实现并存**：`liquid_glass.dart` 与 `liquid_glass_sampled.dart` 分别适配 Shader filter 与 Canvas 采样回退，属于有意设计；但两条路径缺乏自动化视觉回归/一致性测试，后续容易漂移（P2-13）。
4. **重复持久化模式各自实现**：主事件仓库有完整原子写/备份队列，但宠物仓库（P1-01、P1-02）、玻璃设置（P2-07）、自定义背景（P2-08）各自重复实现更弱的 JSON/文件写盘逻辑。建议后续统一收敛到一个共享 `AtomicJsonFile`/`ManagedFileWriter` 工具，而不是复制主仓库实现。
5. **跨层判断**：`cd_data → platform/platform_io.dart` 是抽象 I/O 适配，可接受；`pet/data → countdowns/data/storage_directory.dart` 跨 feature 依赖共享目录工具，建议后续下沉到 `lib/platform` 或 `lib/core`。`presentation` 依赖 `pet/application` + `pet/presentation` 使首页与宠物成为同一个组装体，当前可接受但增加了首页测试夹具成本。
6. **未使用代码**：静态 import 扫描未发现完全孤立的 Dart 文件；由于未运行 `flutter analyze`，不能确认不存在未使用成员/import 警告。
7. **全局状态与资源释放**：无第三方状态管理框架，主要为 `ChangeNotifier` + 手写监听。`MusicWaveform` 的 33ms `Timer.periodic` 在 `dispose()` 取消并移除生命周期 observer（`music_waveform.dart:75-105`），`LiquidGlass` 控制器在 `dispose()` 释放 shader/filter（`liquid_glass.dart:562-574, 984-993`），整体生命周期处理较认真。需要继续关注仪表盘式首页中的定时器与 `unawaited` 副作用（P2-01/P2-09）。

## 3. 问题总表

> 完整的问题描述、原因、影响、修复建议和验证方式见各分报告及 `IMPROVEMENT_ROADMAP.md`。本表是统一编号源。

| ID | 等级 | 问题 | 关键位置 | 详细报告 |
|---|---|---|---|---|
| P0-01 | P0 | Release/CI 产物缺失全部 早期内置音频曲库，界面仍展示不可播放曲目 | `assets/audio/library/`（仅 `.gitkeep`）、`.gitignore:48-49`、`bundled_sound_catalog_test.dart:42-47`、`.github/workflows/ci.yml` / `release.yml` | CROSS_PLATFORM_REVIEW、SECURITY_AND_DEPENDENCY_REVIEW |
| P0-02 | P0 | Android Release APK 使用 debug 签名并会被 `release.yml` 发布 | `android/app/build.gradle.kts:45-50` | CROSS_PLATFORM_REVIEW、SECURITY_AND_DEPENDENCY_REVIEW |
| P0-03 | P0 | 宠物 `caredFor` 丢弃签到/邀请/创建完成奖励字段，导致奖励记录丢失与可重复领取 | `lib/features/pet/domain/pet_companion.dart:145-170` | ARCHITECTURE_REVIEW、DATA_INTEGRITY_REVIEW |
| P1-01 | P1 | `PetController` 先改内存后保存、失败不回滚；`initialize()` 异常静默重置并可能覆盖损坏文件 | `pet_controller.dart:48-57, 137-152` | ARCHITECTURE_REVIEW、DATA_INTEGRITY_REVIEW |
| P1-02 | P1 | 宠物仓库直接 `writeAsString` 非原子、无备份；损坏静默返回 `null`；`pet-companion.v1.json` 内写 `schemaVersion: 2` | `pet_repository.dart:19, 25-52`、`pet_companion.dart:210-226` | DATA_INTEGRITY_REVIEW |
| P1-03 | P1 | macOS 沙盒仅声明 user-selected 只读权限，导出写文件静态上会被沙盒拒绝 | `macos/Runner/{DebugProfile,Release}.entitlements`、`countdown_data_transfer_dialogs.dart:162-207` | CROSS_PLATFORM_REVIEW |
| P1-04 | P1 | Android/iOS 导出 JSON/`.cdbak` 写入应用私有目录，无分享/系统保存入口，用户无法正常取出 | `countdown_data_transfer_dialogs.dart:151-160, 183-196`、`ios/Runner/Info.plist` | CROSS_PLATFORM_REVIEW |
| P1-05 | P1 | 创建/编辑倒数日时宠物奖励失败被同一错误提示吞并，事件已保存却提示“操作失败”，重试可能重复创建 | `countdown_home_screen.dart:1452-1470, 1672-1689` | ARCHITECTURE_REVIEW、DATA_INTEGRITY_REVIEW |
| P1-06 | P1 | 宠物 UI 的签到/邀请/改名未捕获保存异常；桌面浮层加载中多数动作按钮仍可点 | `pet_companion_sheet.dart:307-326`、`pet_desktop_overlay.dart:246-305` | ARCHITECTURE_REVIEW |
| P1-07 | P1 | `.cdbak` 解压大小校验发生在内容实际解压之后，ZIP bomb 可能先耗尽内存；`archive 4.1.0` 的 `verify: true` 未执行 CRC 校验，文档“ZIP 完整性”过度承诺 | `full_backup.dart:456-518`、`pubspec.lock`（archive 4.1.0） | DATA_INTEGRITY_REVIEW、SECURITY_AND_DEPENDENCY_REVIEW |
| P1-08 | P1 | 带时区偏移的 ISO 导入后按对象自身字段显示，跨日/跨时区日期时间出现偏移 | `countdown_exchange.dart:487-526`、`countdown_home_screen.dart:5035-5046`、`countdown_data_transfer_dialogs.dart:2032-2038`、`countdown_event.dart:545-585` | ARCHITECTURE_REVIEW、DATA_INTEGRITY_REVIEW |
| P1-09 | P1 | JSON/完整备份导入接受任意事件 ID，但受管资源存储要求 `[A-Za-z0-9_-]{1,128}`，导入事件后续添加/更换封面或音频会失败 | `countdown_exchange.dart:423-449`、`managed_blob_store.dart:235-249`、`countdown_controller.dart:628-638` | DATA_INTEGRITY_REVIEW |
| P1-10 | P1 | 完整备份“范围”不含宠物、玻璃设置、自定义背景、导出文件与快照，命名易误解；孤儿扫描也只覆盖 covers/sounds | `full_backup.dart:340-420`、`scanOrphanResources`、`docs/ARCHITECTURE.md` | DATA_INTEGRITY_REVIEW |
| P2-01 | P2 | 首页 `_queueCompletedCountdownRewards` 在 build 中调用并以 `unawaited` 发起写盘，失败成未处理异步异常且本轮不重试 | `countdown_home_screen.dart:303-305, 1476-1497` | ARCHITECTURE_REVIEW、PERFORMANCE_REVIEW |
| P2-02 | P2 | `.cdbak` 准备阶段抛错时 `transaction` 尚未赋值，本次创建的 `staging/<txnId>` 目录残留到下次启动/下次导入 | `full_backup.dart:688-736` | DATA_INTEGRITY_REVIEW |
| P2-03 | P2 | `.cdbak` 提交成功后旧资源清理期间若出现未捕获异常，外层 catch 可能恢复旧 JSON，但旧文件已部分删除（静态路径风险） | `full_backup.dart:862-958` | DATA_INTEGRITY_REVIEW |
| P2-04 | P2 | 封面存储未设置 10 MB 上限，仅选择器/完整备份校验限制，与 ARCHITECTURE/PRIVACY 文档不一致 | `cover_image_store.dart:32-55`、`docs/ARCHITECTURE.md:66`、`docs/PRIVACY.md:18` | DATA_INTEGRITY_REVIEW |
| P2-05 | P2 | 普通 JSON 导入保留并直接使用外部 `coverImagePath`/`soundPath`，未约束必须位于受管目录 | `countdown_exchange.dart:423-449`、`countdown_event.dart:154-180`、`media_file_checks.dart:8-33` | SECURITY_AND_DEPENDENCY_REVIEW |
| P2-06 | P2 | 玻璃设置直接 `writeAsString` 非原子、损坏静默回落默认；`glass-settings.v1.json` 写 `schemaVersion: 2` | `glass_settings.dart:59, 215-244` | DATA_INTEGRITY_REVIEW |
| P2-07 | P2 | 自定义背景保存先删除旧文件再重命名，崩溃窗口会丢背景；无大小上限 | `app_background_store.dart:45-69` | DATA_INTEGRITY_REVIEW |
| P2-08 | P2 | 首页封面在 `build` 中同步执行 `existsSync/lengthSync/openSync/readSync`，列表重建/滚动时重复阻塞 UI 线程 | `countdown_home_screen.dart:3141-3157`、`media_file_checks.dart:8-33` | PERFORMANCE_REVIEW |
| P2-09 | P2 | `CountdownController.events` 每次 getter 全量排序并重复计算 `statusAt`；首页 build/刷新多处调用 | `countdown_controller.dart:63-86`、`countdown_home_screen.dart:303, 525, 710, 726, 765` | PERFORMANCE_REVIEW |
| P2-10 | P2 | `.cdbak` 解析/编码/校验/暂存读取在主 isolate 同步执行并保留多份完整字节副本，大备份可能卡 UI 或 OOM | `full_backup.dart:456-609, 773-810`、`countdown_controller.dart:463-501` | PERFORMANCE_REVIEW、DATA_INTEGRITY_REVIEW |
| P2-11 | P2 | 无障碍与视觉回归不足：仅首页标题限制最大字体 1.2，无高对比度适配，语义标记有限，无 golden/跨平台截图对比测试 | `countdown_home_screen.dart:1724-1725`、`test/` | ARCHITECTURE_REVIEW、TEST_COVERAGE_REVIEW |
| P2-12 | P2 | 发布链路不完整：无正式签名/公证（Windows、macOS、iOS），macOS 仅 x64，iOS 仅模拟器 Debug，无 Apple Silicon 构建，无真机测试，私密漏洞报告未启用 | `.github/workflows/ci.yml`、`scripts/package_windows.ps1`、`SECURITY.md` | CROSS_PLATFORM_REVIEW、SECURITY_AND_DEPENDENCY_REVIEW |
| P2-13 | P2 | 超大单文件与双套玻璃实现抬高维护成本 | 见 2.1 文件清单、`liquid_glass.dart` / `liquid_glass_sampled.dart` | ARCHITECTURE_REVIEW |
| P2-14 | P2 | 测试缺口：无集成/golden/benchmark/真机测试；宠物字段保持与写失败、时区偏移、损坏恢复等未覆盖；干净检出音频测试提前 return；DST 测试未在非 UTC 时区实际执行 | `test/`、`bundled_sound_catalog_test.dart:42-47`、`countdown_date_boundaries_test.dart:159-187` | TEST_COVERAGE_REVIEW |
| P2-15 | P2 | 仓库与文档漂移：`android/app/src/main/jniLibs` 保留约 18–19 MB 被排除的 `.so`；README 对 Windows 安装包内置 早期内置曲目音频的描述与 CI 产物不符；PDF 展示文档为旧基线快照 | `android/app/src/main/jniLibs/`、`README.md:50-52`、`docs/RELEASE_CHECKLIST.md:112` | CROSS_PLATFORM_REVIEW、SECURITY_AND_DEPENDENCY_REVIEW |
| P3-01 | P3 | 界面文案硬编码中文，未接入 Flutter 本地化；搜索/排序/设置英文可用性不足 | `lib/` 各 presentation 文件 | ARCHITECTURE_REVIEW |
| P3-02 | P3 | Android 预览音频未处理 AudioFocus，可能与其他应用音频混播 | `AndroidPreviewAudioController.kt:83-118` | CROSS_PLATFORM_REVIEW |
| P3-03 | P3 | 导入重复判定仅比较标题、目标时间、全天标记与重复规则，备注/里程碑等不同的事件也会被当作重复跳过 | `countdown_exchange.dart:532-539` | ARCHITECTURE_REVIEW、DATA_INTEGRITY_REVIEW |
| P3-04 | P3 | `COUNTDOWN_DAYS_SHOWCASE.pdf` 仍为测试 227、CI 7 job 的历史快照（文档已披露）；README 测试记录“本轮提交”无 SHA | `README.md:117-122`、`docs/RELEASE_CHECKLIST.md:112` | PROJECT_AUDIT、IMPROVEMENT_ROADMAP |

> 统计：P0 × 3、P1 × 10（P1-01 至 P1-10）、P2 × 15（P2-01 至 P2-15）、P3 × 4。

## 4. 分阶段审计结论摘要

### 4.1 第一阶段 项目结构审计
- 模块划分总体清晰，领域层零依赖；核心问题是 4 个超大 presentation/data 文件与宠物/主业务耦合。详见 `ARCHITECTURE_REVIEW.md` 第 1-3 节与本文第 2 节。
- 未发现完全未被 import 的源文件；未运行 Dart analyzer，因此未确认未使用成员。

### 4.2 第二阶段 数据层专项审计
- 优势：`jsonCanonical` 编码 + SHA-256 仅覆盖事件数组、`schemaVersion` 独立验证、读取失败尝试 `.bak`、保存前写 `.tmp` 并 `flush`、读失败进入只读保护、`.cdbak` 逐资源 SHA-256 与 ZIP 路径检查、两阶段事务与损坏日志保护，整体高于常见水平。
- 缺口：P1-07（解压限制与 CRC）、P1-08（时区偏移导入）、P1-09（事件 ID 规则不一致）、P2-02（暂存残留）、P2-03（提交后清理回滚边界）、P2-04（封面上限）、P2-06/P2-07（设置与背景写盘）、P1-10（备份范围）。详见 `DATA_INTEGRITY_REVIEW.md`。

### 4.3 第三阶段 业务逻辑审计
- 重复周期（周/月/年、月末/闰日钳制、跨年）、里程碑、进度、月历匹配均有针对性测试，核心日期逻辑质量较好。
- 已确认缺陷：宠物 `caredFor` 字段丢失（P0-03）、带偏移时间的日期显示（P1-08）、重复内容判定过宽（P3-03）；无法验证真实本地 DST 转换因 CI/单元测试环境未固定非 UTC 时区（P2-14）。详见 `ARCHITECTURE_REVIEW.md` 第 4 节。

### 4.4 第四阶段 性能审计
- 无实测基准，仅静态分析。主要风险：封面同步 I/O（P2-08）、`events` getter 反复排序（P2-09）、完整备份主线程同步 ZIP/校验与内存放大（P2-10）、低端 GPU 上每卡片玻璃滤镜/共享透镜成本。已有优化：图片缓存与解码尺寸限制、共享透镜、`_CountdownValue` 签名去抖、波形定时器按生命周期暂停。详见 `PERFORMANCE_REVIEW.md`。

### 4.5 第五阶段 UI/UX 与视觉系统
- 桌面/移动自适应布局、深浅主题、空状态/占位/错误态、缺失封面与音频提示在代码中已有较多实现；不足在无障碍字体缩放/语义覆盖、无跨平台视觉回归测试，以及移动导出与 macOS 导出可用性（P1-03/P1-04/P2-11）。详见 `ARCHITECTURE_REVIEW.md` 第 5 节与 `CROSS_PLATFORM_REVIEW.md`。

### 4.6 第六阶段 电子宠物团子专项审计
- 已确认 P0-03、P1-01、P1-02、P1-05、P1-06、P2-01。成长阶段/衰减公式、奖励上限逻辑本身简单清晰，但存在字段丢失、写失败状态不一致、损坏静默重置、UI 未捕获异常和与主业务耦合。详见 `ARCHITECTURE_REVIEW.md` 第 6 节。

### 4.7 第七阶段 跨平台构建与兼容性
- 五平台配置与 ID/名称/版本总体一致；CI 8 个 job，含 Android/Linux/Windows/macOS Release 构建与 iOS 模拟器 Debug 构建；真实设备验证缺失。发布阻断项：P0-01、P0-02、P1-03、P1-04。详见 `CROSS_PLATFORM_REVIEW.md`。

### 4.8 第八阶段 测试体系审计
- 270 项测试，重点覆盖领域边界、存储恢复、JSON 交换、`.cdbak` 事务和首页 UI；缺少宠物持久化字段回归、时区偏移导入、集成/golden/benchmark/真机测试；覆盖率门槛只保证行覆盖，不能发现字段丢失这类语义回归。详见 `TEST_COVERAGE_REVIEW.md`。

### 4.9 第九阶段 依赖与安全审计
- 65 个 Pub 依赖 OSV 查询 0 已知漏洞；第三方背景/玻璃许可证文件齐全；Android 无 INTERNET 权限，组件 `exported=false`；ZIP 路径穿越/符号链接防护完整。风险：P0-02、P1-07、P1-09、P2-05、内置音频版权/分发材料不在仓库、私密漏洞报告未启用。详见 `SECURITY_AND_DEPENDENCY_REVIEW.md`。

## 5. 结论与建议顺序

1. **先解决发布阻断项**：决定内置音频是否随 Release 分发（若分发，需解决版权/仓库分发方式与 CI 资产注入；若不分发，移除“早期内置音频曲库已打包”的产品承诺并在界面隐藏不可用曲目），配置 Android 正式签名，启用私密漏洞报告。
2. **再修宠物模块数据一致性与耦合**：修复 `caredFor` 字段透传，统一宠物原子持久化与写失败回滚，解耦首页创建流程与宠物奖励，补齐 UI 错误处理与回归测试。
3. **随后修平台可用性与数据边界**：macOS entitlement、移动导出可达性、时区偏移导入、事件 ID 校验、`.cdbak` 解压流式上限/暂存清理与封面上限。
4. **最后做性能与维护性改进**：按需 profile 后优化封面检查与排序，再考虑拆分巨型文件；不要先做大规模重构。

本报告及 7 份专项报告完成后即停止。任何代码修改需项目负责人确认后另行排期，并遵循 `IMPROVEMENT_ROADMAP.md` 中的测试与验证计划。