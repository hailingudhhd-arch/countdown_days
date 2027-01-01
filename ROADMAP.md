# 项目路线图

目标：把「倒数日」从功能丰富的跨平台应用推进为**经得起长期维护的成熟软件**。从第十二轮起进入工程稳定性专项，**功能扩张冻结**：在架构收敛、跨端一致性、真实运行验证和长期稳定性达成退出条件前，不排期新的用户功能。

状态说明：`已完成` 已有代码与本机可复现验证；`进行中` 部分实现或仍缺设备/环境验证；`阻塞` 当前执行环境无法完成，需指定硬件/系统环境；`暂缓` 明确移出当前路线图，不再作为下一阶段待办。

最后更新：2027-01-01（Round30：全项目缺陷修复——数据恢复中心保护不受支持版本的主文件/`.bak` 不被旧备份覆盖或重建，完整备份宠物模块拒绝非整数 `schemaVersion`，健康检查备份快照诊断路径指向实际快照；新增 4 项测试，本地测试 **666 项（665 通过 + 1 项 Windows-only 跳过）**，覆盖率核心 91.42%/存储 86.16%/导入导出 86.76%/整体 86.95%；代码提交 `e765086`；报告见 [Round30 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md)。Round25 48 项审计、Round26 P0-1、Round27 P0-2、Round28 缺陷清理与 Round29 稳定性债务清理报告保留为历史证据。O1 与 P0-3/P1/P2 尚未整改，五平台真机/签名未验证，正式 RC 仍 No-Go，保持发布准备冻结、不新增功能。）

## 当前基线

- **Round16 完成用户指定的产品成熟度收尾后重新进入发布准备冻结；Round17 完成发布收尾审计（[Round17 发布收尾审计](docs/ROUND17_RELEASE_CLOSEOUT.md)，只做文档/依赖/证据复核，无新增功能；提交 `4ff42fb` 的 Cross-platform CI run `52865381394` 8/8 success、Data Contract CI run `52865381411` success）；Round18 完成文档/音频/恢复入口一致性审计（[Round18 一致性审计](docs/CONSISTENCY_AUDIT_2026-12-31.md)，只改文档）；Round19 将 README 重构为产品优先结构并把长历史归档到 [PROJECT_HISTORY.md](docs/PROJECT_HISTORY.md) / [TEST_HISTORY.md](docs/TEST_HISTORY.md)（只改文档）；Round20 完成 `.cdbak` 两项缺口测试、交互式恢复源选择与 7 张新增 Golden 基线（提交 `4fa264d` 的 Cross-platform CI run `52901284953` 8/8 success，Data Contract CI run `52901284954` success）；Round21 补充大量事件列表与键盘弹出编辑页 Golden，基线增至 16 张（提交 `4ed1889` 的 Cross-platform CI run `52913205605` 8/8 success，Data Contract CI run `52913205598` success）；Round22 彻底移除早期内置音乐曲库及全部残留（提交 `b6e7114` 的 Cross-platform CI run `52947521418` 8/8 success，Data Contract CI run `52947521358` success）**（Round14 起冻结，Round16 经用户明确要求做最后一轮产品完善）：只接受 P0 发布阻断修复与验收证据补充，不再新增功能；冻结条件与发布前待补项见 [功能冻结检查单](docs/RELEASE_FREEZE_CHECKLIST.md)，逐项产品成熟度核对见 [产品成熟度审计](docs/PRODUCT_MATURITY_AUDIT.md)，升级规则见 [升级迁移说明](docs/UPGRADE_MIGRATION.md)。
- Flutter 五平台源码与 CI 构建保持通过（Round15 收尾提交 `09e3b48`：Cross-platform CI run `52770349901` 8/8 success，Data Contract and HarmonyOS Native CI run `52770349788` success；Round16 提交 `bad3caa` 的 Cross-platform CI run `52789806046` 8/8 success、Data Contract and HarmonyOS Native CI run `52789806055` success；Round26 代码提交 `da51b6d` 的远端 CI 记录见 [Round26 报告](docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md)；Round27 代码提交 `1552db5` 的远端 CI 记录见 [Round27 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md)；Round29 提交 `0572138` 的 Cross-platform CI run `53070290201` 与 Data Contract CI run `53070290136` 均 success；Round30 代码提交 `e765086` 的 Cross-platform CI run `53072354025`（8/8 success）与 Data Contract CI run `53072354097` 均 success（均为 L1）；L1 构建不等于真机运行）；本机 Linux 主机完成 `dart format`、`flutter analyze --no-pub --fatal-infos --fatal-warnings`、全量 Flutter 测试 **666 项（665 通过、1 项 Windows-only 跳过）**、覆盖率门槛（核心 91.42%、存储 86.16%、导入导出 86.76%、整体 86.95%）、架构审计 75 文件/217 imports/0 违规/2 已知循环/0 新增循环、50k 回归门槛沿用 Round14 对比 Round10 基线 38/38 通过记录（Round20/21/26/27 未改事件排序热路径，Round27 仅增存储读写后回读与未来版本守卫）；当前数字唯一入口见 [测试报告](docs/TEST_REPORT.md)。
- **测试与 CI 口径**：本地 `flutter test` 为 **666 项（665 通过 + 1 项 Windows-only 跳过）**；远端 `Cross-platform CI` 为 **8 个 job**（质量与覆盖率、依赖审计、Android、Linux、Windows、macOS、iOS、summary），其中 `quality` job 运行同一套测试（Round24 提交 `8b83bd6` 的 run `52963378084` 中 `quality` 通过 621 + 1 跳过；Round26 提交 `da51b6d`、Round27 提交 `1552db5`、Round29 提交 `0572138`、Round30 提交 `e765086` 的远端结果见对应报告）。本地测试数量与 CI job 数量不是同一计数，不混写；历史 270 项/7 job 仅适用于 2026-12-27/28 历史快照。
- 统一设备能力层、sync v2 事件级版本/墓碑/幂等、**1k/10k/25k/50k 主机 RSS/事件/Widget/备份四档基线**、设计 Token v2 与 Debug/Profile 诊断中心已有代码底座；Round14 补齐 ZIP/导入事务/时区缓存/背景恢复/移动导出/旧版本升级兼容测试与实现，修复旧设置 schemaVersion 未升级等真实缺陷。
- **五平台真实运行、移动端导出真机点按、`wear_app` 编译与模拟器、官方 HarmonyOS SDK/签名/真机仍未验收**；当前仅完成 OpenHarmony 公共 SDK 未签名 HAP 预检与 GitHub Actions L1 构建，不能写成五平台或双原生端可用。50k 完整备份导入 Round14 复测约 15.3 s，仍为发布前观察项。

