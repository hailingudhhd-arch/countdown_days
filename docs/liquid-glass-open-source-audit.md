# 液态玻璃开源界面调研与适配记录

> **历史记录（2026-12-25 基线）**：文中“早期内置音频曲库”“当时全量测试结果”等属于当时状态。当前内置音频仅为随仓库的 CC0 `sample_chime.wav` 示例提示音（Round22 已彻底移除早期曲库），当前测试/CI 基线见 [TEST_REPORT.md](TEST_REPORT.md)。

日期：2026-12-25  
范围：在 GitHub 上检索 Apple Liquid Glass 相关仓库，筛选适合 `倒数日`（Flutter 3.47.1 / Windows Skia，兼容 Android、Linux、macOS、iOS）的设计与实现，并记录实际落地的界面改动、许可边界与验证方式。

## 调研规模与筛选原则

当日 GitHub Search API 的结果量：`liquid glass` 约 12,393 个仓库，`apple liquid glass` 约 1,353 个，`liquid glass flutter` 约 346 个，`topic:liquid-glass` 约 3,405 个。数量过大，逐仓安装既不现实也会引入重复折射层；本次按以下标准筛选：

1. **许可证清晰**：优先 MIT / Apache-2.0，排除无许可证或 `NOASSERTION` 仓库的代码复用。
2. **与 Flutter + Windows 兼容**：不引入第二套 GPU 着色器/折射管线，避免 Windows Skia 兼容风险与双份内存开销。
3. **设计价值**：重点吸收排版层级、配色 token、玻璃高光、按压弹簧反馈和卡片信息组织方式。
4. **已有能力不重复造轮子**：主光学核心继续使用仓库内已适配的 `sdegenaar/liquid_glass_widgets` 1.8.1。

## 重点仓库评估

星标为调研时约数，会随时间变化。

