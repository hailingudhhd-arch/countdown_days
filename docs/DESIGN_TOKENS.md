# 跨平台设计 Token 与适配口径

本文件把当前 UI 的视觉与布局参数收敛为可核对的设计 Token 清单。Flutter 端的实现是当前唯一可执行来源；第九轮新增机器可读契约 `shared_contracts/contracts/design-tokens.json` 与 HarmonyOS ArkTS 映射 `harmony_app/entry/src/main/ets/theme/DesignTokens.ets`，并通过脚本与 Flutter 侧测试做数值对拍。对拍只证明数值一致，不代表 ArkUI 视觉或真机验收完成。

## 1. 来源文件

| Token 域 | Flutter 真源 | 说明 |
|---|---|---|
| 颜色主题与组件形状 | `lib/app/liquid_glass_design.dart`（`GlassVisualTheme`、`GlassDesign`）、`lib/app/app_theme.dart` | 4 套主题、圆角/间距/品牌渐变/动效时长 |
| 卡片色调与密度 | `lib/app/liquid_glass_design.dart`（`CardToneMode`、`GlassCardDensity`） | 多彩/清透、舒展/紧凑，持久化在 `glass-settings.v1.json` |
| 响应式断点与高度约束 | `lib/app/responsive_layout.dart`（`AppBreakpoints`、`ResponsiveLayout`） | 所有页面共用，不在页面内另写宽度判断 |
| 折叠能力与面板限制 | `lib/app/foldable_capability.dart` | 由 `DisplayFeature` 几何推导，不写死设备分辨率 |
| 页面转场与文字过渡 | `lib/app/glass_motion.dart` | 桌面/无障碍减少动画路径 |
| 状态色与字体基准 | `lib/app/app_theme.dart` 的 `ColorScheme.fromSeed` 与 `AppBarTheme` | 组件文字继承 Material 3 排版 |

## 2. 颜色 Token

| Token | 值 | 用途 |
|---|---|---|
| `theme.aurora.seed` | `#6558F5` | 极光主题种子色 |
| `theme.aurora.gradient` | `#6558F5 → #9A6BFF → #FF8DB8`（0/0.52/1） | 品牌徽章、主行动按钮、空态 |
| `theme.ocean.seed` | `#0077D9` | 海湾主题种子色 |
| `theme.ocean.gradient` | `#0068C9 → #27A8FF → #7BE8F2`（0/0.54/1） | 同上，海湾配色 |
| `theme.sunset.seed` | `#D95F2B` | 落日主题种子色 |
| `theme.sunset.gradient` | `#E2552B → #FF914D → #FFD36E`（0/0.55/1） | 同上，落日配色 |
| `theme.mint.seed` | `#008F70` | 薄荷主题种子色 |
| `theme.mint.gradient` | `#008A6C → #2AC7A0 → #B6F2D9`（0/0.55/1） | 同上，薄荷配色 |
| `brand.highlight` | `#66FFFFFF → #00FFFFFF`（顶 → 底） | 玻璃顶部高光叠加 |
| `card.tone` | `vivid`（多彩）/ `clear`（清透） | 事件色光晕强度 |
| `countdown.ink` | 事件色向 `scheme.onSurface` 线性插值 32% | 保证大数字在清透玻璃上的对比度 |

色彩由 `ColorScheme.fromSeed` 派生语义色，不在页面直接散落十六进制值；事件自身颜色由用户数据 `colorValue` 提供。

## 3. 形状、间距与排版 Token

| Token | 值 |
|---|---|
| `radius.pill` | `999` |
| `radius.header` | `30` |
| `radius.card` | `30`（Material Card 基线 24） |
| `radius.badge` | `15` |
| `radius.dialog` | `28` |
| `radius.bottomSheet` | 顶部 `30` |
| `radius.listTile` / `popupMenu` | `20` |
| `radius.snackBar` | `18` |
| `spacing.pageHorizontal` | `20` |
| `spacing.card` | `16` 四边 |
| `content.maxWidth` | `760`（手机单列；宽屏内容由 `responsive_layout.dart` 的 `detailPaneWidth` 与 `contentMaxWidth=1720` 约束） |
| `typography.appBarTitle` | `22 / w800 / letterSpacing -0.4` |
| `typography.bodyBase` | Material 3 默认正文，跟随系统文字缩放；`textScale` 参与布局计算 |
| `tap.targetMin` | Material 最小触控目标（48dp，主题与控件默认值） |

## 4. 动效 Token

