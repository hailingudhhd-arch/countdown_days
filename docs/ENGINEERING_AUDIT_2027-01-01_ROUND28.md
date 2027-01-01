# Countdown Days Round28 全项目缺陷清理与回归治理报告

审计日期：2027-01-01  
基线提交：`e639df3`（`docs: align release checklist and platform baselines with Round27`，本地与远端 `origin/main` 一致）  
代码提交：`f5967ea`（`fix: close defect cleanup gaps in recovery, dates, media and a11y`，23 files changed, 998 insertions(+), 42 deletions(-)）  
执行依据：用户新下发的《Countdown Days 全项目缺陷清理与回归治理任务》附件；本轮只做缺陷修复与回归治理，不新增产品功能，不改变共享数据格式/schemaVersion，不删除测试、不降低断言、不屏蔽日志。

## 1. 全部发现的问题及严重程度

### 1.1 本轮已确认并修复的问题（10 项）

| 编号 | 严重程度 | 领域 | 问题 | 处理 |
| --- | --- | --- | --- | --- |
| F1 | P0/P1 | 备份恢复/事务 | `.cdbak` v2 恢复 journal 只用“当前事件 != 恢复前事件”判断是否已提交；恢复只改宠物/设置/背景或事件与恢复前完全相同时，已提交数据会被误判为未提交并回滚/删除新资源；同时 `newEventsDigest` 对归档相对路径计算，未对保存后的受管路径计算 | 已修复 |
| F2 | P0/P1 | 媒体存储 | `ManagedFileStore.save`（封面/音频共用）写临时文件并改名后不回读目标字节；截断/损坏/被干扰文件可被当作成功保存返回，且失败时可能留下损坏新文件 | 已修复 |
| F3 | P1 | 导出文件 | `writeCountdownExportFile`/`writeCountdownExportBytes` 改名后不回读导出文件；截断的 JSON/备份可被报告为导出成功 | 已修复 |
| F4 | P1 | 日期/缓存 | 已过期的定时事件在本地午夜前 `isToday` 仍为 true，但 `CountdownController.events` 排序缓存跳过所有 `isPast` 事件，缓存有效期拖到更远未来边界；首页按事件列表 identity 缓存的“今天/已结束”计数与筛选跨午夜陈旧 | 已修复 |
| F5 | P1 | 日期/时区 | UTC 标记的全天事件在 `CountdownTickIndex` 和首页声音边界中使用 `DateTime.utc(...)` 计算本地日历边界，非 UTC 设备上完成边界偏移 UTC 偏移量（例如 UTC+8 早/晚 8 小时）；与 `CountdownEvent.isCompletedAt` 的字段日历语义不一致 | 已修复 |
| F6 | P1 | 跨设备同步 | Wear 同步在 controller 重载/修复回读失败（`hasReadError=true`、内存事件为空）时仍向手表发布全量删除差分，可能清空手表侧事件 | 已修复 |
| F7 | P1 | 共享契约/导入 | 导入/字段校验未执行 `countdown-event.schema.json` 的字符串约束（id≤128、title≤240、emoji 1–32、可选媒体字符串非空、里程碑 label 非空）；旧数据中 `coverImagePath/soundPath/soundName` 为空字符串时读取后再次序列化会写回 `""` 违反 schema | 已修复 |
| F8 | P1 | 媒体/主题缓存 | 背景图同扩展名替换复用固定文件名，而 `FileImage` 缓存键只含路径+scale；全屏背景与 128px 设置缩略图继续显示旧图 | 已修复 |
| F9 | P1/P2 | 编辑器/状态生命周期 | 导入事件可合法使用 0001–9999 年；编辑器日期选择器固定 `1900..2200`，编辑 2200 年以后或 1900 年以前事件时 `showDatePicker` 范围断言/初始日期越界，开始日期还可能 `lastDate < firstDate` | 已修复 |
| F10 | P2 | 无障碍 | 首次启动引导覆盖首页但未阻断下层语义树，屏幕阅读器仍能聚焦视觉上被遮挡的首页按钮/卡片 | 已修复 |

### 1.2 已观察但本轮未修改的事项（详见第 8 节）

