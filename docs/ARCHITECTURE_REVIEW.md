# 架构、业务逻辑、UI/UX 与电子宠物专项审计

> 审计基线：`main` @ `9f57f41`，2026-12-27。只读审计，未改源码。  
> 方法与限制见 `PROJECT_AUDIT.md` 第 1.2 节：当前环境无 Flutter/Dart SDK，未重新执行 analyze/test/build。

## 1. 架构分层与实际依赖

### 1.1 分层概览

```text
main.dart
  └─ app/                    应用装配、主题、Liquid Glass 运行时、图片缓存、生命周期
       ├─ features/countdowns/
       │    ├─ domain/        CountdownEvent、重复规则、状态、月历、里程碑、进度（纯 Dart）
       │    ├─ data/          JSON codec / repository / exchange / 媒体存储 / .cdbak / 孤儿扫描
       │    ├─ application/   CountdownController（mutation queue、导入导出、恢复）
       │    └─ presentation/  首页 5046 行、编辑页 2551 行、迁移对话框 2055 行、音频播放器、摘要、月历、模板
       ├─ features/pet/
       │    ├─ domain/        PetCompanion、PetAction（纯 Dart）
       │    ├─ data/          JsonFilePetRepository / MemoryPetRepository
       │    ├─ application/   PetController
       │    └─ presentation/  pet_companion_sheet.dart / pet_desktop_overlay.dart
       └─ platform/           platform_io.dart、android_countdown_alarm_bridge.dart
```

实际 import 依赖图与边清单见 `PROJECT_AUDIT.md` 2.2 节（由脚本从 `lib/**/*.dart` import 扫描得到）。

### 1.2 分层评价

| 检查项 | 结论 | 证据 |
|---|---|---|
| 领域层纯度 | 好 | `lib/features/countdowns/domain/countdown_event.dart` 与 `lib/features/pet/domain/pet_companion.dart` 均无任何 import |
| 数据层隔离 | 较好 | 抽象接口 + 内存实现用于测试；`countdowns/data` 只依赖 `platform/platform_io.dart` 与领域层 |
| 用例编排 | 较好 | `CountdownController._mutationQueue` 串行化全部 mutation/导入/导出/孤儿操作（`countdown_controller.dart:47, 572-616`） |
| 跨模块耦合 | 有风险 | 首页直接 import 并调用 `pet/application`、`pet/presentation`（见 `countdown_home_screen.dart` import 与 1452-1497 行）；`pet/data/pet_repository.dart:4` 导入 `countdowns/data/storage_directory.dart` |
| 巨型文件 | 高风险 | `countdown_home_screen.dart` 5,046 行；`countdown_editor_screen.dart` 2,551 行；`countdown_data_transfer_dialogs.dart` 2,055 行；`full_backup.dart` 1,953 行 |
| 双套玻璃实现 | 需持续治理 | `liquid_glass.dart`（1,476 行）与 `liquid_glass_sampled.dart`（990 行）并存，平台能力选择在 `main.dart`/`app.dart`/`liquid_glass.dart` 中完成；缺跨实现视觉一致性测试 |
| 重复实现 | 有 | 主仓库已有完整“临时文件 + `.bak` + 串行队列 + 失败清理”，宠物仓库、玻璃设置、自定义背景各自手写更弱的写盘逻辑（P1-01/P1-02/P2-06/P2-07） |
| 未使用文件 | 未发现 | 静态 import 扫描显示 `lib/` 51 个 Dart 文件全部被引用；未运行 analyzer，不能断言无未使用成员 |
| 资源释放 | 大体良好 | `MusicWaveform` 取消 timer + 移除 observer（`music_waveform.dart:100-105`）；`LiquidGlass` 释放 shader/filter（`liquid_glass.dart:562-574, 984-993`）；`_Sampled` 释放 `ui.Image`（`liquid_glass_sampled.dart:155-158, 334-358`） |

### 1.3 架构层面建议（非本轮改动）

1. 不推翻现有分层；先稳住数据一致性，再按“低风险抽取”拆出首页的封面/音频、筛选排序、宠物奖励接入点与迁移对话框的平台 I/O 工具。
2. 抽象共享的原子 JSON 文件写盘组件给事件仓库、宠物仓库、玻璃设置复用，统一 `.tmp → rename`、备份轮转、损坏恢复与写失败回滚语义。
3. 将 `storage_directory.dart` 下沉至共享 I/O 层，消除 `pet/data → countdowns/data` 的 feature 间依赖。
4. 为两套 Liquid Glass 实现建立同一组 golden/widget 渲染断言或至少参数/输出一致性的测试。