## 第一阶段：架构收敛（当前优先）

| 工作项 | 状态 | 说明与证据 |
|---|---|---|
| 统一设备能力快照与来源仲裁 | 已完成 | `DeviceCapabilitySnapshot` / `CapabilityArbiter` / `DeviceCapabilityTracker`；固定 physicalDisplay > systemWindow > windowMetrics > appLayoutPolicy，冲突可追溯、revision 只在指纹变化时递增 |
| 键盘 inset 进入统一快照 | 已完成 | 快照新增 `padding` / `viewInsets` / `keyboardInset` / `softwareKeyboardVisible` / `availableSize`；软键盘可见时 `AdaptiveDisplayEngine.resolveFromSnapshot` 强制 `single` 并输出 `software-keyboard-visible-single-pane`；`DeviceCapabilityHost` 用实际宿主 `LayoutBuilder` 约束而不是过期 MediaQuery；覆盖键盘打开/重复/关闭去重与旋转后 insets 测试 |
| 布局引擎只消费快照 | 已完成 | 首页与编辑页路由通过 `resolveFromSnapshot` / `capabilitySnapshot` 消费同一快照；纯测试调用可回退 `resolve()` 但会先仲裁；不再允许页面用原始窗口参数覆盖快照 |
| 折叠/展开/半折叠、旋转、窗口尺寸变化 | 进行中 | 追踪器已有事件分类与回归；本轮补键盘变化不误记 `windowResize`。真机连续折叠、自由窗口拖动、外接屏热插拔与多窗口切换仍待第三阶段设备验证 |
| 折叠姿态与分屏状态竞争 | 进行中 | revision 指纹归一化与去重已测；需要设备级高频切换/监听器释放 soak 证据 |
| 外接屏断开降级 | 进行中 | 仲裁器与诊断字段支持 `externalDisplayActive`；真实外接屏路径待设备验证 |
| 模块依赖治理与自动审计 | 已完成（静态） | `tool/audit/architecture_rules.dart` / `architecture_audit.dart` + `test/tooling/architecture_rules_test.dart`：75 文件、216 内部 import、0 层违规、2 个已知循环白名单、0 新增循环；设备决策入口仅首页+引擎 3 处，7 处界面平台分支列入审计清单；`startup_media_check.dart` 归位 feature presentation；见 [依赖治理](docs/ARCHITECTURE_GOVERNANCE.md) 与自动生成 [依赖审计](docs/ARCHITECTURE_DEPENDENCIES.md) |

