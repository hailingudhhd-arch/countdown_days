# 二次开发指南

本文件面向准备阅读源码、修复问题或扩展功能的开发者。项目使用 Flutter 单代码库，目标平台为 Windows、Linux、macOS、Android、iOS。

配套文档：[架构说明](ARCHITECTURE.md)（源码结构、状态流、存储与导入时序）、[模块依赖治理](ARCHITECTURE_GOVERNANCE.md)、[依赖审计快照](ARCHITECTURE_DEPENDENCIES.md)、[测试报告](TEST_REPORT.md)、[故障排查](TROUBLESHOOTING.md)、[平台兼容性](PLATFORM_COMPATIBILITY.md)、[五平台验收表](PLATFORM_ACCEPTANCE.md)、[隐私政策](PRIVACY.md)、[发布检查清单](RELEASE_CHECKLIST.md)、[第三方组件与素材说明](THIRD_PARTY_NOTICES.md)。

## 环境与工具链

- 精确版本固定在 `toolchain_versions.json`：Flutter `3.47.1`、Dart `3.13.1`、Xcode `16.4`、OSV-Scanner `2.8.1`。`.fvmrc` 的 Flutter 版本与 `pubspec.yaml` 的 Dart SDK 约束必须与清单一致，`test/tooling_config_test.dart` 会校验。
- 五平台应用标识与显示名：Android/Linux/Windows 单实例互斥量为 `io.github.hailingudhhd.countdown_days`，iOS/macOS Bundle ID 为 `io.github.hailingudhhd.countdownDays`，显示名统一为“倒数日”；版本号由 `pubspec.yaml` 的 `version` 派生，Windows 安装脚本默认版本需与之同步。
- 校验本机工具链（可指定自定义 Flutter/Dart 路径；macOS 可追加 `--xcode`）：

```powershell
dart tool/verify_toolchain.dart
```

- 常用检查（含覆盖率门槛）：

```powershell
flutter pub get
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub
flutter test --no-pub --coverage --coverage-path=coverage/lcov.info
dart tool/coverage_report.dart --input coverage/lcov.info --markdown coverage/coverage-summary.md --json coverage/coverage-summary.json --enforce
```

也可使用仓库脚本（自动执行工具链校验、格式、静态分析、覆盖率测试与门槛检查）：

```powershell
.\scripts\check.ps1
```

```bash
./scripts/check.sh
```

- 运行应用：

```powershell
flutter run -d windows
```

- 构建 Windows Release 并打包：

```powershell
flutter build windows --release
.\scripts\package_windows.ps1
```

`package_windows.ps1` 生成 `dist/countdown-days-<版本>-windows-x64.zip`、安装包与 `SHA256SUMS-windows.txt`；需要 Inno Setup 6（`iscc`），仅验证 ZIP 时可加 `-SkipInstaller`。安装脚本位于 `installer/`。不要在未确认的情况下覆盖用户真实数据目录。

## 首次运行与无音频默认路径

- 全新克隆不需要自行准备音乐：仓库包含自著的 CC0 示例提示音 `assets/audio/library/sample_chime.wav`，启动后会出现在编辑页内置音频选择器中。
- `暮春.ogg` 是可选曲目，因 `.gitignore` 排除 `*.ogg` 而不会出现在 GitHub 克隆中。`resolveAvailableBundledSoundPaths()` 会在运行时按 `AssetManifest` 过滤真实打包文件；不可用的曲目不会显示，缺失可选曲目或资源清单读取失败时都降级为静音默认路径，不影响启动、编辑或构建。
- `main.dart` 在启动阶段调用 `runStartupMediaCheck()` 并把结果写入诊断中心（不阻塞首帧、不抛出异常）。排查内置音频缺失时先看诊断 JSON 的 `startupMedia` 字段。
- 新增合法音频时同时更新 `bundled_sound_catalog.dart`、`assets/licenses/AUDIO-NOTICES.md` 与相关测试；不要提交未获授权的音频。

## 工程诊断中心（Debug / Profile）

使用 `--dart-define=COUNTDOWN_DIAGNOSTICS=true` 在 Debug 或 Profile 构建中开启，Release 构建始终关闭且所有采样方法为 no-op：

```bash
flutter run --dart-define=COUNTDOWN_DIAGNOSTICS=true
```

开启后，首页 → 设置 → 数据区 → “打开工程诊断中心”可查看并复制 JSON 报告，内容包括：最近一次设备能力快照与布局决策、帧耗时分布、RSS 环形缓冲与内存分项状态、Widget 重建次数、图片/音频缓存统计、数据读写/导入导出耗时、手机-手表同步诊断、首次媒体检查结果。主机侧拿不到 PSS、Dart Heap、Native Heap 时会明确标记 `host-rss-only`，不会用 RSS 冒充分项内存。

## Wear OS / HarmonyOS 与契约检查

- 共享契约与兼容向量：`python3 shared_contracts/scripts/verify_contracts.py`、`python3 shared_contracts/scripts/verify_compat_vectors.py`、`node harmony_app/scripts/verify_compat_vectors.mjs`、`python3 tool/compat/run_compat_lab.py`。
- HarmonyOS 静态检查：`python3 harmony_app/scripts/verify_project_layout.py` 与 `node harmony_app/scripts/verify_design_tokens.mjs`。
- OpenHarmony 公共 SDK 预检（仅编译未签名 HAP，不代表官方 HarmonyOS 或真机验收）：`bash harmony_app/scripts/run_openharmony_preflight.sh`。
- 真实设备运行证据与验收记录规范见 `tool/verification/README.md` 与 `docs/PLATFORM_ACCEPTANCE.md`。

## 目录结构