| 编号 | 严重程度 | 事项 | 结论 |
| --- | --- | --- | --- |
| O1 | P3（观察） | v1 旧格式 journal 在“无资源且事件 JSON 与恢复前完全相同”的成功恢复残留日志时会走回滚分支并返回 `rolledBack=true` | v1 事务只涉及事件与事件引用资源；有资源时解析后路径必变化，无资源时回滚写入相同字节为安全 no-op；保持 v1 journal 字段兼容不扩展 |
| O2 | P2（边界） | `CountdownTickIndex.hasUnprocessedCompleted` 的已结清缓存只用数量判断 `completedIds.length >= _settledCompletedIdCount` | 当前应用仅有“全量恢复同时替换事件并失效排序缓存 → 新 tick index”路径；未发现无事件替换的宠物 ledger 换集合路径。已记录下一轮指纹化加固 |
| O3 | P2（边界） | v2 已提交恢复分支（journal 残留清理）不重新校验 `plannedResources` 文件存在/摘要 | 成功提交前已做完整资源/模块最终回读校验；仅“提交成功校验后、日志清理前崩掉且资源随后损坏/丢失”时不会在恢复分支报告；启动数据健康检查可发现缺失资源，不自动改数据 |
| O4 | 发布阻断 | 五平台 L2/L3/L4 与 Wear OS/HarmonyOS 真机、正式签名验收未完成 | 当前 Linux 主机无 Android SDK/模拟器、Xcode、Windows 桌面、GTK 开发环境、Wear/HarmonyOS 设备；保持“未验证/阻塞”，详见第 7 节 |

## 2. 根因分析

1. **F1 事务提交判定依据不充分**：恢复流程先写 journal 再保存事件/模块/资源；旧恢复代码把“当前事件字符串与恢复前不同”当作提交标志，但 v2 恢复可能保留相同事件而只改其他模块，且摘要曾按归档内相对路径计算，与实际持久化事件（已解析为受管路径）不一致。修复为在写 journal 前基于 `prepared.resources.expectedManagedPath` 解析出预期事件列表并计算 `newEventsDigest`；恢复时计算当前事件摘要，只有 `currentIsNew && allModulesNew` 才视为已提交，回滚条件仍按 `!currentIsPrevious` 判断。
2. **F2/F3 把“rename 成功”等同于“内容落盘正确”**：文件系统重命名只保证目录项变化，不保证临时文件写入完整或目标未被截断；旧代码在 rename 后直接删除 `.bak` 并返回成功。统一在 rename 后逐字节回读目标，失败时删除本次已替换的目标并从 `.bak` 恢复原版本，再删除临时文件。
3. **F4 列表缓存边界集合不完整**：事件状态既有 `isPast` 又有 `isToday` 两个独立维度；排序缓存只处理未来边界，遗漏“已过期但仍在今天”的定时事件到本地午夜的边界。补上该边界后缓存会在午夜失效并生成新列表 identity，首页既有 identity 缓存即可刷新。
4. **F5 日历日期被当作 UTC 瞬间**：全天语义在模型中是“写出字段的日历日期”（`isCompletedAt` 按字段比较），但 tick index/首页声音调度对带 UTC 标记的历史/导入值用 UTC 午夜比较，产生本地时区偏移。统一按 `DateTime(target.year, target.month, target.day + 1)` / `DateTime(occurrence.year, occurrence.month, occurrence.day)` 本地日历边界处理。
5. **F6 读取错误被当作“用户删除了全部事件”**：controller 读取失败时保留磁盘但内存 `_events` 清空并置 `hasReadError`；同步层只跳过 `isLoading`，于是空列表与上次同步快照差分出全量 delete。读取错误期间直接跳过发布，保留上一次成功同步状态，恢复后正常差分。
6. **F7 契约只落在 JSON Schema**：Dart 校验器只覆盖空 id/标题/颜色/日期；`fromJson` 又把空媒体字符串原样保留并在 `toJson` 输出。导入校验补齐 schema 同源字符串约束；读取端把旧数据中的空可选媒体字符串归一化为 `null`（序列化省略字段），保持旧数据可读兼容。
7. **F8 图片缓存键不含文件内容**：背景保存固定文件名导致同扩展名替换路径不变，Flutter `FileImage`/`ResizeImage` 缓存键只由路径、scale 组成，必须显式 `evict`。新增共享 `evictBackgroundImageCache`，在选新图、重置背景、切预设、完整备份恢复后调用，分别清理 1024×640 与 128×128 两个 provider key。
8. **F9 日期选择器范围假设过窄**：编辑器默认假定导入/新建日期在 1900–2200；事件模型和导入校验却支持 0001–9999。按当前 `_date` 动态扩展 `firstDate/lastDate`，开始日期对 1900 前目标扩展到公元 1 年并使用日历构造避免 DST 偏差。
9. **F10 视觉遮挡不等于语义遮挡**：`FirstRunOnboarding` 的 `Material`/`Column` 只覆盖自身绘制区域，Stack 另一兄弟节点仍在语义树中。用 `BlockSemantics` 包住引导层，阻断下层屏幕的语义焦点；实测点击原本已被拦截，回归测试同时验证点击拦截与语义隐藏。