| Token | 值 | 说明 |
|---|---|---|
| `motion.pageForward` | `240ms`，`Curves.easeOutCubic` | 桌面转场位移 `0.018` 归一化高度 + 淡入 |
| `motion.pageReverse` | `200ms` | 反向转场 |
| `motion.countdownSwitch` | `180ms` 正向 / `140ms` 反向 | 数字切换只过渡显示层，不插值真实时间 |
| `motion.press` | `140ms` | 果冻按钮按压 |
| `motion.hover` | `180ms` | 悬停反馈 |
| `motion.reduceMotion` | `MediaQuery.disableAnimations` 或 `accessibleNavigation` | 为真时跳过转场与文字过渡 |

## 5. 响应式断点 Token

### 宽度基线（dp）

| Token | 值 | 结果 |
|---|---:|---|
| `compactTabletMinWidth` | 600 | `>=600` 进入平板/桌面 Presentation |
| `tabletMinWidth` | 840 | `>=840` 可显示三栏首页与常驻详情 |
| `desktopMinWidth` | 1200 | 桌面布局类 |
| `eventGridMinWidth` | 1360 | 列表可切换双列网格 |

### 高度与可用空间约束（dp）

| 能力 | 最小窗口高 | 最小可用内容高 |
|---|---:|---:|
| 多栏首页（含常驻详情） | 560 | 460 |
| 分栏日历 | 480 | 360 |
| 桌面双列事件网格 | 620 | 480 |
| 编辑器侧边面板 | 492 | 420 |
| 展开导航栏（标签常显）可用高度 | 520（可用高度） | — |
| 头部 / 手机底部导航估算 | 72 | 80 |
| 键盘可见阈值（`viewInsets.bottom`） | 80 | — |

`availableHeight = 窗口高 - 安全区 padding - 键盘占用`；`availableContentHeight = availableHeight - 头部 72 - 手机底部导航 80`。任何一项不满足时，多栏首页自动退回单内容列、日历上下堆叠、编辑器改用独立页；宽度单独不能强制密集布局。横屏手机 844×390 与 667×375 因此保留 `NavigationRail` 但只显示单列内容。

折叠设备的 `foldPanelLimit` 在以上宽度/高度结果之上取最小值：双面板最多 2 列、单内屏最多 1 列；普通设备该值为空，不进入折叠逻辑。

## 6. 跨端对齐状态

| 平台 | 颜色/形状/动效 Token | 响应式/折叠 | 备注 |
|---|---|---|---|
| Flutter（Android/iOS/Windows/Linux/macOS） | 已实现 | 宽度+高度+键盘+折叠能力层已实现 | 真机视觉与帧时间仍待验收 |
| HarmonyOS 原生工程 | 数值 Token 已映射到 `DesignTokens.ets`（35 数值 + 4 主题 + 标题字重/品牌高光），与 `design-tokens.json` / Flutter 数值对拍通过 | 已接入 ArkTS 折叠窗口回调与 `FoldableLayoutPlanner`；ArkUI 首页按计划使用 rail/详情/折痕间距 | OpenHarmony 5.0.3 公共 SDK 编译出未签名 HAP；**未用官方 HarmonyOS SDK、未签名、未装设备、无真机视觉验收** |

### 6.1 第九轮新增机器契约与对拍

- 真源文件仍为 Flutter `lib/app/liquid_glass_design.dart` 与 `lib/app/responsive_layout.dart`；`shared_contracts/contracts/design-tokens.json` 是跨端只读镜像（圆角 8 项、间距 2 项、排版 2 项、响应式断点 16 项、动效 6 项，共 35 个数值 Token；4 套主题色值与 stops；`brandHighlight`）。
- `harmony_app/entry/src/main/ets/theme/DesignTokens.ets` 以 ArkTS 常量保存同一组数值，供 `pages/Index.ets` 使用。
- `node harmony_app/scripts/verify_design_tokens.mjs` 对拍 JSON 与 ArkTS 常量，当前输出 `PASS design token parity: 35 numeric tokens, 4 themes`。
- `test/contracts/design_tokens_contract_test.dart`（3 项）对拍 JSON 与 Flutter `GlassDesign` / `AppBreakpoints` / `GlassVisualTheme`，随全量测试通过。
- 未完成：ArkUI 实际渲染的字体、圆角、间距、动效视觉检查与截图；HarmonyOS 官方 SDK 编译；真机/模拟器验收。设计 Token 保留各平台原生交互特征，不要求 Compose/ArkUI 控件外观逐像素复制 Material。