```text
lib/
  main.dart                  应用入口
  app/                       主题、液态玻璃、背景、交互动效、玻璃设置
  features/
    countdowns/
      domain/                事件模型、重复规则、日期状态计算
      application/           控制器：加载、增删改、持久化协调
      data/                  JSON 仓库、只读健康检查、封面/音频文件存储、存储目录
      presentation/          首页、编辑页、月历、概览、律动条
    pet/
      domain/                宠物状态模型
      application/           宠物控制器
      data/                  宠物 JSON 持久化
      presentation/          宠物面板与桌面悬浮层
  platform/                  平台通道与文件适配
third_party/                 本地锁定的液态玻璃与 Android 音频适配
assets/                      音频、图片、背景与许可证文本
test/                        单元与组件测试
tool/benchmarks/             数据规模基准（非全量测试）
docs/                        调研、开发、平台验收与许可证说明
```

## 核心数据流

1. `CountdownEvent` 是不可变领域模型，负责状态计算、重复事件展开与 JSON 编解码。
2. `JsonFileCountdownRepository` 只负责文件读写、备份、恢复与完整性校验，不包含界面逻辑。
3. `CountdownController` 串行化用户操作，保存失败时回滚内存状态并清理新导入的媒体文件。
4. 界面通过控制器读取事件并发出新增/编辑/删除/置顶等意图。

修改业务规则时优先改 `domain` 并补测试，再改控制器与界面。不要在 Widget 内复制日期计算逻辑。

## 存储格式与恢复机制

当前写入 `countdowns.v1.json`（文件名保持历史兼容，内部 schema 当前为 v2）：

```json
{
  "schemaVersion": 2,
  "integrity": {
    "algorithm": "sha256",
    "digest": "<64 位十六进制摘要>"
  },
  "events": []
}
```

- `digest` 是 `events` 数组的规范 JSON 编码的 SHA-256：对象键按字典序排序、无额外空白；读取时不依赖原文件缩进或键顺序。
- **完整性范围与边界**：该摘要只覆盖事件 JSON 的 `events` 数组，不覆盖封面、音频、设置或其他文件；它用于发现意外损坏或普通改动，不是数字签名、MAC 或防篡改机制，有意修改者可以同步重算摘要。`schemaVersion` 单独校验，不能把摘要当成跨设备安全认证。
- 读取 `schemaVersion: 1` 的旧文件时不要求校验字段；若携带 `integrity` 字段会因格式不一致被拒绝，避免旧格式被误标为新格式；下一次成功保存会原子升级为 v2，旧主文件轮转为 `.bak`。
- 写入流程：写入 `.tmp` → 校验可用后把当前主文件轮转为 `.bak` → 将 `.tmp` 重命名为正式主文件；轮转或重命名任一步失败都会回滚主文件（必要时从 `.bak` 复制）并删除残留 `.tmp`，失败的保存不会被下次启动误恢复。
- 启动加载顺序：若存在完整 `.tmp` 则提升；否则读取主文件；主文件损坏或校验失败时回退 `.bak`。若主文件不可信，下一次保存会先把损坏文件复制为 `.corrupt`（已存在则递增为 `.corrupt.1`、`.corrupt.2`…）再修复主文件；损坏备份在轮转前归档为 `.bak.corrupt`（同样递增编号）。归档先复制到唯一 `.partial` 临时名再重命名，归档无法完成时保守停止写入，不删除未归档数据。
- **校验缓存边界**：仓库缓存主文件/备份的“文件签名（修改时间、变更时间、大小）+ 已验证内容 SHA-256”，仅在签名一致且重新读取当前字节的 SHA-256 与缓存摘要一致时复用校验结果，否则回退完整 schema 与摘要解码。不要仅凭 mtime/size 跳过内容校验；恢复 mtime 的同大小外部改写也应触发损坏归档。代价是热保存轮转时需读取并哈希主文件（10,000 条事件主机保存约 225–249 ms），以数据安全优先。
- `JsonFileCountdownRepository` 与 `MemoryCountdownRepository` 的读取、写入和备份快照共用同一条串行队列：`load()` 不会与后续 `save()` 并发，启动加载或并发读取不会看到写入中的中间状态；不要绕过仓库直接写事件文件。
- 测试与开发调试请使用临时目录或 `MemoryCountdownRepository`，不要读写 `%LOCALAPPDATA%\countdown_days\countdowns.v1.json`。

### 数据健康检查（只读）

- `DataHealthCheckService`（`lib/features/countdowns/data/data_health_check.dart`）只检查、不修复：主事件文件及其 `.bak`/`.tmp`、`backups/*.json`（不超过 20 MB 时逐份解码校验，超限提示未校验）、事务日志 `backups/full-import-journal.json` 与 `staging/` 残留、事件引用的封面/音频是否存在且非空、受管目录中无引用的资源。它不写文件、不恢复临时文件、不删除或移动任何资源。
- 当主事件文件读取失败（`hasReadError = true`）时跳过资源引用扫描并给出 `resource_check_skipped` 提示，避免把仍被引用的资源误报为孤儿；目录提供方不可用时返回 `health_check_unavailable` 报告而非抛出异常。
- 保留的历史损坏归档（`.corrupt`、`.corrupt.N`、`.bak.corrupt*`）会以 warning 报告并计入 `preservedArchiveCount`，不影响当前主文件与备份各自的有效性判定；报告中的 `DataHealthIssue` 可选提供 `filePath`、`fileState`、`hasUsableBackup`、`hasValidTemporary`、`impact`、`recoveryPath` 结构化字段。
- 真实运行模式在首页首帧后异步执行一次检查，不阻塞首页；存在异常时用 SnackBar 提示数量并可打开报告。设置“数据迁移与备份”里的“检查数据健康”按钮可手动重试。报告对话框只展示统计、错误/提示详情和处理建议，并明确声明不会自动修改文件；“复制诊断”输出 `toDiagnosticText()`，诊断 JSON 为 `toDiagnosticJson()`，两者均只含版本/计数/结构化异常，不包含事件标题、备注或媒体文件名。
- 测试：`test/features/countdowns/data/data_health_check_test.dart`（14 项：健康目录、主文件损坏/缺失/不可读、备份损坏与超限、临时/暂存/事务日志、资源缺失与孤儿、目录不可用、损坏归档 warning 与诊断脱敏等只读场景）与 `test/features/countdowns/presentation/countdown_data_health_test.dart`（4 项：设置页正常/失败、启动提示不自动修复、检查异常不阻塞首页）。

