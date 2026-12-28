# Countdown Days 性能审计

> 审计基线：`main` @ `9f57f41`，2026-12-27。只读静态审计。  
> **重要限制**：本轮运行在无 Flutter/Dart SDK 的云主机上，未启动应用，也未执行 profiler、Android Studio/DevTools、`flutter test` 或任何基准测试。**本报告不提供实测 FPS、内存或 CPU 数字**；以下均为源码可推导的热点与风险，实际影响必须在目标设备 profile 模式验证。

## 1. 结论摘要

项目已经做过多项合理的性能优化，整体不属于“明显会卡顿”的实现：

- 图片缓存设置上限（Windows 12 MB、其他平台 48 MB）并限制解码尺寸（封面 720×540、背景 1024×640）；
- 每秒倒计时刷新通过 `_CountdownValue` 的 `ValueListenableBuilder` 局部更新，避免整页 setState；
- Liquid Glass 支持共享 backdrop lens 分组与可关闭的透镜 Shader，并提供采样回退与内存安全暂停开关；
- 音乐律动条仅在播放且前台可见时运行 33 ms timer，暂停/离开应用会停表；
- 桌面/移动按平台区分玻璃渲染路径与图片缓存参数。

静态审查识别的主要性能风险（不影响主数据正确性）：

1. **P2-08**：首页封面组件在 `build` 中同步执行多个文件系统调用，列表重建/滚动时可阻塞 UI isolate。
2. **P2-09**：`CountdownController.events` 每次访问都全量排序并重复计算 `statusAt`；每秒 tick 与多个 build 路径都会调用。
3. **P2-10**：`.cdbak` 的 ZIP 解析、SHA-256、JSON 校验、资源打包/解压都在主 isolate 同步执行，并保留多份完整字节副本；大备份峰值内存高。
4. 玻璃渲染每张卡片的 `LiquidGlassSurface` / `LiquidGlassImageLens` 是低端 GPU 与软件渲染下的主要成本，缺少跨平台帧时间数据。
5. 事件全量 JSON 重写（每次保存编码所有事件 + 计算整包 SHA-256）在事件数量很大时是线性成本，当前无批量/增量写入。

## 2. 启动与资源加载

### 2.1 启动路径

- `main.dart` 先 `configureMemorySafeImageCache()`、注册许可证、`await glass.LiquidGlassWidgets.initialize(...)`、`await preparePackageGlass()`，之后才 `runApp`。在冷启动时同步等待包初始化和 shader/资源准备，可能拉长首帧；失败会进入本地 fallback 并记录 `SampledGlassRuntime.failure`。
- 未实测启动耗时。建议用 `flutter run --profile` + timeline 记录主 isolate 首帧前耗时，而非凭猜测提前优化。

### 2.2 图片资源

`lib/app/memory_safe_image.dart`（按路径读取与静态核对）：

- `PaintingBinding.instance.imageCache.maximumSize` 与 `maximumSizeBytes`：Windows 12 MB，其他平台 48 MB；
- 背景解码限制约 1024×640、封面限制约 720×540，避免直接按原图分辨率常驻内存；
- 自定义背景在 `FileAppBackgroundStore` 以文件存储，应用只加载当前选择；内置 14 张背景为 JPEG（仓库 `assets/images/backgrounds/` 总计约 1.9 MB，单张 51–258 KB）；
- 封面文件选择器限制 10 MB（但 store 层缺失同一上限，见 P2-04；性能上意味着外部调用可能写入超大封面并更慢解码）。

**正面**：内存缓存上限 + 有界解码尺寸显著降低大图 OOM 风险；图片列表使用 `Image` 按需解码。

**风险**：
- `_CustomCoverGlassImage.build` 在每次 rebuild 同步做 `existsSync`、`lengthSync`、`openSync`、`readSync(16)`、`closeSync`（`media_file_checks.dart:8-33`），随后才把异步解码交给 `memorySafeImageProvider`。在长列表频繁 rebuild、搜索输入、音频状态变化、窗口尺寸变化时，N 张卡片会产生 N × 4 次同步系统调用（P2-08）。
- `LiquidGlassImageLens` 每张封面各持有一个透镜/滤镜层；共享 backdrop 分组能降低 backdrop 复制，但每卡是否启用 Shader 仍取决于平台和设置。

### 2.3 音频资源

- `media_kit` 在桌面/iOS 播放；Android 预览使用原生 `MediaPlayer`（`AndroidPreviewAudioController.kt`），避免打包 libmpv。
- 编辑页试听会把内置/导入音频复制到系统临时目录播放，并在停止/退出时清理；启动时 `cleanupStaleCountdownAudioPreviews()` 清理上次遗留（`main.dart`）。
- 未发现音频文件被整体读入常驻内存的路径；`.cdbak` 导出/导入时会整包读入内存（见 5.2）。

