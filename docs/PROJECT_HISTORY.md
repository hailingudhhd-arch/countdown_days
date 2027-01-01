# 项目发展记录与阶段验证

> 本文归档自 README 的历史阶段记录，保留各轮实现与验证证据。当前状态与测试基线以 [TEST_REPORT.md](TEST_REPORT.md)、[ROADMAP.md](../ROADMAP.md) 与 [CHANGELOG.md](../CHANGELOG.md) 为准；这些记录中的测试数量与 CI 状态只代表当时节点。

## 产品演进与各轮整改记录

2027-01-01 Round30 全项目缺陷修复与稳定性治理（代码提交 `e765086`，基于 `0572138`）：确认并修复 3 项缺陷——D1 数据恢复中心把不受支持版本的主文件/`.bak` 当普通损坏导致可被旧备份覆盖或重建（新增 `unsupportedVersion` 探测状态、健康报告标记不可自动修复、拒绝覆盖计划与显式恢复源、不重建受保护 `.bak`）；D2 完整备份导出与解析对宠物非整数 `schemaVersion` 漏检（与宠物仓储判定对齐）；D3 健康检查备份快照 `backup_file_corrupt`/`backup_unchecked_too_large` 诊断路径误指主 `.bak`（改为实际快照路径）；新增 4 项回归测试，本地全量 **666 项（665 通过 + 1 跳过）**，覆盖率核心 91.42%/存储 86.16%/导入导出 86.76%/整体 86.95%，format 187 文件、analyze 0、契约与架构 217 imports/0 违规通过，远端 Cross-platform CI run `53072354025` 8/8 success、Data Contract CI run `53072354097` success；报告 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md`；O1 与 P0-3/P1/P2 仍未整改，五平台 L2/L3/L4、Wear OS、官方 HarmonyOS 与正式签名仍 blocked，正式 RC No-Go。
2027-01-01 Round29 稳定性债务清理（代码提交 `7cc37ad`，基于 `9d34eda`）：按“只修已确认缺陷、不新增功能、不扩大修改范围”约束，先复核 Round25 P0 数据恢复（Round25 唯一未收口 P0-1 已在 Round26 修复，本轮复跑数据恢复专项 33 项通过，未改 `data_health_repair.dart`）；随后修复 Round28 登记的 O2（tick 索引已结清缓存绑定完成台账列表实例，等长台账替换不再漏报未处理完成事件）与 O3（完整备份 v2 日志记录资源可选 `sha256`，已提交恢复校验受管资源存在与摘要，失败时保留日志与暂存且不回滚已提交数据，健康检查文案补充资源提示）；新增 2 项回归测试，本地全量 **662 项（661 通过 + 1 跳过）**，覆盖率核心 91.42%/存储 86.02%/导入导出 86.76%/整体 86.92%，format 187 文件、analyze 0、契约与架构 217 imports/0 违规通过；提交后续已推送远端（Cross-platform CI run `53070290201` success、Data Contract CI run `53070290136` success）；报告 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md`；O1 与 P0-3/P1/P2 仍未整改，五平台 L2/L3/L4、Wear OS、官方 HarmonyOS 与正式签名仍 blocked，正式 RC No-Go。

2027-01-01 Round28 全项目缺陷清理与回归治理（代码提交 `f5967ea`，基于 `e639df3`）：修复 F1 v2 恢复提交判定、F2/F3 媒体与导出写入回读恢复、F4 跨午夜排序缓存、F5 UTC 全天事件本地日历边界、F6 读取错误期间 Wear 同步全量删除风险、F7 共享 schema 字符串约束与旧空媒体字段归一化、F8 背景图缓存清除、F9 日期选择器范围、F10 引导层语义阻断；新增 13 项测试，本地全量 660 项（659 通过 + 1 跳过），覆盖率核心 91.40%/存储 85.98%/导入导出 86.76%/整体 86.90%；远端 Cross-platform CI run `53058801388` 8/8 success、Data Contract CI run `53058801311` success；报告 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md`；登记 O1/O2/O3 未修改（O2/O3 由 Round29 修复），P0-3 与 P1/P2 尚未整改，真机/签名仍 blocked，正式 RC No-Go。

2027-01-01 Round27 第一阶段 P0-2 存储一致性（代码提交 `1552db5`）：`countdown_store_codec.dart` / `countdown_event.dart` 拒绝 store、integrity、事件与里程碑未知字段，导入预览与 `full_backup.dart` 映射中文错误；事件仓库、宠物仓库与玻璃设置存储对高于当前版本的 `schemaVersion` 统一 fail-closed（读取不回退旧备份、保存不覆盖/不归档/不提升）；事件与宠物仓库写临时文件后与改名后精确回读并解码，失败时归档损坏普通主文件并从有效备份恢复；背景仓库临时/目标逐字节校验与 `.bak` 恢复；完整备份导入 journal v1/v2 清理 stale `.tmp` 并精确回读；玻璃设置连续损坏归档为 `.corrupt`/`.corrupt.1`；新增 13 项测试，本地全量 **647 项（646 通过 + 1 跳过）**，覆盖率核心 91.37%/存储 85.64%/导入导出 86.58%/整体 86.74%，format 186 文件、analyze 0、契约与架构 216 imports/0 违规通过；代码提交 Cross-platform CI run `53006367519` 8/8 success、Data Contract CI run `53006367563` success；报告 `docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md` 与长期协议 `docs/STORAGE_CONSISTENCY.md`；P0-3 与 P1/P2 尚未逐项整改，五平台 L2/L3/L4、Wear OS、官方 HarmonyOS 仍 blocked，正式 RC No-Go。

2026-12-31 Round23 README 功能导航图：仅改 README 与 CHANGELOG，增加按目标定位实际入口的 Mermaid 导航图并补充“选择恢复源”说明；提交 `be7a804` 的 Cross-platform CI run `52959063543` 8/8 success、Data Contract CI run `52959063597` success。

2026-12-31 Round24 全项目工程质量审计（P0 收口）：完成本地/远端 `be7a804` 对账、第二批整改祖先核验、CI #46（run `52442898962`）macOS/iOS runner 未分配证据复盘；统一 README/ROADMAP/CHANGELOG/TEST_REPORT/TEST_HISTORY 当前 622 项（621 通过 + 1 跳过）基线；新增 CI 配置防回归与文档基线一致性 2 项测试；审计报告 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md` 记录 P1-1 恢复前安全快照/原子替换窗口、P1-2 移动端导出分享与回读校验缺口，P1-3 `.cdbak` 审计通过；本地覆盖率核心 91.28%/存储 85.17%/导入导出 85.92%/整体 86.63%，契约与架构审计通过；提交 `8b83bd6` 的 Cross-platform CI run `52963378084` 8/8 success、Data Contract CI run `52963378042` success；真机/签名/Wear/官方 HarmonyOS 仍 blocked。

