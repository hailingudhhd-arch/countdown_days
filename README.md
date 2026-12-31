# 倒数日

[![Cross-platform CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml)

这是一个面向 **Windows、Linux、macOS、Android、iOS** 的 Flutter 单代码库起点。仓库锁定 Flutter `3.47.1`（Dart `3.13.1`），SDK 安装在工作区的 `work/toolchains/flutter`，不会写入系统级 Flutter 目录。

仓库当前包含四块边界清晰、互不阻塞的工程资产：现有 Flutter 五端应用（`lib/`、`android/`、`ios/`、`windows/`、`linux/`、`macos/`）、语言无关的跨端数据契约（`shared_contracts/`）、独立 Wear OS 手表工程（`wear_app/`，仅有源码，未编译未运行）与独立的 HarmonyOS Stage 原生可行性工程（`harmony_app/`）。HarmonyOS 工程不进入 Flutter 依赖图；第九轮已用公开 OpenHarmony 5.0.3 公共 SDK 编译出未签名 HAP，但**尚未经官方 HarmonyOS SDK 编译、签名安装或真机验证**，不能算作已完成鸿蒙适配；其证据边界见 [harmony_app/README.md](harmony_app/README.md) 与 [FEASIBILITY.md](harmony_app/docs/FEASIBILITY.md)。

## 界面预览

以下截图来自 Windows x64 真实运行（Round14 展示册素材，非 AI 生成界面图）：

| 首页 | 月历视图 | 数据概览 |
|---|---|---|
| ![首页](tool/showcase/assets/shot_003.jpg) | ![月历视图](tool/showcase/assets/shot_016.jpg) | ![数据概览](tool/showcase/assets/shot_017.jpg) |

当前 `main` 已在该基线之上继续迭代（包括 Round16 首次启动引导与删除撤销），截图用于展示主界面和核心入口，新引导页尚未重新截图。

工程名为 `countdown_days`，应用显示名为“倒数日”。正式应用标识统一为 `io.github.hailingudhhd.countdown_days`（Android `applicationId`、HarmonyOS `bundleName`、Linux `APPLICATION_ID`、Windows 单实例互斥量），iOS/macOS 因 Apple Bundle ID 约定使用 `io.github.hailingudhhd.countdownDays`，单元测试 Bundle ID 为 `io.github.hailingudhhd.countdownDays.RunnerTests`；上述平台标识已由 `test/tooling_config_test.dart` 静态约束，不保留模板占位标识符。版本以 `pubspec.yaml` 的 `version`（当前 `0.1.2+3`）为唯一来源：Android/iOS/macOS/Windows/Linux 由 Flutter 构建注入，Windows 安装脚本与 `installer/countdown_days.iss` 使用版本名 `0.1.2`，HarmonyOS `AppScope/app.json5` 的 `versionName/versionCode` 必须同步为 `0.1.2/3`；`tool/release_check.dart` 与单元测试共同校验，缺失或不一致会阻断构建/发布。

**当前状态（2026-12-30 Round16，2026-12-31 补记 CI：用户提出的“第十二轮”产品成熟度收尾）**：按用户指定清单完成发布前最后一轮产品完善，**完成后重新进入发布准备冻结**；只接受发布阻断修复与验收证据补充，不再新增功能。本轮新增：三页可跳过的首次启动引导（持久化完成状态、遵循减少动画、Android 通知权限延后到引导完成后请求）、删除单级撤销（提示条“撤销”可恢复事件字段及封面/音频字节，新删除/导入/恢复或提示条关闭后令牌失效，保存失败自动回滚恢复的媒体并保留重试）、统一 `AppErrorFeedback`/`AppErrorCode` 分类与首页变更失败“重试”入口、README 真实运行截图、升级迁移说明与逐项产品成熟度审计。没有重复实现既有 `.cdbak`、原子写入、缓存、折叠屏与诊断中心。当前 Linux 主机验证：**605 项测试（604 通过 + 1 Windows-only 跳过）**、覆盖率核心 91.28%/存储 85.01%/导入导出 85.92%/整体 86.58%、静态分析 0 问题、架构审计 0 违规；50k 回归门槛沿用 Round14 38/38 通过记录，本轮未改事件排序/存储热路径。首次启动引导/权限延后与删除撤销新增 11 项测试。提交 `bad3caa` 推送后 Cross-platform CI run `52789806046` **8/8 success**（quality 604 通过 + 1 跳过、依赖审计、Android APK、Windows ZIP/安装包、iOS 模拟器、Linux、macOS、summary；仅代表 L1 构建），Data Contract and HarmonyOS Native CI run `52789806055` **success**（`contracts` 通过，OpenHarmony 预检与官方设备 job 按设计 skipped）。逐项核对结果见 [产品成熟度与发布质量审计](docs/PRODUCT_MATURITY_AUDIT.md)，升级规则见 [升级与数据迁移说明](docs/UPGRADE_MIGRATION.md)，冻结条件与发布前缺口见 [功能冻结检查单](docs/RELEASE_FREEZE_CHECKLIST.md)。移动端导出真机点按、五平台真实运行、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机无障碍与内存验收仍 blocked，不得把主机测试当作发布签收。

**2026-12-31 Round17 发布收尾审计**：按用户提出的“第十二轮收尾审计”完成远端一致性复核，不新增功能。校正 CHANGELOG/README/STABILITY_BASELINE 中易被误读为当前状态的 301 项历史快照；复核正式应用标识（受版本控制源码、构建配置与 README 均不含 Flutter 模板占位标识）并把扫描范围扩到 iOS/macOS 工程文件；确认 Cross-platform CI #46（run `52442898962`）失败是 GitHub hosted runner 未分配 macOS/iOS job 所致，#47（run `52462402239`）8/8 成功；单独升级 `crypto 3.0.8` 并关闭因 `launch_at_startup 0.6.0` 要求 Dart SDK `^3.14.0` 而无法解析的 PR #5；审查并合并 `actions/cache v6.1.0` 与 `actions/setup-node v7.2.0` 更新（Dependabot 重分组为 PR #6，合并提交 `0487187`，Cross-platform CI run `52882171027` 8/8 success、Data Contract CI run `52882171063` success）；升级 `archive 4.8.3` 安全修复并将 `ArchiveLimitException` 映射为大小超限错误，关闭 PR #7 由主线提交替代；ROADMAP 更新为 75 文件/215 import/0 违规并补充备份快照轮转（每种 reason 保留 10 份）为已完成、通用自动迁移框架/恢复向导的任意备份选源/Liquid Glass 实验室为暂缓（修复计划预览与确认流程已于后续核对为现有实现）。提交 `4ff42fb` 的 Cross-platform CI run `52865381394` **8/8 success**（质量、依赖审计、Android、Windows、Linux、iOS 模拟器、macOS、summary；仅 L1 构建），Data Contract CI run `52865381411` success。完整证据见 [Round17 发布收尾审计](docs/ROUND17_RELEASE_CLOSEOUT.md)；当前仍保持发布准备冻结，真机/正式签名/Wear/官方 HarmonyOS 等阻塞项不变。

**2026-12-31 Round18 一致性审计**：按用户提出的代码—测试—文档—发布产物一致性清单完成复核，不新增功能。确认第二批审计提交 `ad7f963`（`.cdbak` 流式解压与提交边界）、`a7bc459`（设置/背景原子持久化）、`aead2e3`（排序与媒体检查缓存）均为当前 `main` 祖先，代码与测试已在后续轮次持续覆盖；CHANGELOG 历史段已明确标注并写入提交哈希。澄清测试口径：本地 **605 项（604 通过 + 1 项 Windows-only 跳过）** 与远端 Cross-platform CI **8 个 job** 不是同一计数，当前 ROADMAP 不再使用 270 项/7 job 的旧基线。音频分发实测：干净克隆仅跟踪 `assets/audio/library/sample_chime.wav`（CC0 示例提示音，1 首可播放），`暮春.ogg` 被 `.gitignore` 排除；内置目录登记 2 项并由 `AssetManifest` 动态过滤，缺失可选曲目时选择器隐藏且保留静音/本地导入，相关说明已同步到 ARCHITECTURE、PLATFORM_COMPATIBILITY、README 与音频许可说明。文档修正健康检查描述：除只读检查外，已有“查看修复计划 → 用户确认 → 失败回滚 → 自动复验”的修复向导，交互式从任意历史备份选恢复源仍为暂缓；ROADMAP 补充 Golden（7 张主机基线）与数据健康修复为已完成（主机）。完整清单见 [Round18 一致性审计](docs/CONSISTENCY_AUDIT_2026-12-31.md)。

## 当前产品起点

2026-10-17 控件交互已接入同一开源光学核心：按钮按压、开关和滑杆拖动的真实折射、色散、高光与弹簧已运行检查；修复透明手柄黑角，保留极致透明和鼠标透镜。桌面正式程序与安装包/APK 已同步。平台限制与开源调研见 [液态玻璃开源界面调研记录](docs/liquid-glass-open-source-audit.md)，早期本机验证记录未随开源仓库发布。

2026-10-03 边缘折射已进一步接入开源 Snell 模型：扩大有限曲面、统一逻辑像素参数，保留平坦中心与极致透明。边缘折射复核属于早期本机验证记录，未随开源仓库发布；开源组件适配见 [液态玻璃开源界面调研记录](docs/liquid-glass-open-source-audit.md)。

2026-10-03 已直接替换主光学核心：固定复用 MIT `sdegenaar/liquid_glass_widgets` 1.8.1（commit `c35d7e115a52e05389dd8d98c6b32d4582931c33`）完整 SDF/normal/refraction/dispersion/Fresnel/specular，通过共享背景 Canvas 适配到原 App。100% 极致透明、原鼠标透镜和业务数据保留；原依赖版本不升级。Windows 正式主入口与光学像素验证已运行，Android 已编译；其他平台及 Windows 辅助功能仍有未验证或未通过项。详见 [开源适配说明](third_party/liquid_glass_widgets/COUNTDOWN_ADAPTATION.md)；早期完整审计未随开源仓库发布。

首个可用版本已经形成完整闭环：可以创建、编辑、删除和置顶多个倒数日，支持全天或精确到时分秒的具体时间、每周/每月/每年重复、Emoji 与卡片颜色。新建事件默认使用精确时间（09:00:00），也可以切换为全天事件。非全天倒数会同时显示天、时、分、秒并每秒刷新；非重复事件到期后自动转为“已经过去”，重复事件自动计算下一次日期。

事件支持最多 240 字的备注，会显示在倒数卡片底部并参与搜索。首页顶部提供液态玻璃搜索框与「全部 / 进行中 / 今天 / 已过去 / 置顶」快捷筛选（带实时数量），可按名称、备注、日期或重复周期检索，多个关键词用空格分隔；没有匹配结果时可一键清除搜索与筛选。卡片「更多操作」新增「复制一份」，可复制名称（追加“副本”）、目标时间、重复规则、图标、颜色和备注，但不共享封面与声音文件，也不会自动置顶。桌面端支持 `Ctrl+F` 聚焦搜索、`Esc` 清空搜索、`Ctrl+N` 新建倒数日。同时修复了打开编辑页时被覆盖背景反复请求帧的问题，避免编辑长表单时产生无意义的空闲刷新。

2026-12-26 新增四项整理与规划功能：

- **起始日期与时间进度**：单次倒数日可在编辑页设置可选的起始日期（早于目标日期），卡片会显示“时间进度”百分比与进度条；重复事件、未设置起始日期或到期后不显示进度，避免跨周期倒流。旧数据无需迁移，可正常读取。
- **月历视图**：首页右上角可在「列表 / 月历」之间切换。月历以周一开头，支持上月、下月和“今天”，每天用彩色圆点标记事件（超过 3 个显示 `+N`）；点击某天查看当天安排，再次点击取消选择；选中日期后可直接“在这天新建”，目标日期自动填入该日。每周、每月、每年重复事件按实际发生日标记，月末与闰日自动对齐。
- **排序菜单**：工具栏新增排序按钮，可在「智能排序 / 最近到期 / 按名称 / 最近创建 / 按颜色」之间切换，同时作用于列表与月历下方的卡片。排序状态本轮为内存态，重新打开应用恢复智能排序。
- **数据概览**：首页右上角打开「倒数日概览」面板，展示总数、进行中、今天、已过去数量，置顶数量，下一个倒数日（含“就是今天”提示），以及未来 12 个月的倒数分布柱状图。概览为只读快照，不会修改数据。

同日新增 **里程碑规划、快速模板与复制摘要**：

- **里程碑规划**：新建或编辑单次倒数日时，可以在「里程碑（可选）」里添加阶段目标和日期，例如考试的“基础复习 / 模拟冲刺 / 考前检查”。倒数卡片会显示下一个未到期的里程碑、日期、已完成数量和剩余天数；数据概览也会优先展示最近的里程碑；搜索支持按里程碑名称匹配。重复倒数日不参与里程碑展示，避免跨周期后日期失真。里程碑随事件 JSON 持久化，旧数据无需迁移。
- **快速模板**：新建页顶部提供「生日 / 纪念日 / 考试 / 旅行 / 每周复盘」五个一键模板，自动填入名称、图标、颜色、重复周期、目标日期和备注；其中考试和旅行模板还会自动设置起始进度与三阶段里程碑。所有字段仍可手动修改，只有点击保存后才会写入。
- **复制摘要**：卡片「更多操作」新增「复制摘要」，一键把当前倒数状态复制为可读文本（如“寒假旅行：还有 20 天”），方便粘贴到聊天或备忘录。
- **界面同步**：首页卡片新增里程碑条、编辑页新增里程碑列表与添加对话框、数据概览新增「最近里程碑」卡片，均沿用现有的液态玻璃与果冻回弹规范。

同日还整合了一批来自高星 GitHub 仓库的交互设计模式（项目内无依赖实现，不新增第三方 pub 依赖）：

- **按钮磁吸跟随**：主新建按钮、保存按钮和快速模板芯片会朝鼠标指针方向轻微吸附，松手后以弹性曲线回位。
- **按压粒子爆发**：按下主按钮、保存或模板芯片时出现一次性扩散环与粒子，使用 `CustomPainter` 重绘而不重建页面。
- **卡片 3D 倾斜与跟随光斑**：桌面端悬停倒数卡片时产生极轻微的 3D 倾斜与径向高光，移出后自动复位。
- **列表错峰入场**：首页卡片按顺序淡入、上移并轻微缩放，动画有限且结束后不再占用帧调度。
- **卡片滑动操作**：左滑卡片露出「置顶 / 取消置顶」「删除」，右滑露出「复制」；带阻尼、吸附回弹、点击关闭，并提供读屏可用的无障碍自定义动作。
- **表单校验抖动**：编辑页标题为空点击保存时，标题行短促抖动提示，不会把输入框移出屏幕。

这些效果统一受系统“减少动画”和设置里「按钮回弹与动态交互」开关控制，关闭后全部退回静态。调研仓库、星标快照、许可证与取舍见 [GitHub 高星交互设计调研记录](docs/github-interaction-effects-audit.md)。

事件可以设置 JPG/JPEG 或 PNG 自定义封面，编辑页支持即时预览、更换和移除，单张图片上限为 10 MB。Windows、Linux、macOS、Android 和 iOS 均通过系统文件选择器选图；选择后应用会把图片复制到自己的私有数据目录，不依赖原始图片继续存在。macOS 沙盒的 Debug/Profile 与 Release 配置均已加入用户所选文件读写权限 `com.apple.security.files.user-selected.read-write`，用于导入选择与导出保存。

2026-12-26 音乐律动条已重建：由原来的居中镜像波形改为底部对齐的独立均衡器柱，每根柱独立跃动并叠加节拍脉冲，底部细轨道显示真实播放进度；首页全局播放条增加「正在播放」标识。律动只在声音实际播放时运行，暂停、离开应用或关闭音乐律动显示后自动停止定时刷新。

事件还可以导入 MP3、WAV、M4A、AAC 或 OGG 自定义声音（最大 50 MB），编辑页支持试听、更换和移除，倒数卡片可直接播放。内置音频目录登记 2 项：随仓库分发的自著 CC0 示例提示音 `assets/audio/library/sample_chime.wav`（显示为“示例提示音”）与可选的 `暮春.ogg`（显示为“暮春”）。启动时会读取资源清单并把真实可用路径交给选择器；未打包的可选曲目不会出现在列表中，缺失任何内置音频时仍保持静音默认路径并允许本地导入，不会阻止启动或构建。本地导入的声音会复制到私有 `countdown_days/sounds/` 目录。声音播放由随 App 分发的 `media_kit` 音频解码库适配 Windows、Linux、macOS、Android 和 iOS，不依赖 Windows 额外安装 OGG 解码扩展。请只导入你有权使用的音频，应用不会从网络下载歌曲。

说明：因版权与仓库体积原因，`.gitignore` 排除了 `assets/audio/library/*.ogg`；`暮春.ogg` 是可选增强项，GitHub 克隆默认只有示例提示音，可自行放入有授权的 `暮春.ogg` 后再打包。自动测试在缺少 `暮春.ogg` 时验证示例提示音可选、可选曲目被隐藏以及清单解析失败时降级为静音；存在该 OGG 时同时验证其资源加载与非空。媒体来源与许可见 [内置音频与示例音频说明](assets/licenses/AUDIO-NOTICES.md)。

试听时会先把内置或刚导入的音频写入系统临时目录，再以文件源交给 App 内置解码器；试听失败、停止或退出编辑页都会清理临时文件，避免大段内存音频流导致桌面或移动端播放器异常退出。

事件保存在各系统的标准应用数据目录中，使用带 `schemaVersion` 的 JSON 主文件和上一版本 `.bak` 备份；仓库的读取与写入共用同一串行队列，崩溃遗留的完整 `.tmp` 会在下次启动恢复。读取失败时应用进入保护性只读状态，不会用空列表覆盖原文件。Windows 和 Linux 桌面端限制为单实例，避免两个窗口用旧快照互相覆盖。首次启动会创建一个可删除的“新年”示例。

当前存储格式为 `schemaVersion: 2`：每次保存都会为事件数组的规范 JSON 编码写入 SHA-256 完整性摘要，读取时先校验再解析；摘要不匹配或 JSON 损坏的主文件会被拒绝并尝试回退 `.bak`。**该 SHA-256 仅用于发现事件 JSON 的意外损坏或普通改动，不是防篡改安全机制，也不能阻止有意修改者重新计算摘要；摘要不覆盖封面、音频、设置等其他文件，`schemaVersion` 与摘要分开校验。** `schemaVersion: 1` 旧数据仍可直接读取，下一次成功保存时原子升级为 v2 并保留旧版 `.bak`。主文件名 `countdowns.v1.json` 是历史兼容名称，不代表内部 schema 版本。格式、迁移和恢复机制见 [开发指南](docs/DEVELOPMENT.md)。

液态玻璃设置底部新增「数据迁移与备份」：可以把全部事件、置顶/重复/单次分类事件或指定目标日期范围内的事件导出为带版本与 SHA-256 摘要的 JSON；导入支持选择本地 JSON、查看校验与重复统计预览，再选择合并导入或完整替换。导入确认前不会改动数据，确认后先自动写入 `countdown_days/backups/pre-import-*.json` 快照；备份失败或保存失败会中止并回滚。旧版 `schemaVersion: 1` 文件可导入并提示无摘要。纯 JSON 导入会原样保留事件中的本机封面/音频路径但不包含媒体文件，预览会对这类事件给出跨设备可能失效的警告，并建议改用 `.cdbak`；需要连同媒体迁移时应使用完整备份。桌面端使用系统保存对话框；Android 通过 `ACTION_CREATE_DOCUMENT` 系统文档创建界面、iOS 通过 `UIDocumentPickerViewController(forExporting:asCopy:true)` 系统文件导出界面选择保存位置，成功后显示文件名与所选位置（`content://` 显示为“系统文件选择器所选位置”，iOS 显示为系统“文件”应用所选位置）。只有缺少该通道的旧原生壳才回退到应用私有 `countdown_days/exports/` 目录。移动端原生面板尚未在真机/模拟器点按验证，详细规则见 [开发指南](docs/DEVELOPMENT.md)。

同一设置区还提供 **完整备份（`.cdbak`）**：ZIP 容器内包含 `manifest.json`、`countdowns.json`、`checksums.json` 与 `assets/covers/`、`assets/audio/`，对事件数据、每个封面和每个音频分别记录 SHA-256，跨设备导入时可一并恢复媒体。解析时对每个 ZIP 条目执行路径检查、流式解压上限与 CRC32 校验，解密条目、符号链接、超限或声明大小不一致的条目会被拒绝。导入采用“暂存 → 校验 → 备份快照 → 事务日志 → 提交 JSON → 回读验证 → 清理旧资源”的两阶段流程；JSON 回读验证通过即为提交点，之后旧资源清理失败只报告警告而不会回滚已提交数据；提交前任一步骤失败会回滚并保留原有封面和音频。若应用在导入中途退出，下次启动会根据 `backups/full-import-journal.json` 自动回滚未完成的导入。`.cdbak` 的 SHA-256 用于发现损坏与不一致，同样不是数字签名，不防有意篡改。完整备份格式与测试见 [架构文档](docs/ARCHITECTURE.md) 与 [开发指南](docs/DEVELOPMENT.md)。

同一设置区提供 **“扫描无用资源”**：只读遍历应用私有 `covers/` 与 `sounds/` 中符合受管命名规则的文件，对比当前所有事件引用，先显示无引用文件列表、数量与可释放空间；**只有用户点击确认删除后**才会逐个调用受管存储删除，删除前会重新扫描，预览后又被事件引用的文件会自动跳过；取消不会修改任何文件，应用不会自动清理资源。临时文件、备份文件、未知扩展名和子目录会被忽略且不删除。

同一设置区新增 **“检查数据健康”**，应用在真实运行模式下也会于首页首帧后异步执行一次只读健康检查：核对主事件文件、`.bak`/`.tmp`、`backups/` 下的 JSON 快照、完整导入事务日志、暂存目录、事件引用的封面与音频是否存在且非空，以及受管目录中没有被引用的资源。检查结果按“错误 / 提示”以报告对话框展示数量、详情和处理建议；**检查本身不自动修复、移动或删除任何文件**。发现可修复问题时，报告对话框提供 **“查看修复计划”**：先预览将执行的文件恢复步骤（从有效 `.bak` 恢复主文件、提升有效 `.tmp`、用有效主文件重建损坏备份，执行前再次校验文件指纹），只有用户点击确认后才执行；每步失败自动回滚修复前文件，完成后自动重跑健康检查并展示复验结果。不可自动修复的问题会列出建议，恢复仍可使用完整备份或手动处理；超过 20 MB 的备份只提示未校验，目录不可用时会在报告中说明。

后台运行方面，Windows/Linux/macOS 窗口隐藏或最小化后会继续保留倒数刷新定时器；Android/iOS 退到后台时由系统决定是否暂挂，重新回到前台会用当前真实时间重新计算，不会出现倒数跳停。Android 端已接入系统 `AlarmManager` 到期闹钟、本地通知与自定义声音前台播放服务（需要通知权限；缺少精确闹钟权限时会提示），其他平台尚未接入系统级后台通知。

Windows 版提供标准安装程序：安装时会把完整运行目录、构建产物中的内置音频（默认是 `sample_chime.wav` 示例提示音；若本地构建时提供了可选的 `暮春.ogg` 也会一并包含）和音频解码器一起安装，并创建开始菜单入口；桌面快捷方式可按需勾选。应用右上角的“液态玻璃设置”内提供“开机自启动”开关，默认关闭。开启后会只为当前 Windows 用户登记启动项，关闭会立即移除该项，无需重装或管理员权限。

Windows DWM 负责系统窗口材质、圆角和标题栏；应用内部完整折射由 Flutter 的开源 Shader 核心负责。已实测的 Intel HD 4000 自动使用兼容 renderer，并保留完整光学与用户保存的开关；设置显示实际后端。已移除不产生模糊或折射的第二套 D3D11/Direct2D/DirectComposition 纯色色调设备，避免重复 GPU 驻留。Windows 高性能 GPU 后端默认关闭，用户仍可在设置中开启并重启生效；渲染适配说明见 [液态玻璃开源界面调研记录](docs/liquid-glass-open-source-audit.md)。

右上角的“电子宠物”入口可以呼出陪伴宠物“团子”。可以为它改名、喂食、玩耍或休息；心情和精力会随真实时间缓慢变化，每次互动可获得成长值并自动保存到本地。点击宠物本身也会触发一次玩耍互动。

全局交互按钮加入了果冻回弹：按下时轻微收缩，松开后以弹簧模拟回弹并带轻微过冲；系统开启“减少动画”时自动停用，也可在液态玻璃设置里单独关闭「按钮回弹与动态交互」开关。该开关现在同时控制磁吸、粒子、卡片倾斜、错峰入场、滑动吸附和校验抖动，关闭后所有相关动效保持静止。

界面已加入液态玻璃层，包含背景模糊、半透明本体、与法线和形状相关的真实边缘折射、轻微 RGB 色散、Fresnel 和动态镜面高光。首页采用渐变徽章顶栏、emoji 渐变徽章卡片、加深对比的大数字与渐变主按钮，并按实际可用宽度提供两套交互形态：**手机（`<600dp`）** 使用底部导航、单列列表、月历与事件列表上下堆叠、可拖动详情面板和独立编辑页；**平板/桌面（`>=600dp`）** 切换为侧边 `NavigationRail`、分栏日历、滑入式编辑侧边面板，`>=840dp` 的首页为“导航 + 事件列表 + 常驻详情”三栏，`>=1360dp` 列表可展开双列网格。手机只与平板分离 Presentation 层，控制器、数据仓库与业务规则完全共用。详见 [响应式 UI 架构](docs/RESPONSIVE_UI_ARCHITECTURE.md)。首页标题区保留概览入口，宠物以独立小组件展示；右上角的“液态玻璃设置”保留无刻度连续滑杆，数值实时作用于现有玻璃组件；透明度和透镜强度单独保存在 `glass-settings.v1.json`（临时文件回读后替换，保留 `.bak`，主文件损坏时回退备份并保留 `.corrupt`），下次启动自动恢复。设置内还提供 **4 套界面主题（极光 / 海湾 / 落日 / 薄荷）**、**卡片色调（多彩 / 清透）**、**卡片密度（舒展 / 紧凑）** 和 **按钮回弹与动态交互** 开关，全部立即生效并持久化。设置里还新增 **背景图库**：内置 14 张来自高星 GitHub 开源仓库（MIT / CC0）的壁纸，可随时一键切换，也可继续上传自己的照片；来源与许可证见 `assets/licenses/BACKGROUNDS-NOTICES.md`。关闭着色器时仍保留基础玻璃回退；回退不代表完整折射效果。GitHub 液态玻璃仓库调研、筛选与适配细节见 [液态玻璃开源界面调研记录](docs/liquid-glass-open-source-audit.md)。

当前 Android 已接入本地到期通知与闹钟；桌面/锁屏小组件、其他平台系统通知和云同步尚未接入。这些功能会建立在现有 Repository 和事件模型上逐步加入。

2026-12-29 第八轮复核（针对第七轮 `19d19e9`）：

- **性能回归修复**：首页外层不再随 `CountdownController` 每次通知整体重建，标题计数、列表/日历与常驻详情分别订阅；筛选、排序、筛选计数增加 identity 键缓存，详情空态复用筛选计数；列表滚动控制器支持 resize remount 恢复 offset，并对 `>= 2000` 条大列表离开列表后回顶，避免 50k 可变高度列表深偏移重建。新增「控制器刷新不重建导航/宠物/FAB」Widget 回归测试。
- **宽高联合断点**：`responsive_layout.dart` 增加可用高度、键盘 `viewInsets`、折叠面板上限；最低窗口/内容高约束为多栏首页 560/460、分栏日历 480/360、事件网格 620/480、编辑器侧栏 492/420。`844×390`、`667×375` 低高度横屏手机保留侧边导航但只显示单内容列、日历上下堆叠且编辑器改用独立页；键盘弹出时同样撤回多栏。新增键盘 Insets Widget 测试。
- **三折叠能力层**：新增 `lib/app/foldable_capability.dart`，由 `DisplayFeature` 几何推导面板区、姿态与窗口事件抽象，不写死设备分辨率；普通设备无折叠能力时自动退化，半折叠横向铰链退回单列。当前是 Flutter 能力抽象与布局限幅，**不等同于三折叠真机验收**。
- **跨平台数据契约**：新增 `shared_contracts/`，固化事件 JSON Schema、存储 v1/v2 校验、SHA-256 规范 JSON、时区/重复规则、`.cdbak` 清单与上限、折叠姿态枚举及 5 个合法 / 4 个非法参考向量；Flutter 用 `test/contracts/shared_data_contract_test.dart` 与契约/fixture 对拍。说明见 [shared_contracts/README.md](shared_contracts/README.md)。
- **HarmonyOS 原生可行性工程**：新增独立 Stage ArkTS/ArkUI 工程 `harmony_app/`（phone/tablet/2in1，API 12 / HarmonyOS），包含契约/规范 JSON/SHA-256、事件日期计算、JSON 导入导出、沙箱存储、AVPlayer、提醒服务与最小 ArkUI 首页源码。离线校验脚本通过，但**本机无 HarmonyOS SDK 与真机，未编译、未运行**；`.cdbak` 完整备份、折叠窗口、音频焦点与提醒真机行为尚未实现/验证。
- **验证**：`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 Flutter 测试 472 项（471 通过、1 项 Windows-only 跳过）、覆盖率门槛通过（核心 92.53%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.18%；`responsive_layout.dart` 93.30%、`foldable_capability.dart` 80.72%）。50k 隔离基准在当前共享慢主机上的 20 项门槛失败与同机 round6 对照结果见 [第八轮维护报告](docs/MAINTENANCE_REPORT_2026-12-29_ROUND8.md)；真机/模拟器视觉与帧时间验收仍未执行。
- 相关文档：[响应式 UI 架构](docs/RESPONSIVE_UI_ARCHITECTURE.md)、[设计 Token](docs/DESIGN_TOKENS.md)、[架构文档](docs/ARCHITECTURE.md)、[五平台验收表](docs/PLATFORM_ACCEPTANCE.md)。

2026-12-29 第九轮复核（针对第八轮 `acd2567`）：

- **P0 性能回归修复**：移除首页卡片“查看详情”按钮外层多余的 `LiquidGlassCapsule`（50k 初始帧玻璃表面 38 → 32 附近），冷启动 50k 首帧相对同机 round6 从 +24.4% 收窄到单次 +6.6% / 三次中位数 -1.1%，历史基线门槛 `1746.765 < 1883.179` 通过；搜索输入改用 `ValueNotifier` + `ValueListenableBuilder` 只重建工具栏与列表，并新增导航 rail/宠物组件/详情列/新建按钮不重建的 Widget 回归；计时刷新新增 `CountdownEvent.isCompletedAt` 避免每 tick 为 50k 事件构造完整状态对象。**自动门槛 38 项中仍有 2 项超上限**：计时刷新 348.443 ms（上限 345.908 ms，三次中位数 330.126 与同机 round6 329.979 持平）、热态首页 RSS 362.4 MB（上限 350.920 MB，三次重复 356.5–361.4 MB 持续高于 round6 同机 346.2 MB），不能写“全部性能门槛通过”。
- **HarmonyOS 原生编译预检**：用公开 OpenHarmony 5.0.3.135（API 15）公共 SDK + hvigor 5.16.2 在临时副本真实编译 ArkTS 并产出未签名 `entry-default-unsigned.hap`（`BUILD SUCCESSFUL`）；修复第八轮既有 `CountdownCalculator.ets` 重复规则 `indexOf` 类型错误。新增可复现脚本 `harmony_app/scripts/run_openharmony_preflight.sh`。**没有官方 HarmonyOS SDK（华为账号门控）、没有签名、没有安装/启动或真机验证**，该预检不是官方 HarmonyOS 验收。
- **HarmonyOS 折叠原生接入与 `.cdbak`**：新增 `FoldableLayout.ets`（姿态/面板数/折痕间距/rail/三栏策略，API 12/15 双轴枚举，不写死分辨率）、`FoldableCapabilityService.ets`（窗口尺寸、避让区、折叠状态与折痕区域监听并发布 `AppStorage` 快照，`keyboardInsetVp` 仍为 0）、`CdbackArchiveService.ets` + `ZipStoreCodec.ets`（`.cdbak` v2 导出/导入、ZIP 安全中央目录校验、`moduleRevisions`/资源哈希/引用校验与失败回滚，只打包被引用资源）。均只通过 ArkTS 编译，未设备运行。
- **ArkUI 设计 Token**：新增 `shared_contracts/contracts/design-tokens.json`、`harmony_app/entry/src/main/ets/theme/DesignTokens.ets`、`harmony_app/scripts/verify_design_tokens.mjs` 与 `test/contracts/design_tokens_contract_test.dart`，35 个数值 Token、4 套主题对拍通过；不代表视觉/真机验收。
- **验证**：`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 Flutter 测试 477 项（476 通过、1 项 Windows-only 跳过）、覆盖率门槛通过（核心 92.77%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.20%）；共享契约、Harmony 契约向量、设计 Token 对拍、工程静态检查全部 PASS；OpenHarmony 预检未签名 HAP 产出成功。独立 CI 工作流模板新增手动 `harmony-openharmony-preflight` 与 `if: false` 的 `harmony-official-device` 占位，但因缺 `workflow` scope 仍未进入 `.github/workflows/`。详见 [第九轮维护报告](docs/MAINTENANCE_REPORT_2026-12-29_ROUND9.md)。

2026-12-29 第十轮（多设备形态适配 + 性能收尾 + 跨端工程完善）：

- **统一设备能力架构**：新增 `lib/app/device_capability.dart`、`lib/app/display_topology.dart`、`lib/app/adaptive_display_engine.dart`，把屏幕/折叠/手表/窗口能力与布局决策分离，不写死品牌或机型；外屏强制单栏、三面板不足/桌面姿态/低高度回退单栏，折痕间距 `max(creaseGap, 12)`。架构说明见 [docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md](docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md)。
- **WideSlabLayout 阔直板**：按最短边、宽高比、可用窗口与多窗口状态识别阔直板，首页增加今日/最近事件/重要里程碑概览条与横屏双列网格，卡片最大宽 460、内容最大宽 760；普通直板不误判。
- **大折叠 / 三折叠自适应**：双面板列表+详情并排；三面板列表+详情+右侧时间线；折叠/展开保持编辑文本与状态；≥2000 条事件离开列表进日历返回顶部为主动取舍。
- **Wear OS 独立应用**：新增独立 `wear_app/`（独立 Compose for Wear OS 首页/详情/复杂功能、圆方屏布局策略、旋转表冠/触摸/实体键、双槽离线缓存、同步引擎、低打扰通知、30 分钟 Worker、JVM 单测与模拟器截图测试源码），不缩小手机 UI、不使用手机玻璃效果；**本机没有 Android SDK/模拟器/JDK17，未编译、未安装、未运行**。
- **手机-手表同步桥**：Android `WearPhoneSyncBridge.kt` + Dart `WearSyncBinding` 以 Data Layer 请求/响应增量 envelope，冲突与未来 revision 不覆盖本地；真实配对同步未验证。多块传输仅协议层，手机桥当前单块。
- **跨端同步契约**：`shared_contracts` 增加 `wearos`、设备能力策略、sync v2 schema 与 3 合法/4 非法 fixture；Dart `CrossDeviceSyncEngine`、Wear `WearSyncEngine` 对齐；`.cdbak` 与资源完整性继续沿用既有契约。
- **性能收尾**：新增 `CountdownTickIndex` 使计时刷新不再每 tick 遍历/构造 50k 状态；独立 tick 基准 50k 事件 P50 0.003ms / P95 0.004ms / max 0.292ms；连续 soak `scroll_tick` 通过（host RSS 非真机 PSS，calendar/search 诊断增长归因 host renderer）。50k 全量基准结果：历史 round6 绝对门槛 18 项超限，主因当前共享主机较历史记录变慢；同一主机 round6 `cdccf35` 对照下冷启动 +0.1%、热态首帧 -6.4%、滚动 P95 -30.3%、计时刷新 -5.6%、编辑页 -41.0%、搜索重建 2033 vs 2056，热态 RSS 286.8 vs 274.8 MB（+4.4%，仍低于门槛 350.92 MB）。
- **Token / Liquid Glass 降级 / 截图**：`design-tokens.json` 增加设备形态配置与 `liquidGlassFallback` 三档（低档关闭 shader/模糊/阴影/动效）；Flutter 7 张 golden 基准覆盖普通竖/横低高、阔直板竖/横、双折叠、三折叠与文字缩放 1.3；Wear 圆/方截图测试需模拟器生成。
- **独立 CI 模板**：新增 `tool/ci/device-wear-workflow.yml`（Flutter 设备/视觉/契约、Wear JVM 单测、手动 Wear API 33 模拟器截图，互不阻塞）；与 `data-contract-workflow.yml` 一样因 OAuth 缺 `workflow` scope 未进入 `.github/workflows/`，未实跑；原五平台 CI 成功条件未改。
- **验证**：`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 Flutter 测试 520 项（519 通过、1 项 Windows-only 跳过）、覆盖率门槛通过（核心 93.01%、全部 `lib/` 86.18%）；共享契约 8 合法/8 非法 fixture 校验、Harmony 契约向量、设计 Token 对拍与静态检查 PASS；Wear OS 未经 Gradle 编译。提交 `9a1869c` 推送后 GitHub Actions Cross-platform CI（run `52517238189`）8 项任务全部成功（耗时 9m25s，含 Android release APK 构建）。真机/模拟器与 Wear 编译均未执行。详见 [第十轮维护报告](docs/MAINTENANCE_REPORT_2026-12-29_ROUND10.md)。

2026-12-30 第十一轮（跨平台工程收敛：能力仲裁、事件级同步、50k 内存曲线、兼容性实验室）：

- **统一设备能力仲裁层**：`DeviceCapabilitySnapshot` 统一收集屏幕/窗口/铰链/姿态/输入/系统特性，仲裁优先级固定为物理显示 > 系统窗口 > 窗口尺寸 > 应用布局策略，记录冲突与 revision 历史；修复 Host 注入 tracker 不更新与 Scope 默认不订阅；旋转 Widget 测试通过。布局引擎只消费快照，不判断品牌/机型。
- **跨端同步 v2 冲突解决**：per-event `eventRevisions`、删除墓碑、离线队列幂等 ack、指数重试；删除 vs 编辑冲突不丢本地数据，旧 `deletedEventIds` 与 schemaVersion=1 兼容；Dart 8 项冲突测试与共享契约/JS 摘要对拍通过，Wear Kotlin 模型/协议/引擎/测试源码已对齐但本机未编译。
- **50k 内存治理**：事件生命周期统计、60 条分页与“再加载”入口；1k/10k/50k 独立进程、16 cycles 内存曲线归档 `docs/benchmarks/round11/`；三档无事件对象累积（live=peak=created=n），主机 RSS 仍呈 0.24–0.54 MB/cycle 慢漂移（非真机 PSS，不作零增长结论）。
- **设计 Token v2 / Debug 诊断中心**：新增 spacingScale、typographyScale、elevation、motionCurves、accessibility 与 `UnifiedDesignTokens`/`AccessibilityPolicy`；HarmonyOS 89 个数值 Token 对拍通过。新增 `performance_diagnostics.dart`（帧/RSS 环形缓冲、重建/操作/缓存统计、JSON 导出），Release 双重门禁完全关闭。
- **兼容性实验室**：8 个 canonical/SHA-256 向量 + 4 个日期语义向量，Python/JS-ArkTS/Dart 均通过；Kotlin 测试源码未执行；新增独立模板 `tool/ci/compat-lab-workflow.yml`。
- **运行时验证与 Wear/HarmonyOS**：新增 `tool/verification/runtime_evidence.py` 校验器、五平台运行时工作流模板与 Wear round/square 模拟器模板；本机五平台运行时证据全部 `blocked`（缺 clang++/GTK3、Android SDK、Xcode、Windows 主机）。Wear 新增最近事件快速切换条与离线重启截图步骤，仍未编译/运行；HarmonyOS 仅 OpenHarmony 公共 SDK 预检 HAP 重新编译成功，官方 SDK/签名/安装未完成。详见 [第十一轮维护报告](docs/MAINTENANCE_REPORT_2026-12-30_ROUND11.md)。

2026-12-30 第十二轮（设备能力唯一快照、诊断中心页面、无音频默认路径、HarmonyOS 键盘约束）：

- **设备能力唯一快照**：`DeviceCapabilitySnapshot` 增加键盘 inset/可见性、availableSize 与 `keyboardInset` 变更类型；`AdaptiveDisplayEngine.resolveFromSnapshot` 在软键盘可见时强制单栏；`DeviceCapabilityHost` 改用实际宿主 `LayoutBuilder` 尺寸，修复分屏/测试下过期 MediaQuery 误判平板布局。
- **工程诊断中心**：Debug/Profile 且 `--dart-define=COUNTDOWN_DIAGNOSTICS=true` 时可从设置打开诊断页，展示能力快照/布局决策、帧耗时、内存分项（主机 `host-rss-only`）、Widget 重建、图片/音频缓存、操作与同步耗时，并支持刷新/复制 JSON；Release 完全 no-op。
- **首次安装无音频路径**：新增自著 CC0 `assets/audio/library/sample_chime.wav`，`暮春.ogg` 为可选；启动媒体检查不阻塞，`AssetManifest` 过滤缺失项，选择器只显示真实打包项，空时显示静音/本地导入提示。
- **HarmonyOS 键盘适配**：`FoldableCapabilityService` 接入 `keyboardHeightChange` / `TYPE_KEYBOARD` 计算 `keyboardInsetVp`（不再固定 0），`FoldableLayoutPlanner` 键盘可见时降为单栏；仅 OpenHarmony 5.0.3.135 公共 SDK 未签名 HAP 预检，官方 HarmonyOS 验收仍 blocked。详见 [第十二轮维护报告](docs/MAINTENANCE_REPORT_2026-12-30_ROUND12.md)。

2026-12-30 第十三轮（工程可靠性清单审计、同步故障修复、备份不变量与 1k/10k/25k/50k 四档基线）：

- **架构依赖治理**：新增 `tool/audit/architecture_rules.dart`、`architecture_audit.dart` 与进入全量测试的 `architecture_rules_test.dart`；当前 72 文件/212 内部 import、0 分层违规、2 个已知循环白名单、0 新增循环、布局决策入口仅首页+引擎 3 处；`startup_media_check.dart` 归位 feature presentation；新增 [依赖治理](docs/ARCHITECTURE_GOVERNANCE.md) 与自动生成 [依赖审计](docs/ARCHITECTURE_DEPENDENCIES.md)。
- **同步 v2 真实缺陷修复**：重复同步请求在首次应用后以旧 baseRevision 重放会被误判为冲突，现检测精确重放并返回 `upToDate`（0 应用/无冲突）；legacy schema v1 客户端不再能覆盖本地 v2 删除墓碑；新增 6 项故障注入测试（重复事件/ops、设备时钟偏差、legacy v1 墓碑、重启离线队列、分块中途退出恢复）。
- **备份与契约**：新增完整备份“导出→清理→导入→再导出→再次导入”不变量测试；兼容向量扩至 11 个（新增 store v1、同步 legacy v1、Wear 离线队列）+4 日期语义，Python 15 checks / JS-ArkTS 16 checks / Dart 12 项通过，Kotlin 未执行并标 `not-run`。
- **四档性能基线**：新增 25,000 档内存曲线与 `.cdbak` 导出/导入基准；四档事件/Widget 隔离矩阵归档 `docs/benchmarks/round13/`，50k 回归门槛对比 Round10 基线 **38/38 通过**；50k 完整备份导入约 12.1 s（无媒体，导出 1.6 s）明确列为下一轮优化项，主机 RSS/软件渲染器数据不冒充真机 PSS 或 GPU 帧时间。
- **文档统一**：新增 [测试报告](docs/TEST_REPORT.md) 作为当前测试数字唯一入口（575 项：574 通过 + 1 Windows-only 跳过；核心 91.24%、整体 86.37%），清理 CONTRIBUTING/ARCHITECTURE/DEVELOPMENT/RELEASE_CHECKLIST 过期数字，并更新 ROADMAP 与发布门禁。五平台真实运行、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机内存分项与无障碍验收仍 blocked。详见 [第十三轮维护报告](docs/MAINTENANCE_REPORT_2026-12-30_ROUND13.md)。

2026-12-30 第十四轮（发布前定点整改、升级兼容与功能冻结）：

- **P0 补强**：新增 ZIP 截断/随机字节/重复条目/5000 条目上限/单文件声明超限故障注入；新增事务日志写入失败不改旧数据、提交后回读不一致回滚事件/资源/v2 模块；事件排序缓存加入时区/UTC 签名失效（修复运行中切时区后复用旧顺序）；旧设置 schemaVersion 1 保存升级为 2（原实现仍写 1），并新增背景主文件缺失/为空时从 `.bak` 恢复、失效偏好启动清理。
- **P1 与升级兼容**：Android `ACTION_CREATE_DOCUMENT` 与 iOS `UIDocumentPickerViewController` 接入系统保存面板，Dart 通道/取消/失败/旧壳回退与 `content://` 友好文案测试通过（原生仅 CI 构建，未真机点按）；新增旧版本安装→新版本加载/保存→v2 完整备份→干净恢复升级兼容测试，事件、设置、背景、封面、音频与旧 v1 `.cdbak` 完整保留。
- **门禁与冻结**：全量 **591 项（590 通过 + 1 Windows-only 跳过）**，覆盖率核心 91.37%、存储 85.33%、导入导出 85.75%、整体 86.55%；50k 回归门槛对比 Round10 基线 38/38 通过，四档基准归档 `docs/benchmarks/round14/`（首次宿主机 RSS 漂移与重跑记录在报告中披露，50k 备份导入约 15.3 s 列为发布前观察项）；新增 [功能冻结检查单](docs/RELEASE_FREEZE_CHECKLIST.md)，开发冻结生效。提交 `fbcd9d0` 的 GitHub Actions run `52727119801` 8/8 成功（质量/覆盖率、Android APK、iOS 模拟器、Windows、Linux、macOS、依赖审计与汇总，仅代表 L1 构建）；真机/Wear/官方 HarmonyOS/内存分项仍 blocked。详见 [第十四轮维护报告](docs/MAINTENANCE_REPORT_2026-12-30_ROUND14.md)。
2026-12-30 第十五轮（发布前工程一致性审计：身份/版本、ZIP 中央目录、发布物清单）：

- **身份与版本统一**：`harmony_app/AppScope/app.json5` 改为 `io.github.hailingudhhd.countdown_days` + `0.1.2/3`，`release_check.dart`、Harmony 静态检查与 `tooling_config_test.dart` 共同校验 Android/Linux/Windows/Apple/macOS/Harmony 标识和版本来源，消除独立实验工程的命名/版本漂移。
- **`.cdbak` 预检**：`full_backup.dart` 在 `ZipDirectory.read()` 前校验 EOCD 中央目录大小（4 MiB 上限）、偏移、条目数与分卷/ZIP64 特例，防止异常声明在解析阶段消耗资源；新增覆盖 7 种异常输入的故障注入测试。
- **发布物可追溯与独立契约工作流**：`tool/release_manifest.dart` 与 2 项单测可生成 `release-manifest.json`，已接入 `.github/workflows/release.yml` 的 `publish`（生成清单并把其 SHA-256 追加进 `SHA256SUMS.txt`）。同步启用 `.github/workflows/data-contract.yml`：push/PR 运行共享契约、兼容向量、设计 Token 与 HarmonyOS 静态检查；手动触发 OpenHarmony 预检；官方设备 job 保留 `if: false`，未冒充真机验收。
- **文档纠错**：同步 README、DEVELOPMENT、ARCHITECTURE、PRIVACY 的移动端系统保存面板与内置音频现状；旧审计文档顶部加“历史快照”提示；`AUDIO-NOTICES.md` 补 `sample_chime.wav` SHA-256。
- **验证**：全量 **594 项（593 通过 + 1 Windows-only 跳过）**，覆盖率核心 91.37%、存储 85.50%、导入导出 85.75%、整体 86.58%；格式 178 文件 0 改动、静态分析 0 问题；Round15 收尾提交 `09e3b48` 推送后 GitHub Actions Cross-platform CI run `52770349901` 8/8 success（质量/覆盖率、依赖审计、五平台 L1 构建与 summary；仅代表构建）；Data Contract and HarmonyOS Native CI run `52770349788` success（`contracts` 通过，OpenHarmony 预检与官方设备 job 按设计 skipped）。移动端导出真机、五平台真实运行、Wear/HarmonyOS 官方环境与正式签名仍 blocked。移动端导出、数据迁移回归、跨平台能力快照、50k 基准与诊断中心沿用 Round10–14 既有实现，本轮未重复扩张。

## 构建主机矩阵

| 目标 | 本地构建主机 | 关键工具 |
|---|---|---|
| Android | Windows、Linux 或 macOS | Android Studio、Android SDK、JDK |
| Windows | Windows | Visual Studio 2022、Desktop development with C++ |
| Linux | Linux | Clang、CMake、Ninja、GTK 3 开发包 |
| macOS | macOS | Xcode、CocoaPods |
| iOS | macOS | Xcode、CocoaPods；真机/发布还需 Apple 签名配置 |

Windows 不能直接产出 iOS/macOS 应用；WSL 也不能代替 Windows 原生 C++ 工具链。仓库中的 GitHub Actions 使用固定工具链版本（Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4` 与固定运行器），执行质量检查（覆盖率摘要写入 Job Summary 并上传 `coverage-report` artifact）、OSV-Scanner 依赖审计和五平台 Release 编译（iOS 为模拟器 Debug 验证），并归档 Android APK、Windows ZIP 与安装包、Linux `tar.gz`、macOS ZIP 与 iOS 模拟器包（各产物保留 30 天，iOS 模拟器包 14 天）；最后的 `summary` job 汇总质量、审计与五平台构建结果并上传 `ci-summary` artifact。独立工作流 `.github/workflows/data-contract.yml` 用于校验共享契约参考向量、设计 Token 对拍、HarmonyOS 静态可行性，并含手动触发的 OpenHarmony 原生编译预检与占位的官方 SDK 设备 job。推送 `vMAJOR.MINOR.PATCH` 标签会触发校验、自动生成发布说明与 `release-manifest.json`，并发布 GitHub Release。

## 平台支持状态

下表仅记录有可追溯证据的状态；CI 编译通过不等同于模拟器或真实设备运行验证。最近一次完整 CI 见 [Cross-platform CI 工作流](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml)。

| 平台 | Debug 编译通过 | Release 构建通过 | 模拟器运行验证 | 真实设备验证 | 证据与说明 |
|---|---|---|---|---|---|
| Windows | 未单独复核 | 是（CI + 本地） | 不适用（桌面平台） | 是（本机运行） | CI 构建 Release ZIP/安装包；本机 Windows 运行 `countdown_days.exe` 并截图（0.1.2 周期） |
| Android | 未单独复核 | 是（CI Release APK，Debug 签名） | 未验证 | 未验证 | 当前 CI 执行 `flutter build apk --release`；无 `android/key.properties` 时回退 debug 签名，正式签名配置入口已准备（见 [Android 正式签名配置说明](docs/ANDROID_RELEASE_SIGNING.md)）；未在模拟器或真机运行 |
| iOS | 是（CI 模拟器 Debug 编译） | 未验证 | 未验证（仅构建，未启动模拟器） | 未验证 | CI 执行 `flutter build ios --simulator --debug --no-codesign` |
| Linux | 未单独复核 | 是（CI `tar.gz`） | 不适用（桌面平台） | 未验证 | 未在 Linux 主机运行 |
| macOS | 未单独复核 | 是（CI ZIP，未签名/未公证） | 不适用（桌面平台） | 未验证 | 未在 Mac 真机运行 |
| HarmonyOS（独立原生实验工程） | 未验证 | 未验证 | 未验证 | 未验证 | OpenHarmony 5.0.3 公共 SDK 预检编译出未签名 HAP（`tool/ci` 原生预检模板未在 Actions 实跑）；无官方 HarmonyOS SDK、无签名/安装/启动/真机；不阻塞 Flutter 五平台发布，详见 `harmony_app/docs/FEASIBILITY.md` |
| Wear OS（独立手表工程） | 源码完成 | 未编译 | 未验证 | 未验证 | 独立 `wear_app/`（Compose for Wear OS、缓存、同步、通知、Worker、单测源码）；本机无 Android SDK/模拟器/JDK17，未 Gradle 编译、未安装/启动、未真实配对同步、未运行截图测试；不阻塞 Flutter 五平台发布 |

> 仓库早期 0.1.2 的 CI 曾配置五平台 Debug 构建，但相关提交没有保留可追溯的 Actions 运行记录，因此这里不把“配置存在”写成“Debug 编译通过”。

逐项验收步骤、证据要求与发布门禁见 [五平台验收表](docs/PLATFORM_ACCEPTANCE.md)；其中 L2 模拟器/桌面运行、L3 真机运行与 L4 正式签名/发布目前均为“未验证”。

## 当前这台 Windows 主机与测试记录

当前验证环境使用 `.fvmrc` 固定的 Flutter 3.47.1 / Dart 3.13.1、Visual Studio 2022 与便携 JBR SDK 25.0.2；`flutter doctor` 仍有 SDK branch/PATH 提示，默认 `JAVA_HOME` 为 JRE，运行 Android 命令需指定 JBR。下列测试数量均对应实际运行或历史提交记录，测试日期为提交日期（Asia/Shanghai）。

> 下表是逐日追加的**历史阶段快照**：早期条目中的测试数量、CI 和“未推送”状态只代表当时节点，不代表当前仓库状态。当前基线为 **605 项测试（604 通过 + 1 Windows-only 跳过）**，最新 CI 与依赖审计见本页“当前状态”、[测试报告](docs/TEST_REPORT.md) 与 [Round17 发布收尾审计](docs/ROUND17_RELEASE_CLOSEOUT.md)。

| 日期 | 提交 | 测试数 | 覆盖变化 | 验证范围与备注 |
|---|---|---:|---|---|
| 2026-12-26 | `b870ea4` | 155 | 里程碑/模板功能后 | 含 141 个相关上游控件测试；Windows Release/安装包与 Android 通用/ARM64 Release 已构建，普通 Windows 主入口已截图验证；无 Android 实机或 Apple/Linux 原生运行验证 |
| 2026-12-26 | `7de10e2` | 163 | 新增 8 项交互测试 | 交互效果接入；`flutter analyze --no-pub` 通过；该轮未重建 Windows 安装包与 Android APK |
| 2026-12-26 | `f7f559b` | 184 | 新增 7 项存储完整性/迁移与 14 项日期边界测试 | 数据完整性升级；全仓格式与静态分析通过 |
| 2026-12-26 | `f11d572` | 209 | 新增 25 项导入导出、快照备份、回滚与预览测试 | JSON 导入导出接入；全仓格式检查与静态分析通过 |
| 2026-12-26 | `3c9deff` | 225 | 新增 16 项存储原子性、导入校验、回滚、预览与导出写入测试 | 第二阶段工程加固；`dart format` 83 个文件 0 改动；CI 升级到 `actions/checkout@v7` 并补充 pub/Gradle 缓存 |
| 2026-12-26 | `f1c3784` | 227 | 新增 2 项工具链/版本一致性测试 | 固定工具链、覆盖率门槛、五平台 Release 产物归档、OSV-Scanner 依赖审计与语义化标签 Release 流程；本地覆盖率 92.67% / 85.16% / 86.49% / 84.91%；`dart tool/release_check.dart` 与 `scripts/package_windows.ps1 -SkipInstaller` 通过 |
| 2026-12-26 | CI run `51954285092`（head `9fb6f79`） | 227 | — | 七个 job（质量检查、依赖审计与五平台构建）全部通过并归档产物；`release.yml` 已通过 actionlint 静态校验，首次正式标签发布尚未执行 |
| 2026-12-26 | 第三轮审查（基线 `ece36f9`） | 228 | 新增 1 项应用标识/名称/版本一致性测试 | 移除占位应用标识，补齐四类平台支持状态与测试记录；`dart format`、`flutter analyze`、`flutter test` 结果见本轮提交说明 |
| 2026-12-27 | `bd6872b` | 239 | 新增 11 项音频错误、缺失资源与并发读写测试 | 数据持久化与资源管理阶段一；`dart format`、`flutter analyze`、`flutter test` 通过；本地 Android 构建因仅有 JRE 未验证，CI 尚未运行 |
| 2026-12-27 | `94a1e28` | 260 | 新增 21 项完整备份、事务导入与界面测试 | `.cdbak` 完整备份与两阶段事务导入；`dart format` 0 改动、`flutter analyze --fatal-infos --fatal-warnings` 无问题、全量 `flutter test` 260 项通过；阶段提交时 CI 尚未运行，孤儿资源扫描未实现 |
| 2026-12-27 | 本轮提交（阶段三） | 270 | 新增 9 项孤儿资源扫描、回查跳过、失败继续与确认清理界面测试，另新增 1 项 CI 固定 SHA/缓存配置回归测试 | 无用资源只读扫描、预览、用户确认删除；`dart format` 0 改动、`flutter analyze --fatal-infos --fatal-warnings` 无问题、全量 `flutter test` 270 项通过；本地全量覆盖率核心 91.29%、存储 85.54%、导入导出 84.22%、整体 84.87%；阶段提交时 CI 尚未运行，平台真机仍待验证 |
| 2026-12-28 | `81e16e6`、`7699470`、`18e82aa` | 288 通过 + 1 跳过 | 新增 19 项宠物持久化/错误提示/奖励解耦、导入时区、媒体存储 ID 与暂存清理测试 | 全项目审计整改第一批；远端 CI run `52189103297`（8 个 job）全部通过 |
| 2026-12-28 | `ad7f963`、`a7bc459`、`aead2e3` | 301 通过 + 1 跳过 | 新增 13 项 `.cdbak` 流式解压/CRC、玻璃设置与背景原子写、纯 JSON 媒体路径警告、排序与封面检查缓存、日期边界测试 | 全项目审计整改第二批；`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 `flutter test` 301 通过 + 1 项仅 Windows 跳过；本地 2000 事件智能排序冷缓存 14 ms / 热缓存 5 µs；该阶段结束时提交尚未推送（后续已推送，当前 CI 见当前状态）；历史快照 |
| 2026-12-28 | `33041ab`、`0b829e0` | 302（301 通过 + 1 跳过） | 建立首次稳定性基线 | Android 预览音频焦点修复（Kotlin 原生，无 Dart 新增测试）与基线报告；远端 CI run `52206685719` 8 个 job 全部通过；Android 真机音频焦点仍未验证 |
| 2026-12-28 | 本轮维护提交 | 323（322 通过 + 1 跳过） | 新增 21 项：数据健康检查单元测试 12、健康检查界面测试 4、仓库并发/恢复测试 4、控制器并发新增测试 1；基准脚本不计入常规全量测试 | 只读数据健康检查、并发/恢复回归、五平台验收表与 2000/5000/10000 条事件基准；`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 `flutter test` 322 通过 + 1 跳过；本地覆盖率核心 92.07%、存储 84.44%、导入导出 84.86%、整体 85.63%；模拟器/真机/正式签名未验证 |
| 2026-12-28 | 本轮音频精简提交 | 323（322 通过 + 1 跳过） | 无新增测试；内置音频目录从 67 首精简为仅“暮春”1 首，更新选择器断言与文档 | `dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 `flutter test` 322 通过 + 1 跳过；覆盖率门槛通过，整体 85.62%；当前仓库工作区无 OGG 实体文件 |
| 2026-12-28 | 本轮底层稳定性维护提交 | 335（334 通过 + 1 跳过） | 新增 12 项：临时写失败清理 3、背景旧备份清理 1、宠物未初始化写入保护 1、精确到期排序缓存 1、音频会话销毁竞态 1、首页/编辑页/设置/背景 UI 稳定性 6 | 数据安全、核心逻辑、资源释放与 UI 竞态修复；`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 `flutter test --coverage` 334 通过 + 1 跳过；覆盖率门槛全部通过（核心 92.10%、存储 84.95%、导入导出 85.00%、整体 85.87%）；2000/5000/10000 条事件主机侧基准已复跑；Windows/Android 原生构建与真机验收未验证 |
| 2026-12-28 | 本轮异常注入与异步生命周期提交 | 362（361 通过 + 1 跳过） | 新增 27 项：原子清理 3、仓库/受管存储/背景备份恢复 6、宠物控制器并发 3、音频生命周期 6、事件排序边界 3、UI 并发与背景失败恢复 6（表内按测试文件归类，少数为替换旧失败注入用例） | 临时路径不跟随符号链接、清理/恢复失败保留原始异常、背景替换保留旧备份、背景失败不改界面、音频最新曲目待播、慢保存不阻塞下一次编辑；`dart format` 0 改动、`flutter analyze --fatal-infos --fatal-warnings` 无问题、全量测试 361 通过 + 1 跳过；覆盖率门槛通过（核心 92.10%、存储 84.95%、导入导出 85.02%、整体 85.97%）；Windows/Android 原生构建与真机验收未验证 |
| 2026-12-28 | 本轮深层稳定性与规模基准提交 | 375（374 通过 + 1 跳过） | 新增 13 项：事件仓库损坏归档/恢复 4、宠物仓库损坏归档与临时提升 1、健康检查状态与符号链接诊断 2、音频工厂失败恢复/暂停切换/销毁 3、控制器销毁在途保存 1、长期资源 Widget 3 | 损坏主文件/备份归档为 `.corrupt`/`.bak.corrupt`，复制恢复后摘要重验以文件签名缓存保持保存性能，音频工厂失败不再卡死会话；健康检查新增正常/警告/错误状态与临时路径非普通文件诊断；新增 100/1000/2000/5000/10000 条主机数据层与 Widget 基准（不代表真机帧率/流畅度）；`dart format` 0 改动、`flutter analyze --fatal-infos --fatal-warnings` 无问题、全量测试 374 通过 + 1 跳过；覆盖率门槛通过（核心 92.10%、存储 84.69%、导入导出 84.80%、整体 85.88%）；Windows/Android 真机验收与 iOS/macOS 安装未验证 |
| 2026-12-28 | 本轮批量业务、恢复边界与长期稳定性提交 | 397（396 通过 + 1 跳过） | 新增 22 项：宠物控制器批量奖励事务 6、首页批量奖励 Widget 2、原子清理编号归档 3、事件仓库恢复与同大小篡改 7、健康检查归档/诊断 2、音频 50 次切换与失败恢复 2；长期首页进入退出测试扩为 50 次 | 宠物完成奖励改为单次批量保存与合并提示，移除 500 条完成记录截断并保证失败不部分提交、可重试；损坏归档使用 `.corrupt.N` 不覆盖旧证据，仓库缓存增加当前字节 SHA-256 复核以识别恢复 mtime 的同大小篡改；隔离进程基准拆冷/热并补交互指标，新增 20000/50000 压力档；健康检查识别 `.corrupt` 归档并提供脱敏诊断复制；`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 `flutter test` 396 通过 + 1 跳过；覆盖率门槛通过（核心 92.41%、存储 85.57%、导入导出 85.37%、整体 86.03%）；Windows/Android/Linux 真机与 iOS/macOS 签名安装未验证 |
| 2026-12-29 | 本轮第八轮提交（待推送后见 Actions） | 472（471 通过 + 1 跳过） | 新增 22 项：宽高/键盘/折叠布局 5、尺寸矩阵与重建隔离 5+、折叠能力 6、共享数据契约 6 | 首页重建隔离与缓存、宽高联合断点、低高度横屏、三折叠能力层、shared_contracts、HarmonyOS 独立原生可行性工程；`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、覆盖率门槛通过（核心 92.53%、存储 85.15%、导入导出 85.42%、全部 86.18%）；50k 隔离基准完成但历史基线门槛 20 项失败（同机 round6 对照见第八轮报告）；HarmonyOS 未编译；真机/模拟器验收未执行 |
| 2026-12-29 | 本轮第九轮提交（待推送后见 Actions） | 477（476 通过 + 1 跳过） | 新增 5 项：`isCompletedAt` 重复规则一致性 1、搜索不重建壳层 Widget 1、设计 Token 契约 3 | 移除详情按钮多余玻璃胶囊、搜索 `ValueNotifier` 局部重建、计时刷新免 50k 状态构造；50k 门槛 36/38 通过，冷启动门槛 1746.765 < 1883.179、搜索重建 2033，剩余计时刷新 +0.73% 与热态 RSS +3.3% 超阈（同机三次对照见第九轮报告）；OpenHarmony 5.0.3 公共 SDK 编译出未签名 HAP，ArkTS 折叠窗口/`.cdbak` v2/设计 Token 落地；无官方 HarmonyOS SDK、签名、设备运行，真机验收未执行 |
| 2026-12-29 | 本轮第十轮（提交 9a1869c，CI run 52517238189 8/8 成功） | 520（519 通过 + 1 跳过） | 新增/扩展：设备能力与自适应引擎 13+4、WideSlab/响应式矩阵、tick 索引 4、同步契约 10、手机端 Wear 绑定 1、设备 Token/降级 4、Flutter golden 7 等 | 统一设备能力/DisplayTopology/AdaptiveDisplayEngine、WideSlabLayout、双/三折叠与时间线、Wear OS 独立工程源码+手机同步桥、sync v2 契约与引擎、tick 索引/微基准/soak、Liquid Glass 三档降级、7 张 golden、独立设备/Wear CI 模板；`dart format` 0 改动、`flutter analyze` 无问题、520 项测试通过（1 跳过）、覆盖率门槛通过（核心 93.01%、全部 86.18%）；50k 历史绝对门槛 18 项超限但同机 round6 对照无 CPU 路径回退（热态 RSS +4.4%）；Wear 未编译/未运行，真机与模拟器验收未执行 |
| 2026-12-30 | 第十一轮（提交 `26082ad`，CI run `52675249476` 8/8 成功） | 558（557 通过 + 1 跳过） | 新增：设备能力仲裁 12+1、sync v2 冲突 8、生命周期/分页 6、诊断中心 5、兼容性实验室等 | `DeviceCapabilitySnapshot`/仲裁器/Host、sync v2 事件级 revision+墓碑+离线队列、1k/10k/50k 主机 RSS 曲线、设计 Token v2、Debug/Profile 诊断采集核心、Python/JS/Dart 兼容性实验室、运行时证据校验器与独立 CI 模板；`dart format` 0 改动、`flutter analyze` 0 问题；五平台真机/模拟器、Wear 编译运行、HarmonyOS 官方 SDK/签名全部 blocked |
| 2026-12-30 | 第十二轮稳定性专项（提交见 `git log`） | 567（566 通过 + 1 跳过） | 新增：键盘快照与布局单栏 2、Host 键盘/宿主尺寸 2、诊断页面 2、诊断集成 1、声音目录重写 3 与 `app_test` 动态断言 | 设备能力唯一快照（keyboardInset/softwareKeyboardVisible/availableSize、`resolveFromSnapshot`、Host 用实际 `LayoutBuilder` 尺寸）、Debug/Profile 工程诊断页面与 JSON 导出、`sample_chime.wav` 自著 CC0 示例音与无音频降级、HarmonyOS `keyboardInsetVp` 接入键盘高度并单栏；OpenHarmony 预检 BUILD SUCCESSFUL（未签名）；五平台运行/Wear 编译/官方 HarmonyOS/50k 真机内存仍 blocked |
| 2026-12-30 | 第十三轮（提交见 `git log`，基于 `8707c57`） | 575（574 通过 + 1 跳过） | 新增：架构审计 1、同步故障注入 6、备份往返不变量 1 | 架构依赖审计 0 违规/2 已知循环；同步修复重复请求幂等与 legacy v1 墓碑保护；兼容向量 11 个；四档内存/备份/事件/Widget 基线归档 `docs/benchmarks/round13/`，50k 回归对比 Round10 基线 38/38 通过；`dart format` 0 改动、`flutter analyze` 0 问题、覆盖率门槛通过（核心 91.24%、整体 86.37%）；50k 备份导入 12.1 s 列为待优化；五平台运行/Wear/官方 HarmonyOS/真机内存仍 blocked |
| 2026-12-30 | 第十五轮（发布前工程一致性审计，冻结内 P0；提交 `8845cf0`，CI run `52761811858` 8/8 成功；收尾提交 `09e3b48` 启用两条 workflow，Cross-platform CI `52770349901` 8/8 与 Data Contract CI `52770349788` 均成功） | 594（593 通过 + 1 跳过） | 新增：ZIP 中央目录预检 1、release manifest 2；扩展 tooling 断言 | HarmonyOS 包名/版本统一并纳入发布校验与测试；`.cdbak` 中央目录预检拒绝 7 种异常声明；发布物清单 `release-manifest.json` 工具与单测完成，此前被 GitHub 拒绝的两条 workflow（`data-contract.yml`、`release.yml`）已补齐 `workflow` scope 后推送；README/DEVELOPMENT/ARCHITECTURE/PRIVACY 纠错与旧审计快照标注；全量 594 项、核心 91.37%/存储 85.50%/整体 86.58%；五平台 CI 构建通过，真机/正式签名/Wear/官方 HarmonyOS 仍 blocked |
| 2026-12-31 | Round16（产品成熟度收尾，对应用户提出的“第十二轮”；提交 `bad3caa`，Cross-platform CI run `52789806046` 8/8 成功，Data Contract CI run `52789806055` 成功） | 605（604 通过 + 1 跳过） | 新增：首次启动引导 4、删除撤销控制器 3、首页删除 SnackBar 撤销 1、统一错误反馈映射 3 | 首次启动三页引导（可跳过、写入 glass-settings、遵循减少动画与语义）、Android 通知权限延后至引导完成后；删除单级撤销恢复事件字段与受管封面/音频字节，新删除/导入/恢复/提示条关闭使令牌失效，保存失败回滚并保留重试；`AppErrorFeedback` 分类与首页失败重试入口；README 真实截图、`docs/UPGRADE_MIGRATION.md`、`docs/PRODUCT_MATURITY_AUDIT.md`、Round16 报告；全量 605 项、格式 184 文件 0 改动、静态分析 0 问题、架构 75 文件/215 import/0 违规、覆盖率核心 91.28%/存储 85.01%/导入导出 85.92%/整体 86.58%；五平台 L1 CI 通过，真机/正式签名/Wear/官方 HarmonyOS 仍 blocked；重新进入发布准备冻结 |
| 2026-12-30 | 第十四轮（发布前定点整改与功能冻结） | 591（590 通过 + 1 跳过） | 新增：ZIP 故障 1、导入事务前/后异常 2、时区缓存 1、背景恢复 4、启动失效路径清理 1、移动导出通道/文案 6、旧版本整机升级兼容 1 | 修复旧设置 schemaVersion 1 保存未升级与切时区后排序缓存未失效；背景 `.bak` 自动恢复；Android/iOS 系统保存面板与旧壳回退；全量 591 项、覆盖率核心 91.37%/整体 86.55%、架构 73 文件/213 import/0 违规、Round14 四档基准与 50k 门槛 38/38；开发冻结生效；五平台真机/Wear/官方 HarmonyOS/50k 备份导入优化仍为发布前待办 |


新终端会继承已经保存的用户级环境变量。可随时运行检查：

```powershell
.\scripts\doctor.ps1
```

## Windows 初始化（其他电脑）

1. 从官方渠道安装 [Git for Windows](https://git-scm.com/download/win)。
2. 安装 [Visual Studio](https://visualstudio.microsoft.com/downloads/)，勾选 **Desktop development with C++** 及推荐组件。
3. 安装 [Android Studio](https://developer.android.com/studio)，在 SDK Manager 中安装 Android API 36、Build-Tools、Platform-Tools、Command-line Tools、Emulator、CMake、NDK (Side by side)，并按需安装模拟器镜像。
4. 在 Windows 设置中开启“开发者模式”；建议同时启用 Win32 长路径支持。
5. 网络可访问 GitHub 后，在仓库根目录执行：

```powershell
.\scripts\bootstrap.ps1
```

该脚本会下载锁定版本的 Flutter、缓存 Android/Windows 引擎、生成尚缺的五个平台原生目录、执行 `pub get`，最后运行 `flutter doctor -v`。它不会静默安装 Visual Studio 或 Android Studio。

安装 Android SDK 后接受许可证：

```powershell
.\work\toolchains\flutter\bin\flutter.bat doctor --android-licenses
```

## macOS 初始化

先安装 Git、Xcode、Xcode Command Line Tools、CocoaPods 和 Android Studio（若需构建 Android），然后执行：

```bash
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

第一次使用 Xcode 时还需打开一次 Xcode、接受许可，并按 `flutter doctor -v` 提示完成配置。iOS 真机与商店发布证书不属于此基础环境。

## Linux 初始化

Debian/Ubuntu 可先安装 Flutter 桌面依赖：

```bash
sudo apt-get update
sudo apt-get install -y git clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

其他发行版请安装对应的 Clang、CMake、Ninja、pkg-config 与 GTK 3 开发包。

## 日常命令

Windows：

```powershell
.\scripts\check.ps1
.\work\toolchains\flutter\bin\flutter.bat devices
.\work\toolchains\flutter\bin\flutter.bat run -d windows
```

macOS/Linux：

```bash
./scripts/check.sh
./work/toolchains/flutter/bin/flutter devices
./work/toolchains/flutter/bin/flutter run
```

`check` 会依次校验工具链版本、检查格式（含 `tool/`）、运行静态分析、带覆盖率测试并检查覆盖率门槛。提交前应全部通过。

数据规模基准（常规 100 / 1000 / 2000 / 5000 / 10000 条事件；设置 `COUNTDOWN_INCLUDE_STRESS=1` 追加 20000 / 25000 / 50000 压力档；不随常规全量测试运行）：

四档 1k/10k/25k/50k 性能、内存曲线与完整备份往返基线（2026-12-30 第十四轮复测归档见 [benchmarks/round14](docs/benchmarks/round14/)；上一轮见 [benchmarks/round13](docs/benchmarks/round13/)）：

```bash
python3 tool/benchmarks/run_memory_curve.py
python3 tool/benchmarks/run_backup_roundtrip.py
COUNTDOWN_BENCH_SCALES=1000,10000,25000,50000 COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart
dart tool/benchmarks/check_regression.dart --current build/benchmarks --baseline tool/benchmarks/baselines/round10_baseline.json
```

Round14 50k 回归门槛 38/38 通过（冷/热首页 RSS 260.4/288.1 MB，搜索重建 2033 Element）；完整备份导入 50k 档本轮主机无媒体约 15.3 s、导出约 2.0 s，仍作为发布前观察/优化项，不代表真机存储性能。当前测试数量、覆盖率与阻塞项统一见 [测试报告](docs/TEST_REPORT.md)。

```powershell
.\work\toolchains\flutter\bin\dart.bat tool/benchmarks/run_isolated_benchmarks.dart
$env:COUNTDOWN_INCLUDE_STRESS = "1"; .\work\toolchains\flutter\bin\dart.bat tool/benchmarks/run_isolated_benchmarks.dart
```

```bash
dart tool/benchmarks/run_isolated_benchmarks.dart
COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart
```

隔离运行器按档位分别启动独立 `flutter test` 进程：数据层每档单独进程；Widget 每档的冷启动与热态也各自使用独立进程，避免冷启动与 RSS 跨档累积混表。产物写入 `build/benchmarks/event_scale_benchmark.md/.json`、`widget_scale_benchmark.md/.json`，压力档写入 `event_stress_benchmark.md/.json`、`widget_stress_benchmark.md/.json`，每进程原始结果位于 `build/benchmarks/isolated/`。数据层基准仅代表当前主机侧数据耗时；Widget 基准为无 GPU 的 WidgetTester 软件渲染器墙钟耗时（含手势与帧等待），不代表真机 GPU 帧时间、滚动流畅度或移动端内存；Widget 基准使用未来事件以隔离宠物完成奖励积压。五平台逐项验收步骤与证据要求见 [五平台验收表](docs/PLATFORM_ACCEPTANCE.md)。

## Windows 安装包

先构建 Windows Release，再用 Inno Setup 6 编译安装脚本：

```powershell
.\work\toolchains\flutter\bin\flutter.bat build windows --release
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" .\installer\countdown_days.iss
```

生成的安装程序为 `outputs/installer/倒数日-安装包.exe`。它默认以当前用户权限安装，适合不需要管理员权限的桌面使用场景。

Windows 本地事件文件默认位于：

```text
%LOCALAPPDATA%\countdown_days\countdowns.v1.json
```

> `countdowns.v1.json` 是历史文件名，为兼容已有安装保持不变；当前内部写入的是 `schemaVersion: 2`，请以文件内容中的 `schemaVersion` 为准。

自定义封面复制到同一应用数据根目录下的：

```text
countdown_days/covers/
```

自定义声音复制到：

```text
countdown_days/sounds/
```

内置音频资源位于应用包的 `assets/audio/library/`：随仓库分发的是自著 CC0 示例提示音 `sample_chime.wav`（默认可用，保障全新克隆无需额外音频）；可选曲目 `暮春.ogg` 仍受 `.gitignore` 排除，本地提供并打包后才会进入构建产物，缺失时选择器自动隐藏该曲目并保留静音/本地导入路径。来源与许可见 [assets/licenses/AUDIO-NOTICES.md](assets/licenses/AUDIO-NOTICES.md)。

Android 使用应用私有文件目录；iOS/macOS 使用 Application Support；Linux 使用 `XDG_DATA_HOME` 或 `~/.local/share`。不要在应用运行时手工编辑主文件或封面目录。

## 目录约定

```text
lib/
  main.dart     应用入口
  app/          主题、液态玻璃、背景、交互动效与玻璃设置
  features/     按业务拆分：countdowns（倒数日）与 pet（电子宠物）
  platform/     平台通道与文件适配
test/           尽量镜像 lib/ 结构
scripts/        引导、诊断、质量检查
tool/           工具链校验、覆盖率报告、发布校验与数据规模基准
docs/           开发指南、五平台验收表、项目说明书、许可证说明与开源调研
third_party/    本地锁定的玻璃与音频适配包
work/           本地 SDK 与临时文件，不提交
```

完整模块说明与扩展约定见 [开发指南](docs/DEVELOPMENT.md)。

原生目录 `android/`、`ios/`、`windows/`、`macos/`、`linux/` 已生成，应随仓库提交。以后不要无条件重复生成，以免覆盖签名、权限或插件的原生配置。

## CI 与发布边界

`.github/workflows/ci.yml` 包含格式/分析/覆盖率测试、OSV-Scanner 依赖审计、五个平台的 Release 编译与产物归档，以及最后的 `summary` 汇总 job：`quality` 把覆盖率表写入 Actions Job Summary 并上传 `coverage-report` artifact（lcov、Markdown、JSON 与测试日志），`summary` 汇总质量、审计与五平台构建结果并上传 `ci-summary` artifact。`release.yml` 在推送 `v*.*.*` 标签时校验版本、复用 CI 并发布 GitHub Release（支持手动 dry-run），`dependency-audit.yml` 每周运行依赖审计。CI 通过仅表示代码和基础工程可以编译，不代表已经完成：

- Android keystore、Play Console 配置
- Apple 证书、Provisioning Profile、App Store Connect 配置
- Windows 代码签名与商店身份
- macOS 签名、公证与沙盒权限

密钥不得提交到 Git，也不要把 `--dart-define` 当作秘密存储；客户端二进制中的值可能被提取。

## 参考

- [开发指南（二次开发与存储格式）](docs/DEVELOPMENT.md)
- [架构说明（源码映射、状态流与存储/导入时序）](docs/ARCHITECTURE.md)
- [故障排查（真实报错与恢复步骤）](docs/TROUBLESHOOTING.md)
- [平台兼容性与验证矩阵](docs/PLATFORM_COMPATIBILITY.md)
- [五平台验收表与发布前报告模板](docs/PLATFORM_ACCEPTANCE.md)
- [2026-12-28 稳定维护报告（数据健康检查、并发回归、基准与验收表）](docs/MAINTENANCE_REPORT_2026-12-28.md)
- [2026-12-28 稳定维护报告（第二轮：底层稳定性修复与回归测试）](docs/MAINTENANCE_REPORT_2026-12-28_ROUND2.md)
- [2026-12-28 稳定维护报告（第三轮：异常注入与异步生命周期）](docs/MAINTENANCE_REPORT_2026-12-28_ROUND3.md)
- [2026-12-28 稳定维护报告（第四轮：深层稳定性、并发与规模基准）](docs/MAINTENANCE_REPORT_2026-12-28_ROUND4.md)
- [2026-12-28 稳定维护报告（第五轮：批量业务处理、恢复边界与长期稳定性）](docs/MAINTENANCE_REPORT_2026-12-28_ROUND5.md)
- [2026-12-29 稳定维护报告（第六轮：备份—迁移—诊断—修复生命周期闭环）](docs/MAINTENANCE_REPORT_2026-12-29_ROUND6.md)
- [2026-12-29 稳定维护报告（第七轮：手机 / 平板双形态响应式 UI 改造）](docs/MAINTENANCE_REPORT_2026-12-29_ROUND7.md)
- [2026-12-30 稳定维护报告（第十一轮：跨平台工程收敛、能力仲裁、事件级同步、50k 内存曲线、兼容性实验室）](docs/MAINTENANCE_REPORT_2026-12-30_ROUND11.md)
- [测试报告与质量基线（当前测试数、跳过项、覆盖率）](docs/TEST_REPORT.md)
- [模块依赖治理与边界规则](docs/ARCHITECTURE_GOVERNANCE.md)
- [模块依赖审计（自动生成）](docs/ARCHITECTURE_DEPENDENCIES.md)
- [2026-12-30 稳定维护报告（第十二轮：设备能力唯一快照、诊断中心页面、无音频默认路径、HarmonyOS 键盘约束）](docs/MAINTENANCE_REPORT_2026-12-30_ROUND12.md)
- [2026-12-30 稳定维护报告（第十三轮：工程可靠性清单审计、同步故障修复、备份不变量与四档基线）](docs/MAINTENANCE_REPORT_2026-12-30_ROUND13.md)
- [2026-12-30 稳定维护报告（第十四轮：发布前定点整改、升级兼容与功能冻结）](docs/MAINTENANCE_REPORT_2026-12-30_ROUND14.md)
- [功能冻结检查单（Round14：冻结条件、允许/禁止清单与发布前待补证据）](docs/RELEASE_FREEZE_CHECKLIST.md)
- [响应式 UI 架构（宽度断点、双形态交互与尺寸矩阵）](docs/RESPONSIVE_UI_ARCHITECTURE.md)
- [隐私政策](docs/PRIVACY.md)
- [发布检查清单](docs/RELEASE_CHECKLIST.md)
- [Android 正式签名配置说明](docs/ANDROID_RELEASE_SIGNING.md)
- [项目视觉与功能说明书（PDF，Round14 基线）](docs/COUNTDOWN_DAYS_SHOWCASE.pdf)
- [贡献指南](CONTRIBUTING.md)
- [安全策略与漏洞报告](SECURITY.md)
- [开源许可证（MIT）](LICENSE)
- [项目路线图](ROADMAP.md)
- [更新日志](CHANGELOG.md)
- [第三方开源组件与素材说明](docs/THIRD_PARTY_NOTICES.md)
- [Flutter 安装](https://docs.flutter.dev/install)
- [Flutter 支持的平台](https://docs.flutter.dev/reference/supported-platforms)
- [Flutter 平台集成](https://docs.flutter.dev/platform-integration)
- [Android Studio 安装](https://developer.android.com/studio/install)
- [Xcode](https://developer.apple.com/xcode/)