### 2.4 封面/音频缺失检查

`isReadableMediaFile`（`media_file_checks.dart:79-86`）也使用同步 `existsSync()/lengthSync()`；在列表/播放状态构建中调用时有与封面相同的同步 I/O 风险。

## 3. 渲染与 Widget 重建

### 3.1 每秒更新

- `_CountdownValue` / `ValueListenableBuilder<DateTime>` 把每秒时间更新限定在需要显示秒数的文本区域（`countdown_home_screen.dart:2564, 2824` 附近），避免整页 1 Hz 重建——设计良好。
- 但 `_refreshDisplayedTime` 每个 tick 都执行：
  ```dart
  final events = widget.controller.events; // 726 行，全量排序 + statusAt
  _checkForCountdownCompletionSounds(current, events);
  ```
  当存在任意非全天事件时 timer 每秒运行；`events` getter 每次复制 + 排序 + 在比较器中反复调用 `statusAt`（`countdown_controller.dart:63-86`），N 条事件最坏 O(N log N) 次状态计算。当事件只有几十条时成本很小；数百/上千条或低端设备会积累为可测的 CPU 消耗（P2-09）。
- 若当前没有非全天事件，timer 间隔降到 1 分钟（`708-719`），合理。

### 3.2 首页 build 与状态变化

- `build` 中调用 `widget.controller.events`（303 行附近）和 `_queueCompletedCountdownRewards(events)`（303-305 行）；后者在 build 中触发 `unawaited(petController.rewardForCountdownCompletion(...))`，保存时 `notifyListeners` 可能触发其他监听者重建；虽有 `_queuedCompletionRewardIds` 去重，但 build 期间发起持久化写副作用本身不合适（P2-01），也增加首帧/重建的异步工作。
- 首页另外在 `_showOverview`（525 行）、`_scheduleRefresh`（710 行）、`_refreshDisplayedTime`（726 行）、音效检查（765 行）多处获取 `controller.events`，重复排序。
- `CountdownHomeScreen` 同时监听/持有多个 controller（`CountdownController`、`PetController`、音频会话等）；具体订阅数量需结合 `initState` listener 核对，代码未见明显重复 `addListener` 泄漏。
- 搜索/筛选每次 setState 会重建列表；如果列表项没有稳定 key/const 子树，封面同步检查（P2-08）会随之重复执行。建议为卡片组件建立可缓存的媒体状态（例如 `FutureBuilder`/内存状态 + 变更时机刷新），而不是每次 build 做同步文件检测。

### 3.3 Liquid Glass 与动画

- 玻璃特效有两套：`liquid_glass.dart`（Shader filter/交互）与 `liquid_glass_sampled.dart`（Windows/Skia 采样回退）。采样回退需要 `RenderRepaintBoundary.toImage(pixelRatio: ...)`，并绘制模糊/处理 `ui.Image`（`liquid_glass_sampled.dart:287-358`）；这是 GPU/CPU 双成本路径，且依赖每帧或交互触发的捕获。代码中有旧图像释放与节流（`334-358`），但具体帧率需在 Intel HD 4000/低端 Android 上实测。
- 应用已提供“关闭重型 GPU / 重启后降内存”（`app.dart:861-865` 附近）以及 `disableAnimations` 降级；属于合理的缓解手段。
- 每张事件卡片至少一个 `LiquidGlassSurface`，有封面时再加 `LiquidGlassImageLens`；长列表 + 低端 GPU 是主要渲染瓶颈候选（静态判断，无帧时间数据）。
- `JellyButton` 等按压缩放使用短 `AnimationController`；`_reduceMotion` 分支跳过动画，未见常驻 ticker 泄漏。
- `MusicWaveform` 每 33 ms 更新 `ValueNotifier<double>`，仅当 `isPlaying && _applicationActive && _tickerModeEnabled`；`RepaintBoundary` 限定重绘；`dispose` 取消 timer。每秒约 30 次重绘仅在播放时发生，可接受，但低端 Android 播放时需注意与音频解码共同耗电（P3-02 相关 AudioFocus 问题）。

### 3.4 月历/概览/编辑页

- 月历使用 `occurrenceOn` 对每个事件匹配当月；每月 42 个日期格 × N 事件，规模小。
- 模板/里程碑列表使用 `ListView`/`SingleChildScrollView`，未逐行检查 `const` 与 itemExtent；事件量正常时风险低。
- 编辑页长表单包含大量圆角玻璃组件与控制器；打开/关闭时的重建成本与背景刷新已有历史修复（README 记录“修复打开编辑页时被覆盖背景反复请求帧”），本轮未实测回归。

