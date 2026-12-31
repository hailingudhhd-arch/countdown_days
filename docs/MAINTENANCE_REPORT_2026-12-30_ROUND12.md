# Countdown Days 第十二轮维护报告：工程稳定性专项第一批落地

日期：2026-12-30  
基线：`main` 分支 `26082ad`（第十一轮代码与报告已推送）。  
主题：按“架构收敛 → 跨端一致性 → 运行验证 → 长期稳定性”落实稳定专项：设备能力唯一快照与键盘约束、Debug/Profile 工程诊断中心页面、首次安装无音频默认路径、HarmonyOS 键盘适配、路线图重写。

> 结论先行：本轮把第八点中的“功能堆叠”停下，完成了可在 Linux 主机上验证的四块代码与文档交付：**设备能力快照统一消费（含软键盘单栏约束与宿主实际尺寸）、可复制 JSON 的工程诊断页面、自著 CC0 示例音频与缺失降级路径、HarmonyOS `keyboardInsetVp` 不再写死 0**。五平台真实运行、Wear OS 编译/模拟器、官方 HarmonyOS SDK/签名/真机、50k 真机 PSS/Dart Heap/Native Heap 与无障碍真机验收受当前环境限制仍为 `blocked`，下文明确区分已完成与未完成。

## 1. 统一设备能力仲裁与键盘约束

### 1.1 实现

- `lib/app/device_capability_snapshot.dart`
  - 快照新增 `padding`、`viewInsets`、`keyboardInset`（`max(0, viewInsets.bottom)`）、`softwareKeyboardVisible`（≥80dp）、`availableSize`；`toDiagnosticJson()` 输出 padding/viewInsets/availableSize/keyboardVisible/externalDisplayActive。
  - 仲裁前对 padding/viewInsets 做有限值与非负归一化；两者进入快照指纹，并新增 `CapabilityChangeKind.keyboardInset`；分类时键盘可见性或 inset 改变记为 `keyboardInset`，不再误记为 `windowResize`。
  - `DeviceCapabilityHost` 改为在 `LayoutBuilder` 中用**实际宿主盒尺寸**驱动快照，而不是只信任 MediaQuery。这修复了一个真实边界：当应用被嵌入窗口、分屏或测试 `setSurfaceSize` 约束到小于底层 Flutter View 的盒子时，旧路径会用过期 MediaQuery 尺寸误判成平板布局；新增回归测试锁定“宿主 320×640、MediaQuery 1200×900 时快照为 320×640 且布局为手机单栏”。
- `lib/app/adaptive_display_engine.dart`
  - `resolve(capabilitySnapshot: ...)` 直接路由到 `resolveFromSnapshot(snapshot)`，页面传入的原始 windowSize/viewInsets 不再覆盖快照。
  - `resolveFromSnapshot` 从唯一快照读取 windowSize/padding/viewInsets/textScale；`softwareKeyboardVisible` 为真时强制 `paneMode=single`，诊断 reason 为 `software-keyboard-visible-single-pane`；`AdaptiveDisplayPlan.toDiagnosticJson()` 新增 `reason`。
- `lib/features/countdowns/presentation/countdown_home_screen.dart`
  - 首页 build 优先读取 `DeviceCapabilitySnapshotScope.maybeOf(context)` 并 `resolveFromSnapshot`；快照缺失时才回退到带原始参数的 `resolve()`；每次 build 把最近能力快照与布局决策写入诊断中心。编辑页路由继续传同一快照。
- 测试覆盖：
  - 新增 `test/app/device_capability_keyboard_test.dart`（2 项）：1200×900 折叠基线双栏 → 键盘 inset 360 后快照键盘字段、可用高度、诊断 JSON；`resolveFromSnapshot` 强制单栏且原始窗口参数不能覆盖快照；tracker 打开/重复/关闭键盘 inset 只产生一次 `keyboardInset` 变更且重复值不递增 revision。
  - 扩展 `test/app/device_capability_host_test.dart`（由 1 项增至 3 项）：运行时旋转、键盘 inset 经 MediaQuery 传播至 Host/Scope、宿主实际盒尺寸优先于过期 MediaQuery。

