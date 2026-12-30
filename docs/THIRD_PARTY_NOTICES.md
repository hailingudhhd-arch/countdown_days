# 第三方开源组件与素材说明

本项目按原许可证使用以下第三方组件与素材。完整许可证文本保留在各依赖包或 `assets/licenses/`、`third_party/` 目录中。本文件仅作汇总，不替代原许可证。

核验基线（2026-12-26）：已对照 `pubspec.yaml`、`pubspec.lock` 与 `flutter pub deps --style=compact --no-dev` 核对直接运行时依赖；Flutter SDK 及其传递依赖的许可证由 Flutter 工具链随发布包通过 `NOTICES` 汇总。

## 运行时依赖

| 组件 | 版本 / 位置 | 用途 | 许可证 |
|---|---|---|---|
| `flutter`、`flutter_localizations` | Flutter SDK `3.47.1` / Dart `3.13.1` | UI 框架与本地化（`MaterialLocalizations`、中文日期/文案） | BSD-3-Clause，以 Flutter SDK 内 `LICENSE` 与发布包 `NOTICES` 为准 |
| `liquid_glass_widgets` | `third_party/liquid_glass_widgets`（上游 1.8.1，固定 commit） | 液态玻璃 SDF、折射、色散、Fresnel 与高光核心 | MIT，许可证见 `third_party/liquid_glass_widgets/LICENSE` |
| `media_kit` | `^1.2.6` | 跨平台音频解码与播放 | MIT |
| `media_kit_libs_audio` | `^1.0.7` | 音频平台原生库 | MIT |
| `file_selector` | `^1.1.0` | 系统文件选择与保存 | BSD-3-Clause |
| `launch_at_startup` | `^0.5.1` | Windows 开机自启动 | MIT |
| `crypto` | `^3.0.7` | 事件存储与完整备份的 SHA-256 校验 | BSD-3-Clause |
| `archive` | `^4.1.0` | `.cdbak` 完整备份 ZIP 容器的打包与解包（原为 `media_kit` 传递依赖，现直接依赖） | MIT |

## 开发依赖

| 组件 | 版本 | 用途 | 许可证 |
|---|---|---|---|
| `flutter_lints` | `^6.0.0` | 静态检查规则 | BSD-3-Clause |

Flutter SDK 及其传递依赖的许可证由 Flutter 工具链管理，发布包中已按 Flutter 默认方式附带 `NOTICES` 汇总。

## 本地适配包

| 目录 | 说明 | 许可证 |
|---|---|---|
| `third_party/liquid_glass_widgets/` | 锁定版本的液态玻璃控件与着色器；适配说明见其中 `COUNTDOWN_ADAPTATION.md` | MIT |
| `third_party/liquid_glass/` | 上游玻璃组件通知汇总 | 见其中 `THIRD_PARTY_NOTICES.md` |
| `third_party/media_kit_libs_android_audio/` | Android 预览用的平台音频桥接覆盖，避免构建时下载原生 jar；仅保留 Flutter 插件注册与 `MediaPlayer` 桥接，不包含 libmpv 二进制；衍生自 `media_kit_libs_android_audio 1.3.8` | MIT，许可证见 `third_party/media_kit_libs_android_audio/LICENSE` |

## 着色器与液态玻璃光学素材

`shaders/` 下与本项目液态玻璃相关的上游适配均保留许可证声明；下表前四项许可证文本由 `lib/app/liquid_glass_sampled.dart` 的 `registerLiquidGlassLicenses()` 注册到 Flutter LicenseRegistry，vendored 源码许可证随 `third_party/` 源码保留：

| 文件 | 上游来源 | 许可证 / 文本 |
|---|---|---|
| `shaders/liquid_glass_core.glsl`、`shaders/liquid_glass.frag` | 项目内 SDF / Snell / Fresnel / 高光组合；结合下列上游实现 | 项目 MIT；上游声明汇总见 `third_party/liquid_glass/THIRD_PARTY_NOTICES.md` |
| `shaders/haze_edge_refraction.glsl` | `chrisbanes/haze`（commit `84ec8030…`）边缘折射配置移植为 GLSL | Apache-2.0，`assets/licenses/HAZE-APACHE-2.0.txt` |
| `shaders/easy_edge_refraction.glsl` | `AhmeedGamil/liquid_glass_easy`（commit `36e6bcf8…`）折射位置函数适配 | MIT，`assets/licenses/LIQUID-GLASS-EASY-MIT.txt` |
| `shaders/anuero_specular.glsl` | `anuero/LiquidGlass`（commit `892f75fb…`）高斯带与双高光瓣适配 | MIT，`assets/licenses/ANUERO-MIT.txt` |
| `third_party/liquid_glass_widgets/` | `sdegenaar/liquid_glass_widgets` 1.8.1（固定 commit）及 vendored `liquid_glass_renderer` / `motor` 适配 | MIT，`third_party/liquid_glass_widgets/LICENSE`、`THIRD_PARTY_NOTICES`、`lib/src/engine/LICENSE` |

## 内置背景图库

14 张背景均来自标注 MIT 或 CC0-1.0 的高星 GitHub 壁纸仓库，逐张来源、原路径和许可证见：

- [assets/licenses/BACKGROUNDS-NOTICES.md](../assets/licenses/BACKGROUNDS-NOTICES.md)
- `assets/licenses/AESTHETIC-WALLPAPERS-MIT.txt`
- `assets/licenses/NORDIC-WALLPAPERS-MIT.txt`
- `assets/licenses/ROSE-PINE-WALLPAPERS-CC0-1.0.txt`
- `assets/licenses/DRACULA-WALLPAPER-MIT.txt`

## 交互设计与界面调研

- 交互效果调研记录见 [github-interaction-effects-audit.md](github-interaction-effects-audit.md)；相关交互效果由项目内代码实现，不新增第三方运行时依赖。
- 液态玻璃调研记录见 [liquid-glass-open-source-audit.md](liquid-glass-open-source-audit.md)。

## 内置音频

`assets/audio/library/` 当前登记 2 项：自著 CC0 示例提示音 `sample_chime.wav`（由项目用正弦波合成，随仓库与构建分发）和可选曲目“暮春”`暮春.ogg`（由项目维护者提供并确认随本地构建与安装包分发，不属于第三方开源代码）。因版权与体积原因，仓库通过 `.gitignore` 排除 `.ogg` 文件，因此 GitHub 源码克隆默认只有示例提示音；缺失可选曲目时应用以静音默认路径运行并允许本地导入。逐项来源与许可见 [assets/licenses/AUDIO-NOTICES.md](../assets/licenses/AUDIO-NOTICES.md)。贡献者不要提交未获授权的音乐、图片或字体素材；如发现版权问题请通过 Issue 或 [SECURITY.md](../SECURITY.md) 联系维护者处理。