新增字段时保持向后兼容：`fromJson` 对缺失字段提供默认值，`toJson` 仅追加可选字段；破坏性结构变更必须提升 `schemaVersion` 并提供旧版本迁移测试。

## 宠物完成奖励批量事务

- `PetController.rewardForCountdownCompletions(Iterable<String> eventIds)` 是完成奖励的唯一批处理入口：按首次出现顺序去重并忽略空 ID，在一次 `_mutate` 中计算新增完成 ID 与金币增量，只执行一次 `repository.save`；每条新完成事件奖励 50 积分，金币上限 999999。单事件 `rewardForCountdownCompletion` 委托该实现。
- `PetCompanion.completedCountdownIds` 不再在读取时截断为 500 条；反序列化时去掉空字符串和重复 ID 并保持首次出现顺序，字段名与 `schemaVersion` 不变。这样超过 500 条历史完成后旧事件不会因记录被截断而重复发奖。
- 幂等与失败语义：已存在于完成记录中的 ID 不再发奖；同批重复 ID 只发一次；保存失败时内存状态不提前更新、磁盘不产生部分提交，控制器返回空结果，调用方可按同一批 ID 重试。
- 首页 `CountdownHomeScreen` 在时间刷新/监听触发后收集本轮新完成事件，按 ID 加入在途集合（已在集合中的跳过），只调用一次批量奖励方法；成功后移除在途 ID 并显示一条合并 SnackBar（单条带事件标题，多条显示“已发放 N 条倒数日完成奖励，共获得 M 积分。”），失败时只释放 ID 由下一次刷新重试。若保存期间事件被删除，仍按已捕获 ID 发奖并保留完成记录（沿用“完成即享有奖励”规则）。
- 测试：`test/features/pet/application/pet_controller_test.dart` 覆盖 100/1000/10000 条单次写盘与幂等、部分已领+重复顺序、失败回滚与重试、在途重复触发；`test/features/pet/presentation/pet_completion_reward_batch_test.dart` 覆盖 730 条过期事件单次保存/单条提示和失败后下一轮刷新重试。

## JSON 导入导出与备份

`countdown_store_codec.dart` 是唯一编解码入口，`countdown_exchange.dart` 负责导入预览、合并计划与导出筛选；仓库和设置界面共用同一套规则。

### 导出

- 格式与本地存储一致：`schemaVersion: 2`、`integrity`（规范 JSON 的 SHA-256）与 `events`。
- 分类筛选：`全部事件 / 置顶事件 / 重复事件 / 单次事件`；时间范围按 `targetAt` 的本地日历日期闭区间比较。
- 文件名：全量导出为 `countdown-days-backup-YYYYMMDD-HHmmss.json`，筛选导出为 `countdown-days-export-YYYYMMDD-HHmmss.json`。
- 桌面端通过 `file_selector` 弹出保存位置；Android 通过 `ACTION_CREATE_DOCUMENT`、iOS 通过 `UIDocumentPickerViewController(forExporting:asCopy:true)` 调用系统保存面板选择目标位置，成功后结果对话框显示文件名与位置（`content://` 与 iOS 系统“文件”标记转为友好文案）。用户取消返回 `null` 且不写文件；原生写入失败原样报错。缺少通道的旧原生壳回退到应用私有 `countdown_days/exports/` 目录。系统面板尚未真机点按，Android 端写入失败时可能留下由系统创建的未完成目标文件，需后续在真机验收中确认清理策略。
- 桌面与旧壳回退路径经 `writeCountdownExportFile` 写入：先写同目录 `.tmp`，已有目标先轮转为 `.bak`，再原子替换；成功清理 `.bak`，失败清理 `.tmp` 并恢复旧文件，避免留下半截 JSON。系统保存面板路径由原生层把内存中的完整导出字节写入用户所选 URI（Android `ContentResolver` 流 / iOS 临时文件 + 文档导出器）。

### 导入校验与预览

- `schemaVersion` 仅接受 `1` 或 `2`。v2 必须包含 `algorithm: sha256` 与 64 位小写十六进制摘要，摘要不匹配直接拒绝；v1 无摘要时给出“旧版”警告并执行结构与日期校验，v1 携带 `integrity` 字段则直接拒绝。
- 日期先按严格 ISO-8601 模式校验再调用 `CountdownEvent.fromJson`：拒绝不存在的日历日期（如 2 月 30 日）、缺时间部分、非冒号时区或超过 ±14:00 的偏移；字段校验拒绝空 ID、首尾带空白的 ID、空标题、越界颜色值及超出 0001–9999 年的日期。
- 文件读取在进入解析器前检查 20 MB 上限、空文件与 UTF-8 编码；校验函数 `decodeCountdownImportBytes` 可独立测试。
- 预览统计：文件事件数、有效事件数、错误/警告、与现有数据重复数、文件内重复数、合并新增/跳过数与结果总数、替换总数；重复事件在事件行上以“现有重复”“文件内重复”标签标出。
- 确认前只读：不写入存储、不创建快照。取消预览不会改变任何数据。

### 合并与替换