## 2. 业务逻辑审计

### 2.1 日期计算与重复周期

| 能力 | 实现位置 | 结论 | 说明 |
|---|---|---|---|
| 全天/定时状态 | `countdown_event.dart:342-347, 482-530` | 基本正确 | 全天使用 `_calendarDate` 的 UTC 日号差；定时使用绝对 `Duration` |
| 周重复 | `countdown_event.dart:412-430` | 正确 | 按日历日差取整周并向前滚；跨年/跨 52 周逻辑清晰 |
| 月重复 | `countdown_event.dart:432-467` | 正确 | `targetAt.day.clamp(1, daysInMonth)` 保留原始锚点日，短月后回弹；测试覆盖 31/30/29/28 与闰年 |
| 年重复 | `countdown_event.dart:446-473` | 正确 | 2 月 29 日事件在平年落到 2 月 28 日，闰年恢复 2 月 29 日；有测试 |
| 闰年/闰日 | `_daysInMonth` 等（`countdown_event.dart`）与 `countdown_date_boundaries_test.dart:8-110` | 正确 | 覆盖 2024-02-29、平年、月末钳制 |
| 月历匹配 | `occurrenceOn`（`countdown_event.dart:377-410`） | 正确 | 单次/周/月/年规则均匹配；使用 `_calendarDate` 避免时分秒干扰 |
| 里程碑 | `countdown_event.dart:254-300` | 正确 | 排序不改原列表；重复事件返回 `null` 并计 0；按日历日比较；编辑器/控制器对重复事件清理里程碑 |
| 时间进度 | `progressAt`（`countdown_event.dart:355-368`） | 正确 | 仅单次且 `startAt < targetAt` 才显示；区间夹取 0..1 |
| 排序 | `CountdownController.events`（`countdown_controller.dart:63-86`） | 语义正确，性能一般 | 置顶 → 未过期在前 → 按下一次 occurrence 升序 → 已过期按 target 降序（`right.target.compareTo(left.target)` 即最近过期在前）→ 创建时间 |
| 编辑/删除 | `countdown_controller.dart:201-318` | 主数据路径有回滚 | 先写新媒体、保存 JSON、成功后再删旧媒体；失败恢复内存并删除新资源 |
| 批量/复制 | `duplicate`（`countdown_controller.dart:325-350`） | 正确 | 40 rune 标题限制内截断并追加“ 副本”，不带媒体/置顶 |

### 2.2 已确认业务缺陷

#### P0-03 宠物 `caredFor` 丢弃奖励/签到字段

**位置**：`lib/features/pet/domain/pet_companion.dart:145-170`。

```dart
return PetCompanion(
  name: current.name,
  level: level,
  experience: experience,
  happiness: ...,
  energy: ...,
  lastCaredAt: now,
  coins: ...,
  lastAction: action,
);
```

构造函数还有 `lastCheckInAt`、`lastInviteAt`、`inviteRewardCount`、`createdCountdownRewards`、`completedCountdownIds` 五个字段（`pet_companion.dart:24-38`），这里都没有传入，全部回落默认值（`null/0/空列表`）。

**影响**：

- 用户当天签到后喂食/玩耍/休息，`lastCheckInAt` 被清空，可再次签到领 10 积分；`inviteRewardCount` 清零使 5 次邀请上限失效；`lastInviteAt` 清空使同一天可重复领邀请奖励。
- 任意一次照顾操作都会清空 `completedCountdownIds`，已完成倒数日再次触发会重复发 50 积分；`createdCountdownRewards` 统计丢失。
- 即使 UI 只读展示积分，也会造成“喂食后签到按钮又恢复可点”的行为回归，且写盘后成为持久化数据损坏。

**推荐修复**：`caredFor` 改为基于 `copyWith` 更新等级/经验/心情/精力/金币/`lastCaredAt`/`lastAction`，不要重建对象；添加单元测试验证五种字段在 `feed/play/rest` 后保持不变。

**验证**：新增测试：签到 → 喂食 → 断言 `canCheckIn == false`、`inviteRewardCount` 不变、`completedCountdownIds` 不变；`dart format`/`flutter analyze`/`flutter test`。

#### P1-08 带时区偏移 ISO 导入后显示偏移

**位置**：

