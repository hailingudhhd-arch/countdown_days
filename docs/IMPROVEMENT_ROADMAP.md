# Countdown Days 审计问题修复路线图


> **历史快照（非当前状态）**：本文记录 2026-12-27 审计基线的当时结论，其中的测试数量、音频是否打包、移动端导出方式等可能已经过时。当前状态以 [README.md](../README.md)、[CHANGELOG.md](../CHANGELOG.md)、[ROADMAP.md](../ROADMAP.md) 与 [TEST_REPORT.md](TEST_REPORT.md) 为准。
> 基线：`main` @ `9f57f41`，2026-12-27。  
> 本文件是审计后的**建议计划**，不是已实施记录。当前未修改任何业务代码、数据格式、CI 或 Git 历史。每个阶段应独立提交、独立验证；涉及平台行为必须由具备设备/签名的环境验证，不得把“静态审查通过”写成“真机验证通过”。  
> 问题编号与 `PROJECT_AUDIT.md` 第 3 节一致。工作量用 S/M/L 粗略表示（S：约半天以内；M：1–2 天；L：多天，需单独设计），仅供排期参考。

## 0. 决策门槛（开始改代码前需项目负责人确认）

1. **内置 67 首音乐的发布策略（P0-01）**：
   - **2026-12-28 决策更新**：项目负责人已确认内置音频只保留 1 首“暮春”，其余 66 首已从目录、界面和当前文档中移除；`.ogg` 文件仍不随 Git 跟踪，后续发布时是否内置 `暮春.ogg` 仍需按授权与发布流程确认。
   - **2026-12-30 第十二轮更新**：已改为「自著 CC0 示例提示音 `sample_chime.wav`（随仓库分发）+ 可选 `暮春.ogg`（不随仓库）」；启动按 `AssetManifest` 过滤真实可用文件，缺失时降级静音并保留本地导入，详见 `assets/licenses/AUDIO-NOTICES.md`。
   - 方案 A（推荐若版权允许）：随发布包分发 → 确定音频资产的合法托管/注入方式、许可证与署名材料，CI Release 前校验 67 个文件存在且非空；
   - 方案 B：不随仓库/发布包分发 → 移除或隐藏所有“已内置 67 首”的 UI/README/安装包宣传，只保留“用户导入音频”，无音库时不显示不可用曲目。
   - 该决策影响发布阻断修复方式，未确认前不要修改 `bundled_sound_catalog_test.dart` 的宽松分支掩盖问题。
2. **Android 正式签名材料（P0-02）**：是否有可用的发布 keystore 与 CI secrets？若无，发布产物只能标注为“未签名内部测试构建”，不进入正式 Release（不得继续用 debug 签名冒充 release）。
3. **语义化版本/发布范围**：`0.1.2+3` 是否作为下一正式 tag 基线？`[Unreleased]` 变更是否升为 `0.2.0`？是否同时发布 iOS/macOS/Windows 正式签名产物，还是先明确“仅源码/未签名预览”？
4. **宠物/玻璃设置/背景是否纳入 `.cdbak`**（P1-10）：若纳入需升级备份 `formatVersion` 并保持旧版可读；若不纳入需在 UI 明确标注备份范围，避免“完整备份”误解。

## 1. 阶段一：发布阻断与数据丢失（P0）

### 1.1 P0-03 修复宠物 `caredFor` 字段丢失（S）

- **改动**：`lib/features/pet/domain/pet_companion.dart` 的 `caredFor` 用 `copyWith` 或显式透传 `lastCheckInAt`、`lastInviteAt`、`inviteRewardCount`、`createdCountdownRewards`、`completedCountdownIds`；顺带对 `level` 做 1..999 钳制（仅在域内验证后加）。
- **测试**：修改 `test/features/pet/application/pet_controller_test.dart` 的“uses bounded rewards...”避免依赖字段丢失；新增 3 个 action × 字段保持测试、签到后喂食当日不可再签到、完成奖励不重复发放、邀请上限不重置。
- **验证**：`dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze --fatal-infos --fatal-warnings`、`flutter test --coverage`、`dart tool/coverage_report.dart ... --enforce`。
- **回滚**：纯域逻辑 + 测试，可独立 revert，不涉及数据结构。