| 仓库 | 规模 | 许可证 | 处理方式 |
|---|---|---:|---|
| [sdegenaar/liquid_glass_widgets](https://github.com/sdegenaar/liquid_glass_widgets) | 992★ | MIT | **已使用**：仓库内置 1.8.1 主光学核心（SDF、法线、折射、色散、Fresnel、高光、按压动效），本次不升级、不替换。 |
| [chrisbanes/haze](https://github.com/chrisbanes/haze) | — | Apache-2.0 | **已适配**：边缘 shader 折射，保留 `assets/licenses/HAZE-APACHE-2.0.txt` 与 notices。 |
| [AhmeedGamil/liquid_glass_easy](https://github.com/AhmeedGamil/liquid_glass_easy) | 161★ | MIT | **已适配**：Snell / 有限肩部折射，保留许可与 notices。 |
| [anuero/LiquidGlass](https://github.com/anuero/LiquidGlass) | — | MIT | **已适配**：高光层，保留许可与 notices。 |
| [seunghan91/ios27-design-system](https://github.com/seunghan91/ios27-design-system) | 49★ | MIT | **设计参考**：iOS 27 风格排版层级、圆角分级（large/medium/small）、玻璃材质与系统配色 token；据此整理 `lib/app/liquid_glass_design.dart`。 |
| [bilalgursen/liquid-glass](https://github.com/bilalgursen/liquid-glass) | 8,050★ | MIT | **设计参考**：按钮透镜、弹簧回弹与光线动效思路；据此重写本项目的 `JellyButton`，使用 Flutter 原生 `SpringSimulation`，未复制其 WebGL 代码。 |
| [rdev/liquid-glass-react](https://github.com/rdev/liquid-glass-react) | 7,019★ | MIT | **设计参考**：玻璃高光与浮层层次，用于卡片高光、顶部控件与主按钮氛围光。 |
| [bilalgursen/liquid-glass](https://github.com/bilalgursen/liquid-glass) 等 Web/React 实现 | 2k–8k★ | MIT/Apache-2.0 | 仅作视觉参考；未引入 JS/TS 依赖。 |
| [Kyant0/AndroidLiquidGlass](https://github.com/Kyant0/AndroidLiquidGlass) | 5,289★ | Apache-2.0 | 仅作 Compose 侧视觉参考。 |
| [whynotmake-it/flutter_liquid_glass](https://github.com/whynotmake-it/flutter_liquid_glass) | 468★ | Apache-2.0 | **评估后不接入**：与现有光学核心重复，会叠加第二套 shader 与 GPU 开销。 |
| [renancaraujo/liquido](https://github.com/renancaraujo/liquido) | 200★ | MPL-2.0 | **评估后不接入**：README 标注 experimental、仅 Impeller，不适合当前 Windows Skia 主路径。 |
| [PlugFox/g1455](https://github.com/PlugFox/g1455) | 50★ | MIT | 已评估，成本优先折射方案；暂不替换现有主核心。 |
| [shayann07/liquidglass](https://github.com/shayann07/liquidglass) | 40★ | Apache-2.0 | 已评估，多栈测量与触控响应思路；暂不引入。 |
| [berkaycatak/adaptive_platform_ui](https://github.com/berkaycatak/adaptive_platform_ui) | 287★ | MIT | 已评估，偏原生 iOS 组件，桌面端收益有限。 |
| [colbymaloy/flutter_liquid_glass](https://github.com/colbymaloy/flutter_liquid_glass) | 98★ | 无许可证 | **不采用**：许可不明确。 |
| [DnV1eX/LiquidGlassKit](https://github.com/DnV1eX/LiquidGlassKit) | 499★ | 无许可证 | **不采用**：许可不明确。 |
| [0kzh/glisse](https://github.com/0kzh/glisse)、[AndrewPrifer/liquid-dom](https://github.com/AndrewPrifer/liquid-dom)、[dashersw/liquid-glass-js](https://github.com/dashersw/liquid-glass-js)、[callstack/liquid-glass](https://github.com/callstack/liquid-glass)、[skydoves/Cloudy](https://github.com/skydoves/Cloudy)、[shuding/liquid-glass](https://github.com/shuding/liquid-glass)、[iyinchao/liquid-glass-studio](https://github.com/iyinchao/liquid-glass-studio)、[samasante/liquid-glass](https://github.com/samasante/liquid-glass)、[Glass-HQ/liquid-glass](https://github.com/Glass-HQ/liquid-glass) | 657–2,633★ | MIT/Apache-2.0 | 仅作光感、边缘高光和布局节奏的视觉参考。 |

> 结论：GitHub 上不存在可直接拼装成 Windows Flutter 应用的“全套高星液态玻璃 UI 包”。最稳妥的方案是保留已经验证的主光学核心，把其余高星项目的**设计系统与交互手感**提炼成本项目自己的组件和 token。

## 本次实际落地的界面改动

### 1. 新的视觉 token 与界面主题

新增 [`lib/app/liquid_glass_design.dart`](../lib/app/liquid_glass_design.dart)：

- 统一页面最大阅读宽度 `760`、卡片圆角 `30`、按压/悬停时长等设计常量。
- `GlassVisualTheme`：4 套主题——**极光**（紫粉，默认）、**海湾**（清透天蓝）、**落日**（暖橙琥珀）、**薄荷**（森林青绿）；每套都有自己的种子色与 app-icon 渐变。
- `CardToneMode`：**多彩** / **清透**，控制卡片事件色光晕与染色强度。
- `GlassCardDensity`：**舒展** / **紧凑**，控制卡片内边距、间距、字号与波纹高度。
- `GlassBrandBadge`：渐变徽章 + 高光层 + 柔和色光晕，用于顶部品牌标识和空状态。

### 2. 首页重构

- **自定义玻璃顶栏**：品牌渐变徽章、“倒数日”标题、动态副标题（“N 个期待，正在悄悄靠近” / 窄屏自动精简），右侧宠物与设置玻璃按钮。
- **宽屏居中呼吸列**：内容最大宽度 760，超宽窗口不再把卡片拉成整屏长条；窄屏自动铺满。
- **倒计时卡片重构**：
  - emoji 从普通文字块变为渐变渐变徽章；
  - 标题改为更紧凑的大字重标题 + chevron，不再被关在空荡的胶囊里；
  - 日期与重复规则变成轻量 soft-pill 元数据；
  - pinned / 播放声音 / 更多操作保留玻璃胶囊与原有测试 key；
  - 倒计时大数字使用加深的 `accentInk`，在浅色清透玻璃上保持对比度；
  - 宽卡片（内宽 ≥ 430）把徽章、标题、元数据和操作放在同一行；窄屏自动换成两行，避免挤压和重叠；
  - 默认封面背景增加第三颗色光球，并把渐变与光球强度提升约 1.5 倍，保持随玻璃透明度渐隐的规则。
- **主操作按钮**：`新建倒数日` 从右下角半透明玻璃改成底部居中的渐变 CTA（渐变随界面主题切换，带白色高光边与柔和投影）；保留 `create-countdown` 键在 `FloatingActionButton` 上。
- **空状态**：改为一张居中的液态玻璃大卡片，带主题渐变徽章、说明和渐变主按钮。
- **主题切换**：`MaterialApp.theme` 按当前 `GlassVisualTheme` 取缓存主题；切换立即生效，不重新创建重复 `ThemeData`。

### 3. 按钮回弹动效

重写 [`lib/app/jelly_button.dart`](../lib/app/jelly_button.dart)：

- 保留上游 `GlassPressMotion` 的光学压力响应；
- 外层增加可中断的 `Listener` + `AnimationController`：
  - 按下：95 ms 收缩到 `0.92`（卡片内标题可按 `0.97`）；
  - 松开：用 `SpringSimulation`（`mass 0.72`、`stiffness 430`、阻尼比 `0.40`）从当前值回弹到 `1.0`，带轻微过冲；
  - 支持连续点击打断、指针取消、拖动离开，但永不拦截子控件手势；
  - 系统“减少动画”开启时自动停用；
  - 设置里新增“按钮回弹动效”开关，关闭后所有 `JellyButton` 立即恢复静止。
- 覆盖首页、卡片、弹窗菜单、设置、编辑页等全部 47 处 `JellyButton` 调用。

### 4. 设置里的可切换入口

在原有液态玻璃设置底部新增“界面风格”区域，所有选项持久化到 `glass-settings.v1.json` 并在下次启动恢复：

| 入口 | 选项 | 持久化字段 |
|---|---|---|
| 界面主题 | 极光 / 海湾 / 落日 / 薄荷 | `visualTheme` |
| 卡片色调 | 多彩 / 清透 | `cardToneMode` |
| 卡片密度 | 舒展 / 紧凑 | `cardDensity` |
| 按钮回弹动效 | 开 / 关 | `buttonBounceEnabled` |

### 4.1 内置开源背景图库（2026-12-26）

设置面板新增“背景图库”横向画廊，内置 **14 张**来自高星 GitHub 壁纸仓库的预设背景，点击缩略图即可立即切换；保留原有“选择照片”自定义上传与“恢复默认”按钮。背景优先级为：自定义照片 > 预设背景 > 内置默认照片，选择写入 `backgroundPresetId` / `backgroundPath` 并在下次启动恢复。

| 来源仓库 | 调研时星标 | 许可证 | 内置张数 | 应用内名称 |
|---|---|---|---|---|
| [D3Ext/aesthetic-wallpapers](https://github.com/D3Ext/aesthetic-wallpapers) | 约 3,754 ★ | MIT | 4 | 极光波谷、月夜雪山、暮色湖面、林间旅人 |
| [linuxdotexe/nordic-wallpapers](https://github.com/linuxdotexe/nordic-wallpapers) | 约 1,907 ★ | MIT | 4 | 彩岩海岸、冰川蓝湖、浅雾流体、沙丘微光 |
| [rose-pine/wallpapers](https://github.com/rose-pine/wallpapers) | 约 607 ★ | CC0-1.0 | 3 | 几何星屑、留白点阵、云上塔影 |
| [dracula/wallpaper](https://github.com/dracula/wallpaper) | 约 450 ★ | MIT | 3 | 紫夜山影、粉雾流体、星环旅途 |

- 图片统一压缩为最长边 ≤ 1920 px 的 JPEG（质量 86），14 张合计约 1.8 MB，位图文件位于 `assets/images/backgrounds/`。
- 4 份原始许可证全文与逐图来源、原始路径、未采用仓库说明见 `assets/licenses/BACKGROUNDS-NOTICES.md` 及 `assets/licenses/` 下对应 `.txt` 文件。
- 新增 `lib/app/background_catalog.dart` 作为唯一的预设目录与来源元数据；新增 `test/app/background_presets_test.dart` 验证目录资源完整性、设置持久化与 UI 切换。
- 调研时排除 `dharmx/walls`（9,794 ★，无许可证）、`SniperGER/iOS-Wallpapers`（1,882 ★，无许可证且含 Apple 版权素材）、`AngelJumbo/gruvbox-wallpapers`（1,321 ★，无许可证）、`niumoo/bing-wallpaper`（3,935 ★，Apache-2.0 但图片来自 Bing，图片再分发许可不明）。

原有透明度、透镜折射强度、液态玻璃折射、Windows 高性能 GPU 后端、开机自启动、自定义背景、音乐律动条等入口全部保留，且未改变顶部透明度滑杆的位置，避免破坏既有操作路径。

### 5. 许可与合规

- 本次**没有**直接复制上述参考仓库的源代码或资源文件；新代码为本项目原创实现，仅参考通用设计理念、排版比例与弹簧参数思路。
- 已内置的第三方光学代码继续沿用 `third_party/liquid_glass/THIRD_PARTY_NOTICES.md` 与 `assets/licenses/` 下的原始许可证与 notices，未删除、未替换、未修改许可声明。
- 后续如直接移植某仓库的实质性代码，必须同时补充对应 LICENSE / NOTICE 并更新 `THIRD_PARTY_NOTICES.md`。

## 验证

- `flutter analyze`：无问题。
- 新增 `test/app/appearance_settings_test.dart`：验证设置面板内主题、卡片色调、卡片密度、按钮回弹开关可切换并写入存储。
- `test/app/glass_settings_test.dart`：补充 JSON 与内存存储的新字段读写、默认值、迁移断言。
- 全量 `flutter test`：除仓库按设计不打包 早期内置曲目 `.ogg` 导致的 2 个既有失败外，其余测试全部通过。
- Windows `flutter build windows --debug`：构建成功；真机启动后截图检查新版首页与设置面板。