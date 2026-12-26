# 第三方开源组件与素材说明

本项目按原许可证使用以下第三方组件与素材。完整许可证文本保留在各依赖包或 `assets/licenses/`、`third_party/` 目录中。本文件仅作汇总，不替代原许可证。

## 运行时依赖

| 组件 | 版本 / 位置 | 用途 | 许可证 |
|---|---|---|---|
| `liquid_glass_widgets` | `third_party/liquid_glass_widgets`（上游 1.8.1，固定 commit） | 液态玻璃 SDF、折射、色散、Fresnel 与高光核心 | MIT，许可证见 `third_party/liquid_glass_widgets/LICENSE` |
| `media_kit` | `^1.2.6` | 跨平台音频解码与播放 | MIT |
| `media_kit_libs_audio` | `^1.0.7` | 音频平台原生库 | MIT |
| `file_selector` | `^1.1.0` | 系统文件选择与保存 | BSD-3-Clause |
| `launch_at_startup` | `^0.5.1` | Windows 开机自启动 | MIT |
| `crypto` | `^3.0.7` | 事件存储 SHA-256 校验 | BSD-3-Clause |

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
| `third_party/media_kit_libs_android_audio/` | Android 预览用的平台音频桥接覆盖，避免构建时下载原生 jar | 基于上游 `media_kit_libs_audio`（MIT） |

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

`assets/audio/library/` 内的 67 首音频由项目维护者提供并确认随本地构建与安装包分发，不属于第三方开源代码；因版权与体积原因，仓库通过 `.gitignore` 排除这些 `.ogg` 文件，不随 GitHub 源码分发。贡献者不要提交未获授权的音乐、图片或字体素材；如发现版权问题请通过 Issue 或 [SECURITY.md](../SECURITY.md) 联系维护者处理。