- **合并导入**：保留现有事件；如果导入事件的 `id` 已存在，或“标题（去除首尾空格并忽略大小写）+ 目标时间 + 全天标记 + 重复规则”与现有/已加入事件一致，则跳过并计入重复数。
- **完整替换**：用文件中的全部有效事件替换当前事件，文件内内容重复的事件按原样保留；如果文件为空而现有数据非空，界面与 `CountdownController.importEvents` 都会拒绝，避免绕过界面误清空。
- 控制器在备份前复用 `CountdownExchange.validateEventFields` 再校验一次，保证绕过预览直接调用导入 API 时同样拒绝无效事件。
- JSON 只包含事件元数据，不包含封面图片与自定义音频的二进制内容。事件里的本机媒体路径会按原样保留，便于同机备份还原；跨设备导入后这些路径可能失效，需要重新选择封面或声音，且不会删除目标设备原有媒体文件。

### 自动备份与回滚

- 确认导入后、修改内存状态前，仓库串行写入 `countdown_days/backups/pre-import-<UTC 时间戳>.json`，内容同样是带 SHA-256 的 schema v2；写完后回读并通过 `CountdownStoreCodec.decode` 校验摘要，再重命名为正式快照；失败会清理 `.tmp`。同一原因最多保留最新 10 份。
- 快照写入失败：立即中止，不修改内存与主文件，控制器错误信息为“导入前自动备份失败，未修改本地数据。”。
- 主保存失败：仓库级原子写入与 `.tmp` 清理保证失败保存不会污染主文件；控制器恢复内存事件并再次调用 `repository.save(previous)` 把导入前数据写回存储。写回成功提示“导入失败，已回滚到导入前的数据。”；写回也失败时提示“导入失败，自动回滚写入也失败，请使用导入前备份恢复。”。
- 合并导入没有新增事件时不创建快照也不写入存储。

## 完整备份（`.cdbak`）与事务导入

### 备份包格式

```text
manifest.json
countdowns.json
checksums.json
assets/covers/<file>
assets/audio/<file>
```

- `manifest.json` 记录 `format: "countdown-days-full-backup"`、`formatVersion: 1`、`appName`、`createdAt`（UTC）、`eventCount`、`coverCount`、`audioCount`。`formatVersion` 只描述备份容器；事件数据仍由 `countdowns.json` 内的 `schemaVersion` 描述。
- `countdowns.json` 由 `CountdownStoreCodec.encode` 生成，事件模型与字段语义不变；导出时把设备绝对路径替换成包内相对标识 `assets/covers/<name>` 或 `assets/audio/<name>`，导入时再从暂存资源映射回目标设备的受管绝对路径。
- `checksums.json` 的 `algorithm` 为 `sha256`：`eventData.path/digest` 校验整个 `countdowns.json` 原始字节，`covers[]` 与 `audio[]` 逐文件记录 `path/digest`；文件列表必须与包内资产一一对应，数量必须与 manifest 一致。事件数组的内层 `integrity` 仍由 `CountdownStoreCodec` 校验。
- 上限：单个归档 ≤ 256 MB、解压总量 ≤ 512 MB、条目数 ≤ 5000、`countdowns.json` ≤ 20 MB、单个封面 ≤ 10 MB、单个音频 ≤ 50 MB。解析时按 ZIP 目录逐条流式解压并在写入缓冲区前执行单文件上限，超限立即中止；解压后校验声明大小一致与 CRC32。ZIP 内只允许上述根文件、`assets/`、`assets/covers/`、`assets/audio/` 目录；拒绝加密条目、不支持的压缩方式、符号链接、重复条目、绝对路径、盘符、反斜杠、`.`/`..`/空路径段。
- 该 SHA-256 清单用于发现损坏、缺件或普通改动，不是数字签名，不防有意篡改。旧版纯 JSON 导入导出、`schemaVersion` 1→2 兼容、既有默认路径文件名（`countdowns.v1.json`）均保持不变。纯 JSON 导入预览对带本机封面/音频路径的事件给出“路径保留但不含媒体、跨设备可能失效”的警告。

### 暂存/提交两阶段与恢复

1. 解析与校验：按 ZIP 目录逐条读取条目，校验路径、加密/压缩方式、流式解压上限、声明大小与 CRC32，再解码 manifest、校验全资源 SHA-256、事件数据（`schemaVersion` 1/2、字段、严格日期、重复 ID）以及事件引用的每个媒体文件都在包内存在。
2. 准备：由 `CountdownExchange.buildPlan` 计算合并/替换结果；把资源写入 `<应用数据>/countdown_days/staging/<txnId>/`，再创建 `pre-full-import` 快照，最后原子写入 `backups/full-import-journal.json`（记录事务 ID、暂存目录、导入前事件快照与计划资源路径）。
3. 提交：从暂存区调用现有 `FileCoverImageStore.save` / `FileAudioFileStore.save` 写入受管目录，替换事件资源路径；`repository.save(finalEvents)` 后重新 `load()` 并对比规范编码确认提交成功。
4. 成功收尾：JSON 回读验证通过后即为提交点；清理 `previous` 事件引用、但导入后不再被引用的旧封面/音频（删除失败或清理阶段异常仅写入 `cleanupWarnings`，不回滚已提交数据）；清理暂存目录与事务日志；控制器此时才替换内存事件并通知界面。若旧资源清理失败，残留文件交给孤儿资源扫描人工确认处理。
5. 失败回滚：提交前失败不修改事件 JSON 并删除本次新资源与暂存；JSON 保存或回读校验失败时重新写回 `previous` 并回读确认，成功后删除新资源并清理日志；若回滚写入也失败，保留新资源与事务日志并抛出 `failureState: rollbackFailed`，界面提示使用导入前快照。
6. 启动恢复：控制器加载仓库前调用 `recoverInterruptedImport`。无日志时清理残留 `staging/` 与日志 `.tmp`；有日志时若仓库数据仍等于日志中的 `previousCountdowns`，视为未提交并删除日志列出的新资源、写回 `previous` 并回读验证；若数据已变化视为已提交，仅清理暂存与日志。日志损坏或路径越界会抛 `FullBackupException`，控制器进入只读保护状态，不改动本地数据。
7. 旧资源清理与孤儿扫描：完整备份成功提交后仍只清理 `previous` 事件曾引用且不再被引用的资源；其他历史遗留的无引用文件由下方“孤儿资源扫描与确认清理”单独处理，不自动删除。