## 第二阶段：跨端一致性

| 工作项 | 状态 | 说明与证据 |
|---|---|---|
| sync v2 事件级 revision 与墓碑 | 已完成 | Dart `CrossDeviceSyncEngine` 与共享契约 v2；低 revision 拒绝、同 revision 冲突保留本地、删除/编辑冲突、过期 fullSnapshot 不删新编辑、长期离线不复活；Round13 修复 exact replay 被误判冲突与 legacy v1 覆盖本地墓碑 |
| 幂等与离线队列恢复 | 已完成 | 重复 `opId` 仅应用一次、队列 ack 幂等、指数退避重试；`sync_conflict_resolution_test.dart` 8 项；Round13 `sync_fault_injection_test.dart` 6 项覆盖时钟偏差、legacy v1 墓碑、重复事件/ops 请求、重启持久队列与分块中途退出 |
| 同步诊断接入诊断中心 | 已完成 | `WearSyncBinding.diagnosticsSnapshot()` 暴露 revision/请求数/冲突数/最近请求 base；`WearSyncBinding` 测试断言计数；App 生命周期注入/清理 provider |
| Dart / Python / JS-ArkTS 契约与兼容向量 | 已完成 | `verify_contracts.py` 9 valid/8 invalid；Round13 扩至 11 向量（新增 store-v1、sync legacy-v1、wear 离线队列）+4 日期语义：`verify_compat_vectors.py` 15 checks、`verify_compat_vectors.mjs` 16 checks、`test/contracts` 12 项、`run_compat_lab.py` 4/4；Kotlin 未执行 |
| Kotlin（Wear）与 ArkTS 运行时同步对拍 | 阻塞 | 源码与测试向量已对齐；本机无 JDK 17 / Android SDK，`verify_contract_logic.mjs` 与 OpenHarmony 预检仅证明静态/编译层；需第三阶段环境执行真实冲突/离线恢复/重复请求场景 |
| 双设备同时编辑与中途退出恢复实测 | 阻塞 | 需手机 + 手表或两台真实设备；当前仅为纯逻辑与契约证据 |

## 第三阶段：真实运行验证

| 平台 / 目标 | L1 构建 | L2/L3 实际运行 | 下一步（需对应环境） |
|---|---|---|---|
| Windows | CI Release + installer 通过 | 阻塞 | 在 Windows 10/11 实测安装、升级、卸载、文件权限、托盘与音频；保存截图/日志/环境并跑 `runtime_evidence.py` |
| Android | CI Release APK 通过 | 阻塞 | 模拟器安装启动、真机前后台/权限/音频；保存运行证据；正式签名配置入口已准备（`android/key.properties`，无文件时 CI 回退 debug 签名），仍需真实 keystore、签名校验与真机安装 |
| iOS | CI simulator Debug 通过 | 阻塞 | macOS + Xcode 模拟器启动与交互验证；真机签名发布另列 |
| macOS | CI Release `.app` ZIP 通过 | 阻塞 | 沙盒文件授权、音频、窗口生命周期验证 |
| Linux | CI Release tar.gz 通过 | 阻塞 | 原生桌面环境启动、音频、文件权限；当前主机缺 `clang++` / GTK3 头无法本地构建 |
| Wear OS | 阻塞 | 阻塞 | JDK 17 + Android SDK：Gradle 编译、圆屏/方屏模拟器、表冠/触摸、离线缓存、手机-手表配对同步 |
| HarmonyOS 官方环境 | 阻塞（仅 OpenHarmony 预检） | 阻塞 | 官方 SDK 编译、HAP 签名安装、Stage 生命周期、通知权限、AVPlayer 音频焦点、折叠状态、`.cdbak` 双向导入导出；OpenHarmony 预检仅作编译级证据 |

