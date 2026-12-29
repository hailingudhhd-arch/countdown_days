# 跨平台设计 Token 与适配口径

本文件把当前 UI 的视觉与布局参数收敛为可核对的设计 Token 清单。Flutter 端的实现是当前唯一可执行来源；HarmonyOS 原生工程仅复用了布局策略与基础视觉值，ArkUI 主题文件尚未建立完整 Token 映射，不能视为已实现全量设计系统。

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
| HarmonyOS 原生工程 | 仅基础 ArkUI 颜色，尚未建立全量 Token 文件 | 尚未接入窗口与折叠几何 | 源码级可行性，未经 SDK 编译 |

后续若扩充 HarmonyOS UI，应将本文件中的颜色、圆角、间距、断点与高度约束映射为独立 ArkUI Token 文件，并用契约测试与 Flutter 数值对拍；在此之前不得把 Flutter 的 Token 覆盖率写成 HarmonyOS 覆盖率。