2026-12-31 Round25 全项目 48 项工程质量审计（仅文档，基线 `7fc74e1`，审计提交 `b55d464`）：按 12 个领域 48 项给出逐项验收表与 P0/P1/P2 统一问题清单（36 通过 / 11 部分通过 / 1 阻塞），将原清单第 12 领域拆为文档/代码/CI 对账与实际安装包/发布候选对账；唯一未收口 P0 为恢复前独立安全快照与修复写入先删后改名窗口；补齐 29 条历史 CI 失败结案；本地复验 622 项（621 通过 + 1 跳过）、覆盖率与 Round24 持平、契约与架构审计通过；审计提交 `b55d464` 的 Cross-platform CI run `52977821506` 首次 macOS job 因 CocoaPods CDN DNS 环境失败（其余 7 job 成功），重跑 attempt 2 后 8/8 success、Data Contract CI run `52977821451` success；报告 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md`；正式 RC 判定 No-Go，下一轮先做 P0-1 再按依赖做 P1。

2026-12-31 Round26 第一阶段 P0-1 数据恢复与事务安全（代码提交 `da51b6d`）：`data_health_repair.dart` 新增恢复前独立安全快照（`backups/repair-snapshots/`，含原目标与提升 `.tmp` 来源字节，写入回读校验）、journal v2 提交点（复验通过先落 committed）、未提交崩溃启动自动回滚/已提交只归档、快照与目标路径校验、快照篡改或外部新内容拒绝覆盖并保留现场；POSIX 原子 rename 不再先删后改名，Windows 失败走 `.replace.bak` 回退；`CountdownController` 启动先调用 `recoverInterruptedRepair()` 再接 `repository.load()`，`app.dart` 注入服务，健康检查文案同步；新增 `test/features/countdowns/data/data_recovery_safety_test.dart` 12 项，本地全量 **634 项（633 通过 + 1 跳过）**，覆盖率核心 91.33%/存储 85.36%/导入导出 85.97%/整体 86.65%，format 185 文件、analyze 0、契约与架构 216 imports/0 违规通过；报告 `docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md`；P0-2/P0-3 与 P1/P2 尚未逐项整改，Windows 真机/五平台 L2-L4/Wear/官方 HarmonyOS 仍 blocked，正式 RC No-Go。

2026-12-31 Round22 彻底清理早期内置音乐曲库：`bundled_sound_catalog.dart` 仅保留自著 CC0 示例提示音 `assets/audio/library/sample_chime.wav`（显示“示例提示音”），旧可选曲目条目、`.gitignore` 旧 `.ogg` 规则、测试动态分支、工具脚本、许可证说明、历史文档与本说明书 PDF 全部同步；`assets/audio/library/` 仅 `.gitkeep` 与 `sample_chime.wav`，用户本地导入与静音降级保持不变。本地全量 620 项通过、格式/静态分析/覆盖率门槛通过；提交 `b6e7114` 的 Cross-platform CI run `52947521418` 8/8 success、Data Contract CI run `52947521358` success；真机与官方平台验收边界不变。

2026-10-17 控件交互已接入同一开源光学核心：按钮按压、开关和滑杆拖动的真实折射、色散、高光与弹簧已运行检查；修复透明手柄黑角，保留极致透明和鼠标透镜。桌面正式程序与安装包/APK 已同步。平台限制与开源调研见 [液态玻璃开源界面调研记录 ](liquid-glass-open-source-audit.md)，早期本机验证记录未随开源仓库发布。

2026-10-03 边缘折射已进一步接入开源 Snell 模型：扩大有限曲面、统一逻辑像素参数，保留平坦中心与极致透明。边缘折射复核属于早期本机验证记录，未随开源仓库发布；开源组件适配见 [液态玻璃开源界面调研记录 ](liquid-glass-open-source-audit.md)。

2026-10-03 已直接替换主光学核心：固定复用 MIT `sdegenaar/liquid_glass_widgets` 1.8.1（commit `c35d7e115a52e05389dd8d98c6b32d4582931c33`）完整 SDF/normal/refraction/dispersion/Fresnel/specular，通过共享背景 Canvas 适配到原 App。100% 极致透明、原鼠标透镜和业务数据保留；原依赖版本不升级。Windows 正式主入口与光学像素验证已运行，Android 已编译；其他平台及 Windows 辅助功能仍有未验证或未通过项。详见 [开源适配说明](../third_party/liquid_glass_widgets/COUNTDOWN_ADAPTATION.md)；早期完整审计未随开源仓库发布。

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

这些效果统一受系统“减少动画”和设置里「按钮回弹与动态交互」开关控制，关闭后全部退回静态。调研仓库、星标快照、许可证与取舍见 [GitHub 高星交互设计调研记录 ](github-interaction-effects-audit.md)。

事件可以设置 JPG/JPEG 或 PNG 自定义封面，编辑页支持即时预览、更换和移除，单张图片上限为 10 MB。Windows、Linux、macOS、Android 和 iOS 均通过系统文件选择器选图；选择后应用会把图片复制到自己的私有数据目录，不依赖原始图片继续存在。macOS 沙盒的 Debug/Profile 与 Release 配置均已加入用户所选文件读写权限 `com.apple.security.files.user-selected.read-write`，用于导入选择与导出保存。

2026-12-26 音乐律动条已重建：由原来的居中镜像波形改为底部对齐的独立均衡器柱，每根柱独立跃动并叠加节拍脉冲，底部细轨道显示真实播放进度；首页全局播放条增加「正在播放」标识。律动只在声音实际播放时运行，暂停、离开应用或关闭音乐律动显示后自动停止定时刷新。

事件还可以导入 MP3、WAV、M4A、AAC 或 OGG 自定义声音（最大 50 MB），编辑页支持试听、更换和移除，倒数卡片可直接播放。内置音频目录仅登记 1 项：随仓库分发的自著 CC0 示例提示音 `assets/audio/library/sample_chime.wav`（显示为“示例提示音”）；早期内置曲库已全部移除。启动时会读取资源清单并把真实可用路径交给选择器；资源缺失时仍保持静音默认路径并允许本地导入，不会阻止启动或构建。本地导入的声音会复制到私有 `countdown_days/sounds/` 目录。声音播放由随 App 分发的 `media_kit` 音频解码库适配 Windows、Linux、macOS、Android 和 iOS，不依赖 Windows 额外安装 OGG 解码扩展。请只导入你有权使用的音频，应用不会从网络下载歌曲。

说明：仓库与构建只包含自著 CC0 示例提示音，不再包含或加载任何旧内置曲目。自动测试验证目录仅 1 项、示例提示音可加载以及清单解析失败时降级为静音。媒体来源与许可见 [内置音频与示例音频说明](../assets/licenses/AUDIO-NOTICES.md)。

试听时会先把内置或刚导入的音频写入系统临时目录，再以文件源交给 App 内置解码器；试听失败、停止或退出编辑页都会清理临时文件，避免大段内存音频流导致桌面或移动端播放器异常退出。

事件保存在各系统的标准应用数据目录中，使用带 `schemaVersion` 的 JSON 主文件和上一版本 `.bak` 备份；仓库的读取与写入共用同一串行队列，崩溃遗留的完整 `.tmp` 会在下次启动恢复。读取失败时应用进入保护性只读状态，不会用空列表覆盖原文件。Windows 和 Linux 桌面端限制为单实例，避免两个窗口用旧快照互相覆盖。首次启动会创建一个可删除的“新年”示例。

当前存储格式为 `schemaVersion: 2`：每次保存都会为事件数组的规范 JSON 编码写入 SHA-256 完整性摘要，读取时先校验再解析；摘要不匹配或 JSON 损坏的主文件会被拒绝并尝试回退 `.bak`。**该 SHA-256 仅用于发现事件 JSON 的意外损坏或普通改动，不是防篡改安全机制，也不能阻止有意修改者重新计算摘要；摘要不覆盖封面、音频、设置等其他文件，`schemaVersion` 与摘要分开校验。** `schemaVersion: 1` 旧数据仍可直接读取，下一次成功保存时原子升级为 v2 并保留旧版 `.bak`。主文件名 `countdowns.v1.json` 是历史兼容名称，不代表内部 schema 版本。格式、迁移和恢复机制见 [开发指南 ](DEVELOPMENT.md)。

液态玻璃设置底部新增「数据迁移与备份」：可以把全部事件、置顶/重复/单次分类事件或指定目标日期范围内的事件导出为带版本与 SHA-256 摘要的 JSON；导入支持选择本地 JSON、查看校验与重复统计预览，再选择合并导入或完整替换。导入确认前不会改动数据，确认后先自动写入 `countdown_days/backups/pre-import-*.json` 快照；备份失败或保存失败会中止并回滚。旧版 `schemaVersion: 1` 文件可导入并提示无摘要。纯 JSON 导入会原样保留事件中的本机封面/音频路径但不包含媒体文件，预览会对这类事件给出跨设备可能失效的警告，并建议改用 `.cdbak`；需要连同媒体迁移时应使用完整备份。桌面端使用系统保存对话框；Android 通过 `ACTION_CREATE_DOCUMENT` 系统文档创建界面、iOS 通过 `UIDocumentPickerViewController(forExporting:asCopy:true)` 系统文件导出界面选择保存位置，成功后显示文件名与所选位置（`content://` 显示为“系统文件选择器所选位置”，iOS 显示为系统“文件”应用所选位置）。只有缺少该通道的旧原生壳才回退到应用私有 `countdown_days/exports/` 目录。移动端原生面板尚未在真机/模拟器点按验证，详细规则见 [开发指南 ](DEVELOPMENT.md)。