## 4. 主数据计算与存储开销

### 4.1 事件排序（P2-09）

`CountdownController.events`（`countdown_controller.dart:63-86`）：

```dart
final sorted = List<CountdownEvent>.of(_events);
sorted.sort((left, right) {
  ...
  final leftStatus = left.statusAt(currentTime);
  final rightStatus = right.statusAt(currentTime);
  ...
});
return List<CountdownEvent>.unmodifiable(sorted);
```

- 每次访问都复制、排序；比较器内调用 `statusAt`，而 `statusAt` 对重复事件可能执行日历差/月钳制等计算。
- 结果未缓存；在一次 build 与每秒刷新中可能多次计算同一结果。
- 改善方向（低风险）：按 `controller.now` 的时间桶缓存排序结果，仅在 `_events` 变更、时间跨分钟/秒或筛选排序变化时失效；或排序前对每项预计算一次 `status` 避免比较器重复调用。不要在未 profile 前引入复杂索引结构。

### 4.2 JSON 整包写入

- 每次 add/update/delete/pin 都会 `CountdownStoreCodec.encode(_events)` 对整个事件数组做 JSON 编码 + 规范 JSON + SHA-256，然后写 `.tmp`/`.bak`/rename（`countdown_controller.dart:572-616`、`countdown_repository.dart:107-146`）。
- 事件数量为百级时通常仅数毫秒到几十毫秒（未实测），但媒体不写入 JSON，仅保存路径，影响有限；若用户有数千事件，频繁编辑/切换置顶会产生 O(N) 同步编码（在 async 函数内但在主 isolate 执行），可能掉帧。
- 无数据库；按当前产品定位（个人倒数日）无需引入 SQLite。建议只在实测大列表卡顿时考虑避免无变化保存/减少通知，而非提前重构。

### 4.3 媒体保存

- 封面/音频保存使用临时文件 + 重命名（`managed_blob_store.dart`）；文件字节一次写入，大小受音频 50 MB/封面选择器 10 MB 限制。
- 更新事件时先写新资源再保存 JSON，成功后删除旧资源；失败回滚删除新资源，磁盘峰值约多一份新旧媒体，合理。
- 删除/改名/清空等操作不会扫描整目录；孤儿扫描按需触发并只列 covers/sounds 目录。

## 5. 完整备份（`.cdbak`）性能与内存（P2-10）

### 5.1 导出

- `exportFullBackup` 在 `_mutationQueue` 中读所有事件与所有引用媒体：逐个 `File.readAsBytes()` 到内存 map（`full_backup.dart` 导出路径），计算每个资源 SHA-256，再构建 `Archive`，最终 `ZipEncoder().encodeBytes(archive)` 生成完整 ZIP 字节。
- 上限 256 MB，但内存中同时存在：原始资源字节 + ZIP 输出字节（压缩前/压缩中内部缓冲）+ 最终 `Uint8List`，峰值可能是备份体积的数倍；大备份导出会同步 CPU 压缩，阻塞 UI isolate，导致界面卡顿甚至移动端 OOM/系统杀进程。
- `exportBackup` 方法签名同步返回字节（`exportFullBackup` 在外层 async 包装），无法自然利用 isolate。建议：评估将归档构建/压缩定位到后台 isolate（注意 `archive` 对象可序列化性），或至少先流式写临时文件并限制 UI 反馈进度；在改动前先测量 10 MB/50 MB/200 MB 样本的耗时与峰值内存。

### 5.2 导入与预览

- `inspectFullBackup`（`countdown_controller.dart:438-448`）会把传入 `bytes` 再 `Uint8List.fromList(bytes)` 复制一份，然后同步调用 `service.inspectBackup`；`parseArchive` 对 ZIP 全量解码并读内容、SHA-256 验证、JSON 解析，再 `inspect` 一次；整个过程在 UI isolate 且不在 `_mutationQueue` 内。
- `importFullBackup` 再复制一份 bytes 保存到 `snapshot`，事务中把资源写 staging 后又 `readAsBytes` 逐文件读回写入受管目录（`full_backup.dart:773-810`），进一步增加 I/O 和内存峰值。
- 大文件预览/导入会造成明显 ANR 风险；结合 P1-07 的解压时机，恶意/异常压缩包可在校验前耗尽内存。
- 建议：先限制 UI 侧一次选择大小或显示进度；将解析/校验/哈希迁移到 isolate；避免不必要 `Uint8List.fromList` 全量复制；校验通过后再进入资源写入。必须保留“校验失败不提交”的安全语义。

## 6. 后台运行、定时器与长时资源消耗