### 1.2 边界与未完成

- 覆盖的是设备形态/布局决策入口；编辑页/数据弹窗中用于局部 `maxHeight` 的 `MediaQuery.sizeOf` 仍按自身弹层约束计算，不承担设备形态判断。
- 外接屏热插拔、自由窗口拖动、半折叠连续切换仍需第三阶段真实设备证据；当前只能证明纯逻辑/Widget 事件分类与去重正确。

## 2. 工程诊断中心（Debug / Profile）

### 2.1 实现

- `lib/app/performance_diagnostics.dart`
  - 新增 `_capabilitySnapshot`、`_layoutDecision`、`_startupMediaCheck`、`syncDiagnosticsProvider`、`memoryBreakdownProvider` 与 `recordLayoutObservation` / `recordStartupMediaCheck`。
  - `memoryBreakdown()` 分开输出 `rssBytes` / `pssBytes` / `dartHeapBytes` / `nativeHeapBytes`；主机无法取得后三项时 status 为 `host-rss-only` 并注明需真机/VM Service，绝不把 RSS 冒充分项内存。
  - `isEnabled` 现在允许 Debug 或 Profile 构建，但仍需 `--dart-define=COUNTDOWN_DIAGNOSTICS=true`（或测试 override）；Release 始终关闭且采样方法在任何分配前返回。
  - `snapshot()` 包含 `frames`、`widgetRebuilds`、`operations`、`imageCache`、`audio`、`memory.breakdown`、`deviceCapability`、`layoutDecision`、`startupMedia`、`sync`。
- 新增 `lib/app/performance_diagnostics_page.dart`
  - 仅 Debug/Profile 启用时展示采样内容；默认 2 秒 Timer 刷新（`refreshInterval` 可注入用于测试），AppBar 提供刷新与“复制 JSON 报告”；分区展示能力快照/布局决策、帧耗时、内存分项、Widget 重建/图片缓存/音频统计、操作耗时/同步队列/首次媒体检查，末尾可展开原始 JSON。Release/未开启时只显示门禁说明且不启动 Timer。
- 首页设置面板在诊断启用时显示“打开工程诊断中心”入口（key `open-performance-diagnostics`）。
- `lib/sync/wear_sync_binding.dart` 增加 `diagnosticsSnapshot()` 与请求数/冲突数/最近请求 base 计数；`lib/app/app.dart` 在初始化后注入 `syncDiagnosticsProvider` 并在 dispose 清理。
- `lib/features/countdowns/application/countdown_controller.dart` 为 `load`/`save`/`importEvents`/`importFullBackup` 写入操作耗时；`save` 仅在诊断启用时计时。
- 测试：
  - 新增 `test/app/performance_diagnostics_page_test.dart`（2 项）：禁用页无刷新/复制按钮且不采样；启用页渲染能力/布局/内存分项/同步/操作耗时并复制可解析 JSON（通过 mock `Clipboard.setData` 断言）。
  - 新增 `test/app/performance_diagnostics_integration_test.dart`（1 项）：控制器 load/save/import 操作被记录、`memory.breakdown` 主机状态为 `host-rss-only`、禁用后不写入观测。
  - 扩展 `test/sync/wear_sync_binding_test.dart`（1 项）：断言 requestCount/conflictCount/lastRequestedBaseRevision/revision/opLogCount。
  - 原 `test/app/performance_diagnostics_test.dart` 5 项继续通过。

### 2.2 限制

- 诊断页面的 Profile 模式门禁与真实 Profile 构建尚未在本机启动验证；当前仅通过单元/Widget 测试与静态门禁。
- PSS、Dart Heap、Native Heap 的真实数值仍需 Android/iOS 设备或 VM Service 接入，诊断中心只预留 provider 与展示契约。
- 同步诊断当前覆盖 Dart 手机侧 binding 计数，不包含 Wear 原生端传输队列回传。

## 3. 首次安装与无音频默认路径

### 3.1 实现