同一设置区还提供 **完整备份（`.cdbak`）**：ZIP 容器内包含 `manifest.json`、`countdowns.json`、`checksums.json` 与 `assets/covers/`、`assets/audio/`，对事件数据、每个封面和每个音频分别记录 SHA-256，跨设备导入时可一并恢复媒体。解析时对每个 ZIP 条目执行路径检查、流式解压上限与 CRC32 校验，解密条目、符号链接、超限或声明大小不一致的条目会被拒绝。导入采用“暂存 → 校验 → 备份快照 → 事务日志 → 提交 JSON → 回读验证 → 清理旧资源”的两阶段流程；JSON 回读验证通过即为提交点，之后旧资源清理失败只报告警告而不会回滚已提交数据；提交前任一步骤失败会回滚并保留原有封面和音频。若应用在导入中途退出，下次启动会根据 `backups/full-import-journal.json` 自动回滚未完成的导入。`.cdbak` 的 SHA-256 用于发现损坏与不一致，同样不是数字签名，不防有意篡改。完整备份格式与测试见 [架构文档 ](ARCHITECTURE.md) 与 [开发指南 ](DEVELOPMENT.md)。

同一设置区提供 **“扫描无用资源”**：只读遍历应用私有 `covers/` 与 `sounds/` 中符合受管命名规则的文件，对比当前所有事件引用，先显示无引用文件列表、数量与可释放空间；**只有用户点击确认删除后**才会逐个调用受管存储删除，删除前会重新扫描，预览后又被事件引用的文件会自动跳过；取消不会修改任何文件，应用不会自动清理资源。临时文件、备份文件、未知扩展名和子目录会被忽略且不删除。