### 1.2 P0-01 内置音频发布完整性（M，需先做 0.1 决策）

- **方案 A 改动**：CI 构建前用受控 artifact/secret 注入音频到 `assets/audio/library/`（不放公开仓库或按版权许可放入并提交），增加哈希校验；`bundled_sound_catalog_test.dart` 在发布模式严格断言 67 首 OGG 存在、非空、数量与目录一致；在 `ci.yml` 的 Android/Linux/Windows/macOS/iOS 构建前统一注入；`release.yml` 发布前 gate。
- **方案 B 改动**：`bundled_sound_catalog`/编辑器音源列表按“实际可用音源”降级隐藏内置音乐库（或禁用并说明）；更新 README、CHANGELOG、安装包描述、`docs/PLATFORM_COMPATIBILITY.md`；测试断言干净检出时 UI 不出现不可播放曲目且不显示“67 首已打包”。
- **验证**：在干净克隆 + CI 环境（无本地未跟踪文件）运行测试与至少一个桌面 Release 构建；检查安装包/APK 内容（`unzip -l` / `aapt2 dump resources` 或检查资产目录）；不得仅凭本地带音库的工作区验证。
- **回滚**：调整构建/资产校验与文案，不涉及用户数据。

### 1.3 P0-02 Android 正式签名（M）

- **改动**：`android/app/build.gradle.kts` 读取 CI secrets/本地 `key.properties` 配置 release `signingConfig`；缺失时 release 构建失败或显式生成 `release-unsigned.apk` 而不命名为可发布产物；`ci.yml`/`release.yml` 注入 secrets 并运行 `apksigner verify --print-certs` 校验非 debug 证书；`scripts/package_windows.ps1` 保持只打包有效 APK/明确提示未签名。
- **测试**：`test/tooling_config_test.dart` 增加“release 不得引用 debug signingConfig（除非显式 debug 变体）”静态断言；CI 增加签名验证步骤；在无 secrets 的 fork/PR 上只跑 debug/assemble 构建，不阻断贡献者。
- **验证**：在具备 keystore 的 CI 或本地执行 `flutter build apk --release` + `apksigner verify --print-certs`；确认 `release.yml` 未签名产物不会被发布。
- **回滚**：配置与 CI 改动；若发现签名配置错误，先停止发布而非回退 debug 签名发布。

### 1.4 阶段一验收门

- 270+ 新增测试全部通过（历史基线不能替代本次复跑）；
- 干净检出 CI 质量与五平台 job 通过，Android Release 证书验证通过；
- 手工在 Android 真机/模拟器验证 APK 安装升级一次（签名稳定时）；
- 输出提交 SHA、修改文件、测试/CI 结果、未解决项。

## 2. 阶段二：宠物与设置持久化一致性（P1-01、P1-02、P1-05、P1-06；P2-01、P2-06、P2-07）

### 2.1 统一原子写与恢复（M）

- 建议抽取最小共享工具（不重写主仓库）：原子 JSON 写（`.tmp` + flush + rename）、可选 `.bak` 轮转、读取失败回退/上抛语义；先给宠物仓库使用，可控后复用于玻璃设置；背景文件采用“旧文件转 `.bak`/原子替换，失败可恢复”，保留原扩展名并清理残留 `.tmp`。
- **P1-02**：`JsonFilePetRepository` 改原子写+备份+明确版本校验/迁移策略；保留文件名 `pet-companion.v1.json`（避免丢用户数据），文档说明文件名历史与内容 schema；`load` 区分“不存在”与“损坏/IO 错误”，损坏时尝试 `.bak`，仍失败向上抛。
- **P1-01**：`PetController._mutate` 保存成功后再替换 `_companion` 并通知（或失败精确回滚）；`initialize` 捕获异常时进入错误态/保持原文件不被 starter 覆盖，可提供“重置宠物”显式按钮；增加 `isLoading` 守卫禁止写入/读入竞态。
- **P2-06**：玻璃设置原子写 + 损坏时尝试 `.bak`/提示，不再静默全清；保持文件名不变避免迁移丢设置。
- **P2-07**：背景保存原子替换/备份 + 大小上限校验。
- **测试**：注入写失败/损坏/中断模拟的 fake repository 与文件系统测试；断言原文件字节保留、失败后内存状态与通知一致、重启恢复；`initialize` 竞态测试。
- **验证**：同阶段一全量检查；建议在 Windows/macOS 各跑一次文件替换测试（Windows rename 行为不同）；无真实设备要求但需平台 CI。

