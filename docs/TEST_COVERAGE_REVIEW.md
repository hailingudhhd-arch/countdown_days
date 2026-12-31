# Countdown Days 测试体系与覆盖率专项审计


> **历史快照（非当前状态）**：本文记录 2026-12-27 审计基线的当时结论，其中的测试数量、音频是否打包、移动端导出方式等可能已经过时。当前状态以 [README.md](../README.md)、[CHANGELOG.md](../CHANGELOG.md)、[ROADMAP.md](../ROADMAP.md) 与 [TEST_REPORT.md](TEST_REPORT.md) 为准。
> 审计基线：`main` @ `9f57f41`，2026-12-27。  
> **未重新运行测试**：当前云主机无 Flutter/Dart SDK，本轮未执行的命令包括 `dart format`、`flutter analyze`、`flutter test --coverage`、`dart tool/coverage_report.dart --enforce`。下文测试数量来自对 `test/**/*.dart` 的静态正则清点；覆盖率数字来自仓库文档/此前本地 Windows 运行的记录，仅作为历史基线，**不得视为本轮验证结果**。

## 1. 测试规模与分布

### 1.1 总体清点（静态扫描）

| 指标 | 数值 |
|---|---:|
| 测试文件 | 39 个 |
| `test(...)` | 180 |
| `testWidgets(...)` | 90 |
| **合计** | **270** |
| 跳过测试 | 1 处运行时条件：`test/app_test.dart:175` `skip: !Platform.isWindows`（Linux CI 中该 Windows 专属 widget 测试被跳过，其余 269 项运行） |
| `integration_test/` | 无 |
| golden 测试 | 无 |
| benchmark / 性能测试 | 无 |
| 真机自动化 | 无 |
| `pumpAndSettle` / `pump(const Duration...)` 调用 | 约 272 处（主要集中在 90 个 widget tests） |
| 测试中 `DateTime.now()` 直接调用 | 未发现（核心时间测试使用固定日期，确定性较好） |

### 1.2 按目录分布

| 目录 | 测试项数 | 说明 |
|---|---:|---|
| `test/app/` | 42 | Liquid Glass 渲染/采样/控制器、外观设置、背景预设、交互效果、hover lens、透明度回归等 widget 测试（多数依赖测试渲染器，不验证真实 GPU 输出） |
| `test/features/countdowns/application/` | 31 | 控制器行为、mutation queue、导入导出、回滚、并发、恢复等 |
| `test/features/countdowns/data/` | 67 | 仓库/编解码/交换格式/完整备份/媒体存储/孤儿扫描/存储目录/Android 闹钟桥等 |
| `test/features/countdowns/domain/` | 46 | 事件状态、进度、重复周期（周/月/年）、闰年/月长边界、DST 命名测试、里程碑、月历 |
| `test/features/countdowns/presentation/` | 46 | 首页、编辑页、组织器/搜索筛选排序、数据迁移对话框、里程碑模板、资源清理、音频播放器、内置音库、摘要、月历概览等 |
| `test/features/pet/application/` | 3 | 仅 `PetController` 三项测试 |
| `test/features/pet/data/` | 1 | 仅 `JsonFilePetRepository` 一项“保存并重读”测试，覆盖极薄 |
| 根目录（`test/*.dart` 等） | 34 | `app_test.dart`、布局/键盘/快速切换/Toast/弹窗等集成式 widget 测试 |

> 注：按目录数字为静态扫描近似归类；`app_test.dart`、`test/widget_test.dart` 等根目录测试与 `test/app/` 合计 76 项，覆盖玻璃/主题/整体界面。

## 2. 现有覆盖率门禁与历史结果

### 2.1 门禁配置（`tool/coverage_report.dart`）

| 分组 | 路径范围 | 最低行覆盖率 | 历史本地结果（文档记录，未复跑） |
|---|---|---:|---:|
| 核心业务 | `countdowns/domain`、`countdowns/application`、`pet/domain`、`pet/application` | 90% | 91.29% |
| 存储与文件读写 | `countdowns/data`、`pet/data` | 83% | 85.54% |
| JSON 导入导出链路 | `countdown_controller.dart`、`countdown_exchange.dart`、`countdown_repository.dart`、`countdown_store_codec.dart`、`countdown_data_transfer_dialogs.dart` | 84% | 84.22% |
| 整体 | 所有 lcov 记录的文件 | 82% | 84.87% |

CI `quality` job 运行 `flutter test --coverage` 后执行 `dart tool/coverage_report.dart --enforce`，不达标失败；覆盖率摘要写入 GitHub Step Summary，并上传 `coverage-report` artifact（lcov、markdown、json、test log，保留 14 天）。这是合格且可验证的工程化基础。

### 2.2 历史测试数量口径核对