同一设置区新增 **“检查数据健康”**，应用在真实运行模式下也会于首页首帧后异步执行一次只读健康检查：核对主事件文件、`.bak`/`.tmp`、`backups/` 下的 JSON 快照、完整导入事务日志、暂存目录、事件引用的封面与音频是否存在且非空，以及受管目录中没有被引用的资源。检查结果按“错误 / 提示”以报告对话框展示数量、详情和处理建议；**检查本身不自动修复、移动或删除任何文件**。发现可修复问题时，报告对话框提供 **“查看修复计划”**：先预览将执行的文件恢复步骤（从有效 `.bak` 恢复主文件、提升有效 `.tmp`、用有效主文件重建损坏备份，执行前再次校验文件指纹），只有用户点击确认后才执行；每步失败自动回滚修复前文件，完成后自动重跑健康检查并展示复验结果。不可自动修复的问题会列出建议，恢复仍可使用完整备份或手动处理；超过 20 MB 的备份只提示未校验，目录不可用时会在报告中说明。

后台运行方面，Windows/Linux/macOS 窗口隐藏或最小化后会继续保留倒数刷新定时器；Android/iOS 退到后台时由系统决定是否暂挂，重新回到前台会用当前真实时间重新计算，不会出现倒数跳停。Android 端已接入系统 `AlarmManager` 到期闹钟、本地通知与自定义声音前台播放服务（需要通知权限；缺少精确闹钟权限时会提示），其他平台尚未接入系统级后台通知。

Windows 版提供标准安装程序：安装时会把完整运行目录、构建产物中的内置音频（仅 `sample_chime.wav` 示例提示音）和音频解码器一起安装，并创建开始菜单入口；桌面快捷方式可按需勾选。应用右上角的“液态玻璃设置”内提供“开机自启动”开关，默认关闭。开启后会只为当前 Windows 用户登记启动项，关闭会立即移除该项，无需重装或管理员权限。

Windows DWM 负责系统窗口材质、圆角和标题栏；应用内部完整折射由 Flutter 的开源 Shader 核心负责。已实测的 Intel HD 4000 自动使用兼容 renderer，并保留完整光学与用户保存的开关；设置显示实际后端。已移除不产生模糊或折射的第二套 D3D11/Direct2D/DirectComposition 纯色色调设备，避免重复 GPU 驻留。Windows 高性能 GPU 后端默认关闭，用户仍可在设置中开启并重启生效；渲染适配说明见 [液态玻璃开源界面调研记录 ](liquid-glass-open-source-audit.md)。

右上角的“电子宠物”入口可以呼出陪伴宠物“团子”。可以为它改名、喂食、玩耍或休息；心情和精力会随真实时间缓慢变化，每次互动可获得成长值并自动保存到本地。点击宠物本身也会触发一次玩耍互动。

全局交互按钮加入了果冻回弹：按下时轻微收缩，松开后以弹簧模拟回弹并带轻微过冲；系统开启“减少动画”时自动停用，也可在液态玻璃设置里单独关闭「按钮回弹与动态交互」开关。该开关现在同时控制磁吸、粒子、卡片倾斜、错峰入场、滑动吸附和校验抖动，关闭后所有相关动效保持静止。

界面已加入液态玻璃层，包含背景模糊、半透明本体、与法线和形状相关的真实边缘折射、轻微 RGB 色散、Fresnel 和动态镜面高光。首页采用渐变徽章顶栏、emoji 渐变徽章卡片、加深对比的大数字与渐变主按钮，并按实际可用宽度提供两套交互形态：**手机（`<600dp`）** 使用底部导航、单列列表、月历与事件列表上下堆叠、可拖动详情面板和独立编辑页；**平板/桌面（`>=600dp`）** 切换为侧边 `NavigationRail`、分栏日历、滑入式编辑侧边面板，`>=840dp` 的首页为“导航 + 事件列表 + 常驻详情”三栏，`>=1360dp` 列表可展开双列网格。手机只与平板分离 Presentation 层，控制器、数据仓库与业务规则完全共用。详见 [响应式 UI 架构 ](RESPONSIVE_UI_ARCHITECTURE.md)。首页标题区保留概览入口，宠物以独立小组件展示；右上角的“液态玻璃设置”保留无刻度连续滑杆，数值实时作用于现有玻璃组件；透明度和透镜强度单独保存在 `glass-settings.v1.json`（临时文件回读后替换，保留 `.bak`，主文件损坏时回退备份并保留 `.corrupt`），下次启动自动恢复。设置内还提供 **4 套界面主题（极光 / 海湾 / 落日 / 薄荷）**、**卡片色调（多彩 / 清透）**、**卡片密度（舒展 / 紧凑）** 和 **按钮回弹与动态交互** 开关，全部立即生效并持久化。设置里还新增 **背景图库**：内置 14 张来自高星 GitHub 开源仓库（MIT / CC0）的壁纸，可随时一键切换，也可继续上传自己的照片；来源与许可证见 `assets/licenses/BACKGROUNDS-NOTICES.md`。关闭着色器时仍保留基础玻璃回退；回退不代表完整折射效果。GitHub 液态玻璃仓库调研、筛选与适配细节见 [液态玻璃开源界面调研记录 ](liquid-glass-open-source-audit.md)。

