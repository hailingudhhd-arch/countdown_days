# Round16 维护报告：产品成熟度与发布质量收尾（对应用户提出的“第十二轮”清单）

日期：2026-12-30  
基线：`main`（Round15 收尾 `8c7a8e6`，身份/版本统一、ZIP 中央目录预检、发布物清单与两条 workflow 已启用）  
范围：用户提出的 P0–P5 候选清单。先逐项核对现有源码，再只实现尚未存在且能在本机闭环的部分，避免重复 `.cdbak`、原子写入、基础缓存、折叠屏布局与诊断中心。

## 1. 本轮实现

### 1.1 首次启动引导与权限说明（12-01）

- 新增 `lib/app/first_run_onboarding.dart`：三页引导（首页/数据本地保存/开始使用），可随时“跳过”，完成后记录本地偏好。
- 完成状态存入 `glass-settings.v1.json` 的 `onboardingCompleted` 字段；`JsonFileGlassSettingsStore` 默认 `false`，`MemoryGlassSettingsStore` 默认 `true` 以避免无关注入测试弹出引导（可显式传 `initialOnboardingCompleted: false` 测试）。
- 引导带 `Semantics` 标签，遵循系统减少动画；实现时发现 `PageController.animateToPage(Duration.zero)` 在减少动画下会触发框架断言，改为 `jumpToPage` 并新增回归测试。
- Android 通知权限请求从应用启动阶段延后到首次引导完成或已有完成标记后执行（`_requestAndroidNotificationPermissionIfNeeded`），让引导能够先解释权限用途；未实机验证系统权限弹窗顺序。

### 1.2 删除单级撤销与媒体恢复（12-05）

- `CountdownController` 新增 `deleteWithUndo` / `undoDelete` / `discardDeletionUndo` 与 `CountdownDeletionUndo` 快照：
  - 提交删除前读取受管封面/音频字节与扩展名；删除仍走原 `_mutate` 事务与提交后清理。
  - 首页删除成功后在 6 秒 SnackBar 提供“撤销”，可恢复事件全部字段与媒体；恢复媒体会生成新的受管存储路径。
  - 新删除、JSON 导入、完整备份恢复或 SnackBar 关闭会使旧令牌失效；提示条关闭后释放内存中的大音频快照。
  - 撤销保存失败时回滚已恢复的媒体文件与内存事件，但保留令牌供用户重试。
- `ManagedFileStore` / `ManagedMemoryStore` 增加受管路径 `read`；`CoverImageStore` / `AudioFileStore` 保持原接口，新增可选 `CoverImageReader` / `AudioFileReader` 能力，避免破坏既有测试 fake；普通 `delete` 契约不变。
- 限制说明：这是删除的单级撤销，不是覆盖批量编辑/删除的通用命令栈；未声称完成全部撤销场景。

### 1.3 统一错误反馈（12-03）

- 新增 `lib/app/app_error_feedback.dart`：`AppErrorCode`（`INVALID_INPUT`、`STORAGE_PROTECTED`、`MEDIA_UNDO_UNSUPPORTED`、`UNKNOWN`）与 `AppErrorFeedback`。
- 首页 `_runMutation` 对未预期异常统一映射文案；未知错误显示“重试”SnackBar 入口；数据冲突与各页面既有业务文案保持。
- 未实现全局错误码展示面板；该文件保持纯 Dart，不依赖 feature 层，符合架构审计。

### 1.4 文档与交付

- 新增 `docs/PRODUCT_MATURITY_AUDIT.md`：逐项核对 12-01–12-17 与 P3–P5，区分“新增/已有/部分/阻塞”。
- 新增 `docs/UPGRADE_MIGRATION.md`：升级兼容范围、备份步骤、升级后核验、回退边界（不支持旧版本写 v2 新数据）。
- README 新增 3 张 Round14 Windows x64 真实运行截图（`tool/showcase/assets/shot_003/016/017.jpg`），不是 AI 生成界面图；当前状态更新为 Round16 并重新冻结。
- 同步 `CHANGELOG.md`、`ROADMAP.md`、`docs/TEST_REPORT.md`、`docs/RELEASE_FREEZE_CHECKLIST.md` 与自动生成的 `docs/ARCHITECTURE_DEPENDENCIES.md`。

## 2. 验证结果（Linux 主机 `vm`）

| 检查 | 结果 |
|---|---|
| `dart format --output=none --set-exit-if-changed lib test tool` | 通过，184 个文件 0 改动 |
| `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` | **605 项：604 通过，1 项 Windows-only 跳过** |
| 覆盖率门槛 | 通过：核心 91.28%、存储 85.01%、导入导出 85.92%、整体 86.58% |
| 架构审计 | 75 文件、215 内部 import、0 分层违规、2 个已知循环、0 新增循环 |
| 共享契约 / 兼容向量 / 设计 Token / Harmony 检查 | 沿用既有命令，推送前重跑记录见下 |
| 50k 回归门槛 | 本轮未改事件排序/存储热路径，沿用 Round14 对比 Round10 基线 38/38 通过记录；未重新采样 50k 四档 |
| 远端 CI（2026-12-31 补记） | 提交 `bad3caa`：Cross-platform CI run `52789806046` **8/8 success**（quality 604 通过 + 1 跳过，CI 覆盖率报告与本地一致；iOS 缓存恢复 warning 未导致失败），Data Contract and HarmonyOS Native CI run `52789806055` **success**（OpenHarmony 预检与官方设备 job 按设计 skipped） |

新增 11 项测试：

- 首次启动引导 4 项：跳过、完整三页流程、减少动画/语义、设置文件默认 false 与持久化。
- 删除撤销 3 项控制器测试：恢复事件与媒体、令牌失效（新删除/导入）、保存失败回滚媒体并保留可重试令牌。
- 首页删除 SnackBar 撤销 1 项。
- 统一错误反馈映射 3 项。

## 3. 未完成 / 阻塞（不得写成通过）

- 五平台真实运行、Android/iOS 系统保存面板真机点按、系统通知权限弹窗顺序与引导真机视觉：当前云主机无 Android SDK/Xcode/Windows 主机。
- Wear OS Gradle 编译/模拟器/配对；官方 HarmonyOS SDK、签名、真机与完整 `.cdbak` 运行。
- 无障碍读屏/键盘全程/高对比真机验收、真机 PSS/Dart Heap/Native Heap、24 小时真机 soak。
- 批量操作统一命令栈与批量撤销、全局错误码展示面板未实现；`docs/PRODUCT_MATURITY_AUDIT.md` 已如实列为部分/未做。
- 正式签名与正式 tag 发布未执行。

## 4. 冻结与后续

按用户要求，本轮完成后重新进入发布准备冻结：后续只接受 P0 发布阻断修复与验收证据补充，不再以“增加测试数量”为由扩张功能。已补充 GitHub Actions 的 Cross-platform CI run `52789806046`（8/8 success）与 Data Contract CI run `52789806055`（success）到 README / 本报告 / 冻结检查单，7 项冻结条件均已满足（仅代表 L1 构建与主机验证，真机/正式签名仍 blocked）。