### 孤儿资源扫描与确认清理

- `FullBackupService.scanOrphanResources(events)` 为只读操作：只遍历 `countdown_days/covers/` 与 `countdown_days/sounds/` 下的直接普通文件，且文件名必须匹配 `<事件ID>.<受支持扩展名>`（ID 仅 `[A-Za-z0-9_-]{1,128}`，封面 `jpg/jpeg/png/webp/gif/bmp`，音频 `mp3/wav/m4a/aac/ogg`）。子目录、符号链接、`.tmp`/`.bak`、未知扩展名和其他文件计入 `ignoredFileCount`，不会被删除或计入扫描数。
- 引用集合来自当前所有事件的 `coverImagePath` / `soundPath`，按规范化绝对路径比较（Windows 忽略大小写）；结果按封面→音频、路径排序，包含文件名、类型、字节数与修改时间，以及 `scannedFileCount`、`ignoredFileCount`、分类数量与 `totalBytes`。
- `cleanupOrphanResources(events:, orphans:)` 仅接收预览得到的孤儿项，并在删除前重新扫描当前事件：只有“请求列表中且重扫仍为孤儿、类型一致”的文件才会经 `FileCoverImageStore.delete` / `FileAudioFileStore.delete` 删除（存储层再次校验受管目录和文件名）。重新扫描时已被引用、已不存在或重复请求的项进入 `skipped`；单个删除异常进入 `failures` 并继续其他项；已删除项不回滚。不在重扫结果中的任意路径不会被删除。
- `CountdownController` 将扫描与清理都排入 `_mutationQueue` 串行执行，只读保护状态下拒绝；设置页“扫描无用资源”只在 `supportsFullBackup` 时显示。空结果显示提示；非空先打开预览展示数量、可释放空间、前 30 个文件、非受管文件忽略说明与不可恢复提示，取消不执行删除，确认后报告删除/跳过/失败数量。没有任何后台自动清理。
- 测试：`test/features/countdowns/data/orphan_resource_scanner_test.dart` 覆盖扫描统计与忽略规则、目录不存在、清理前重扫跳过新引用与非法路径、单文件删除失败继续；`test/features/countdowns/presentation/countdown_resource_cleanup_test.dart` 覆盖预览、空结果、取消不删除、确认删除、跳过/失败报告与不可用模式。

### 测试

- `test/features/countdowns/data/full_backup_test.dart`：正常导出/恢复、合并重复与资源映射、全重复无快照、空备份替换拒绝、schemaVersion 1 兼容、缺失/空资源导出拒绝、缺失引用拒绝、事件/封面/音频/内层 SHA-256 不匹配、JSON/清单/ZIP 损坏、ZIP 条目 CRC 不匹配、声明解压大小虚假的 ZIP 炸弹在超限处中止、不支持版本、ZIP 路径穿越、资源写入后提交失败回滚、旧资源清理失败警告、导入中途中断后的启动恢复、损坏恢复日志保护。
- `test/features/countdowns/presentation/countdown_data_transfer_test.dart`：完整备份预览（资源计数、校验徽标、合并/替换切换、全重复禁用）、导出保存与结果提示、导入取消/确认与结果提示、被篡改的备份在写入前被拒绝、`.cdbak` 文件解码上限。

## CI、覆盖率、产物与发布

### 工具链与工作流

- `.github/workflows/ci.yml` 共 8 个 job：`quality`、`dependency-audit`、Android / Linux / Windows / macOS / iOS 五个平台构建，以及最后的 `summary` 汇总；`ci.yml` 同时提供 `workflow_call` 供发布流程复用。
- 所有运行器固定版本：Linux 为 `ubuntu-24.04`，Windows 为 `windows-2025`，macOS/iOS 为 `macos-15-intel`，不依赖 `*-latest` 漂移。
- 所有外部 action 固定到 commit SHA 并在行尾注明版本：checkout `v7.0.1`、cache `v5.1.0`、upload-artifact `v7.0.2`、download-artifact `v8.0.2`、flutter-action `v2.24.0`、setup-xcode `v1.7.0`（均使用 Node.js 24 运行时）。
- `.github/actions/setup-toolchain` 从 `toolchain_versions.json` 读取 Xcode `16.4`（仅 macOS/iOS），按 `.fvmrc` 安装 Flutter/Dart，并运行 `dart tool/verify_toolchain.dart` 校验实际版本，版本不一致会直接失败。
- 缓存策略：`actions/cache@v5.1.0` 按 `pubspec.lock` 缓存各平台 pub 缓存（Windows 为 `~/AppData/Local/Pub/Cache`，其余为 `~/.pub-cache`）；flutter-action 同时缓存 Flutter SDK；Android 额外按 Gradle 配置缓存 `~/.gradle/caches` 与 `~/.gradle/wrapper`。不缓存 Xcode DerivedData 等构建产物，避免陈旧编译缓存影响结果。
- Android job 在构建前写入临时 Gradle init 脚本，把对 `repo.maven.apache.org` / `repo1.maven.org` 的请求重定向到 Google 托管的 Maven Central 镜像，避免共享 runner 被 Maven Central 返回 HTTP 429 时构建失败；该脚本只存在于 CI 运行环境，不改变项目本地构建配置。
- macOS 与 iOS 模拟器 job 固定使用 `macos-15-intel`（4 vCPU / 14 GB），避开 `macos-latest`（macOS 26 arm64，3 vCPU / 7 GB）在高峰期排队 15 分钟后被 GitHub 以容量不足取消的问题；Xcode 固定为 `16.4`，两者均为编译验证，不依赖 arm64 宿主。