### 2.2 解除首页与宠物奖励耦合（M）

- **P1-05**：`_create`/`_edit` 不再把宠物奖励放在同一错误提示事务中；事件保存成功即返回成功，宠物奖励作为独立 best-effort 任务并在失败时给出非阻断提示（如“倒数日已保存，宠物奖励未发放，将重试”）；提供幂等补偿（如保存待发奖励事件/按事件 ID 去重）。
- **P2-01**：移除 `build` 中的 `_queueCompletedCountdownRewards` 副作用；改为事件变更/定时检查触发的显式异步方法，并由测试验证不丢奖励、不重复发、不产生未处理异常。
- **P1-06**：宠物 `_checkIn`/`_invite`/`_rename` 全部 try/catch 并显示 SnackBar；桌面浮层操作按钮加 `isLoading` 禁用；剪贴板失败处理不阻断或提示清楚。
- **测试**：widget 测试覆盖写失败 SnackBar、加载中按钮禁用、创建成功但宠物失败只提示奖励失败；单元测试奖励失败不重复/可重试。
- **验证**：全量检查；可运行现有 `app_test`。

### 2.3 阶段二验收门

- 宠物所有写操作失败后 UI、内存、磁盘三者一致；
- 原宠物/设置/背景文件损坏有恢复或错误提示，不被静默覆盖；
- 创建倒数日不因宠物失败出现假失败提示/重复事件；
- 全量测试通过并更新测试基线数字（仅在真实运行后更新 README/CHANGELOG/DEVELOPMENT）。

## 3. 阶段三：数据边界与导入健壮性（P1-07、P1-08、P1-09、P2-02、P2-03、P2-04、P2-05）

### 3.1 `.cdbak` 安全解析与事务边界（M/L）

- **P1-07**：把 ZIP 条目内容读取改为受限流式解压：先核对条目元数据路径/类型，再解压到累计计数缓冲；超过单条目/总上限立即中止，再创建 `Uint8List`；不依赖 `verify: true` 做 CRC（要么显式校验 CRC32，要么删除参数并更新文档/注释为 SHA-256 验证）；对 `readAsBytes` 前的文件大小先做 checks。
- **P2-02**：`_prepareTransaction` 失败清理本次 staging；`cleanupStagedArtifacts` 能访问本次 transactionId/dir。
- **P2-03**：把“旧资源删除/清理”与 JSON 提交边界划清：提交并验证后先清除/标记 journal，再删除旧资源；提交后的任何清理异常只产生 warning 并由孤儿扫描收尾，不再触发旧 JSON 回滚。补充状态机测试。
- **P2-04**：`FileCoverImageStore`/`MemoryCoverImageStore` 在构造强制 10 MB（或统一常量），所有入口校验；更新任何与文档不一致处。
- **P2-05**：普通 JSON 导入对受管目录外媒体路径给出明确策略（推荐预览阶段识别并默认阻止/清空 + 提示，或用户显式确认“保留本机路径”）；`.cdbak` 维持严格包内校验。
- **测试**：ZIP bomb/虚假 uncompressedSize、暂存失败残留、提交后注入异常、封面超限、外部媒体路径提示、损坏媒体 UI 退化；不写无验证价值的纯覆盖率测试。
- **验证**：全量检查 + Windows/Linux 文件系统测试；CI 五平台构建；用真实恶意样本人工验证不 OOM/不崩溃。

### 3.2 导入时区与 ID 一致性（M）