当前 Android 已接入本地到期通知与闹钟；桌面/锁屏小组件、其他平台系统通知和云同步尚未接入。这些功能会建立在现有 Repository 和事件模型上逐步加入。

2026-12-29 第八轮复核（针对第七轮 `19d19e9`）：

- **性能回归修复**：首页外层不再随 `CountdownController` 每次通知整体重建，标题计数、列表/日历与常驻详情分别订阅；筛选、排序、筛选计数增加 identity 键缓存，详情空态复用筛选计数；列表滚动控制器支持 resize remount 恢复 offset，并对 `>= 2000` 条大列表离开列表后回顶，避免 50k 可变高度列表深偏移重建。新增「控制器刷新不重建导航/宠物/FAB」Widget 回归测试。
- **宽高联合断点**：`responsive_layout.dart` 增加可用高度、键盘 `viewInsets`、折叠面板上限；最低窗口/内容高约束为多栏首页 560/460、分栏日历 480/360、事件网格 620/480、编辑器侧栏 492/420。`844×390`、`667×375` 低高度横屏手机保留侧边导航但只显示单内容列、日历上下堆叠且编辑器改用独立页；键盘弹出时同样撤回多栏。新增键盘 Insets Widget 测试。
- **三折叠能力层**：新增 `lib/app/foldable_capability.dart`，由 `DisplayFeature` 几何推导面板区、姿态与窗口事件抽象，不写死设备分辨率；普通设备无折叠能力时自动退化，半折叠横向铰链退回单列。当前是 Flutter 能力抽象与布局限幅，**不等同于三折叠真机验收**。
- **跨平台数据契约**：新增 `shared_contracts/`，固化事件 JSON Schema、存储 v1/v2 校验、SHA-256 规范 JSON、时区/重复规则、`.cdbak` 清单与上限、折叠姿态枚举及 5 个合法 / 4 个非法参考向量；Flutter 用 `test/contracts/shared_data_contract_test.dart` 与契约/fixture 对拍。说明见 [shared_contracts/README.md](../shared_contracts/README.md)。
- **HarmonyOS 原生可行性工程**：新增独立 Stage ArkTS/ArkUI 工程 `harmony_app/`（phone/tablet/2in1，API 12 / HarmonyOS），包含契约/规范 JSON/SHA-256、事件日期计算、JSON 导入导出、沙箱存储、AVPlayer、提醒服务与最小 ArkUI 首页源码。离线校验脚本通过，但**本机无 HarmonyOS SDK 与真机，未编译、未运行**；`.cdbak` 完整备份、折叠窗口、音频焦点与提醒真机行为尚未实现/验证。
- **验证**：`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 Flutter 测试 472 项（471 通过、1 项 Windows-only 跳过）、覆盖率门槛通过（核心 92.53%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.18%；`responsive_layout.dart` 93.30%、`foldable_capability.dart` 80.72%）。50k 隔离基准在当前共享慢主机上的 20 项门槛失败与同机 round6 对照结果见 [第八轮维护报告 ](MAINTENANCE_REPORT_2026-12-29_ROUND8.md)；真机/模拟器视觉与帧时间验收仍未执行。
- 相关文档：[响应式 UI 架构 ](RESPONSIVE_UI_ARCHITECTURE.md)、[设计 Token ](DESIGN_TOKENS.md)、[架构文档 ](ARCHITECTURE.md)、[五平台验收表 ](PLATFORM_ACCEPTANCE.md)。

2026-12-29 第九轮复核（针对第八轮 `acd2567`）：

- **P0 性能回归修复**：移除首页卡片“查看详情”按钮外层多余的 `LiquidGlassCapsule`（50k 初始帧玻璃表面 38 → 32 附近），冷启动 50k 首帧相对同机 round6 从 +24.4% 收窄到单次 +6.6% / 三次中位数 -1.1%，历史基线门槛 `1746.765 < 1883.179` 通过；搜索输入改用 `ValueNotifier` + `ValueListenableBuilder` 只重建工具栏与列表，并新增导航 rail/宠物组件/详情列/新建按钮不重建的 Widget 回归；计时刷新新增 `CountdownEvent.isCompletedAt` 避免每 tick 为 50k 事件构造完整状态对象。**自动门槛 38 项中仍有 2 项超上限**：计时刷新 348.443 ms（上限 345.908 ms，三次中位数 330.126 与同机 round6 329.979 持平）、热态首页 RSS 362.4 MB（上限 350.920 MB，三次重复 356.5–361.4 MB 持续高于 round6 同机 346.2 MB），不能写“全部性能门槛通过”。
- **HarmonyOS 原生编译预检**：用公开 OpenHarmony 5.0.3.135（API 15）公共 SDK + hvigor 5.16.2 在临时副本真实编译 ArkTS 并产出未签名 `entry-default-unsigned.hap`（`BUILD SUCCESSFUL`）；修复第八轮既有 `CountdownCalculator.ets` 重复规则 `indexOf` 类型错误。新增可复现脚本 `harmony_app/scripts/run_openharmony_preflight.sh`。**没有官方 HarmonyOS SDK（华为账号门控）、没有签名、没有安装/启动或真机验证**，该预检不是官方 HarmonyOS 验收。
- **HarmonyOS 折叠原生接入与 `.cdbak`**：新增 `FoldableLayout.ets`（姿态/面板数/折痕间距/rail/三栏策略，API 12/15 双轴枚举，不写死分辨率）、`FoldableCapabilityService.ets`（窗口尺寸、避让区、折叠状态与折痕区域监听并发布 `AppStorage` 快照，`keyboardInsetVp` 仍为 0）、`CdbackArchiveService.ets` + `ZipStoreCodec.ets`（`.cdbak` v2 导出/导入、ZIP 安全中央目录校验、`moduleRevisions`/资源哈希/引用校验与失败回滚，只打包被引用资源）。均只通过 ArkTS 编译，未设备运行。
- **ArkUI 设计 Token**：新增 `shared_contracts/contracts/design-tokens.json`、`harmony_app/entry/src/main/ets/theme/DesignTokens.ets`、`harmony_app/scripts/verify_design_tokens.mjs` 与 `test/contracts/design_tokens_contract_test.dart`，35 个数值 Token、4 套主题对拍通过；不代表视觉/真机验收。
- **验证**：`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 Flutter 测试 477 项（476 通过、1 项 Windows-only 跳过）、覆盖率门槛通过（核心 92.77%、存储 85.15%、导入导出 85.42%、全部 `lib/` 86.20%）；共享契约、Harmony 契约向量、设计 Token 对拍、工程静态检查全部 PASS；OpenHarmony 预检未签名 HAP 产出成功。独立 CI 工作流模板新增手动 `harmony-openharmony-preflight` 与 `if: false` 的 `harmony-official-device` 占位，但因缺 `workflow` scope 仍未进入 `.github/workflows/`。详见 [第九轮维护报告 ](MAINTENANCE_REPORT_2026-12-29_ROUND9.md)。