### 覆盖率

- `quality` 运行 `flutter test --coverage --coverage-path=coverage/lcov.info --reporter expanded`，失败时输出失败用例注解。
- `tool/coverage_report.dart` 解析 lcov，按模块统计行覆盖率并生成 Markdown/JSON 摘要；`--enforce` 门槛：核心业务（领域模型 + 控制器）≥ 90%、存储与文件读写 ≥ 83%、JSON 导入导出链路 ≥ 84%、全部 `lib/` ≥ 82%。
- 本地当前测试数量、跳过项与覆盖率基线统一记录在 [测试报告](TEST_REPORT.md)；本文件不重复维护数字，避免与 README/报告互相矛盾。
- CI 上传 `coverage-report` artifact（`lcov.info`、Markdown、JSON、`flutter-test.log`，保留 14 天），并在 Job Summary 展示摘要。
- GitHub Actions 展示方式评估：采用仓库原生的 Job Summary（`$GITHUB_STEP_SUMMARY` Markdown 表格）+ artifact 下载完整报告，不引入 Codecov/Coveralls 或 PR 评论机器人，避免额外账号、外部令牌与第三方服务依赖；每次运行在 Actions 页面即可看到模块覆盖率、门槛与最低覆盖文件。
- 最新重点文件覆盖率与模块门槛以 CI `coverage-report` artifact 和 [测试报告](TEST_REPORT.md) 为准；重复周期与闰年/月末/夏令时边界由 `test/features/countdowns/domain/` 下对应测试覆盖，不为追求数字新增无业务断言价值的测试。

### 构建产物归档

- 各平台在 `quality` 与 `dependency-audit` 都通过后执行构建，上传 `dist/` 到 artifact（保留 30 天；iOS 模拟器包保留 14 天）：
  - `artifact-android-apk`：`countdown-days-<版本>-android.apk`
  - `artifact-windows-x64`：`countdown-days-<版本>-windows-x64.zip`、`countdown-days-<版本>-windows-x64-setup.exe`、`SHA256SUMS-windows.txt`
  - `artifact-linux-x64`：`countdown-days-<版本>-linux-x64.tar.gz`
  - `artifact-macos-x64`：`countdown-days-<版本>-macos-x64.zip`
  - `ci-ios-simulator`：`countdown-days-<版本>-ios-simulator-debug.zip`
- `<版本>` 取自 `pubspec.yaml` 并把 `+` 替换为 `-`（如 `0.1.2-3`）。Windows 安装包由 `scripts/package_windows.ps1` 调用 Inno Setup 6 生成。
- Android APK 当前未配置正式签名；macOS 产物未签名/未公证；iOS 仅模拟器 Debug 包，不代表 App Store 可发布版本。
- `summary` job 在全部作业结束后以 `if: always()` 运行，读取 `needs.*.result`，将质量检查、依赖审计与五平台构建结果汇总为 Markdown 表格写入 Job Summary，并上传 `ci-summary` artifact（保留 30 天）；其名称不匹配 `artifact-*`，不会被 Release 发布步骤误收。

### 依赖安全审计

- `.github/actions/dependency-audit` 按 `toolchain_versions.json` 下载对应版本的 OSV-Scanner Linux 二进制与 `SHA256SUMS`，校验 SHA-256 后执行 `osv-scanner scan source --lockfile=pubspec.lock`，同时输出表格文本与 JSON 报告并写入 Job Summary；发现漏洞时构建失败。
- `ci.yml` 与 `.github/workflows/dependency-audit.yml`（每周一 UTC 03:23 及手动触发）都会运行审计；报告上传为 `dependency-audit-report` artifact，保留 30 天。
- `.github/dependabot.yml` 继续每周检查 pub 与 GitHub Actions 更新，并按生态分组以减少 PR 噪音。

### 正式 Release 流程

- `.github/workflows/release.yml` 在推送形如 `v*.*.*` 的语义化版本标签时触发；手动 `workflow_dispatch` 为 dry-run，只执行校验与全部 CI 构建，不创建 Release。
- `validate` job 执行 `dart tool/release_check.dart --tag <tag> --output release-notes.md`：要求标签等于 `v<pubspec 版本名>`、`installer/countdown_days.iss` 默认版本与 `pubspec.yaml` 一致、`harmony_app/AppScope/app.json5` 的 `bundleName/versionName/versionCode` 与根应用一致、`CHANGELOG.md` 存在该版本且日期为 `YYYY-MM-DD` 的段；标签触发时还验证标签指向当前提交。发布说明包含版本/日期、CHANGELOG 段、与上一版本的对比链接、校验说明与已知限制。
- `ci` job 通过 `uses: ./.github/workflows/ci.yml` 复用完整的质量、审计与五平台构建。
- `publish` job 仅在标签触发时运行：下载全部 `artifact-*`，确认 Android APK / Windows ZIP / Windows 安装包 / Linux 包 / macOS ZIP 各恰好一个，移除各平台的 `SHA256SUMS-*.txt` 并生成合并 `SHA256SUMS.txt`，再用 `gh release create --verify-tag` 创建或 `gh release upload --clobber` 更新 Release（标题 `倒数日 <tag>`，并标记 latest）。发布物清单工具 `tool/release_manifest.dart` 可生成 `release-manifest.json`（记录 tag、commit SHA、Flutter/Dart/Xcode/OSV-Scanner 固定版本、`pubspec.lock` 与测试报告摘要、CI run 链接及每个产物的平台/架构/字节数/SHA-256）；将其接入 `publish` 的补丁保存在 `tool/ci/release-manifest-workflow.patch`，因当前 GitHub 凭据缺 `workflow` scope 尚未应用到 `.github/workflows/release.yml`，正式标签发布前需由具备权限的维护者应用并核对。
- 发布步骤：更新 `pubspec.yaml` 版本（如 `0.2.0+4`），同步 `installer/countdown_days.iss` 默认版本（`0.2.0`）、`harmony_app/AppScope/app.json5` 的 `versionName/versionCode`（`0.2.0/4`）与 `CHANGELOG.md` 带日期段 → 本地运行检查与 `dart tool/release_check.dart --manifest-only` → 推送 `main` 并等待 CI 通过 → 可选先运行 Release `workflow_dispatch` dry-run → `git tag v0.2.0 && git push origin v0.2.0` → 在 Actions 与 Releases 页面核对资产和 `SHA256SUMS.txt`；若已应用发布清单补丁或手动生成清单，同时核对 `release-manifest.json` 及其摘要。