- **P1-08**：确定规范化策略：导入带偏移的定时时间统一转本地时间存储（或所有显示/日历统一 `.toLocal()`）；全天事件拒绝非零偏移或按日期段解析；检查 `occurrenceOn`/`effectiveTargetAt`/`_withDate` 与显示函数一致。加 `TZ=Asia/Shanghai`、`TZ=America/New_York` 测试运行（可在 `scripts/check.sh`/CI 添加矩阵步骤）。
- **P1-09**：统一事件 ID 校验函数，导入/导出/受管存储共用；限制标题（40 rune 上限? 与编辑器一致）、里程碑标签长度/非空；预览给出明确错误。注意兼容已有用户数据：旧数据中已有非法 ID 不应导致读取失败，仅对新增/导入严格或在编辑媒体时给出可操作提示/迁移。
- **测试**：正负偏移跨日、全天偏移、DST 时区回归；Unicode/空格/超长 ID；导入后加封面可保存；旧数据向后兼容。
- **验证**：全量检查；跨时区环境测试；`.cdbak`/JSON 导入导出往返测试。

### 3.3 阶段三验收门

- 所有负向样本被拒绝且原数据/资源保持完整；
- 新格式/校验规则向后兼容旧 JSON/schemaVersion1/旧 `.cdbak formatVersion 1`；
- 文档（ARCHITECTURE/PRIVACY/TROUBLESHOOTING/TEST）与实际一致；
- 独立提交并记录 SHA/测试/CI。

## 4. 阶段四：跨平台可用性与发布链路（P1-03、P1-04、P2-12、P2-15、P3-02、P3-04）

### 4.1 macOS 沙盒导出（S/M）

- **P1-03**：`macos/Runner/DebugProfile.entitlements` 与 `Release.entitlements` 增加 `com.apple.security.files.user-selected.read-write`；在 macOS 沙盒 Release/Profile 构建实测 JSON 与 `.cdbak` 导出保存到用户选择路径；若仍失败检查 `file_selector_macos` 权限流程（安全作用域书签/临时例外）。
- **验证**：必须在 macOS 上执行；不能只靠 CI 编译通过。若没有 macOS 环境，保持问题项 open，不标记完成。

### 4.2 移动端导出可达性（M）

- **P1-04**：设计统一导出落点接口：
  - Android：通过 `ACTION_CREATE_DOCUMENT`（SAF）让用户选择保存位置，或使用系统分享（`FileProvider` + `ACTION_SEND`）；
  - iOS：使用 `UIDocumentPickerViewController` 导出到“文件”或 `UIActivityViewController` 分享；
  - 私有目录仅作为无平台能力时的备选，并在 UI 明确说明如何取出（若无法取出，不要宣称“已导出成功可访问”）。
- 注意 `.cdbak` 与 JSON 两种格式、文件名/编码；需在 Android 真机/模拟器与 iOS 模拟器验证。
- **测试**：抽象接口 + mock 单测调用；原生侧手工验证或集成测试；不应只断言 SnackBar 文案。

### 4.3 发布工程 & 其他（M）

- **P2-12**：Windows 代码签名（如证书可用）+ Inno Setup 安装包签名；macOS universal（arm64+x64）构建、Developer ID 签名/公证；CI 增加 `flutter build ios --release --no-codesign` 编译验证；新增 macOS arm64 job；启用 GitHub Private vulnerability reporting 并更新 `SECURITY.md` 日期/渠道（核实生效后）。
- **P2-15**：`android/app/src/main/jniLibs/*.so` 来源/版本/许可证记录与仓库瘦身（LFS 或构建期下载校验）；更新 `COUNTDOWN_DAYS_SHOWCASE.pdf` 到最新真实截图/测试基线（仅在发布前或需要时）。
- **P3-02**：`AndroidPreviewAudioController` 处理 AudioFocus（请求/释放、音频焦点丢失暂停并通知上层），加单元/手工验证。
- **P3-03**：明确重复提示语义（扩大签名还是保留当前）；修改前需产品确认 `countdown_exchange.dart:532-539` 与对应测试。
- **验证**：真实签名/打包/安装验证；无证书时明确标注未签名预览，不虚假宣称正式发布。

