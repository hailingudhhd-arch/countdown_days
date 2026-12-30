# 模块依赖治理与边界规则

本文档补充 [系统架构](ARCHITECTURE.md)，定义可自动检查的模块依赖规则、平台隔离边界、公共接口与弃用策略。依赖清单由脚本生成，不手工维护数字：

```bash
dart tool/audit/architecture_audit.dart
flutter test --no-pub test/tooling/architecture_rules_test.dart
```

最新快照见 [模块依赖审计（自动生成）](ARCHITECTURE_DEPENDENCIES.md)：当前扫描 72 个 Dart 文件、212 条内部 import，分层违规 0、新增循环依赖 0、布局决策入口集中在首页与引擎、界面层平台分支 7 处（均用于文件/音频/窗口行为，不用于设备形态判断）。

## 1. 分层与允许依赖方向

| 层 | 允许依赖 | 禁止依赖 |
|---|---|---|
| `features/*/domain` | 同层领域模型 | data / application / presentation / platform / app |
| `features/*/data` | 同层数据、领域模型（含跨功能领域模型，用于完整备份聚合）、`lib/platform` 适配 | application / presentation / app |
| `features/*/application` | 领域、数据、同层、`lib/app` 中无界面依赖的共享基础设施（诊断、设置） | presentation |
| `features/*/presentation` | application / data / domain / 同层 / `lib/app` 共享组件 / `lib/platform` | 直接写文件或绕过控制器修改业务状态 |
| `lib/platform` | 同层平台桥接、领域模型 | application / presentation / app |
| `lib/sync` | 同步协议与事件应用层 | presentation / platform；不依赖 Flutter Widget |
| `lib/app` | 除 `app.dart` 外的文件为共享基础设施，只可依赖 `app`、`platform` 与 `glass_settings.dart`/`app_background_store.dart` 所需的 feature data 存储接口 | 新增对其他 presentation/application 的反向依赖 |
| `lib/app/app.dart`、`lib/main.dart` | 组合根，唯一装配 presentation/application/data/sync 与平台服务入口 | — |

自动检查位于 `tool/audit/architecture_rules.dart`，`test/tooling/architecture_rules_test.dart` 在每次 `flutter test` 中执行：新增跨层反向依赖或新的文件级循环会直接失败。

## 2. 已知循环依赖（白名单与退出条件）

| 循环 | 原因 | 处置 |
|---|---|---|
| `app/liquid_glass.dart ↔ app/liquid_glass_sampled.dart` | 采样光学运行时与 `LiquidGlassScope` 共享作用域类型；历史文件拆分边界不彻底 | 本轮不重写玻璃子系统；若后续重构 `LiquidGlass`，先把 Scope/采样类型抽到独立文件并删除白名单 |
| `features/countdowns/presentation/countdown_audio_backend_io.dart ↔ countdown_audio_player.dart` | IO 音频后端实现导入播放器抽象/异常类型，播放器反过来通过工厂创建平台后端 | 若后续调整音频工厂，把抽象与工厂接口移到独立文件后删除白名单 |

白名单只允许上述两组；新增循环会被 `architecture_rules_test.dart` 与审计脚本拒绝。不要为了“看起来模块化”拆出大量单函数文件，治理重点是消除真实耦合。

## 3. 设备形态与平台分支边界

- **设备形态/布局决策唯一入口**：`AdaptiveDisplayEngine.resolve` / `resolveFromSnapshot`。生产代码中调用点仅限 `app/adaptive_display_engine.dart` 与 `countdown_home_screen.dart`（首页与编辑路由）；新增调用点必须更新审计测试，页面不得自行用 `MediaQuery.sizeOf` 判断手机/平板/折叠形态。
- **平台分支允许范围**：`lib/app` 的平台能力/路径/缓存（例如 Windows 单实例、图片缓存降额）、`lib/platform` 的桥接、音频后端选择、文件选择/保存对话框、桌面快捷键和启动检查。界面层现有 `Platform.is*` 全部列入自动生成的审计清单，只服务于上述能力差异，不承担设备形态判断；新增分支需在评审中说明为何不能用统一能力快照或平台接口替代。
- **平台专属实现隔离**：`launch_at_startup_service_io.dart`、`windows_background_bridge.dart`、`countdown_audio_backend_io.dart` 等 IO/平台文件不得在 domain/application 中直接导入；需要平台能力时由共享基础设施接口注入。
- **多端独立工程**：`wear_app/`、`harmony_app/` 与 `shared_contracts/` 是独立构建资产，不进入 Flutter 五平台 CI 的阻塞路径；共享数据契约只能通过版本化 fixtures 对拍，不能共享源代码路径。

## 4. 公共接口边界

- `CountdownController` 是事件状态修改的唯一应用层入口；界面不直接调用 repository 保存业务事件。
- `CountdownStoreCodec` 是事件 JSON 规范化与完整性校验唯一入口；`FullBackupService` 负责 `.cdbak` 容器、manifest、资源摘要与事务恢复；`CrossDeviceSyncEngine` 负责同步冲突与墓碑规则。
- `shared_contracts/contracts/*.json` 与 `shared_contracts/fixtures/` 是跨语言公共数据契约；格式变化必须同步更新 schema、valid/invalid fixtures、`compat/vectors.json` 与 Dart/ArkTS/Kotlin 测试。
- `DeviceCapabilitySnapshot` / `AdaptiveDisplayEngine` 的公开纯函数输入输出保持可测试；平台服务通过构造参数注入，不在函数内部直接读 `Platform` 或 `MediaQuery`。

## 5. 弃用与兼容策略

1. 持久化字段只追加可选字段；破坏性结构变更提升 `schemaVersion`，同时提供旧版本读取与迁移测试（如 store v1 → v2、sync schema v1 → v2）。
2. 被替换的公开接口先保留一个迭代周期，标注 `@Deprecated('...')` 并指向替代入口；新测试不再调用旧接口，旧数据读取路径保持覆盖。
3. 事件排序、日期重复规则、同步冲突、备份格式等核心语义变更必须同时更新：领域测试、契约 fixtures、跨语言 vectors 与 CHANGELOG。
4. 旧版同步客户端（schema v1）缺少 per-event revision 与墓碑：v2 端遇到本地墓碑时必须报告冲突而不得被旧端事件复活；该规则由 `sync_fault_injection_test.dart` 锁定。

## 6. 模块变更影响清单

| 修改范围 | 必须同步检查 |
|---|---|
| 领域模型/日期规则 | 领域单测、JSON fixture、跨语言 vectors、store schema/迁移 |
| 数据存储/备份 | 兼容矩阵测试、完整备份测试、导出→导入→再导出不变量、恢复回滚用例 |
| 同步协议/引擎 | `shared_contracts` schema/fixtures/vectors、Dart 冲突与故障注入测试、Wear Kotlin/ArkTS 源码对齐 |
| 设备能力/布局 | `architecture_audit.dart`、键盘/宿主/旋转测试、golden 形态矩阵、HarmonyOS `FoldableLayout` 对拍 |
| `lib/app` 基础设施 | 更新审计白名单（如确有必要）、`flutter analyze`、全量测试与架构审计报告 |
| 平台桥接/文件访问 | `docs/PLATFORM_ACCEPTANCE.md` 证据表；CI 构建与真机验收分开记录 |
| 新依赖/工具链 | `toolchain_versions.json`、`docs/THIRD_PARTY_NOTICES.md`、OSV 审计与 CI |

审计报告在改动依赖后必须重新生成并提交；若 `architecture_audit.dart` 输出 `violations` 或 `newCycles` 非零，按 CI 阻断处理，不接受只改测试期望绕过。