- 允许输入：`countdown_exchange.dart:487-526`（`_isoDateTimePattern` 接受 `Z` 或 `±HH:MM`，最大 ±14:00；`DateTime.tryParse` 对带偏移时间返回 **UTC DateTime**）。
- 显示不转本地：`countdown_home_screen.dart:5035-5046` `_formatTarget`；`countdown_data_transfer_dialogs.dart:2032-2038` `_formatDateTime`；二者直接取 `date.year/month/day/hour/...`。
- 日历/重复：`countdown_event.dart:545-547` `_calendarDate` 与 `558-585` `_withDate` 直接使用对象自身年月日字段（未 `.toLocal()`）。

**示例**：用户在 UTC+8 时区导入 `targetAt = "2026-12-31T00:30:00+08:00"`（本地时间 2026-12-31 00:30，对应 UTC 2026-12-30 16:30）。`DateTime.tryParse` 得到 UTC 2026-12-30 16:30；`_formatTarget` 显示 `2026-12-30 16:30:00`，比导入文件原意早一天；全天事件若带偏移（`2026-12-31T00:00:00+08:00`）会被当作 UTC 日 12-30，月历/倒计时天数也偏移一天。

**原因**：存储/计算混用了“绝对时刻（UTC 实例）”与“本地年月日字段”，没有在边界统一 `.toLocal()` 或统一以 UTC 展示。

**推荐修复**：明确策略并在边界规范化：对定时事件，在导入解析后 `.toLocal()` 存本地时间（与 UI 创建使用本地 `DateTime` 一致），或所有显示/日历函数统一 `toLocal()`；全天事件应拒绝非零时区偏移或按日期字符串截取年月日。补充解析/导入/显示/日历测试，包含正负偏移、跨日、DST 时区。

#### P1-09 导入事件 ID 与受管资源存储规则冲突

**位置**：

- 导入校验：`countdown_exchange.dart:423-449` 仅要求 `id.trim().isNotEmpty` 且 `id == id.trim()`；允许空格、斜杠、任意长度、Unicode、emoji。
- 媒体存储：`managed_blob_store.dart:235-249`：`^[A-Za-z0-9_-]+$` 且长度 ≤128，否则抛 `ArgumentError`。
- 正常控制器生成媒体标识：`countdown_controller.dart:628-638` 用 `event.id` 拼接 `_cover_/sound_` 再传给 store。

**影响**：JSON 或 `.cdbak` 导入的合法事件（如 `id: "生日-2026"`、`id: "my event"`、>128 字符）可以在列表正常显示，但用户之后编辑并添加/更换封面或声音时，`ManagedBlobStore.save` 校验失败，保存报错；此外含 Unicode 的 ID 在孤儿扫描命名正则/资源匹配中不会被识别为受管资源。不会造成路径穿越（有 store 校验兜底），但造成功能不一致和潜在遗留资源不可扫描。

**推荐修复**：导出/导入校验统一使用资源存储同一规则（建议放宽存储规则支持 Unicode 或导入时拒绝不安全 ID 并给明确错误）；在导入预览中提示无效 ID；为 `validateEventFields` 与 `ManagedBlobStore` 增加共享校验函数与边界测试。

#### P3-03 重复识别范围过窄（需确认产品语义）

`countdown_exchange.dart:532-539` 的 `_contentSignature` 只包含 `title.trim().toLowerCase()`、`targetAt.microsecondsSinceEpoch`、`allDay`、`repeatRule`。因此：

- 同一标题/时间但不同备注、里程碑、颜色、Emoji、媒体的事件会被判定为重复，合并时跳过；
- 同标题/时间但全天与定时事件不算重复（`allDay` 不同）。
如果产品期望按用户可见内容判重，需扩展签名或改为提示用户选择；当前文档写明了签名口径（`countdown_exchange.dart:376` 附近警告文案），风险为 P3 设计确认项。

### 2.3 时区/夏令时/极端日期测试真实性

