# 倒数日

[![Cross-platform CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml)
[![Data Contract and HarmonyOS Native CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/data-contract.yml/badge.svg?branch=main)](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/data-contract.yml)

「倒数日」是一款 **本地优先、跨平台**的倒数日与里程碑管理应用：记录重要日期、查看月历与数据概览、管理工作与学习里程碑，并用液态玻璃界面、电子宠物和数据备份让日常使用更顺手。事件与媒体保存在本机，不需要账号，也不依赖云端服务。

- 当前版本：`0.1.2+3`（**预发布 / 源码构建阶段**，尚未发布正式签名 Release）
- 工程：Flutter 单代码库（Windows / Linux / macOS / Android / iOS）+ 共享数据契约 + 独立 HarmonyOS / Wear OS 实验工程
- 当前验证：本地 **666 项测试（665 通过 + 1 项 Windows-only 跳过）**；Round30 修复 3 项已确认缺陷：数据恢复中心不再把不受支持版本的主文件/`.bak` 当普通损坏覆盖（健康报告标记不可自动修复、计划为空且显式恢复源被拒绝），完整备份导出/解析对宠物非整数 `schemaVersion` 与宠物仓储判定对齐，健康检查备份快照诊断路径改指向实际出错快照（提交 `e765086`，新增 4 项测试；Cross-platform CI run `53072354025` 与 Data Contract CI run `53072354097` 均 success）；覆盖率核心 91.42%、存储 86.16%、导入导出 86.76%、整体 86.95%；Round29 复核 Round25 P0 数据恢复并修复 O2/O3（提交 `7cc37ad`，新增 2 项测试），Round27 P0-2 存储一致性（提交 `1552db5`，新增 13 项测试）与 Round28 缺陷清理（提交 `f5967ea`，新增 13 项测试）报告见 [Round28 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md)、[Round29 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md)、[Round30 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md)；Round26 P0-1 见 [Round26 报告](docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md)，存储协议见 [存储一致性](docs/STORAGE_CONSISTENCY.md)；仅代表主机 L0，不代表真机验收，P0-3 与 P1/P2 尚未逐项整改，正式 RC 仍 No-Go
- 快速跳转：[功能导航图](#功能导航图) · [核心功能](#核心功能) · [平台支持](#平台支持) · [界面预览](#界面预览) · [下载与安装](#下载与安装) · [技术架构](#技术架构) · [开发文档](#开发文档)

> 本项目自 Round14 起处于发布准备冻结：只接受发布阻断修复、验收证据补充与文档纠错，不再扩张功能。当前状态、测试数字与发布前缺口分别见 [TEST_REPORT.md](docs/TEST_REPORT.md)、[ROADMAP.md](ROADMAP.md) 与 [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md)。

## 产品介绍

「倒数日」面向 Windows、Linux、macOS、Android、iOS 五个平台，使用同一套 Flutter 代码和业务规则：

- **记录**：支持全天或精确到时分秒的目标时间、每周/每月/每年重复、起始日期进度条、最多 240 字备注、Emoji/颜色/自定义封面/自定义提示音，以及里程碑阶段、快速模板和“复制一份”。
- **查看**：首页列表与月历视图、搜索与快捷筛选、五种排序、数据概览（总数/今天/已过去/置顶/下一个倒数日/未来 12 个月分布）、三栏与折叠屏自适应布局。
- **个性化**：液态玻璃视觉、4 套主题、14 张内置背景与自传照片、卡片色调与密度、按钮回弹/磁吸/粒子/倾斜/错峰入场等交互效果；全部动效尊重系统“减少动画”，也可整体关闭。
- **陪伴**：电子宠物“团子”可改名、喂食、玩耍、休息、每日签到；倒数事件完成后的成长奖励采用批量事务保存，宠物存档失败不会影响倒数日事件。
- **数据安全**：本地 JSON 主文件 + `.bak` 原子备份 + `.tmp` 崩溃恢复、只读保护、JSON 导入导出、带媒体的 `.cdbak` 完整备份、只读数据健康检查、需用户确认的修复计划、孤儿资源手动清理。
- **跨端数据**：`shared_contracts/` 固化事件 JSON Schema、存储 v1/v2 校验、SHA-256 规范 JSON、时区/重复规则、`.cdbak` 清单与同步 v2 契约，Flutter 与实验工程共用参考向量。

里程碑目前支持展示、搜索与按日期自动统计已完成阶段数量；**用户手动标记阶段完成、完成进度交互与年度时间轴尚未实现**，已列入后续候选，不在当前冻结范围内。

## 功能导航图

按“我想做什么 → 去哪里找”快速定位入口。GitHub 会直接渲染下面的流程图；如果当前客户端不显示 Mermaid，可继续阅读下一节“核心功能”的文字说明。

```mermaid
flowchart LR
  Goal["我想…"] --> Add["记录倒数日"]
  Goal --> View["查看与规划"]
  Goal --> Find["查找与整理"]
  Goal --> Safe["备份与恢复"]
  Goal --> Look["外观与陪伴"]
  Goal --> Plat["提醒与平台"]
  Goal --> Dev["开发与发布"]

  Add --> Add1["首页「新建倒数日」<br/>模板：生日 / 纪念日 / 考试 / 旅行 / 每周复盘"]
  Add --> Add2["编辑页<br/>时间、重复、起始日期与进度、备注、封面、提示音、里程碑"]

  View --> View1["首页「列表 / 月历」<br/>切月、选日、在这天新建"]
  View --> View2["首页「数据概览」<br/>总数、今天、已过去、置顶、未来 12 个月分布"]

  Find --> Find1["首页搜索框与快捷筛选<br/>五种排序、置顶、复制一份"]
  Find --> Find2["复制摘要<br/>把当前倒数状态复制为可分享文本"]

  Safe --> Safe1["液态玻璃设置 → 数据迁移与备份<br/>导出 JSON、完整备份 .cdbak、导入完整备份"]
  Safe --> Safe2["检查数据健康<br/>选择恢复源 → 查看修复计划 → 确认执行 → 自动复验"]
  Safe --> Safe3["扫描无用资源<br/>只读预览 → 确认后删除"]

  Look --> Look1["液态玻璃设置<br/>4 套主题、背景图库、自定义背景、动效开关"]
  Look --> Look2["首页「团子」<br/>改名、喂食、玩耍、休息、每日签到"]

  Plat --> Plat1["Android<br/>本地到期通知、闹钟、首次启动三页引导"]
  Plat --> Plat2["Windows<br/>安装包、开机自启动、单实例保护"]

  Dev --> Dev1["技术架构 / 开发文档 / 测试报告<br/>ROADMAP / CHANGELOG / 平台验收"]
```

## 核心功能

### 事件、月历与里程碑

- 创建、编辑、删除、置顶、复制倒数日；支持全天/精确时间、重复规则、起始日期时间进度、封面上传（JPG/JPEG/PNG，单张 ≤ 10 MB）与声音导入（MP3/WAV/M4A/AAC/OGG，≤ 50 MB）。
- 搜索支持名称、备注、日期、重复周期和里程碑名称，多关键词空格分隔；提供「全部 / 进行中 / 今天 / 已过去 / 置顶」筛选与实时计数。
- 月历周一开头，支持上月/下月/今天、彩色圆点与 `+N`、按天查看与“在这天新建”，重复事件按实际发生日标注并处理月末/闰日。
- 里程碑规划：单次倒数日可添加阶段目标与日期，卡片显示下一个里程碑、已完成数量和剩余天数，数据概览展示最近里程碑；重复事件不参与里程碑展示。
- 快速模板：生日 / 纪念日 / 考试 / 旅行 / 每周复盘；一键填充后可继续编辑，保存前不写入数据。
- 复制摘要：把当前倒数状态复制为可分享文本。

### 界面与适配

- **手机（`<600dp`）**：底部导航、单列列表、日历与事件上下堆叠、可拖动详情面板、独立编辑页。
- **平板/桌面（`>=600dp`）**：侧边导航、分栏日历、滑入式编辑侧栏；`>=840dp` 三栏（导航 + 列表 + 常驻详情）；`>=1360dp` 双列网格。
- **阔直板 / 双折叠 / 三折叠**：由设备能力快照与窗口尺寸推导布局，不写死品牌或机型；横竖屏、软键盘、多窗口与折叠变化均有布局回退；真机/折叠屏视觉验收仍待执行。
- **视觉系统**：开源 SDF 折射液态玻璃、Fresnel 与动态高光、卡片渐变徽章与果冻回弹；4 套主题（极光 / 海湾 / 落日 / 薄荷）、14 张开源背景、自定义背景、卡片色调与密度；桌面端 Intel HD 4000 等设备自动使用兼容渲染器并保留基础玻璃回退。
- **动效偏好**：系统“减少动画”与设置内“按钮回弹与动态交互”开关统一控制磁吸、粒子、倾斜、错峰入场、滑动吸附与校验抖动。

### 数据、备份与恢复

- **本地存储**：事件存于各平台标准应用数据目录，`schemaVersion: 2` 主文件附带规范 JSON 的 SHA-256 完整性摘要（仅发现意外损坏，**不是防篡改签名**），保留 `.bak` 并自动恢复有效 `.tmp`；读取失败进入保护性只读状态，不用空列表覆盖原文件；Round27 起拒绝未声明的 JSON 字段、未来 `schemaVersion` 统一 fail-closed，事件/宠物/背景/设置/导入日志写入后回读校验（详见 [存储一致性](docs/STORAGE_CONSISTENCY.md)）。
- **JSON 导入导出**：可导出全部/置顶/重复/单次或指定日期范围事件；导入前显示校验与重复统计预览，确认后先写 `backups/pre-import-*.json` 快照，失败自动回滚；纯 JSON 不包含媒体文件，跨设备迁移建议用 `.cdbak`。
- **完整备份 `.cdbak`**：ZIP 内含 `manifest.json`、`countdowns.json`、`checksums.json`、封面与音频，逐文件 SHA-256；解析时拒绝路径穿越、重复条目、符号链接/加密条目、CRC 不符、声明大小不符与超限条目，采用“暂存 → 校验 → 快照 → 事务日志 → 提交 → 回读验证 → 清理”两阶段提交，启动时可回滚中断导入。
- **数据健康检查与修复**：只读核对主文件、`.bak`/`.tmp`、快照、导入事务日志、暂存目录、媒体引用与孤儿资源；可修复问题时可从通过完整性校验的 `.tmp`、`.bak` 或 `backups/` 历史快照中**选择恢复源**，再按“查看修复计划 → 用户确认 → 执行 → 自动复验”处理，失败自动回滚并保留 `.corrupt` 归档；不会静默自动修复。
- **无用资源扫描**：只读预览无引用封面/音频，用户确认后才删除，删除前重新扫描，取消不修改任何文件。
- **移动端导出**：Android 使用 `ACTION_CREATE_DOCUMENT`、iOS 使用 `UIDocumentPickerViewController(forExporting:asCopy:true)` 调起系统保存面板；只有缺少该通道的旧原生壳才回退到应用私有 `exports/` 目录。移动端原生面板**尚未在真机/模拟器点按验证**。

### 系统集成与隐私

- 数据仅保存在本机应用数据目录，不联网同步、不需要账号；隐私说明见 [PRIVACY.md](docs/PRIVACY.md)。
- Windows 提供标准安装程序与“开机自启动”开关（默认关闭）；Windows/Linux 桌面端限制单实例避免旧快照互相覆盖。
- Android 已接入本地到期通知、`AlarmManager` 到期闹钟与自定义声音前台播放服务（需要通知权限，缺少精确闹钟权限会提示）；其他平台尚未接入系统级后台通知。
- Windows/Linux/macOS 窗口隐藏或最小化后继续保留倒数刷新；Android/iOS 回到前台按真实时间重新计算，不会跳停。

## 平台支持

下表只记录有可追溯证据的状态；**CI 编译通过不等于模拟器运行或真实设备验收**。逐项验收步骤见 [PLATFORM_ACCEPTANCE.md](docs/PLATFORM_ACCEPTANCE.md)，配置细节见 [PLATFORM_COMPATIBILITY.md](docs/PLATFORM_COMPATIBILITY.md)。

| 平台 | Debug 编译 | Release 构建 | 模拟器/桌面运行 | 真实设备 | 说明 |
|---|---|---|---|---|---|
| Windows | 未单独复核 | 是（CI + 本地） | 不适用（桌面平台） | 是（本机运行） | CI 构建 Release ZIP/安装包；本机 Windows 运行 `countdown_days.exe` 并截图（0.1.2 周期） |
| Android | 未单独复核 | 是（CI Release APK，当前回退 debug 签名） | 未验证 | 未验证 | CI 执行 `flutter build apk --release`；正式签名配置入口见 [ANDROID_RELEASE_SIGNING.md](docs/ANDROID_RELEASE_SIGNING.md) |
| iOS | 是（CI 模拟器 Debug 编译） | 未验证 | 未验证（仅构建，未启动模拟器） | 未验证 | CI 执行 `flutter build ios --simulator --debug --no-codesign` |
| Linux | 未单独复核 | 是（CI `tar.gz`） | 不适用（桌面平台） | 未验证 | 未在 Linux 桌面环境启动验证 |
| macOS | 未单独复核 | 是（CI ZIP，未签名/未公证） | 不适用（桌面平台） | 未验证 | 未在 Mac 真机运行 |
| HarmonyOS（独立实验工程） | 未验证 | 未验证 | 未验证 | 未验证 | 仅使用 OpenHarmony 5.0.3 公共 SDK 预检编译出未签名 HAP；无官方 HarmonyOS SDK、签名、安装或真机验证，不阻塞 Flutter 五平台发布 |
| Wear OS（独立手表工程） | 源码完成 | 未编译 | 未验证 | 未验证 | 仅有 `wear_app/` 源码；未 Gradle 编译、未安装/启动、未真实配对同步、未运行截图测试，不阻塞 Flutter 五平台发布 |

当前远端 CI（`.github/workflows/ci.yml`）包含 8 个 job：格式/分析/测试与覆盖率、依赖安全审计、Android APK、Linux `tar.gz`、Windows ZIP/安装包、macOS ZIP、iOS 模拟器构建与汇总。独立工作流 `.github/workflows/data-contract.yml` 校验共享契约、设计 Token 与 HarmonyOS 静态可行性（官方设备 job 保持 `if: false`）。

**正式发布前仍阻塞的事项**：Android 正式 keystore 与签名验证、Apple 签名/公证、Windows 代码签名、五平台真实设备/模拟器运行与导出点按、Wear OS 编译/运行、官方 HarmonyOS SDK/签名/真机、真机无障碍/内存验收，以及 GitHub 私密漏洞报告启用（当前核验为 `enabled=false`）。详见 [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) 第 10 节。

## 界面预览

以下截图来自 Windows x64 真实运行（Round14 展示册素材，非 AI 生成界面图）：

| 首页 | 月历视图 | 数据概览 |
|---|---|---|
| ![首页](tool/showcase/assets/shot_003.jpg) | ![月历视图](tool/showcase/assets/shot_016.jpg) | ![数据概览](tool/showcase/assets/shot_017.jpg) |

当前 `main` 已在该基线之上继续迭代（包括首次启动引导与删除撤销），上述截图用于展示主界面和核心入口，新引导页尚未重新截图。完整视觉与功能说明书见 [COUNTDOWN_DAYS_SHOWCASE.pdf](docs/COUNTDOWN_DAYS_SHOWCASE.pdf)。

## 下载与安装

**当前尚未发布正式的 `v*.*.*` GitHub Release 或签名安装包。** 现阶段可通过以下方式获取或构建：

### 1. 下载 CI 构建产物（临时验证）

打开 [Cross-platform CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml)，选择成功的 `main` 运行，在对应 job 的 Artifacts 中下载最近构建产物（保留 30 天）：

- Windows：Release ZIP 与 Inno Setup 安装包
- Android：Release APK（当前回退 debug 签名，不能用于正式分发）
- Linux：`tar.gz`；macOS：x86_64 ZIP；iOS：模拟器包

### 2. 从源码构建 Windows 安装包

需要 Git、Visual Studio 2022（Desktop development with C++）与 [Inno Setup 6](https://jrsoftware.org/isinfo.php)：

```powershell
.\scripts\bootstrap.ps1
.\work\toolchains\flutter\bin\flutter.bat build windows --release
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" .\installer\countdown_days.iss
```

生成的安装程序位于 `outputs/installer/倒数日-安装包.exe`，默认按当前用户权限安装并创建开始菜单入口。Windows 安装包会把构建产物里的完整运行目录、音频解码器与内置音频一并安装（仅包含自著 CC0 示例提示音 `sample_chime.wav`，旧内置曲库已彻底移除）。

### 3. 从源码构建其他平台

构建主机要求：

| 目标 | 本地构建主机 | 关键工具 |
|---|---|---|
| Android | Windows、Linux 或 macOS | Android Studio、Android SDK、JDK |
| Windows | Windows | Visual Studio 2022、Desktop development with C++ |
| Linux | Linux | Clang、CMake、Ninja、GTK 3 开发包 |
| macOS | macOS | Xcode、CocoaPods |
| iOS | macOS | Xcode、CocoaPods；真机/发布还需 Apple 签名配置 |

各平台初始化、运行与打包步骤见 [开发文档](#开发文档) 与 [PLATFORM_COMPATIBILITY.md](docs/PLATFORM_COMPATIBILITY.md)。

### 数据存放位置

| 平台 | 应用数据位置 |
|---|---|
| Windows | `%LOCALAPPDATA%\countdown_days\`（事件文件 `countdowns.v1.json` 为历史兼容名，当前内容为 `schemaVersion: 2`） |
| Linux | `$XDG_DATA_HOME/countdown_days/` 或 `~/.local/share/countdown_days/` |
| macOS / iOS | Application Support 下的应用数据目录 |
| Android | 应用私有文件目录 |

自定义封面存于 `covers/`，自定义声音存于 `sounds/`；**不要在应用运行时手工编辑主文件或媒体目录**。应用内“液态玻璃设置 → 数据迁移与备份”提供导出、完整备份、健康检查与清理入口。

## 数据备份与恢复

- **日常备份**：设置 →「数据迁移与备份」→ 导出 JSON 或完整备份（`.cdbak`）；推荐跨设备迁移使用 `.cdbak`，它会一并打包封面和声音。
- **导入**：先预览校验与重复统计，再选择合并或替换；确认前不改数据，确认后先写 `backups/pre-import-*.json` 快照，失败自动回滚。
- **异常恢复**：启动时读取失败会进入保护性只读状态并回退 `.bak`；完整备份导入使用事务日志，中途退出会在下次启动回滚未完成的导入；应用不会用空列表覆盖原文件。
- **健康检查**：设置 →「检查数据健康」只读展示问题与建议；可修复项需点击“查看修复计划”并确认后执行，单步失败自动回滚并保留 `.corrupt` 归档，完成后自动复验。Round26 起执行前先在 `backups/repair-snapshots/` 写入并校验独立安全快照，事务日志 v2 记录提交点；修复中途退出时，下次启动会自动从未提交快照回滚，或归档已提交事务，若发现外部新内容则拒绝覆盖并暂停编辑以保护现场。
- **指定恢复源**：健康检查报告可点击“选择恢复源”，从通过完整性校验的 `.tmp`、`.bak` 或 `backups/` 历史快照中选择来源；执行前重新校验路径边界与 SHA-256，指纹变化会拒绝旧计划，所选快照只读且原主文件保留为 `.corrupt` 归档。也可使用默认修复计划或 `.cdbak` 完整备份导入。升级与回退规则见 [UPGRADE_MIGRATION.md](docs/UPGRADE_MIGRATION.md) 与 [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)。

## 技术架构

- **技术栈**：Flutter `3.47.1` / Dart `3.13.1`；五平台原生目录（`android/`、`ios/`、`windows/`、`linux/`、`macos/`）随仓库提交，不依赖云端 SDK。
- **代码分层**：`lib/app/`（主题、液态玻璃、设备能力、诊断、首次启动引导）；`lib/features/countdowns/` 与 `lib/features/pet/` 按 application / data / domain / presentation 分层；`lib/platform/` 封装平台通道与文件适配。
- **跨端契约**：`shared_contracts/` 提供语言无关的 JSON Schema、兼容向量、存储/同步/`.cdbak` 规范，Flutter 测试与独立工程对拍；`harmony_app/`、`wear_app/` 为独立实验工程，不进入 Flutter 依赖图。
- **本地数据**：事件 JSON v2（SHA-256 完整性摘要 + `.bak` + `.tmp` 恢复）、`.cdbak` 事务式导入、受管媒体目录与移动平台保存通道。
- **质量体系**：666 项自动化测试、16 张 Golden 基线（设备形态、大字体、月历、编辑页、键盘弹出编辑页、大量事件列表、数据概览、宠物、主题与减少动画）、架构依赖审计、覆盖率门槛、50k 事件主机侧性能基线、跨平台 CI 与独立数据契约 CI。
- 完整源码映射、状态流、存储与导入时序见 [ARCHITECTURE.md](docs/ARCHITECTURE.md)；响应式与自适应布局见 [RESPONSIVE_UI_ARCHITECTURE.md](docs/RESPONSIVE_UI_ARCHITECTURE.md) 与 [ADAPTIVE_DISPLAY_ARCHITECTURE.md](docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md)；模块边界见 [ARCHITECTURE_GOVERNANCE.md](docs/ARCHITECTURE_GOVERNANCE.md)。

## 开发文档

### 环境初始化

**Windows**（需先安装 Git for Windows、Visual Studio C++ 工作负载与 Android Studio/SDK）：

```powershell
.\scripts\bootstrap.ps1
.\work\toolchains\flutter\bin\flutter.bat doctor --android-licenses
```

**macOS**（需 Git、Xcode、CocoaPods，按需 Android Studio）：

```bash
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

**Linux（Debian/Ubuntu）**：

```bash
sudo apt-get update
sudo apt-get install -y git clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

### 日常检查与运行

```bash
# 格式、静态分析、带覆盖率测试与覆盖率门槛
./scripts/check.sh

# 运行（Windows 用 .\work\toolchains\flutter\bin\flutter.bat run -d windows）
./work/toolchains/flutter/bin/flutter run
```

提交前请确保 `dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 与 `flutter test --no-pub` 全部通过；当前测试基线、覆盖率与跳过项以 [TEST_REPORT.md](docs/TEST_REPORT.md) 为唯一入口。

### 性能基准

```bash
python3 tool/benchmarks/run_memory_curve.py
python3 tool/benchmarks/run_backup_roundtrip.py
COUNTDOWN_BENCH_SCALES=1000,10000,25000,50000 COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart
dart tool/benchmarks/check_regression.dart --current build/benchmarks --baseline tool/benchmarks/baselines/round10_baseline.json
```

主机侧 1k/10k/25k/50k 基线归档在 [docs/benchmarks/round14](docs/benchmarks/round14/)；50k 备份导入约 15.3 s，属于发布前观察项。Widget 基准使用无 GPU 软件渲染器，不代表真机帧率或移动端内存。

### 测试与发布工作流

- `.github/workflows/ci.yml`：质量与覆盖率、依赖审计、五平台 L1 构建与汇总。
- `.github/workflows/data-contract.yml`：共享契约/兼容向量/设计 Token 校验与 HarmonyOS 静态检查（OpenHarmony 预检手动触发，官方设备 job 占位）。
- `.github/workflows/release.yml`：推送 `v*.*.*` 标签时校验版本、复用 CI、生成带 SHA-256 的发布物清单并发布 GitHub Release（尚未首次触发）。
- 发布密钥、签名证书与商店配置不得提交到 Git；发布前检查见 [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) 与 [RELEASE_FREEZE_CHECKLIST.md](docs/RELEASE_FREEZE_CHECKLIST.md)。

更详细的二次开发、存储格式、测试编写与排障见 [DEVELOPMENT.md](docs/DEVELOPMENT.md)、[CONTRIBUTING.md](CONTRIBUTING.md) 与 [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)。

## 项目状态与文档索引

- [更新日志](CHANGELOG.md) · [项目路线图](ROADMAP.md) · [测试报告与质量基线](docs/TEST_REPORT.md)
- [项目发展记录（历史阶段与验证证据）](docs/PROJECT_HISTORY.md) · [逐日历史测试记录](docs/TEST_HISTORY.md) · [Round18 一致性审计](docs/CONSISTENCY_AUDIT_2026-12-31.md) · [Round24 工程质量审计](docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md) · [Round25 48 项审计与验收表](docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md) · [Round26 P0-1 数据恢复整改报告](docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md) · [Round27 P0-2 整改报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md) · [Round28 缺陷清理报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md) · [Round29 稳定性债务清理报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md) · [Round30 全项目缺陷修复报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md)
- [产品成熟度审计](docs/PRODUCT_MATURITY_AUDIT.md) · [升级与数据迁移说明](docs/UPGRADE_MIGRATION.md) · [功能冻结检查单](docs/RELEASE_FREEZE_CHECKLIST.md)
- [发布检查清单](docs/RELEASE_CHECKLIST.md) · [Android 正式签名说明](docs/ANDROID_RELEASE_SIGNING.md) · [五平台验收表](docs/PLATFORM_ACCEPTANCE.md)
- [隐私政策](docs/PRIVACY.md) · [安全策略与漏洞报告](SECURITY.md) · [贡献指南](CONTRIBUTING.md) · [第三方开源组件与素材](docs/THIRD_PARTY_NOTICES.md)
- [内置音频与示例音频说明](assets/licenses/AUDIO-NOTICES.md) · [背景素材许可](assets/licenses/BACKGROUNDS-NOTICES.md) · [项目视觉与功能说明书（PDF）](docs/COUNTDOWN_DAYS_SHOWCASE.pdf)

## 许可证

项目代码采用 [MIT License](LICENSE)。第三方组件、音频与背景素材的许可证分别在 `third_party/`、`assets/licenses/` 与 [THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md) 中列明；请只导入你有权使用的图片与音频。