- 新增 `assets/audio/library/sample_chime.wav`：由 Python 标准库 `wave`/`math` 合成为 0.75 秒 E5→A5 衰减提示音（44.1 kHz、16-bit、单声道 PCM，66,194 字节），项目自著并按 CC0 1.0 贡献；`assets/licenses/AUDIO-NOTICES.md` 记录来源与许可。
- 重写 `lib/features/countdowns/presentation/bundled_sound_catalog.dart`：`BundledSoundOption` 增加从路径推导的 `extension`；当轮目录登记 `sample_chime.wav` 与一个可选旧曲目条目（Round22 已彻底移除该条目）；`resolveAvailableBundledSoundPaths()` 通过 `AssetManifest.loadFromAssetBundle` 过滤真实打包文件，任何异常返回空集，不抛出。
- 新增 `lib/app/startup_media_check.dart`：启动时计算可用内置路径、目录条目数与 `silentFallbackActive`；`main.dart` 在启动阶段执行并记录到诊断中心，不阻塞首帧、缺失文件不报错。
- `countdown_editor_screen.dart`：编辑页启动时异步刷新可用内置音频；选择器只展示真实打包项，计数改为“显示中 / 可用”；无可用内置音频时显示空状态提示（key `sound-picker-empty-message`），引导导入本地音频或静音运行；点选缺失项会被拦截并提示“当前构建未包含该内置音频，请改用本地导入”。
- 文档：README、`docs/DEVELOPMENT.md`、`docs/THIRD_PARTY_NOTICES.md` 与 `assets/licenses/AUDIO-NOTICES.md` 同步说明；`.gitignore` 只排除 `*.ogg`，`sample_chime.wav` 会被仓库与 `assets/audio/library/` 资源打包。
- 测试：
  - 重写 `test/features/countdowns/presentation/bundled_sound_catalog_test.dart`（3 项）：目录两项且路径唯一、sample RIFF/语义/`rootBundle` 加载、`resolveAvailableBundledSoundPaths` 真实 bundle 行为、可选旧曲目历史行为（Round22 已移除）、资源清单异常时降级为静音并测 `runStartupMediaCheck` JSON。
  - 更新 `test/app_test.dart` 内置音频玻璃选择器用例：按旧曲目文件是否存在动态断言可用数量与搜索计数（Round22 已移除该分支，固定 1 项）；sample 可选中且不显示旧“加载失败”提示。

### 3.2 限制

- 未在真实 Windows 安装包、Android/iOS 设备上验证 `AssetManifest` 打包结果；当前证据为 Flutter 测试资源包与代码路径。
- 当轮旧曲目文件不随 Git 仓库分发，测试曾按本地是否存在走不同分支；Round22 已删除该文件、目录条目与分支，测试固定校验仅示例提示音。

## 4. HarmonyOS 键盘适配

- `harmony_app/entry/src/main/ets/services/FoldableCapabilityService.ets`：`snapshot` 的 `keyboardInsetVp` 不再固定为 0；启动时注册 `window.on('keyboardHeightChange')`，停止时注销；`keyboardHeightChange` 回调值（px）按 density 换算优先，否则读取 `TYPE_KEYBOARD` 避让区高度。
- `harmony_app/entry/src/main/ets/domain/FoldableLayout.ets`：当键盘高度达到 `DesignTokens.keyboardVisibilityThreshold` 时，取消 rail 与详情面板（`useRail=false`、`showDetailPane=false`），面板数降为 1，reason 追加 `keyboard-visible-single-column`。
- `harmony_app/scripts/verify_project_layout.py`：静态检查新增 `keyboardHeightChange`、`TYPE_KEYBOARD`、`keyboard-visible-single-column`。
- 验证：`verify_project_layout.py` PASS；`run_openharmony_preflight.sh` 使用 OpenHarmony 5.0.3.135 公共 SDK 重新编译成功，产出未签名 `entry-default-unsigned.hap`（sha256 `9fbf066da61205786388e8be8e44b6b6ba69aaac1d88046707cca6b3f0add950`），`signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false`。
- 未完成：官方 HarmonyOS SDK 编译、HAP 签名安装、Stage 生命周期、通知权限、AVPlayer 音频焦点、折叠状态真机行为、`.cdbak` 双向导入导出与 Flutter/ArkTS 共用数据测试向量执行均仍阻塞。