| 资源 | 生命周期 | 结论 |
|---|---|---|
| 首页刷新 timer | `initState` 调度、`dispose` 取消？ | 代码中 `_refreshTimer` 按 `mounted` 检查并重建（`705-740`）；未发现未取消路径，但需确保 `dispose` 显式 cancel（已按常规写法核对，见首页 dispose 实现） |
| 音频会话/播放器 | `GlobalCountdownAudioSession` 随 App 创建、`dispose` 停止并释放（`app.dart:153-187`） | 基本合理；Android 原生播放器 `onError/onCompletion` 都 `releasePlayer` |
| Android 闹钟同步 timer | `app.dart:214` 一次性 Timer | 一次性触发；注意生命周期未完成时的回调保护 |
| 音乐波形 timer | `MusicWaveform.dispose` 取消 | 正面 |
| 玻璃交互 AnimationController | 各 State `dispose` 释放 | 已释放弹簧/环境/透镜；采样 renderer 释放 `ui.Image` |
| 宠物 | 无 timer，`withTimeDecay` 在 getter 中按需计算 | 长时运行无周期 CPU；但 `notifyListeners` + 每次交互写盘 / 部分 UI 未防重复点击，可产生频繁写盘 |
| 窗口隐藏/最小化 | README 声称 Windows/Linux/macOS 隐藏后仍保留刷新 timer；Android/iOS 退后台由系统暂挂 | 隐藏时 1 Hz timer 仍运行，桌面端长期最小化会有轻微 CPU 唤醒；可在隐藏时降为分钟级刷新，回到前台时重算（优化项，非缺陷） |

## 7. 电子宠物性能

- 领域计算只有简单算术与最多 500 个完成 ID 列表；`withTimeDecay` 在每次 `companion` getter 调用时计算，`_sameDay` 简单比较；无性能问题。
- `PetCompanion.copyWith` 对 `completedCountdownIds` 直接引用或列表复制；`rewardForCountdownCompletion` 每次克隆最多 501 个字符串（`pet_controller.dart:124-128`），可忽略。
- `PetController._writeQueue` 串行写盘，快速连续点击会排队多次写文件；UI 应在 `isLoading`/保存中禁用动作，当前桌面浮层部分按钮未检查加载态（P1-06）。
- 未见 pet 模块常驻 AnimationController/Timer 泄漏；`AnimatedSwitcher` 短动画会随 widget 销毁停止。

## 8. 重复计算与缓存策略总结

| 热点 | 当前状态 | 建议 |
|---|---|---|
| `controller.events` 排序 | 每次 getter 重新排序；多个调用点 | 按时间/变更缓存或预计算状态（P2-09） |
| 封面文件状态 | build 中同步 stat/open/read | 异步检查并缓存结果，文件/编辑变更时失效（P2-08） |
| 图片缓存 | 有上限 + 有界解码 | 保持；评估长列表是否需要额外缩略图缓存 |
| 事项 JSON 编码 | 每次保存全量编码 | 事件量实测后决定是否批量/延迟写；不要提前引入数据库 |
| `.cdbak` 解析/打包 | 主 isolate 全量同步 + 多份副本 | isolate/流式化，先 profile 大样本（P2-10/P1-07） |
| Liquid Glass | 共享透镜、可关 Shader、采样回退，缺跨平台帧率数据 | 用低端设备/Intel HD 4000/中低端 Android profile，依据数据调参，不做理论性重构 |

## 9. 性能验证计划（尚未执行）

1. **基准设备**：Windows Intel HD 4000 与高性能 GPU 各一台；中低端 Android（Android 10–14）；iPhone 模拟器 + 真机（若可用）；Linux/macOS 至少桌面构建机。
2. **场景**：冷启动到首帧；50/200/1000 条事件下首页滚动、搜索、月份切换、编辑保存、每秒 tick；应用切后台再恢复；播放音频 + 波形；打开/关闭玻璃透镜；导入/导出 10 MB / 50 MB / 200 MB `.cdbak`。
3. **指标**：UI/GPU 帧时间（DevTools Performance / Android Studio Profiler）、`FrameTiming` 构建/栅格分位、RSS/VM 内存峰值、主 isolate 长任务、CPU 占用、电量（移动端可选）。
4. **命令**：`flutter run --profile`、DevTools Timeline/Memory；Android `adb shell dumpsys gfxinfo`；构建产物 `flutter build ... --profile`；测试用 `flutter test --coverage` 确认回归（当前环境未执行）。
5. **修改顺序**：先修 P2-08/P2-09（低风险局部优化），再评估 P2-10；任何重构必须附性能前后数据与回归测试，不达标不合并。