- 单元测试运行在 CI `ubuntu-24.04` 默认 UTC 时区，仓库没有设置 `TZ` 环境变量的步骤（`.github/workflows/ci.yml`）。`countdown_date_boundaries_test.dart:159-187` 名为“across a 23-hour / 25-hour DST date”，但使用本地 `DateTime(2026, 3, 8)` 在 UTC 环境仍是 24 小时日期，断言只验证了“按 UTC 日历日比较”，**未实际覆盖本地时区 DST 跳变**。
- 全天事件用 `_calendarDate` 构造 UTC 日历日，设计上规避了 DST 小时差，这是合理策略；但定时事件在 DST 切换日按绝对时刻计算，跨时区迁移/夏令时切换后的本地显示、重复事件在 DST 日的时间保留尚未有真实时区测试（P2-14）。
- 建议在 CI 或测试脚本中增加 `TZ=America/New_York` 与 `TZ=Asia/Shanghai` 的独立测试 run，或在 Dart 测试中避免依赖进程本地时区，显式测试 `DateTime` 实例 + `.toLocal()` 边界。

## 3. 数据流核对（业务视角）

### 3.1 新建/编辑事件

```text
EditorScreen → CountdownHomeScreen._create/_edit
  → CountdownController.add/update (_mutationQueue)
      → 写封面/音频到受管存储（先写新资源）
      → events 修改
      → repository.save（规范 JSON + SHA-256；tmp → bak → rename）
      → 失败：恢复 events、删除新资源、抛出
      → 成功：删除旧资源（update/delete）
  → SnackBar
```

- 主流程的错误处理和回滚比较扎实（`countdown_controller.dart:572-616`、`201-288`）。
- **但 `_create` 把宠物奖励放进同一个 `_runMutation`**：

```dart
await widget.controller.add(...);
await widget.petController.rewardForCountdownCreated();
```

（`countdown_home_screen.dart:1452-1470`）

  若倒数日保存成功但宠物保存失败，`_runMutation` 捕获异常并显示“操作失败，请重试”（`1672-1689`），用户会认为倒数日没保存；再次提交会创建重复事件。见 P1-05。
- **首页 build 中触发宠物完成奖励**：

```dart
_queueCompletedCountdownRewards(events); // 303-305 行，在 build 中
...
unawaited(widget.petController.rewardForCountdownCompletion(event.id)); // 1489
```

  即使奖励写盘失败，`_queuedCompletionRewardIds` 已加入该事件 ID，本次会话不再重试，并产生未处理异步异常（P2-01）。

### 3.2 删除/批量操作

- 支持单条删除、复制；未发现批量多选删除/批量编辑功能（需求中“批量操作”在应用内对应 JSON/`.cdbak` 导入导出和模板批量创建，非列表多选）。审计结论：无已损坏的批量路径；导入替换属于破坏性批量操作，后续单列。
- 编辑页是否保留原图/音：`update` 保存成功后才删除旧媒体，失败删除新资源（`countdown_controller.dart:273-286`），设计正确。

## 4. UI/UX 与视觉系统审计

### 4.1 已有正面实现

- 深浅主题：Material `ThemeMode` + `app_theme.dart`（未在 `app.dart` 发现硬编码单一亮度；主题通过 `setup` 构建；玻璃策略有亮/暗分支）。
- 自适应：首页使用 `LayoutBuilder`（`countdown_home_screen.dart:226-232`、`2016-2018`、`4105-4109`、`4316-4324` 等）根据宽度调整头部/网格列数；桌面/移动使用不同入口（桌面浮层宠物、设置底部面板）。
- 空状态/占位/错误态：缺失封面使用 `_MissingCoverPlaceholder`（`countdown_home_screen.dart:3141-3157, 3168+`）；编辑页区分未设置/丢失/损坏（`countdown_editor_screen.dart:1833, 1883` 附近）；全局音频错误 SnackBar 并给重新导入入口（`app.dart:271` 附近）。
- 动画降级：`glass_motion.dart:24,53`、`interaction_effects.dart:13-14`、`jelly_button.dart:112-116`、`liquid_glass.dart:436-472, 578-609`、`liquid_glass_sampled.dart:463-702` 均读取 `MediaQuery.disableAnimations` 做降级；波形在暂停/离开前台时停表（`music_waveform.dart:75-105`）。
- 键盘快捷键：桌面支持 `Ctrl+F`、`Esc`、`Ctrl+N`（README 描述；首页有 `Shortcuts`/`Actions` 实现），符合桌面习惯。

### 4.2 缺口与风险