统一验收材料规范：`docs/PLATFORM_ACCEPTANCE.md`、`tool/verification/README.md` 与 `tool/verification/runtime_evidence.py`；`docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 中五平台均如实为 `blocked`。**不把 CI 绿色或编译成功写成运行验收。**

## 第四阶段：长期稳定性

| 工作项 | 状态 | 说明与证据 |
|---|---|---|
| 50k 生命周期与分页 | 已完成 | `EventLifecycleTracker` + `EventPager`（60 条/批）；1k/10k/50k 独立进程基准归档 `docs/benchmarks/round11/`，主机 RSS 仍有 0.24–0.54 MB/cycle 慢漂移，不宣称零增长 |
| 内存分项而非混为一个数字 | 进行中 | 诊断中心分别输出 `rssBytes` / `pssBytes` / `dartHeapBytes` / `nativeHeapBytes`，主机缺少后三项时标 `host-rss-only`；真机 PSS / Dart Heap / Native Heap 观测仍待设备 |
| Debug/Profile 工程诊断中心 | 已完成 | 首页设置入口打开诊断页（`--dart-define=COUNTDOWN_DIAGNOSTICS=true`，Debug/Profile 门禁，Release no-op）；展示能力快照/布局决策、帧耗时、内存分项、Widget 重建、图片/音频缓存、数据操作耗时、同步队列和首次媒体检查，环形缓冲并支持复制 JSON；新增页面与集成测试 |
| 数据操作与同步计时覆盖 | 已完成 | `load` / `save` / `importEvents` / `importFullBackup` 等操作写入耗时环；`syncDiagnosticsProvider` 接入手机-手表桥 |
| 图片/音频/页面控制器释放 | 进行中 | 已有图片缓存上限、单播放器会话、50 次进页/退页释放回归；需真机长时与 50k 规模下 RSS/PSS 复测 |
| 无障碍与视觉降级 | 进行中 | 设计 Token v2 含字体缩放钳制/减少动画/高对比/触控目标；已有 1.3 倍字体 golden 与低端玻璃降级三档；屏幕阅读器语义、键盘全程操作、1.3 倍以上全页面矩阵与低性能设备帧率/功耗仍待真机验收 |
| 首次安装与无音频默认路径 | 已完成 | 仓库仅含自著 CC0 `assets/audio/library/sample_chime.wav`；旧内置曲库及可选旧曲目已彻底移除；启动 `runStartupMediaCheck` 不阻塞不抛错；`resolveAvailableBundledSoundPaths` 按 `AssetManifest` 过滤缺失项并保留静音/本地导入；`assets/licenses/AUDIO-NOTICES.md`、README、DEVELOPMENT 与测试同步更新 |
| 1k/10k/25k/50k 内存曲线与备份往返基线 | 已完成（主机） | Round14 复测归档 `docs/benchmarks/round14/memory_curve.*`、`backup_roundtrip.*`；50k 备份导出 2.0 s / 导入 15.3 s（无媒体，复跑 17.1 s）仍列为发布前观察/优化项，不宣称通过历史目标；首次宿主机 RSS 漂移与重跑记录写入 Round14 报告 |
| 1k/10k/25k/50k 隔离事件/Widget 矩阵与回归门槛 | 已完成（主机） | Round14 四档冷热分进程归档 `docs/benchmarks/round14/event_stress_benchmark.*`、`widget_stress_benchmark.*`；`check_regression.dart` 对比 Round10 基线 38/38 通过，搜索重建 Element 在 25k/50k 维持 2033；冷/热首页 RSS 260.4/288.1 MB |
| 完整备份不变量 | 已完成（主机） | `full_backup_test.dart` 含导出→清理→导入→再导出→再次导入不变量；Round14 增加 ZIP 故障注入（截断/随机字节/重复条目/5000 条目上限/声明超限）、事务日志写入失败与提交后回读不一致回滚测试；Round15 增加 EOCD 中央目录预检（4 MiB/条目数上限、越界/不足偏移、分卷/ZIP64、声明条目不一致 7 种异常） |
| 旧版本升级兼容性 | 已完成（主机） | `test/migration/legacy_upgrade_compatibility_test.dart`：旧 schemaVersion 1 事件/设置、背景、封面、音频与旧 v1 `.cdbak` 升级到新版本逐项保留；修复旧设置保存仍写 schemaVersion 1 缺陷；升级后导出 v2 完整备份并在干净环境恢复成功 |
| 通用自动迁移框架与回退工具 | 暂缓 | 当前只保证旧数据向后兼容读取、下一次保存原位升级与升级前备份；不自动改写旧版本文件，不提供跨版本一键回退，详见 [升级与数据迁移说明](docs/UPGRADE_MIGRATION.md) |
| 备份快照轮转与保留上限 | 已完成（主机） | `countdown_repository.dart` 对同一 reason 的备份快照只保留最近 10 份，清理失败不影响已提交导入；`countdown_repository_test.dart` 断言“retains only the ten newest snapshots for the same reason” |
| 移动端文件导出 | 进行中（待真机） | Android `ACTION_CREATE_DOCUMENT` 与 iOS `UIDocumentPickerViewController` 系统保存面板已实现，Dart 通道/取消/错误/旧壳回退/`content://` 文案测试通过；Android/iOS 真机与模拟器点按仍 blocked，仅待 CI 编译 |
| 首次启动引导与权限说明 | 已完成（主机） | Round16 新增三页可跳过引导（`first_run_onboarding.dart`），完成状态写入玻璃设置，遵循减少动画与语义标签；Android 通知权限延后到引导完成后请求；默认“新年”示例事件保持；真机视觉与系统权限弹窗顺序待验收 |
| 删除单级撤销与媒体恢复 | 已完成（主机） | Round16 `CountdownController.deleteWithUndo`/`undoDelete`/`discardDeletionUndo`：提示条“撤销”恢复事件字段与受管封面/音频字节；新删除/导入/完整恢复/提示条关闭使令牌失效，保存失败回滚恢复媒体并保留重试；未建立通用命令栈，批量撤销未实现 |
| 统一错误反馈与重试入口 | 部分完成 | Round16 新增 `AppErrorFeedback`/`AppErrorCode` 映射与首页变更失败“重试”SnackBar；各页面既有业务错误（音频重导入、数据健康等）保留各自文案；无全局错误码展示面板 |
| 数据健康检查与计划确认修复与恢复源选择 | 已完成（主机）/ P0-1 已整改 | 设置“检查数据健康”提供只读报告；“查看修复计划”先校验指纹并预览步骤（从有效 `.bak` 恢复主文件、提升有效 `.tmp`、以有效主文件重建损坏备份）；Round20 起可点击“选择恢复源”，在通过完整性校验的 `.tmp`、`.bak`、`backups/*.json` 历史快照中指定来源，执行前校验路径边界与 SHA-256，文件变化拒绝旧计划，快照只读、原主文件保留为 `.corrupt`，失败回滚并自动复验；Round26 起执行前创建并校验独立安全快照，journal v2 记录提交点，原子替换不再先删后改名，未完成修复在启动时自动回滚或归档提交；`data_health_repair_test.dart`（14 项）、`data_health_repair_ui_test.dart`（4 项）与 `data_recovery_safety_test.dart`（12 项）覆盖；Windows 真机 fallback 未验证 |
| 关键页面 Golden UI 回归 | 已完成（主机） | `test/visual/device_golden_test.dart` + `test/visual/goldens/` 共 16 张基线：原有 7 张设备形态/大字体基线，Round20 新增月历、编辑页、数据概览、宠物面板、海洋/落日主题与减少动画首页，Round21 新增手机大量事件列表滚动态与键盘弹出编辑页；覆盖玻璃、卡片、列表密度、键盘约束与折叠布局回归；真机视觉与帧时间仍待验收 |
| 测试质量与文档一致性 | 已完成（Round25 审计；Round26 P0-1；Round27 P0-2） | [测试报告](docs/TEST_REPORT.md) 统一当前 666 项（665 通过 + 1 Windows-only 跳过）、覆盖率与跳过登记；Round24 增加 README/ROADMAP/TEST_REPORT 基线一致性测试与 CI #46 配置守卫；[Round24 工程质量审计](docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md) 汇总 P0/P1/P2 证据；[Round25 48 项审计与验收表](docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md) 逐项核对 12 领域 48 项（36 通过 / 11 部分通过 / 1 阻塞）；[Round26 P0-1 整改报告](docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md) 修复恢复前安全快照、提交点与启动自动恢复；[Round27 P0-2 整改报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md) 与 [存储一致性](docs/STORAGE_CONSISTENCY.md) 记录未知字段拒绝、未来 schema fail-closed、写后回读与损坏归档修复，新增 13 项测试；[Round28 缺陷清理报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md) 记录 10 项缺陷修复与 13 项测试；[Round29 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md) 复核 P0 数据恢复并修复 O2/O3，新增 2 项测试；[Round30 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md) 修复未来版本数据保护、备份宠物校验与诊断定位，新增 4 项测试；Round19 将 README 重构为产品优先入口，阶段长历史归档到 `docs/PROJECT_HISTORY.md` 与 `docs/TEST_HISTORY.md`；旧审计报告保留历史快照；P0-3 与 P1/P2 尚未逐项整改，重复/脆弱测试自动扫描未实现 |
| 应用身份与版本统一 | 已完成（静态/发布校验） | Android applicationId、Linux APPLICATION_ID、Windows 单实例互斥量为 `io.github.hailingudhhd.countdown_days`，Apple 为 `io.github.hailingudhhd.countdownDays`；HarmonyOS AppScope 包名/版本统一为 `io.github.hailingudhhd.countdown_days` `0.1.2+3` 并纳入 `release_check.dart`、`tooling_config_test.dart` 与 Harmony 布局静态检查；单一版本源为 `pubspec.yaml`，自动改写同步脚本尚未实现（靠校验阻断） |
| 发布物可追溯性 | 已完成（工作流已推送） | `tool/release_manifest.dart` 生成 `release-manifest.json`（tag、commit SHA、ref、固定工具链、`pubspec.lock`/测试报告 SHA-256、CI run 链接、各产物平台/架构/字节数/SHA-256），单测 2 项通过；`.github/workflows/release.yml` `publish` 已接入并在 `SHA256SUMS.txt` 中包含清单摘要；实际语义化标签发布尚未触发 |
| 独立契约与 HarmonyOS 检查工作流 | 已完成（静态/自动 job） | `.github/workflows/data-contract.yml` 已启用：push/PR 运行 `contracts`（共享 Schema、兼容向量、设计 Token、HarmonyOS 静态检查）；`harmony-openharmony-preflight` 手动触发；`harmony-official-device` 保持 `if: false`，官方 SDK/真机仍 blocked |
| 首次贡献体验 | 已完成 | `docs/DEVELOPMENT.md` 增补首次运行、无音频路径、诊断中心开关、Wear/Harmony/契约命令；媒体资源规则写入开发约定 |