## 3. 修改文件与具体修改内容

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/data/full_backup.dart` | v2 journal 写入前按预期受管路径解析事件并计算 `newEventsDigest`；`_recoverInterruptedImportV2` 改为摘要比对 `currentIsNew && allModulesNew` 判提交，回滚仅 `!currentIsPrevious` 恢复事件，`restoredEventCount` 使用实际当前事件数 |
| `lib/features/countdowns/data/managed_blob_store.dart` | rename 后强制回读目标字节并精确比较；失败时删除本次已替换目标、从 `.bak` 恢复上一版；新增仅用于测试的 `afterTargetReplaced` 注入点（默认 null，不改变生产行为/数据格式） |
| `lib/features/countdowns/presentation/countdown_data_transfer_dialogs.dart` | `writeCountdownExportBytes` 增加可选测试钩子 `afterTargetReplaced`，rename 后精确回读目标；失败时恢复 `.bak`（无旧文件则删除损坏新文件）并清理 `.tmp` |
| `lib/features/countdowns/application/countdown_controller.dart` | 排序缓存边界：`status.isPast && !allDay && status.isToday` 的定时事件在下一个本地午夜过期（若边界不晚于当前则当前+1μs），生成新列表 identity 使首页计数/筛选刷新 |
| `lib/features/countdowns/domain/countdown_tick_index.dart` | 全天完成边界不再区分 `isUtc`，统一按字段构造本地日历次日零点 |
| `lib/features/countdowns/presentation/countdown_home_screen.dart` | `_completionBoundaryFor` 对全天事件统一返回本地日历日期零点，去掉 UTC 偏移分支 |
| `lib/sync/wear_sync_binding.dart` | `_syncFromController` 在 `isLoading` 跳过之后增加 `if (_controller.hasReadError) return;`，读取错误期间不发布快照/删除差分 |
| `lib/features/countdowns/data/countdown_exchange.dart` | `validateEventFields` 新增 id/title/emoji runes 长度约束、emoji 非空、媒体字符串非空、里程碑 label 非空校验及中文错误文案 |
| `lib/features/countdowns/domain/countdown_event.dart` | 新增 `_readOptionalMediaString`，`fromJson` 将 `coverImagePath/soundPath/soundName` 空字符串归一化为 null，`toJson` 不再写出空字符串字段 |
| `lib/app/memory_safe_image.dart` | 新增 `evictBackgroundImageCache(path)`，按 1024×640 与 128×128 两个 `memorySafeImageProvider` 缓存键逐项 `evict` |
| `lib/app/app.dart` | 选背景保存后、重置/切预设删除旧背景后、完整备份恢复设置后调用背景缓存清理；首次启动引导外层加 `BlockSemantics` |
| `lib/features/countdowns/presentation/countdown_editor_screen.dart` | `_pickDate` 动态包含当前 `_date` 的 `firstDate/lastDate`；`_pickStartDate` 对 1900 前目标扩展下界到公元 1 年、用日历构造计算前一天并保证 `lastDate >= firstDate` |
| `docs/ARCHITECTURE_DEPENDENCIES.md` | 架构审计自动更新：新增 1 条 `app -> app` 内部 import（`memory_safe_image` 引用 `platform_file_image`），扫描 75 文件/217 imports/0 违规/2 已知循环 |

## 4. 修复前后行为对比

| 编号 | 修复前 | 修复后 |
| --- | --- | --- |
| F1 | 已提交 v2 恢复残留 journal 时，若事件列表与恢复前相同（仅宠物/设置/背景变化）会被当未提交，回滚宠物/设置/背景并删除新资源；再次恢复可能因 staging 已清理失败 | 摘要识别已提交状态，`handled=true, rolledBack=false`，宠物/设置/新事件与资源均保持；事件变化+资源恢复同样保持新事件与封面 |
| F2 | 封面/音频 rename 后即使目标字节错误也返回成功并删除 `.bak` | 回读不一致抛 `FileSystemException('封面/音频/… 写入回读校验失败。')`，恢复旧文件，清理 `.tmp`；新文件场景删除损坏目标 |
| F3 | 导出 JSON/`.cdbak` 可静默写出截断文件并提示成功 | 导出 rename 后回读失败会报错，恢复原导出文件（无旧文件则删除损坏目标），不删除 `.bak` 直到校验通过 |
| F4 | 已过期定时事件跨午夜后 `controller.events` 返回同一 list identity，首页“今天/已结束”计数和筛选保持旧值 | 午夜边界触发新列表 identity，`isToday=false`，计数/筛选刷新 |
| F5 | UTC 标记全天事件在 UTC+8 设备上 `completedCountAt` 与 `isCompletedAt` 相差 8 小时，首页声音可能在错误时间播放 | 与模型日历日期语义一致，按本地零点切换完成状态/播放提醒 |
| F6 | 存储读取失败重载后 Wear 收到全量 `delete` 操作，手表事件被清空 | 读取错误期间保留上次成功同步快照（revision/事件不变），恢复成功后仅发送变更 upsert |
| F7 | 导入可接受 129 字符 id、241 字符标题、33 字符 emoji；旧空媒体字段再次导出写出 `""` 违反 schema | 导入预览/字段校验拒绝违例并给出中文错误；空媒体字段读取归一化为 null 且不再输出，兼容旧数据 |
| F8 | 同扩展名换背景图后全屏和设置缩略图继续显示旧图 | 保存/重置/预设/恢复路径主动清除解码缓存，下一帧加载新图 |
| F9 | 打开 2300 年事件点日期按钮触发范围断言；打开 1800 年事件点开始日期按钮范围反置 | 两个日期选择器正常打开，无异常且保留远未来/远过去日期 |
| F10 | 引导打开时屏幕阅读器仍可聚焦被遮挡的首页卡片/更多按钮 | `BlockSemantics` 阻断下层语义，仅暴露引导层语义；点击仍被遮挡 |

## 5. 新增及修改的测试

本轮新增 13 项回归测试（均完整纳入全量测试集，无删除/弱化既有断言）：

| 测试文件 | 新增/修改内容 |
| --- | --- |
| `test/features/countdowns/data/full_backup_test.dart` | 新增 2 项：`v2 已提交恢复即使事件未变化也不会被恢复日志误回滚`、`v2 已提交的资源恢复在日志残留时保持新事件与资源`；`_BlockingSaveRepository` 新增 `releaseBlockedSave()` |
| `test/features/countdowns/data/cover_image_store_test.dart` | 新增 1 项：`verifies managed bytes after rename and restores the previous cover on corruption`（介质回读、旧图恢复、新图清理） |
| `test/features/countdowns/presentation/countdown_data_transfer_test.dart` | 新增 1 项：`export write verifies read-back and restores the previous file`（导出回读、旧文件恢复、新文件清理） |
| `test/features/countdowns/application/countdown_sort_cache_test.dart` | 新增 1 项：`expires the sorted cache at midnight for a past timed event still marked today` |
| `test/features/countdowns/domain/countdown_tick_index_test.dart` | 新增 1 项：`treats UTC-flagged all-day events as local calendar dates`，并把 UTC 全天事件加入原有穷举一致性用例 |
| `test/sync/wear_sync_binding_test.dart` | 新增 1 项：`read-error reload does not publish deletion ops to the wrist`；`_MemoryRepository` 增加 `failLoad` |
| `test/features/countdowns/data/countdown_exchange_test.dart` | 新增 2 项：`enforces shared schema string limits and normalizes legacy empty media fields`、`validateEventFields reports empty fields on constructed events` |
| `test/app/background_image_cache_test.dart` | 新建 1 项：`same-extension background replacement keeps the same FileImage cache key until evicted`（路径相同、key 相同、evict 清除全屏与缩略图缓存） |
| `test/features/countdowns/presentation/countdown_ui_stability_test.dart` | 新增 2 项：`editing an imported far-future event opens the target date picker`、`editing an imported far-past event opens the start date picker` |
| `test/app/first_run_onboarding_test.dart` | 新增 1 项：`onboarding overlay blocks taps to the home controls underneath`（同时验证点击拦截与 `BlockSemantics` 隐藏下层语义） |

## 6. 完整测试执行结果

执行环境：Linux 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1（Linux x64，主机时区 UTC+8），无 Android SDK/模拟器、无 Xcode/Windows/GTK 桌面环境。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 187 files (0 changed)`，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 全量测试（含覆盖率） | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | `+659 ~1: All tests passed!`，退出码 0（共 660 项：659 通过 + 1 项 Windows-only 跳过；基线 647 项 + 本轮新增 13 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部通过：核心业务 1106/1210=91.40%（≥90%）；存储与文件读写 3574/4157=85.98%（≥83%）；JSON 导入导出 1723/1986=86.76%（≥84%）；全部 `lib/` 15213/17506=86.90%（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked` |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | `PASS compat vectors (python): 15 checks` |
| 架构依赖审计 | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`（2 个均为既有白名单循环） |
| HarmonyOS 静态契约/设计检查 | `node harmony_app/scripts/verify_contract_logic.mjs`、`node harmony_app/scripts/verify_compat_vectors.mjs`、`node harmony_app/scripts/verify_design_tokens.mjs`、`python3 harmony_app/scripts/verify_project_layout.py` | 全部 PASS：参考契约向量、JS/ArkTS 兼容向量 16 项、89 个设计 token/4 主题、Stage 布局与 `.cdbak` 静态检查 |