1. **无障碍（P2-11）**
   - 首页标题使用 `MediaQuery.withClampedTextScaling(maxScaleFactor: 1.2)`（`countdown_home_screen.dart:1724-1725`），限制用户系统字体缩放；正文/卡片大量小字号、固定 `SizedBox` 高度（首页 81 处 `SizedBox(height: ...)` 形态），超长标题/大字体下可能截断或溢出。
   - `Semantics`/`Tooltip` 总量约 45 处，主要覆盖图标按钮；月历日期格、进度条、状态变化（倒数完成/播放错误）缺少明确的 live region/语义标签测试。
   - 未发现 `MediaQuery.highContrastOf` / `boldText` / `platformBrightness` 对比度专门处理。
   - 没有无障碍 widget 测试（如 `meetsGuideline(textContrastGuideline)`、`androidTapTargetGuideline`）。
2. **跨平台视觉一致性（P2-11/P2-14）**
   - 无 golden 测试或跨平台截图回归；现有 `docs/COUNTDOWN_DAYS_SHOWCASE.pdf` 仅有 Windows x64 截图（且为旧测试基线快照）。
   - 桌面使用鼠标悬停透镜/拖拽/键盘快捷键，移动端依赖触摸；Android/iOS 布局是否与桌面窄窗口一致未验证。
3. **移动导出体验（P1-04）**：Android/iOS 导出写入私有 `ApplicationSupport/countdown_days/exports/`，UI 只显示路径；普通用户无法在文件管理器访问，实质不可用。
4. **macOS 导出（P1-03）**：沙盒仅 `files.user-selected.read-only`，保存面板拿到的路径写入需要 `files.user-selected.read-write`；静态审查判定为高风险，需 macOS 实机/模拟器运行确认。
5. **国际化（P3-01）**：界面文案硬编码中文，未引入 `flutter_localizations` 生成文案或 `intl` 日期格式；README 虽称跨平台，但非中文系统下无法本地化，日期格式固定 `yyyy-MM-dd`。不影响中文用户，属长期可维护性问题。
6. **错误反馈一致性**：导入/导出/宠物均有部分异常未捕获（P1-06）；建议所有用户触发写操作统一经 `_runMutation`/错误映射层，避免 SnackBar 丢失或未处理异常。

## 5. 电子宠物“团子”专项审计

### 5.1 模块职责与生命周期

| 部分 | 位置 | 审计结论 |
|---|---|---|
| 领域模型 | `pet_companion.dart:23-235` | 数据字段/默认值/衰减/升级/序列化齐全；`caredFor` 丢字段（P0-03）；`fromJson` 不校验 `schemaVersion` 且容忍缺字段默认值（兼容性好但损坏可能被静默当作旧数据） |
| 仓库 | `pet_repository.dart:14-64` | 文件名 `pet-companion.v1.json`，内容 `schemaVersion: 2`；直接 `writeAsString(flush: true)`，无 `.tmp`/`.bak`/原子重命名；读取 `FormatException`/`FileSystemException` 均返回 `null`（P1-02） |
| 控制器 | `pet_controller.dart:9-172` | 有 `_writeQueue` 串行化写；但先改 `_companion` 再 `await save`，无失败回滚（P1-01）；`initialize` 捕获所有异常重置为 starter；`isLoading` 初始为 true |
| 移动端底栏/弹层 | `pet_companion_sheet.dart` | 提供改名/签到/邀请；`_checkIn/_invite/_rename` 没有 catch（`307-326`、`301-304`）；`nameController.dispose()` 在 `await showDialog` 后执行，dialog 关闭后安全 |
| 桌面浮层 | `pet_desktop_overlay.dart` | 拖拽位置通过 `onPanUpdate`；`_care` 有 catch（`284-292`），`_checkIn/_invite/_rename` 无 catch（`294-305`）；`_actionButton` 只检查 `canAfford` 不检查 `isLoading`（`246-253`），初始化完成前可点击，存在与 `initialize()` 竞态 |
| 主应用集成 | `countdown_home_screen.dart:1452-1497`、`app.dart` | 创建奖励/完成奖励耦合进主流程（P1-05/P2-01）；`app.dart` 中 `unawaited(_petController.initialize())`（初始化异步，UI 立即交互） |
| 动画/资源 | `pet_desktop_overlay.dart`、`pet_companion_sheet.dart` | 使用 `AnimatedSwitcher` 等短动画，未见常驻 timer/AnimationController 泄漏；主要资源风险是重复 `notifyListeners` 与写射线 |

### 5.2 交互与成长计算