2026-12-29 第十轮（多设备形态适配 + 性能收尾 + 跨端工程完善）：

- **统一设备能力架构**：新增 `lib/app/device_capability.dart`、`lib/app/display_topology.dart`、`lib/app/adaptive_display_engine.dart`，把屏幕/折叠/手表/窗口能力与布局决策分离，不写死品牌或机型；外屏强制单栏、三面板不足/桌面姿态/低高度回退单栏，折痕间距 `max(creaseGap, 12)`。架构说明见 [docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md ](ADAPTIVE_DISPLAY_ARCHITECTURE.md)。
- **WideSlabLayout 阔直板**：按最短边、宽高比、可用窗口与多窗口状态识别阔直板，首页增加今日/最近事件/重要里程碑概览条与横屏双列网格，卡片最大宽 460、内容最大宽 760；普通直板不误判。
- **大折叠 / 三折叠自适应**：双面板列表+详情并排；三面板列表+详情+右侧时间线；折叠/展开保持编辑文本与状态；≥2000 条事件离开列表进日历返回顶部为主动取舍。
- **Wear OS 独立应用**：新增独立 `wear_app/`（独立 Compose for Wear OS 首页/详情/复杂功能、圆方屏布局策略、旋转表冠/触摸/实体键、双槽离线缓存、同步引擎、低打扰通知、30 分钟 Worker、JVM 单测与模拟器截图测试源码），不缩小手机 UI、不使用手机玻璃效果；**本机没有 Android SDK/模拟器/JDK17，未编译、未安装、未运行**。
- **手机-手表同步桥**：Android `WearPhoneSyncBridge.kt` + Dart `WearSyncBinding` 以 Data Layer 请求/响应增量 envelope，冲突与未来 revision 不覆盖本地；真实配对同步未验证。多块传输仅协议层，手机桥当前单块。
- **跨端同步契约**：`shared_contracts` 增加 `wearos`、设备能力策略、sync v2 schema 与 3 合法/4 非法 fixture；Dart `CrossDeviceSyncEngine`、Wear `WearSyncEngine` 对齐；`.cdbak` 与资源完整性继续沿用既有契约。
- **性能收尾**：新增 `CountdownTickIndex` 使计时刷新不再每 tick 遍历/构造 50k 状态；独立 tick 基准 50k 事件 P50 0.003ms / P95 0.004ms / max 0.292ms；连续 soak `scroll_tick` 通过（host RSS 非真机 PSS，calendar/search 诊断增长归因 host renderer）。50k 全量基准结果：历史 round6 绝对门槛 18 项超限，主因当前共享主机较历史记录变慢；同一主机 round6 `cdccf35` 对照下冷启动 +0.1%、热态首帧 -6.4%、滚动 P95 -30.3%、计时刷新 -5.6%、编辑页 -41.0%、搜索重建 2033 vs 2056，热态 RSS 286.8 vs 274.8 MB（+4.4%，仍低于门槛 350.92 MB）。
- **Token / Liquid Glass 降级 / 截图**：`design-tokens.json` 增加设备形态配置与 `liquidGlassFallback` 三档（低档关闭 shader/模糊/阴影/动效）；Flutter 7 张 golden 基准覆盖普通竖/横低高、阔直板竖/横、双折叠、三折叠与文字缩放 1.3；Wear 圆/方截图测试需模拟器生成。
- **独立 CI 模板**：新增 `tool/ci/device-wear-workflow.yml`（Flutter 设备/视觉/契约、Wear JVM 单测、手动 Wear API 33 模拟器截图，互不阻塞）；与 `data-contract-workflow.yml` 一样因 OAuth 缺 `workflow` scope 未进入 `.github/workflows/`，未实跑；原五平台 CI 成功条件未改。
- **验证**：`dart format` 0 改动、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 无问题、全量 Flutter 测试 520 项（519 通过、1 项 Windows-only 跳过）、覆盖率门槛通过（核心 93.01%、全部 `lib/` 86.18%）；共享契约 8 合法/8 非法 fixture 校验、Harmony 契约向量、设计 Token 对拍与静态检查 PASS；Wear OS 未经 Gradle 编译。提交 `9a1869c` 推送后 GitHub Actions Cross-platform CI（run `52517238189`）8 项任务全部成功（耗时 9m25s，含 Android release APK 构建）。真机/模拟器与 Wear 编译均未执行。详见 [第十轮维护报告 ](MAINTENANCE_REPORT_2026-12-29_ROUND10.md)。