## 7. 各平台构建和验证结果

验证等级严格按项目 `docs/PLATFORM_ACCEPTANCE.md` 定义：L0 静态检查与自动化测试；L1 CI 构建产物；L2 模拟器/桌面运行；L3 真机运行；L4 正式签名与发布。未实际执行的项目不标记通过。

**本轮代码提交 CI 结果（`f5967ea`）**：
- Cross-platform CI run `53058801388`：`completed / success`，8 个 job 全部 success（Dependency security audit、Format/analyze/test/coverage、iOS simulator build、Linux release build、Android release APK、Windows release build and installer、macOS release build、CI summary）：https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53058801388
- Data Contract and HarmonyOS Native CI run `53058801311`：`completed / success`：https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53058801311

上述 CI 只属于 L1 构建与静态契约检查，不等于 L2/L3/L4 运行或签名验收。

| 平台/工程 | L0 静态与单测 | L1 CI 构建 | L2 模拟器/桌面 | L3 真机 | L4 签名/发布 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| Dart/Flutter 公共层（Linux 主机） | 通过（格式/分析/660 项测试/覆盖率/契约/架构） | 通过（run 53058801388：Format/analyze/test/coverage 3m29s；Dependency security audit success） | 不适用（本机无桌面会话） | 不适用 | 不适用 | 覆盖数据模型、存储、备份恢复、媒体、日期、同步、宠物、UI/无障碍、主题/响应式等单元与 Widget 测试 |
| Android | 本机无 Android SDK/JDK 工具链，未执行 | 通过（run 53058801388：Android release APK，3m46s） | 未验证 | 未验证 | 未验证（无正式 keystore） | 原生闹钟/通知/音频/导出通道仅保持源码检查与 Dart 侧测试，不宣称实机通过；Android release 在无 `key.properties` 时仍回退 debug 签名 |
| iOS | 本机无 Xcode，未执行 | 通过（run 53058801388：iOS simulator build，7m42s） | 未验证 | 未验证 | 未验证（未签名） | 仅模拟器 Debug 编译（CI），无真机/模拟器运行验收 |
| macOS | 本机无 macOS 环境，未执行 | 通过（run 53058801388：macOS release build，5m29s） | 未验证 | 未验证 | 未验证（未签名/公证） | 沙盒权限、保存面板、原生通信未实测 |
| Windows | 本机无 Windows 环境，未执行 | 通过（run 53058801388：Windows release build and installer，4m0s） | 未验证 | 未验证 | 未验证（未签名） | 窗口生命周期、托盘、安装包升级未实测；共享 DART 存储测试已在 Linux 覆盖跨平台逻辑与 `.replace.bak` 分支单测 |
| Linux 桌面 | 本机无 GTK/显示环境，未构建运行 | 通过（run 53058801388：Linux release build，1m57s） | 未验证 | 未验证 | 不适用 | 不能把 Linux 主机上的 `flutter test` 当作 Linux 桌面运行通过 |
| Wear OS 独立工程 | 共享 compat 向量（Python/JS）通过；本机无 Gradle/Android SDK，未编译 | CI 未包含 Wear 工程构建 | 未验证 | 未验证 | 未验证 | 手表同步协议、配对、离线缓存、圆屏/方屏交互未运行验证 |
| HarmonyOS 独立工程 | 4 个静态脚本通过；本机无官方 HarmonyOS SDK/Hvigor/设备 | CI Data Contract run `53058801311` success（OpenHarmony 公共 SDK 未签名预检） | 未验证 | 未验证 | 未验证（未签名） | 官方 HarmonyOS SDK 编译、HAP 签名安装、Stage 生命周期、通知/音频/折叠状态未实测；OpenHarmony 公共 SDK 预检不代表官方验收 |