- 当前 `test/` 静态清点：**270**（180 + 90），与 `README.md:108-122`、`ROADMAP.md:62`、`docs/DEVELOPMENT.md:201,265`、`CONTRIBUTING.md:37,66` 的当前基线 270 一致。
- `README.md:123` 记录测试表注明“本轮提交（阶段三）”，未给出具体 commit SHA，可追溯性略弱；历史行已列 `f1c3784`、`18a36a8` 等旧提交与日期。
- `CHANGELOG.md` 的历史条目中出现“CONTRIBUTING 228 项测试”等旧数字，是历史记录，不代表当前文档过期；当前 `CONTRIBUTING.md` 的 270 口径已核对。
- `docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 仍写测试 227、CI 7 个 job；`docs/RELEASE_CHECKLIST.md:112` 已注明是旧快照并在发布前更新，不视为隐瞒，但属于发布前待更新项（P3-04）。

**结论**：测试基线与当前仓库一致；但 270 是数量，不是质量或完整性证明。下面列出覆盖盲区与高价值缺口。

## 3. 覆盖率不能发现的问题（实证）

### 3.1 P0-03：`caredFor` 字段丢失未被测试捕获

- `test/features/pet/application/pet_controller_test.dart:35-63` 名为“keeps rewards bounded”，先 `checkIn()` 再 `careFor(feed)`，之后只断言 `canCheckIn` 在**额外一次签到后**为 false（此时 `lastCheckInAt` 已在 careFor 被清空，第二次 checkIn 实际成功并重新置值！）。
  - 也就是说该测试不仅没发现 P0-03，反而因字段被清空后的行为“通过”了错误语义：第一次签到 → careFor 清空 → 第二次签到成功 +10 → 第三次签到 false，断言仍成立。
- 没有测试在 careFor 后立即断言 `canCheckIn == false`、`inviteRewardCount` 不变、`completedCountdownIds` 不变。
- **启示**：高行覆盖率 + 名称看似相关的断言仍可能掩盖严重数据丢失；必须增加状态守恒/属性测试。

### 3.2 P1-01/P1-02：宠物持久化测试薄

- `test/features/pet/data/pet_repository_test.dart` 只有极少量主路径测试（约 1-2 项），没有：
  - `save` 中途抛 `FileSystemException` 后文件完整（主仓库已有类似注入测试，可借鉴）；
  - primary 损坏回退 `.bak`（宠物仓库本身无 `.bak` 实现，因此测试无法写）；
  - `load` 抛 `FormatException` 时 `PetController.initialize` 不得用 starter 覆盖原文件；
  - schemaVersion 不匹配/缺失字段的处理。
- `PetController` 仅 3 项测试，没有写失败回滚、并发 `initialize` 与 `careFor`、`isLoading` 期间禁用动作等。

### 3.3 P1-08：时区偏移与 DST 覆盖不足

- `countdown_exchange_test.dart` 只测试非法 `+15:00` 偏移被拒绝及 UTC 全天事件；没有合法偏移 `+08:00` / `-05:00` 的显示、日历、重复测试。
- `countdown_date_boundaries_test.dart:159-187` 的 “23-hour / 25-hour DST date” 测试在 CI 默认 UTC 时区运行（`ci.yml` 未设置 `TZ`），本地 `DateTime(2026, 3, 8)` 并不构成 23 小时日；断言只验证了模型按 UTC 日历日比较的设计，不是真实 DST 行为。若未来改为本地时区计算，测试会给出虚假信心。
- 建议 CI 增加 `TZ=America/New_York` 与 `TZ=Asia/Shanghai` 的独立 `flutter test` run（或显式记录 DST 不由当前测试覆盖）。

### 3.4 P0-01：干净检出时音频测试提前返回，未阻止空音库发布

`test/features/countdowns/presentation/bundled_sound_catalog_test.dart:42-47`：

```dart
final diskPaths = await _bundledSoundDiskPaths();
if (diskPaths.isEmpty) {
  return; // clean Git checkouts do not commit the licensed OGG library
}
```

- 在 CI/全新克隆中 `assets/audio/library/` 只有 `.gitkeep`，该测试直接通过，导致“发布产物缺少 早期内置音频曲库”无法被测试拦截；同时在有本地音库的开发机上通过，形成环境差异盲区。
- 建议：将“音频资产是否存在”变为构建/发布前置校验（按产品策略必须存在则失败，不存在则明确只构建不含内置音库的版本），并让测试在启用 `COUNTDOWN_REQUIRE_BUNDLED_AUDIO=1` 时严格断言 早期内置曲目文件/非空/可解码头；不允许默认静默 return。

### 3.5 其他弱断言/过拟合风险

- **Widget 测试大量 `pumpAndSettle`（约 272 处）**：对动画/循环计时较敏感；若未来存在常驻动画会超时或拖慢 CI；本轮未运行不能判断是否存在潜在 flake。建议关键交互用显式 `pump(duration)` + 状态断言，减少对 settle 的过度依赖。
- **玻璃渲染测试**：`test/app/` 42 项很多在测试渲染器/软件环境下运行，证明组件构建、参数、回退选择不抛异常，**不验证真实 GPU 帧率、模糊观感或 Windows/macOS/Linux/Android/iOS 像素一致**；不能把“测试通过”当作跨平台视觉一致已验收。
- **硬编码测试路径**：`app_test.dart` 有 Windows 条件测试（1 处 skip），其他测试是否包含平台路径假设无法仅凭扫描全部确认；CI Linux 269 项通过（历史）说明大部分可跨测试平台运行。
- **无性能断言**：没有帧时间、启动时间、备份编码耗时/峰值内存测试；性能审计中的 P2-08/P2-09/P2-10 无回归保护。
- **无真实文件对话框/平台通道端到端测试**：`countdown_data_transfer_test.dart` 通过 abstract/memory store 与回调模拟文件选择，无法发现 macOS 沙盒写失败（P1-03）或移动端导出路径不可达（P1-04）。

## 4. 按模块的覆盖缺口矩阵

| 模块/风险点 | 现有测试强度 | 缺口（应按优先级补） |
|---|---|---|
| 事件领域（日期/重复/闰年/里程碑/进度） | **强**（46 项） | 真实非 UTC 时区 DST、带偏移导入后 `statusAt/occurrenceOn` 一致性；极端年份/超大年份溢出未覆盖 |
| 控制器与 mutation queue | **强**（31 项） | 宠物奖励耦合失败路径（P1-05/P2-01）；导入预览与并发 mutation；`inspectFullBackup` 与主队列并发 |
| JSON codec/repository | **强**（20+ 项） | 目录 fsync/真实断电不可测可接受；超大文件/大量事件编码性能无基准；宠物/设置未复用同等等级测试 |
| JSON exchange | **中强**（17 项） | 合法时区偏移显示、导入 ID 规则一致性、标题/里程碑长度限制、外部媒体路径警告、重复签名产品语义 |
| `.cdbak` 全备份与事务 | **较强**（15 项） | ZIP bomb/真实解压上限、暂存目录失败残留（P2-02）、提交后清理异常边界（P2-03）、损坏但 SHA 匹配媒体的 UI 退化、备份范围文档断言 |
| 封面/音频存储与 UI | **中**（存储 6+5 项，UI 部分在 app_test） | 封面 10 MB store 上限（P2-04）、音频丢失/损坏跨设备场景、移动端音频错误文案、Android 原生错误路径仅在 Kotlin 层/接口测试？需补充原生侧或 mock channel 测试 |
| 孤儿扫描/清理 | **中**（4 项 + 清理 UI 测试） | 旧资源清理失败后再次扫描幂等、背景/导出/快照不在范围的行为、符号链接/权限错误 |
| Pet 宠物 | **弱**（3 + 1 项） | 全部 P0-03/P1-01/P1-02/P1-05/P1-06/P2-01 回归测试；桌面浮层加载态/异常反馈 |
| 首页/编辑/迁移/组织器 UI | **中**（40+ 项） | 移动端窄屏/平板/超宽布局、大字体/高对比度/语义、真实导出写文件、macOS entitlement、跨平台 golden |
| 玻璃/主题/视觉 | **中**（42+ 项） | 真实 GPU/profile、视觉回归（golden/截图）、Windows 采样与 Shader 实现一致性、低端设备降级阈值 |
| 平台配置/CI 回归 | **较强**（`test/tooling_config_test.dart` 等） | 应新增：发布产物音频资产非空/数量校验、Android release 非 debug 签名校验、iOS release 编译、macOS arm64 构建、entitlements 断言（read-write） |
| 安全/依赖 | **中** | OSV 扫描只在 CI；无 SBOM/许可证自动检查；ZIP 解析安全属性测试；路径/ID fuzz 测试 |

## 5. 测试质量亮点

- 领域测试覆盖周/月/年、月末钳制、2 月 29 日、跨年周切换、里程碑过滤、进度夹取，断言具体且基于固定日期。
- 存储测试注入损坏 `.tmp`/`.bak`、摘要不匹配、写失败回滚，验证了“用户原数据不被覆盖”。
- `.cdbak` 测试覆盖导出恢复、合并去重、空备份替换拒绝、旧 schemaVersion 1 兼容、缺失资源、SHA 不匹配、JSON 损坏、不支持格式版本、路径穿越、资源成功但 JSON 失败回滚、JSON 成功但旧资源清理失败、导入中断恢复、损坏日志暂停，明显是针对历史缺陷补出的高价值回归。
- 孤儿清理 UI 测试覆盖确认前不删除、取消保留、重新扫描等；Android 原生音频回调在 Dart 侧有统一错误流测试（`countdown_audio_player_test.dart` 等历史项）。
- 测试工具 `tooling_config_test.dart` 约束 CI Action SHA、工具链版本与工作流一致性，属于较成熟的工程化做法。

## 6. 建议新增测试清单（按优先级，附验证价值）

### P0 级（阻断项回归）
1. **`bundled_sound_catalog_test` 严格模式**：干净检出/CI 发布模式下断言 早期内置 OGG 文件 存在且非空；若产品决定不分发内置音频，则测试断言 UI 不展示不可用曲目，并移除“已打包”文案。要求测试在缺失资源时**失败而非 return**（以构建模式区分）。
2. **Android release 签名配置测试/CI 步骤**：解析 `build.gradle.kts`/APK `apksigner verify --print-certs`，拒绝 debug 证书；本地无 keystore 时允许 debug 构建但 release CI 必须失败。
3. **Pet `caredFor` 字段保持**：参数化测试 feed/play/rest，断言 `lastCheckInAt`、`lastInviteAt`、`inviteRewardCount`、`createdCountdownRewards`、`completedCountdownIds` 完全不变；紧接着断言 `canCheckIn == false`（修复 3.1 的错误语义测试）。

### P1 级
4. **Pet 写失败与损坏恢复**：fake repository 在 `save` 时抛错，断言 controller 状态、通知与磁盘不变；`load` 抛 FormatException 时断言原文件字节未被覆盖；或仓库具备 `.bak` 后测试主文件损坏恢复。
5. **宠物 UI 错误反馈**：`PetCompanionSheet`/`PetDesktopOverlay` 的签到、邀请、改名、喂食在 repository 抛错时显示 SnackBar 且不抛出未处理异常；`isLoading` 时动作按钮 disabled。
6. **时区偏移导入**：+08:00/-05:00 定时与全天事件导入 → 显示/月历/重复/里程碑计算一致；在 `TZ=Asia/Shanghai` 与 `TZ=America/New_York` 下运行同一组回归。
7. **事件 ID 统一校验**：导入 `a b`、中文、超长 ID 的预期（拒绝或允许并支持加媒体）；使用与 `ManagedBlobStore` 共享的校验函数测试矩阵。
8. **ZIP 炸弹/虚假大小**：生成声明小、实际大的压缩条目，断言在达到内存限制前拒绝；验证 `entry.content` 不再被无界一次性读取。
9. **暂存残留（P2-02）与提交后异常（P2-03）**：注入 `_prepareTransaction` 写失败，断言 `staging/<txnId>` 被删除；注入提交后旧资源清理/日志清理异常，断言 JSON 与资源引用始终自洽。
10. **封面 10 MB store 上限**：直接调用 cover store/controller 传入超限字节，断言抛出且不落盘；与文档一致。
11. **导出可达性**：为移动端导出抽象 `ExportDestination`，单测断言调用系统保存/分享接口；桌面端单测断言保存路径写入并使用原子写。

### P2/P3 级
12. 大备份性能基准（10/50/200 MB 合成数据）：记录耗时与内存上限（可在非 CI 的 benchmark 测试或手动脚本）；避免仅凭感觉优化。
13. 无障碍 widget 测试：关键页面 `textContrastGuideline`、`androidTapTargetGuideline`、大字体 2.0 不 overflow；至少关键卡片/空状态 golden。
14. 主题/跨平台像素回归：对 `LiquidGlassSurface` 的 Shader 与 Sampled 两条路径做受控参数返回断言/screenshot 对比（注意测试环境差异，golden 需固定平台）。
15. 重复签名产品语义测试：同标题/时间但不同备注/里程碑在合并时的预期（当前被当重复跳过），变更前需要明确产品决定。
16. 乱码/恶意路径 fuzz：对外部媒体路径、超长标题、非法里程碑标签的导入预览错误提示与不崩溃。

## 7. 测试验收标准与复跑指引

修复任一缺陷时：

1. 先写能复现该缺陷的失败测试（红）。
2. 修复至测试通过（绿），同时运行该测试文件与全量 `flutter test`。
3. 执行 `dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze --fatal-infos --fatal-warnings`、`flutter test --coverage`、`dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce`。
4. 涉及平台行为时，触发并核对对应 CI job（Android/Linux/Windows/macOS/iOS 模拟器），并在具备条件的真实设备上补充手工验证记录；未执行不得标记“已完成/已验证”。

上述测试计划均**尚未实施**；本轮仅输出审计报告，未改动 `lib/`、`test/`、CI 或数据文件。