## 5. 路线图与文档审计

- 重写 `ROADMAP.md`：从旧的按功能域罗列改为四阶段（架构收敛/跨端一致性/运行验证/长期稳定性），每项标注 已完成/进行中/阻塞/暂缓；末尾给出阶段退出条件。
- 对旧路线图的处置：
  - 已完成并归档、不再重复列待办：数据底座、JSON 导入导出与备份回滚、CI/依赖审计、文档/许可证、宠物基础能力等；
  - 新增/提升：统一设备能力唯一入口、键盘/宿主尺寸约束、诊断中心页面与内存分项、首次安装无音频路径、HarmonyOS 键盘适配、运行验收证据门禁；
  - 暂缓：标签/更多重复/年度热力图/事件历史/桌面小组件、玻璃实验室与材质预设、更多宠物内容、交互式恢复向导、横向新功能。
- 更新 `CHANGELOG.md`、`docs/PLATFORM_ACCEPTANCE.md`、`docs/DEVELOPMENT.md`、`README.md`、`docs/THIRD_PARTY_NOTICES.md`。

## 6. 本轮实际验证记录（Linux 主机）

| 检查 | 结果 |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool` | 通过，0 改动 |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| `flutter test --no-pub` | 通过，567 项：566 通过、1 项 Windows-only 跳过 |
| `python3 shared_contracts/scripts/verify_contracts.py` | PASS，9 valid / 8 invalid |
| `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS，12 checks |
| `node harmony_app/scripts/verify_compat_vectors.mjs` | PASS，13 checks |
| `node harmony_app/scripts/verify_contract_logic.mjs` | PASS |
| `node harmony_app/scripts/verify_design_tokens.mjs` | PASS，89 个数值 Token、4 主题 |
| `python3 tool/compat/run_compat_lab.py` | PASS，4 个语言侧通过 |
| `python3 harmony_app/scripts/verify_project_layout.py` | PASS（含新增键盘静态约束） |
| `bash harmony_app/scripts/run_openharmony_preflight.sh` | BUILD SUCCESSFUL；未签名 HAP，非官方/非真机验收 |
| `python3 tool/verification/runtime_evidence.py docs/evidence/runtime/host-vm-2026-12-30/manifest.json` | PASS `{'blocked': 5}` |

新增/修改代码与测试文件清单：`lib/app/{device_capability_snapshot,adaptive_display_engine,performance_diagnostics,performance_diagnostics_page,startup_media_check}.dart`、`lib/app/app.dart`、`lib/main.dart`、`lib/sync/wear_sync_binding.dart`、`lib/features/countdowns/application/countdown_controller.dart`、`lib/features/countdowns/presentation/{bundled_sound_catalog,countdown_editor_screen,countdown_home_screen}.dart`、`assets/audio/library/sample_chime.wav`、`assets/licenses/AUDIO-NOTICES.md`、`harmony_app/.../{FoldableLayout.ets,FoldableCapabilityService.ets}`、`harmony_app/scripts/verify_project_layout.py`、对应测试文件。

## 7. 尚未完成（需下一环境/后续轮次）

1. 五平台 L2/L3 真机或模拟器运行验收报告（Windows / Android / iOS / macOS / Linux），以及安装/升级/卸载、音频、文件权限、外接屏/自由窗口真实行为。
2. Wear OS：Gradle 编译、圆屏/方屏模拟器、表冠/触摸、离线缓存、手机-手表真实配对与同步冲突实测。
3. HarmonyOS 官方 SDK 编译、签名安装、通知/音频焦点/折叠/`.cdbak` 双向执行。
4. 50k 真机 PSS / Dart Heap / Native Heap 资源曲线与长时间运行、资源释放实测。
5. 无障碍全页面 1.3 倍以上字体、屏幕阅读器语义、键盘全程操作、高对比/减少动画与低端设备帧率/功耗真机验收。
6. 诊断页面 Profile 构建实机启动验证与 VM Service 真机内存分项接入。