## 8. 尚未解决的问题及原因

1. **O1 v1 旧 journal 相同事件恢复状态判定（P3 观察，未改代码）**：v1 旧格式不恢复宠物/设置/背景，仅恢复事件和事件引用资源；资源恢复会解析出新的受管路径从而使事件变化，只有无资源且事件完全相同的情况会回滚并返回 `rolledBack=true`，但写入的是相同字节，数据语义无损。为保持旧 journal schema 兼容不新增字段；若未来仍保留 v1 导入路径，可在下一轮做格式升级或显式 no-op 判定。
2. **O2 tick index 已结清缓存按数量判断（P2 边界，未改代码）**：当前唯一替换宠物台账的路径（完整备份恢复）紧接着会替换事件并令排序缓存失效，从而重建 tick index；未发现独立宠物恢复路径。若未来增加“只恢复宠物”入口，需在 ledger 恢复后强制重建 index 或缓存台账指纹。本轮已通过代码路径核查，无当前可复现数据丢失。
3. **O3 v2 已提交日志残留分支不复核资源摘要（P2 边界，未改代码）**：完整恢复在声明成功前已逐一回读事件、模块、资源摘要；journal 残留清理分支只负责确认提交态并清理日志。如果成功校验后进程在清理前中断且资源随后被外部损坏，恢复不会修复该资源，需依赖数据健康检查/孤儿扫描提示；下一轮可在 commit 恢复分支增加资源存在/摘要校验并报警。
4. **O4 五平台 L2/L3/L4 与 Wear/HarmonyOS 真机验证（发布阻断）**：当前环境为无 Android SDK/adb/模拟器、无 Xcode、无 Windows、无 GTK 桌面、无官方 HarmonyOS SDK、无 Wear 设备的 Linux 云主机；按附件要求不得用静态检查/CI 构建代填真机或模拟器通过。Android 正式签名仍缺真实 keystore，macOS/Windows/iOS 正式签名/公证未配置。
5. **审计深度边界**：本轮对数据模型/存储/备份恢复/媒体写入/日期时区/控制器缓存/同步/编辑器/启动引导/契约/架构依赖做了源码级检查并补回归；`countdown_home_screen.dart`、`countdown_editor_screen.dart`、`data_health_repair.dart` 等 2000+ 行巨型文件采用历史回归测试 + 定向缺陷路径审计，未声称逐行全量复审；平台原生 Kotlin/ArkTS/Kotlin Wear 工程仅做静态抽查与脚本验证，未进行平台编译和运行。