## 暂缓与移出当前路线图（不再作为下一阶段待办）

以下旧路线图条目与当前稳定性目标无关，统一标记为 `暂缓`，待四个阶段退出条件都满足后再重新评估：

- 事件分类/自定义标签、更多重复周期、年度时间轴/年度热力图、事件历史、桌面小组件；
- Liquid Glass 实验室、独立厚度/透明度/模糊参数、材质预设系统、跨平台菜单透明度统一；
- 宠物成长阶段/新互动/新动画；
- 通用自动迁移框架、跨版本一键回退与交互式迁移向导（当前仅做兼容读取与升级测试）；
- 新平台或新端适配、其他横向功能。

旧路线图中已完成的数据底座、JSON 导入导出、备份回滚、CI/依赖审计、文档与许可证、宠物基础能力等条目已归档，不再重复列入待办。

## 阶段退出条件（按顺序，不并行堆功能）

1. **架构收敛退出**：统一快照覆盖全部布局判断入口；键盘/折叠/自由窗口/外接屏事件有单测与至少一份真实设备证据；无重复监听或状态竞争回归。
2. **跨端一致性退出**：Dart/Kotlin/ArkTS 同一冲突向量全部通过；至少一次真实双设备冲突、离线队列恢复与重复请求验证并归档日志。
3. **运行验证退出**：五平台、Wear OS 与官方 HarmonyOS 各自产出可复核验收报告（设备/环境、版本、步骤、截图、日志、结果）；缺环境的项目保持 `blocked`，不得以 CI 或预检替代。
4. **长期稳定性退出**：50k 事件在真机记录 PSS/Dart Heap/Native Heap 曲线与资源释放证据；诊断页面可导出回归报告；无障碍关键路径与首次安装路径验收通过。

## 发布与优先级原则

1. 数据安全与可恢复性优先于新功能。
2. 每个阶段先补测试与文档，再扩展界面入口；改动必须先有可复现证据。
3. 涉及持久化格式的改动必须向后兼容，并提供回退路径。
4. 无法在本机验证的平台改动在 PR、验收表和报告中明确标注；CI 构建成功不等于真机验收通过。
5. Round14 起进入功能冻结；Round16 按用户明确要求完成产品成熟度收尾后重新冻结：之后只允许 P0 发布阻断修复、验收证据补充与文档纠错；解除冻结需用户明确同意，正式发布以 [发布检查清单](docs/RELEASE_CHECKLIST.md) 与 [功能冻结检查单](docs/RELEASE_FREEZE_CHECKLIST.md) 全部满足为准。
