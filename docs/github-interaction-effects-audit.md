# GitHub 高星交互设计调研与适配记录

日期：2026-12-26

目标：把 GitHub 上高星 Flutter 交互动效中适合“倒数日”的模式整合进项目，提升视觉反馈和开源项目完成度，同时不增加第三方运行依赖、不引入 Gradle/原生构建风险。

## 调研范围与数据

星标数通过 GitHub REST API `GET /repos/{owner}/{repo}` 于 2026-12-26 查询；许可证以仓库 API 返回的 SPDX 标识为准（未单独核验每个文件头）。星标会持续变化，下表是本次调研时的快照。

| 仓库 | 星标 | 许可证 | 代表能力 | 本项目处理方式 |
|---|---:|---|---|---|
| [flutter/packages](https://github.com/flutter/packages) | 5364 | BSD-3-Clause | 官方控件与 `animations` 包 | 参考官方动效规范与曲线节奏，不新增依赖 |
| [letsar/flutter_slidable](https://github.com/letsar/flutter_slidable) | 2854 | MIT | 列表项滑动露出操作 | 在 `SwipeActions` 中复刻滑动/吸附/关闭行为，未复制源码 |
| [hnvn/flutter_shimmer](https://github.com/hnvn/flutter_shimmer) | 1862 | BSD-3-Clause | 流光 / 扫光占位 | 本轮未引入；保持列表静止时不耗帧 |
| [The-ring-io/flutter_staggered_animations](https://github.com/The-ring-io/flutter_staggered_animations) | 1673 | MIT | 列表错峰入场 | 在 `StaggeredReveal` 中实现有限时长的错峰淡入、上移与缩放 |
| [rive-app/rive-flutter](https://github.com/rive-app/rive-flutter) | 1550 | MIT | Rive 矢量交互动画 | 体积与运行时较大，本轮不引入 |
| [Milad-Akarie/smooth_page_indicator](https://github.com/Milad-Akarie/smooth_page_indicator) | 1459 | MIT | 页面指示器切换动画 | 当前产品无需分页指示器，本轮不引入 |
| [gskinner/flutter_animate](https://github.com/gskinner/flutter_animate) | 1123 | BSD-3-Clause | 可组合动画链 | 借鉴“一条链完成入场/反馈”的组织方式，不新增依赖 |
| [hanshengchiu/reorderables](https://github.com/hanshengchiu/reorderables) | 768 | MIT | 列表拖拽重排 | 当前卡片顺序由排序规则决定，本轮不引入拖拽重排 |
| [fluttercandies/like_button](https://github.com/fluttercandies/like_button) | 474 | MIT | 点赞 / 爆发按钮动画 | 参考按压后的粒子爆发思路，实现 `TapBurst` |
| [funwithflutter/flutter_confetti](https://github.com/funwithflutter/flutter_confetti) | 458 | MIT | 粒子礼花 | 借鉴一次性粒子扩散，使用轻量 `CustomPainter` 而非完整引擎 |
| [Klerith/animate_do_package](https://github.com/Klerith/animate_do_package) | 359 | MIT | 常用入场动画 | 与 `StaggeredReveal` 能力重叠，本轮不引入 |
| [dvxlabs520/flutter_micro_interactions](https://github.com/dvxlabs520/flutter_micro_interactions) | 11 | MIT | 微交互按钮合集（抖动、爆发等） | 星标不高，仅作为抖动/爆发交互模式参考，不计入“高星”列表 |

## 最终落地的 6 类交互

实现集中在 `lib/app/interaction_effects.dart`，全部为项目内无依赖实现，未复制上述仓库源码，也未新增 `pubspec.yaml` 依赖。

1. **按钮磁吸跟随 `MagneticPointer`**
   - 鼠标悬停时按钮朝指针方向轻拉，松手以弹性曲线回到原位。
   - 接入主 FAB「新建倒数日」、编辑页「保存」与 5 个快速模板芯片。
2. **按压粒子爆发 `TapBurst`**
   - 按下时在指针位置绘制扩散环与 9–11 个短寿命粒子，单次 520ms，绘制层 `IgnorePointer`，不拦截点击。
   - 使用一个 `AnimationController` + `CustomPainter(repaint: ...)`，动画期间不重建业务组件树。
3. **卡片 3D 指针倾斜与光斑 `PointerTilt`**
   - 桌面端鼠标悬停时卡片产生极轻微 3D 倾斜（最大约 1.26°）和跟随指针的径向高光；移出后复位。
   - 接入首页每一张倒数卡片，静止时不启动 ticker。
4. **列表错峰入场 `StaggeredReveal`**
   - 卡片按索引每次延迟 32ms（最多 8 档）进行 360ms 的淡入、16 逻辑像素上移和 1.5% 缩放。
   - 接入首页倒数卡片列表；动画有限，结束后保持静态恒等变换。
5. **卡片滑动操作 `SwipeActions`**
   - 左滑露出「置顶 / 取消置顶」与「删除」，右滑露出「复制」；带橡皮筋阻尼、松手吸附与回弹。
   - 动作层只在滑动超过 1 逻辑像素时构建，半透明液态玻璃卡片静止时不会透出操作色块；点击卡片关闭已展开面板。
   - 提供 `CustomSemanticsAction`，读屏用户无需依赖手势也能触发操作。
6. **表单校验失败抖动 `ShakeOnInvalid`**
   - 编辑页保存时若标题为空，标题输入行执行一次 420ms 阻尼横向抖动（最大 ±7 逻辑像素），不把输入框移出屏幕。

## 统一开关与可访问性

- 所有新交互都读取 `interactionMotionEnabled(context)`：
  - 系统“减少动画”（`MediaQuery.disableAnimations`）开启时全部停用；
  - 设置里“按钮回弹与动态交互”关闭时全部停用（沿用原有 `GlassMotionScope.buttonBounceEnabled` 持久化开关）。
- 关闭后：`MagneticPointer` / `PointerTilt` 直接返回子组件，`StaggeredReveal` 立即显示为完全不透明，`TapBurst` 不创建粒子层，`SwipeActions` 仍可点击但吸附不播放动画，`ShakeOnInvalid.shake()` 直接返回。

## 验证

- `dart format`：本次涉及文件已格式化（仓库中另有 7 个既有未格式化文件，本轮不顺手改动）。
- `flutter analyze --no-pub`：无问题。
- `flutter test --no-pub`：163 项全部通过，其中新增 `test/app/interaction_effects_test.dart` 8 项，覆盖磁吸、粒子、倾斜、错峰入场、滑动操作及关闭面板、抖动、减少动画/开关停用，以及首页卡片滑动置顶与复制联动。
- 未在本轮重新构建 Windows 安装包与 Android APK；GitHub 源码与桌面源码镜像会同步本次改动。