## 5. 阶段五：性能与维护性（P2-08、P2-09、P2-10、P2-11、P2-13、P2-14、P3-01；按实测驱动）

1. **先测量**：按 `PERFORMANCE_REVIEW.md` 场景在目标设备 profile；记录首帧、50/200/1000 事件操作帧时间、`.cdbak` 10/50/200 MB 耗时与 RSS、玻璃开/关差异。没有基线数据不改架构。
2. **P2-08 封面同步 I/O**：把媒体可读性检查移出 `build`，按事件/媒体路径缓存异步结果，在编辑/导入/删除/启动清理时失效；确保首帧不阻塞。加 widget 测试验证重建期间不重复执行文件系统访问（可注入 checker）。
3. **P2-09 事件排序**：缓存 `events` 排序结果，按数据变更 + 时间桶失效；或预计算 status 避免比较器重复。测量前后差异后再合。
4. **P2-10 备份性能/内存**：逐步引入流式/后台 isolate，避免一次性多份全量复制；保持校验失败不提交的语义；限制/提示最大备份大小。
5. **P2-11 无障碍与视觉回归**：支持更大字体缩放（移除不必要的 1.2 clamp，至少关键正文不截断）、高对比度/粗体适配、补 Semantics/Tooltip、加关键页面 golden/guidelines 测试；跨平台至少人工截图对比记录。
6. **P2-13 巨型文件拆分**：仅在相邻模块有实际改动时进行小步抽取（如导出对话框 I/O 层、首页封面/状态组件），每步保持行为不变 + 测试通过；不做纯格式化大重构。
7. **P3-01 国际化**：评估是否需要英文；若需要引入 `flutter_localizations` 与 ARB 文案，逐步迁移，不做一次性替换全仓字符串。
8. **P2-14 测试基础设施**：补集成测试（启动 → 创建 → 重启持久化）、golden、性能基准脚本、时区矩阵；只在发现真实回归价值时添加，不刷数字。

## 6. 全局发布 Gate（建议写入 `docs/RELEASE_CHECKLIST.md` 的阻断标准）

发布正式 tag 前全部必须满足：

- [ ] P0-01/P0-02 已关闭；发布产物实际包含（或按决策明确不包含）内置音频，APK 证书非 debug。
- [ ] 全量测试在干净检出 + CI 环境通过（记录数量、日期、commit SHA），覆盖率门槛通过。
- [ ] `dart format` 无改动、`flutter analyze --fatal-infos --fatal-warnings` 通过。
- [ ] 五平台 CI 构建通过（macOS 至少 x64；如宣称支持 Apple Silicon 需 arm64/universal 验证；iOS Release 编译检查通过）；真实设备验证结果按 `PLATFORM_COMPATIBILITY.md` 模板如实记录，不用 CI 编译替代真机结论。
- [ ] macOS 导出、移动端导出在对应平台实测通过（P1-03/P1-04）。
- [ ] 数据导入导出：旧 JSON/schemaVersion 1/旧 `.cdbak` 向后兼容样本全部通过；故障恢复/回滚/损坏媒体场景通过。
- [ ] 版本号一致（pubspec/installer/CHANGELOG/tag），第三方许可证/资产来源材料完整，私密漏洞报告已启用。
- [ ] 审计遗留的 P1 均有“修复 + 回归测试”或“维护者明确接受的风险记录 + 发布说明披露”；不接受在发布说明中隐藏。

## 7. 风险与约束提醒

- 任何修改先检查 `git status` 与当前 HEAD；保留用户已有倒数数据；保留 `schemaVersion 1/2` 兼容与旧 JSON 导入导出；不得删除现有功能；不得擅自把旧数据转换成不可逆新格式。
- 各阶段独立提交（建议一个阶段一个或多个逻辑 commit，不混入无关格式化）。每阶段运行 format/analyze/test；涉及平台行为运行对应 CI/真机验证；每阶段汇报修改文件、测试数量与结果、CI 结果、未解决项与 commit SHA。
- **禁止**为了覆盖率数字编写无断言价值的测试，也禁止把未经执行的功能/平台结论写成“已完成/已验证”。本审计报告及路线图本身不修改任何产品行为。