## 9. 可能存在的剩余回归风险

1. **F2/F3 写入回读新增 I/O 开销**：大封面（上限 10 MB）或大导出文件保存后会多一次完整回读，低速存储设备上 UI 保存耗时增加；当前均在异步文件操作内执行，不阻塞主线程，但需要在真机大文件导出/导入场景观察耗时。
2. **F8 缓存清除只针对两个已知 provider 尺寸**：若未来新增其他尺寸的背景缩略图或 `ImageProvider` 包装，需要同步加入 `evictBackgroundImageCache` 的尺寸列表，否则同路径替换可能局部残留旧图。
3. **F4/F5 边界测试使用主机时区 UTC+8**：已覆盖 UTC 标记与本地日界线；对夏令时切换（23/25 小时日）、`DateTime` UTC 与本地混用、系统时钟回拨的极端组合仍依赖既有日期测试与下一轮增加多时区向量（如 `TZ=America/New_York`、`Europe/Berlin` 的 CI 子任务）。
4. **F7 校验严格化与历史数据**：空媒体字符串已做读取归一化兼容，但若存在更早期版本写入的超长 id/title/emoji 或空 emoji，导入/编辑时会进入错误提示路径而非静默保存；属于契约对齐后的预期行为，但真机旧数据升级前建议用数据健康检查先扫描。
5. **F1/O3 仅覆盖逻辑崩溃路径**：Windows 文件锁、杀毒软件占用导致 rename/replace 失败、电源掉电导致文件系统元数据丢失等靠单测注入无法完全复现，仍需 Windows/Android 真机中断恢复验收。
6. **平台原生差异**：Android 闹钟/通知、HarmonyOS ReminderService、Wear 同步/缓存、iOS/macOS 音频会话与沙盒文件访问仅通过静态审查/共享契约，未在对应平台运行，不能排除平台 API 行为差异。