## 数据规模基准与平台验收

### 数据规模基准

```bash
dart tool/benchmarks/run_isolated_benchmarks.dart
COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart
```

- 推荐通过 `tool/benchmarks/run_isolated_benchmarks.dart` 运行：每个档位单独启动 `flutter test` 进程；Widget 冷启动与热态也各自独立进程，避免冷启动和 RSS 在档位间累积混表。常规档位 100、1000、2000、5000、10000 条；设置 `COUNTDOWN_INCLUDE_STRESS=1` 追加 20000、25000、50000 条压力档。完整 1k/10k/25k/50k 矩阵可用 `COUNTDOWN_BENCH_SCALES=1000,10000,25000,50000 COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart` 运行。
- 单脚本仍可运行 `flutter test --no-pub tool/benchmarks/event_scale_benchmark_test.dart` 或 `widget_scale_benchmark_test.dart`，每档 3 次取中位数；脚本位于 `tool/` 下，不在常规 `flutter test` 范围内。`build/` 生成产物不提交。
- 内存曲线：`python3 tool/benchmarks/run_memory_curve.py` 按 1k/10k/25k/50k 四档各启动独立进程记录 RSS 趋势与搜索/排序/过滤 P95，产物为 `build/benchmarks/memory_curve.json/.md`。
- 完整备份往返：`python3 tool/benchmarks/run_backup_roundtrip.py` 按四档记录 `.cdbak` 导出/导入耗时、归档大小、恢复数量与导入后 RSS，产物为 `build/benchmarks/backup_roundtrip.json/.md`。
- 数据指标：JSON 字节/编码/解码、`JsonFileCountdownRepository` 保存/加载、`CountdownController` 初始化、冷/热排序、状态派生与加载后 RSS；Widget 指标：冷/热首页首帧、列表拖动、快速滚动、切日历、连续切月、切回列表、切换排序、搜索耗时与重建 Element 数、计时刷新、编辑页开合、首页冷/热 RSS；完整备份指标：`.cdbak` 归档字节、导出/导入耗时、恢复数量与导入后 RSS。
- 参考结果（2026-12-28，Linux 主机侧隔离进程）：10000 条保存 225–249 ms、加载 216–228 ms、编码约 118–138 ms、解码 149–165 ms；20000 条保存 505.8 ms / 加载 437.4 ms / RSS 321.2 MB；50000 条保存 1060.9 ms / 加载 995.0 ms / RSS 503.0 MB。Widget 热态首帧 10k 约 509 ms、20k 约 613 ms、50k 约 833 ms，50k 连续切月约 3.48 s（主机软件渲染器墙钟，含手势/帧等待）。以上仅用于回归对比，不代表真机帧率、滚动流畅度或移动端内存。

### 五平台验收

- 验收等级：L0 静态检查与自动化测试、L1 CI 构建产物、L2 模拟器/桌面环境运行、L3 物理真机运行、L4 正式签名与发布。
- 逐项清单、证据要求和发布前报告模板见 [五平台验收表](PLATFORM_ACCEPTANCE.md)。当前仅 L0/L1 有通过依据，L2/L3/L4 均为“未验证”；涉及核心数据格式、备份恢复、文件选择/保存、闹钟或音频焦点的改动，发布前必须补对应平台运行验证。

## 扩展指南

### 新增事件字段

1. 在 `CountdownEvent` 添加字段、构造参数、`copyWith`、`toJson`、`fromJson`、`==` 与 `hashCode`。
2. 若是可清空字段，沿用 `_xxxNotProvided` sentinel 模式，区分“未传入”和“显式清空”。
3. 补充旧 JSON 可读测试与往返测试。
4. 更新编辑页、卡片展示与搜索（如需）。

### 新增液态玻璃参数或预设

1. 参数模型位于 `lib/app/glass_settings.dart`，持久化文件 `glass-settings.v1.json`。
2. 新增字段需要默认值，保证旧设置文件可正常读取。
3. 视觉组件通过现有玻璃样式对象读取参数，避免把数值写死在页面里。
4. 新预设要和“界面主题”“卡片色调/密度”解耦，避免组合爆炸。

### 新增背景或音频素材