2026-12-30 第十一轮（跨平台工程收敛：能力仲裁、事件级同步、50k 内存曲线、兼容性实验室）：

- **统一设备能力仲裁层**：`DeviceCapabilitySnapshot` 统一收集屏幕/窗口/铰链/姿态/输入/系统特性，仲裁优先级固定为物理显示 > 系统窗口 > 窗口尺寸 > 应用布局策略，记录冲突与 revision 历史；修复 Host 注入 tracker 不更新与 Scope 默认不订阅；旋转 Widget 测试通过。布局引擎只消费快照，不判断品牌/机型。
- **跨端同步 v2 冲突解决**：per-event `eventRevisions`、删除墓碑、离线队列幂等 ack、指数重试；删除 vs 编辑冲突不丢本地数据，旧 `deletedEventIds` 与 schemaVersion=1 兼容；Dart 8 项冲突测试与共享契约/JS 摘要对拍通过，Wear Kotlin 模型/协议/引擎/测试源码已对齐但本机未编译。
- **50k 内存治理**：事件生命周期统计、60 条分页与“再加载”入口；1k/10k/50k 独立进程、16 cycles 内存曲线归档 `docs/benchmarks/round11/`；三档无事件对象累积（live=peak=created=n），主机 RSS 仍呈 0.24–0.54 MB/cycle 慢漂移（非真机 PSS，不作零增长结论）。
- **设计 Token v2 / Debug 诊断中心**：新增 spacingScale、typographyScale、elevation、motionCurves、accessibility 与 `UnifiedDesignTokens`/`AccessibilityPolicy`；HarmonyOS 89 个数值 Token 对拍通过。新增 `performance_diagnostics.dart`（帧/RSS 环形缓冲、重建/操作/缓存统计、JSON 导出），Release 双重门禁完全关闭。
- **兼容性实验室**：8 个 canonical/SHA-256 向量 + 4 个日期语义向量，Python/JS-ArkTS/Dart 均通过；Kotlin 测试源码未执行；新增独立模板 `tool/ci/compat-lab-workflow.yml`。
- **运行时验证与 Wear/HarmonyOS**：新增 `tool/verification/runtime_evidence.py` 校验器、五平台运行时工作流模板与 Wear round/square 模拟器模板；本机五平台运行时证据全部 `blocked`（缺 clang++/GTK3、Android SDK、Xcode、Windows 主机）。Wear 新增最近事件快速切换条与离线重启截图步骤，仍未编译/运行；HarmonyOS 仅 OpenHarmony 公共 SDK 预检 HAP 重新编译成功，官方 SDK/签名/安装未完成。详见 [第十一轮维护报告 ](MAINTENANCE_REPORT_2026-12-30_ROUND11.md)。

2026-12-30 第十二轮（设备能力唯一快照、诊断中心页面、无音频默认路径、HarmonyOS 键盘约束）：

- **设备能力唯一快照**：`DeviceCapabilitySnapshot` 增加键盘 inset/可见性、availableSize 与 `keyboardInset` 变更类型；`AdaptiveDisplayEngine.resolveFromSnapshot` 在软键盘可见时强制单栏；`DeviceCapabilityHost` 改用实际宿主 `LayoutBuilder` 尺寸，修复分屏/测试下过期 MediaQuery 误判平板布局。
- **工程诊断中心**：Debug/Profile 且 `--dart-define=COUNTDOWN_DIAGNOSTICS=true` 时可从设置打开诊断页，展示能力快照/布局决策、帧耗时、内存分项（主机 `host-rss-only`）、Widget 重建、图片/音频缓存、操作与同步耗时，并支持刷新/复制 JSON；Release 完全 no-op。
- **首次安装无音频路径**：新增自著 CC0 `assets/audio/library/sample_chime.wav`；启动媒体检查不阻塞，`AssetManifest` 过滤缺失项，选择器只显示真实打包项，空时显示静音/本地导入提示。
- **HarmonyOS 键盘适配**：`FoldableCapabilityService` 接入 `keyboardHeightChange` / `TYPE_KEYBOARD` 计算 `keyboardInsetVp`（不再固定 0），`FoldableLayoutPlanner` 键盘可见时降为单栏；仅 OpenHarmony 5.0.3.135 公共 SDK 未签名 HAP 预检，官方 HarmonyOS 验收仍 blocked。详见 [第十二轮维护报告 ](MAINTENANCE_REPORT_2026-12-30_ROUND12.md)。

2026-12-30 第十三轮（工程可靠性清单审计、同步故障修复、备份不变量与 1k/10k/25k/50k 四档基线）：