## 10. 下一轮稳定性改进计划

1. **P1：完成平台端到端验收补齐**：在可用真机/模拟器上按 `docs/PLATFORM_ACCEPTANCE.md` 逐项执行五平台 L2/L3/L4；优先 Android 中断恢复/通知/导出、Windows 安装升级/文件锁恢复、iOS/macOS 沙盒保存/音频会话。
2. **P1：多时区与 DST 回归**：增加 `TZ=UTC`、`America/New_York`（DST 春/秋切换日）、`Europe/Berlin` 的测试矩阵，覆盖全天 UTC 标记、排序缓存午夜边界、重复事件月末/闰年/夏令时；补充首页声音边界 widget 级验证。
3. **P2：O2/O3 加固**：为 `CountdownTickIndex` 增加已完成 ID 集合指纹（或在 PetController restore 后主动重置 index）；v2 已提交残留 journal 恢复分支校验 `plannedResources` 存在性与摘要，不匹配时保留日志并提示数据健康检查而不静默清理。
4. **P2：v1 兼容路径清理**：明确 v1 旧备份导入的长期兼容窗口；在保持旧数据可读的前提下评估统一 journal 版本或为相同事件恢复返回准确状态。
5. **P2：补充跨平台 IO/大文件测试**：为 `ManagedFileStore`、导出写入增加大文件、并发保存、低磁盘/只读目录、Windows 文件被占用等故障注入；覆盖 `storage_directory.dart`、`android_countdown_alarm_bridge.dart`、`windows_background_bridge.dart` 等低覆盖率平台 IO 文件。
6. **P3：真机性能与资源观察**：在真机测量 10 MB 封面/完整备份导出回读耗时、背景缓存清理后的解码内存峰值，并记录基准对比；继续禁止扩大产品功能范围。

---

**最终验收声明**：本轮所有已确认并修复的 10 项问题均有对应源码修改、定向回归测试和全量测试证据；全量 660 项测试（659 通过 + 1 项 Windows-only 跳过）通过，覆盖率门槛通过，共享契约与架构审计通过；未修复观察项与未验证平台已如实列出，不宣称全平台验收完成或正式发布就绪。