## 10. 第十轮设备形态 Token 与 Liquid Glass 降级

机器可读契约新增两段：`deviceProfiles` 与 `liquidGlassFallback`（`shared_contracts/contracts/design-tokens.json`），Flutter 映射在 `lib/app/device_design_tokens.dart`，并由 `test/app/design_tokens_device_test.dart` 做数值对拍。

### 10.1 设备形态配置（不含品牌/固定分辨率）

| 配置 | 页面左右边距 | 内容最大宽 | 卡片圆角 | 玻璃档位 |
| --- | ---: | ---: | ---: | --- |
| `standard` 普通直板 | 20 | 1720 | 30 | high |
| `wideSlabPortrait` 阔直板竖屏 | 16 | 460 | 26 | balanced |
| `wideSlabLandscape` 阔直板横屏 | 14 | 760 | 24 | balanced |
| `largeDisplay` 平板/大折叠/三折叠 | 20 | 1720 | 30 | high |
| `wear` 独立手表 | 方屏 15 / 圆屏按 `WearLayoutPolicy` 计算 | 320 | 22 | none（无模糊、无折射、纯平 OLED） |

手表标题/正文 Token：`titleSizeSp=18`、`bodySizeSp=14`、`usesFlatOled=true`、`usesBlur=false`；圆屏上下安全边距由 `WearLayoutPolicy` 依逻辑尺寸计算（不写死分辨率）。

### 10.2 Liquid Glass 性能降级

| 档位 | shader | 模糊倍率 | 阴影层 | 动效倍率 | 填充透明率 | 适用 |
| --- | --- | ---: | ---: | ---: | ---: | --- |
| `high` | 开 | 1.0 | 2 | 1.0 | 0 | 默认/高性能设备 |
| `balanced` | 开 | 0.65 | 1 | 0.85 | 0 | 中端设备（内存/核心数低于 shader 阈值） |
| `low` | 关 | 0 | 0 | 0 | 0.94 | 低性能设备、低电量/省电模式、系统 `disableAnimations` 或显式降级 |

阈值：shader 建议内存 ≥6144 MB 且核心 ≥6；低于 3072 MB 或核心 <4 直接进入 `low`。`LiquidGlassBackdrop.forceReducedEffects` 或 `MediaQuery.disableAnimations` 触发降级；降级时 `LiquidGlassScope.reducedEffects=true`，采样折射与 `BackdropFilter` 均不创建，只保留着色表面。该策略不改变原有高配设备的默认玻璃外观；手表应用完全不使用该玻璃体系，采用独立 `WearColors`/扁平视觉语言。

> 数值对拍与强制降级 Widget 测试只证明策略与代码路径；低端真机上的实际帧率、功耗与可读性仍按 `docs/PLATFORM_ACCEPTANCE.md` 第 9 节 VIS10-01 验收。

## 10. 第十一轮：统一设计 Token v2（tokenSetRevision 2）

- 机器可读真源：`shared_contracts/contracts/design-tokens.json`（`tokenSetRevision: 2`），Flutter 消费层新增 `lib/app/unified_design_tokens.dart`。
- 新增域：
  - `spacingScale`：4 / 8 / 12 / 16 / 24 / 32。
  - `typographyScale`：display / headline / title / subtitle / body / caption / overline（字号、行高、字重、字距）。
  - `elevation`：none / low / card / dialog / wear / scrimAlpha（手表恒为平铺无阴影）。
  - `motionCurves`：standard / emphasized / exit / linear 曲线与 spring 参数；既有 ms 时长保留。
  - `accessibility`：高对比（描边 2、对比度 7、scrim 0.64、关闭玻璃）、减少动态（时长缩放 0.01、禁用视差与 shader 动效、仅交叉淡入）、字体缩放范围 0.85–2.0、最小触控目标 48（Wear 40）。
  - `deviceProfiles` 增补 shadowTier / motionCurve / minimumTouchTarget。
- 平台映射：HarmonyOS `DesignTokens.ets` 同步常量，`verify_design_tokens.mjs` 校验 89 个数值 Token 与 4 组 motion curve 数组；所有平台共享语义名，但渲染保持原生（Material / ArkUI / Wear 平铺 OLED）。
- 兼容性对拍：`design-tokens` 进入 `shared_contracts/fixtures/compat/vectors.json`；整数值浮点（如 `7.0`）统一写成整数，避免 Python/JS canonical JSON 分歧。
- 限制：数值一致不等于视觉验收；真机字体缩放、高对比主题、减少动态效果与截图差异检测仍未完成。