- **架构依赖治理**：新增 `tool/audit/architecture_rules.dart`、`architecture_audit.dart` 与进入全量测试的 `architecture_rules_test.dart`；当前 72 文件/212 内部 import、0 分层违规、2 个已知循环白名单、0 新增循环、布局决策入口仅首页+引擎 3 处；`startup_media_check.dart` 归位 feature presentation；新增 [依赖治理 ](ARCHITECTURE_GOVERNANCE.md) 与自动生成 [依赖审计 ](ARCHITECTURE_DEPENDENCIES.md)。
- **同步 v2 真实缺陷修复**：重复同步请求在首次应用后以旧 baseRevision 重放会被误判为冲突，现检测精确重放并返回 `upToDate`（0 应用/无冲突）；legacy schema v1 客户端不再能覆盖本地 v2 删除墓碑；新增 6 项故障注入测试（重复事件/ops、设备时钟偏差、legacy v1 墓碑、重启离线队列、分块中途退出恢复）。
- **备份与契约**：新增完整备份“导出→清理→导入→再导出→再次导入”不变量测试；兼容向量扩至 11 个（新增 store v1、同步 legacy v1、Wear 离线队列）+4 日期语义，Python 15 checks / JS-ArkTS 16 checks / Dart 12 项通过，Kotlin 未执行并标 `not-run`。
- **四档性能基线**：新增 25,000 档内存曲线与 `.cdbak` 导出/导入基准；四档事件/Widget 隔离矩阵归档 `docs/benchmarks/round13/`，50k 回归门槛对比 Round10 基线 **38/38 通过**；50k 完整备份导入约 12.1 s（无媒体，导出 1.6 s）明确列为下一轮优化项，主机 RSS/软件渲染器数据不冒充真机 PSS 或 GPU 帧时间。
- **文档统一**：新增 [测试报告 ](TEST_REPORT.md) 作为当前测试数字唯一入口（575 项：574 通过 + 1 Windows-only 跳过；核心 91.24%、整体 86.37%），清理 CONTRIBUTING/ARCHITECTURE/DEVELOPMENT/RELEASE_CHECKLIST 过期数字，并更新 ROADMAP 与发布门禁。五平台真实运行、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、真机内存分项与无障碍验收仍 blocked。详见 [第十三轮维护报告 ](MAINTENANCE_REPORT_2026-12-30_ROUND13.md)。

2026-12-30 第十四轮（发布前定点整改、升级兼容与功能冻结）：

- **P0 补强**：新增 ZIP 截断/随机字节/重复条目/5000 条目上限/单文件声明超限故障注入；新增事务日志写入失败不改旧数据、提交后回读不一致回滚事件/资源/v2 模块；事件排序缓存加入时区/UTC 签名失效（修复运行中切时区后复用旧顺序）；旧设置 schemaVersion 1 保存升级为 2（原实现仍写 1），并新增背景主文件缺失/为空时从 `.bak` 恢复、失效偏好启动清理。
- **P1 与升级兼容**：Android `ACTION_CREATE_DOCUMENT` 与 iOS `UIDocumentPickerViewController` 接入系统保存面板，Dart 通道/取消/失败/旧壳回退与 `content://` 友好文案测试通过（原生仅 CI 构建，未真机点按）；新增旧版本安装→新版本加载/保存→v2 完整备份→干净恢复升级兼容测试，事件、设置、背景、封面、音频与旧 v1 `.cdbak` 完整保留。
- **门禁与冻结**：全量 **591 项（590 通过 + 1 Windows-only 跳过）**，覆盖率核心 91.37%、存储 85.33%、导入导出 85.75%、整体 86.55%；50k 回归门槛对比 Round10 基线 38/38 通过，四档基准归档 `docs/benchmarks/round14/`（首次宿主机 RSS 漂移与重跑记录在报告中披露，50k 备份导入约 15.3 s 列为发布前观察项）；新增 [功能冻结检查单 ](RELEASE_FREEZE_CHECKLIST.md)，开发冻结生效。提交 `fbcd9d0` 的 GitHub Actions run `52727119801` 8/8 成功（质量/覆盖率、Android APK、iOS 模拟器、Windows、Linux、macOS、依赖审计与汇总，仅代表 L1 构建）；真机/Wear/官方 HarmonyOS/内存分项仍 blocked。详见 [第十四轮维护报告 ](MAINTENANCE_REPORT_2026-12-30_ROUND14.md)。
2026-12-30 第十五轮（发布前工程一致性审计：身份/版本、ZIP 中央目录、发布物清单）：

- **身份与版本统一**：`harmony_app/AppScope/app.json5` 改为 `io.github.hailingudhhd.countdown_days` + `0.1.2/3`，`release_check.dart`、Harmony 静态检查与 `tooling_config_test.dart` 共同校验 Android/Linux/Windows/Apple/macOS/Harmony 标识和版本来源，消除独立实验工程的命名/版本漂移。
- **`.cdbak` 预检**：`full_backup.dart` 在 `ZipDirectory.read()` 前校验 EOCD 中央目录大小（4 MiB 上限）、偏移、条目数与分卷/ZIP64 特例，防止异常声明在解析阶段消耗资源；新增覆盖 7 种异常输入的故障注入测试。
- **发布物可追溯与独立契约工作流**：`tool/release_manifest.dart` 与 2 项单测可生成 `release-manifest.json`，已接入 `.github/workflows/release.yml` 的 `publish`（生成清单并把其 SHA-256 追加进 `SHA256SUMS.txt`）。同步启用 `.github/workflows/data-contract.yml`：push/PR 运行共享契约、兼容向量、设计 Token 与 HarmonyOS 静态检查；手动触发 OpenHarmony 预检；官方设备 job 保留 `if: false`，未冒充真机验收。
- **文档纠错**：同步 README、DEVELOPMENT、ARCHITECTURE、PRIVACY 的移动端系统保存面板与内置音频现状；旧审计文档顶部加“历史快照”提示；`AUDIO-NOTICES.md` 补 `sample_chime.wav` SHA-256。
- **验证**：全量 **594 项（593 通过 + 1 Windows-only 跳过）**，覆盖率核心 91.37%、存储 85.50%、导入导出 85.75%、整体 86.58%；格式 178 文件 0 改动、静态分析 0 问题；Round15 收尾提交 `09e3b48` 推送后 GitHub Actions Cross-platform CI run `52770349901` 8/8 success（质量/覆盖率、依赖审计、五平台 L1 构建与 summary；仅代表构建）；Data Contract and HarmonyOS Native CI run `52770349788` success（`contracts` 通过，OpenHarmony 预检与官方设备 job 按设计 skipped）。移动端导出真机、五平台真实运行、Wear/HarmonyOS 官方环境与正式签名仍 blocked。移动端导出、数据迁移回归、跨平台能力快照、50k 基准与诊断中心沿用 Round10–14 既有实现，本轮未重复扩张。
