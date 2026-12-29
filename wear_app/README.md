# Countdown Days · Wear OS 独立手表应用

这是与手机 Flutter 工程完全分离的 Wear OS 工程（`applicationId = io.github.hailingudhhd.countdown_days.wear`）。它使用独立 Compose for Wear OS 界面，不把手机页面直接缩小，也不依赖 Flutter 引擎或 Android 手机兼容层。

## 当前实现

| 模块 | 说明 |
| --- | --- |
| 首页 | 今日倒数、最近事件（最多 3 条）、重要里程碑（最多 2 条） |
| 复杂功能页 | 同步状态、本地版本、待上传操作、资源校验、冲突解决、立即同步 |
| 手表布局 | `WearLayoutPolicy` 根据圆/方屏、逻辑宽高、密度计算边距、字号、圆角与 golden slug；不写死品牌或分辨率 |
| 交互 | 旋转表冠（`onRotaryScrollEvent`）、触摸滚动、实体方向键/确认键/返回键 |
| 离线缓存 | `SharedPreferences` 主/备双槽，带事件 SHA-256、损坏时回退备份并修复主槽 |
| 同步引擎 | 与 `shared_contracts/schemas/sync-envelope.schema.json` 对齐的 v2 envelope、canonical JSON/SHA-256、冲突、资源完整性、离线待上传队列、分块恢复传输 |
| 数据层通信 | Wearable Data Layer：`/countdown/sync/request` → 手机 `/countdown/sync/envelope` → 手表 `/countdown/sync/ack` |
| 后台与通知 | 30 分钟最小周期 `WorkManager`（`batteryNotLow` 约束），低打扰每日一次本地通知，Android 13 启动时请求通知权限 |

手机侧由 `android/app/src/main/kotlin/.../WearPhoneSyncBridge.kt` 与 Flutter `lib/sync/wear_sync_binding.dart` 提供增量 envelope；手机端有变更时按 revision 记录 upsert/delete 操作，手表带 baseRevision 请求后只返回其缺失的增量。若手表 revision 超前或落后于可回放历史，返回当前 revision 的 envelope，由手表进入 `REVISION_MISMATCH` 或冲突待处理，不覆盖本地数据。

## 视觉语言

手表使用独立 OLED 风格：纯黑背景、扁平深色卡片、薄荷/珊瑚/琥珀高对比强调色，**不使用**手机的 Liquid Glass 模糊、折射或动态背景。圆屏采用更大左右与上下安全边距，方屏使用紧凑边距；所有布局由 `WearLayoutPolicy` 计算。

## 构建与测试

要求：JDK 17、Android SDK（compileSdk 36、minSdk 30、targetSdk 33）与 AndroidX/Wear 依赖缓存。

```bash
cd wear_app
./gradlew testDebugUnitTest                 # JVM 单测 + 共享契约 fixture 对拍
./gradlew :app:assembleDebug                # 构建 Wear APK
./gradlew :app:connectedDebugAndroidTest    # 需要已启动的 Wear 模拟器/真机，运行截图测试
```

`connectedDebugAndroidTest` 会在 instrumentation 的 external files 目录 `wear-screenshots/` 写出 `watch_round.png`、`watch_small_round.png`、`watch_square.png` 等截图，供 CI 归档与像素差异比较。

## 实际验证状态

- **已在本机执行**：无 Android SDK / 模拟器 / JDK 17 的 Linux 云主机环境，仅完成代码、Gradle 配置、共享契约 fixture 消费与 Flutter/Dart 侧对齐测试；**没有**执行 Gradle 编译、APK 安装、Wear 模拟器/真机启动、旋转表冠/实体键交互、手机-手表真实配对同步、离线飞行模式与通知权限验收。
- **待在具备 Android SDK 的环境执行**：`tool/ci/device-wear-workflow.yml` 中的 `wear-unit-tests` 与手动触发的 `wear-wear-os-emulator-screenshots`；模拟器标签（`target: wear_os`、`profile: wear_os_round`）需要首次运行时按实际 runner 支持的 Wear AVD 配置校正。
- 多块（chunkCount > 1）重组目前只在协议/恢复传输层测试，手机桥与手表客户端目前按单块 envelope 传输；50k 事件的超大 envelope 应走后续分块实现，避免超过 Data Layer 单条消息大小限制。

## 验收清单（必须真机/模拟器执行，不能由单测替代）

- [ ] 圆形与方形 Wear OS API 30–33 模拟器分别安装、启动首页
- [ ] 浏览最近事件、打开详情、返回；旋转表冠、触摸滑动、实体键导航
- [ ] 复杂功能页同步状态、冲突展示与解决
- [ ] 手机与手表配对后的首次同步、手机新增/删除的增量同步、离线修改后的恢复上传
- [ ] 飞行模式离线重启后仍可查看缓存事件
- [ ] 后台 Worker 调度、低打扰通知、Android 13 通知权限拒绝后的降级
- [ ] 圆/方/小屏截图基准人工核对与差异阈值确认