- 衰减：`withTimeDecay`（`pet_companion.dart:132-143`）每 45 分钟扣 1 心情/2 精力，`lastCaredAt` 按整步推进，负时间差视为 0（系统时钟回拨安全）；`copyWith` 钳制 0..100。
- 升级：`while (experience >= level * 24)` 循环，经验溢出保留；`level` 在 `fromJson/copyWith` 钳制 1..999，但 `caredFor` 内直接 `level += 1` 且新建对象，极端情况下可超过 999（低概率，建议顺带钳制）。
- 奖励：
  - 签到 +10/日：`lastCheckInAt` 同日判断；被 P0-03 清空后可重复领。
  - 邀请 +30/日，最多 5 次：依赖 `inviteRewardCount`/`lastInviteAt`；被 P0-03 清空后上限失效。
  - 创建 +12：无上限/无频率限制，创建后删除可反复刷金币（P3 建议考虑按事件 ID 去重或每日上限；当前金币仅用于宠物互动，非支付资产）。
  - 完成 +50/事件 ID：`completedCountdownIds` 保存最近 500 个；被 P0-03 清空后会重复发；500 上限意味着超过 500 个历史完成事件后最早的可再次领奖（可接受但需注意）。
- 信号完整性：`_sameDay` 使用本地年月日（`pet_controller.dart:160-165`），跨时区旅行可能改变“今天”的判定；无显式时区处理，按本地日历日行为可接受，需文档说明。

### 5.3 推荐修复顺序

1. 修复 `caredFor` 字段透传 + 单元测试（P0-03）。
2. 将 `PetController._mutate` 改为“先计算 next → 暂存 previous → await 保存成功后再替换 `_companion` 并通知；失败保持 previous 并抛出”，或在失败时回滚并通知；`initialize` 失败不要以 starter 覆盖磁盘，应进入只读/错误态或至少保留损坏副本并提示（P1-01）。
3. 宠物仓库改用与主仓库同级的原子写 + 备份恢复，保留 `pet-companion.v1.json` 文件名避免丢用户数据，明确内部 schema；加载失败可回退 `.bak`，再失败向上抛出由 UI 提示（P1-02）。
4. 解除首页创建与宠物奖励的事务耦合，将奖励改为独立的 best-effort 异步任务，成功/失败提示分离（P1-05）。
5. UI 全部 catch 保存异常并提示；浮层动作按钮增加 `isLoading` 禁用；`Clipboard.setData` 失败时给出提示而非阻断后续逻辑（按产品语义处理）。
6. 如仍保留完成奖励 build 触发，改为在 `initState`/事件变更回调/生命周期安全位置调度并捕获错误（P2-01）。

## 6. 本报告对应测试计划（建议，尚未实施）

| 目标 | 新增/调整测试 | 实际价值 |
|---|---|---|
| P0-03 | `PetCompanion` 单元测试：设置全部字段后执行 feed/play/rest，断言签到/邀请/创建奖励/完成 ID 保持不变；`PetController` 同日签到 → 喂食 → 次日之前检查 `canCheckIn` | 直接防止持久化数据丢失与重复领奖 |
| P1-01 | 注入 `save` 抛异常的 `PetRepository`，断言内存状态、通知次数与磁盘不变；记录 `load` 异常模拟损坏文件，断言不被 starter 覆盖 | 验证写失败一致性与损坏保护 |
| P1-02 | 宠物仓库：写 `.tmp` 注入失败/中断、主文件损坏回退 `.bak`、schema 字段校验 | 与主仓库同等级恢复保证 |
| P1-08 | `CountdownExchange.inspect` + 格式化函数对 `+08:00`、`-05:00`、跨日、全天偏移的测试；在 `TZ=Asia/Shanghai`/`America/New_York` 运行 | 防止跨时区日期偏移 |
| P1-09 | 导入含空格/中文/超长 ID 的事件，再调用 `update(coverBytes: ...)`，断言导入在校验阶段明确拒绝或编辑可保存 | 统一 ID 规则，防半可用数据 |
| P1-04/P1-03 | Widget/平台 channel 测试导出调用路径；macOS 沙盒手工验证导出写文件 | 验证导出真实可用 |
| P2-11 | 增加 `meetsGuideline(textContrastGuideline)`、大字体/高对比度/语义 widget 测试与至少关键页面 golden | 量化可访问性和视觉一致性 |
| P3-01 | 若引入 l10n，增加 en/zh 文案冒烟测试 | 防止硬编码回归 |

所有测试完成后执行 `dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze --fatal-infos --fatal-warnings`、`flutter test --coverage` 与相应平台 CI。本审计阶段未执行这些命令。