- 背景放进 `assets/images/backgrounds/`，同步更新 `background_catalog.dart`、`assets/licenses/BACKGROUNDS-NOTICES.md` 与对应许可证全文。
- 只使用拥有明确再分发许可的素材；用户上传素材在运行时复制到应用私有目录，不进入仓库。
- 音频放进 `assets/audio/library/`，并在 `lib/features/countdowns/presentation/bundled_sound_catalog.dart` 登记文件名与显示标签，同时更新 `assets/licenses/AUDIO-NOTICES.md`。当前登记 2 项：随仓库分发的自著 CC0 示例提示音 `sample_chime.wav`，以及可选的 `暮春.ogg`（`.gitignore` 排除 `*.ogg`，不随 Git 仓库分发）。`resolveAvailableBundledSoundPaths()` 通过 `AssetManifest` 过滤真实打包文件；任何一项缺失都不会阻止启动，选择器只展示可用内置曲目并保留本地导入与静音路径。`bundled_sound_catalog_test.dart` 验证示例提示音存在且可加载、缺失可选曲目时隐藏、清单读取异常时降级为静音，以及 `runStartupMediaCheck` 的 JSON 结果；`test/app_test.dart` 根据 `暮春.ogg` 是否存在动态断言选择器计数。

### 新增交互动效

- 通用效果放在 `lib/app/interaction_effects.dart`，使用现有 `ValueNotifier`/`CustomPainter` 思路，避免高频 `setState`。
- 必须响应系统“减少动画”和设置中的动态交互开关。
- 为可交互控件保留语义标签与键盘操作路径。

## 测试约定

- 每个缺陷修复至少补一项回归测试；日期相关改动补闰年、月末、跨年、跨午夜或 UTC 边界用例。
- 仓库测试使用 `Directory.systemTemp.createTemp` 并在 `tearDown` 删除目录。
- 组件测试优先使用内存仓库和确定性时间，不依赖真实时钟与网络。
- 配置一致性测试位于 `test/tooling_config_test.dart`；修改 `toolchain_versions.json`、`.fvmrc`、`pubspec.yaml` 版本/Dart 约束、安装脚本默认版本、平台应用标识或 `CHANGELOG.md` 版本段时需同步维护。当前测试总数、跳过原因与覆盖率统一见 [测试报告](TEST_REPORT.md)。
- 架构依赖规则：修改跨模块 import 或新增布局决策入口后运行 `dart tool/audit/architecture_audit.dart` 并提交更新后的 `docs/ARCHITECTURE_DEPENDENCIES.md`；`test/tooling/architecture_rules_test.dart` 会阻止新的分层反向依赖与循环依赖。
- 持久化与性能回归测试：`test/app/glass_settings_test.dart`（`.bak` 恢复、损坏副本保留、写入失败保留旧值）、`test/app/app_background_store_test.dart`（10 MB 限制、`.tmp`/`.bak` 原子替换与旧扩展名清理）、`test/features/countdowns/application/countdown_sort_cache_test.dart`（缓存边界/时钟回拨/变更失效与 2000 事件排序预算）、`test/features/countdowns/domain/countdown_date_boundaries_test.dart`（百年闰年、跨年 31 日、系统时间回拨）、`test/features/countdowns/presentation/media_file_checks_test.dart`（封面路径状态缓存）。
- 并发与健康检查回归测试：`test/features/countdowns/data/countdown_repository_concurrency_test.dart`（并发保存、读写穿插、失败后可恢复与恢复后再保存）、`test/features/countdowns/application/countdown_controller_concurrency_test.dart`（控制器并发新增串行化）、`test/features/countdowns/data/data_health_check_test.dart` 与 `test/features/countdowns/presentation/countdown_data_health_test.dart`（只读健康检查、损坏归档 warning 与脱敏诊断）。
- 恢复极端边界与长期运行回归：`test/features/countdowns/data/countdown_repository_test.dart`（重复损坏 `.corrupt.N`、主备同时损坏保留、同大小且恢复 mtime 篡改、另一仓库实例篡改、轮转失败重试与恢复失败保留备份）、`test/platform/atomic_file_cleanup_test.dart`（归档编号与符号链接拒绝）、`test/features/countdowns/presentation/countdown_audio_session_test.dart`（50 次快速切歌、旧曲慢加载失败不阻塞新曲）、`test/features/countdowns/presentation/countdown_runtime_resources_test.dart`（50 次首页进入退出资源释放）、`test/features/pet/presentation/pet_completion_reward_batch_test.dart`（批量奖励单次保存/提示与失败重试）。
- **工程维护约定**：涉及奖励、导入或批量写盘的改动必须明确单次事务边界、幂等重试与部分失败语义，并为“重复触发/在途触发/保存失败重试”补回归；涉及文件校验缓存的改动必须证明缓存不把“同大小+恢复 mtime”的外部改写当成安全内容；涉及恢复与归档的改动必须覆盖重复损坏不覆盖证据、普通文件缺失与符号链接拒绝；性能基准改动保留独立进程隔离与冷/热分层，不把主机软件渲染器或进程 RSS 写成真机帧率/移动端内存结论；长期资源测试只能证明已覆盖的进入退出次数与监听释放，不替代真机长时观察。
- 测试数量与结果以实际运行为准，不把 CI 构建通过写成真机验证通过。

## 发布检查清单

完整可勾选检查项见 [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md)，至少包括：

1. 全仓格式（`lib test tool`）、静态分析和测试/覆盖率门槛通过（`scripts/check.ps1` / `check.sh`）。
2. 同步更新 `pubspec.yaml` 版本号、`installer/countdown_days.iss` 默认版本和 `CHANGELOG.md` 带日期版本段，三处版本必须一致。
3. 运行 `dart tool/release_check.dart --manifest-only`，核对 `ROADMAP.md` 状态与已发布内容一致。
4. Windows 至少完成一次本地 release 构建与 `scripts/package_windows.ps1` 冒烟；其他平台注明是否完成实机验证。
5. 推送 `main` 并确认 CI 8 个 job 全绿（`quality`、`dependency-audit`、五个平台构建与 `summary`），在 Actions 页面核对覆盖率 Job Summary 与 `ci-summary` 汇总。
6. 推送 `v<版本>` 标签，确认 Release 工作流通过且资产包含五类安装包与 `SHA256SUMS.txt`；检查第三方许可证与素材来源无遗漏。