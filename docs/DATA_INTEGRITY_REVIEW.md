# Countdown Days 数据层与完整性专项审计

> **历史快照（非当前状态）**：本文记录 2026-12-27 审计基线的当时结论，其中的测试数量（如 270 项）与遗留项可能已经过时。当前测试基线与覆盖率以 [TEST_REPORT.md](TEST_REPORT.md) 为准（截至 Round27 为 647 项：646 通过 + 1 Windows-only 跳过），当前状态见 [README.md](../README.md)、[ROADMAP.md](../ROADMAP.md) 与 [TEST_REPORT.md](TEST_REPORT.md)。

> 审计基线：`main` @ `9f57f41`，2026-12-27。只读审计，未改数据格式/代码。  
> 环境限制：无 Flutter/Dart SDK，未重新执行测试。以下结论基于源码静态阅读、配置核对，以及对 `archive 4.1.0` 上游源码的定点核查。

## 1. 总体结论

**主倒数事件存储是项目质量最高的部分之一**：

- 规范 JSON（对象键逐层排序）+ SHA-256 只覆盖 `events` 数组；`schemaVersion` 单独检查且拒绝 `schemaVersion 1` 携带 `integrity`（`countdown_store_codec.dart:69-104, 117-175`）。
- 读写共用一条串行队列（`countdown_repository.dart:96-105`），`_write` 使用 `countdowns.v1.json.tmp` → `flush` → 旧主文件转 `.bak` → 重命名 `.tmp` 为 primary（`107-146`）。
- 启动恢复：遗留有效 `.tmp` 可取代损坏 primary、有效 primary 转 `.bak`；读取失败时应用进入只读保护，不会用空列表覆盖原文件（`countdown_repository.dart:148-191`、`countdown_controller.dart:100-131`）。
- `.cdbak` 完整备份：`manifest.json` + `countdowns.json` + `checksums.json` + `assets/covers/` + `assets/audio/`，逐资源 SHA-256；ZIP 路径校验覆盖绝对路径、盘符、反斜杠、`.`/`..`/空段、意外条目、重复条目、符号链接、条目数、单文件/总大小上限（`full_backup.dart:456-609, 1588-1660`）。
- 两阶段事务导入：暂存 → 预导入快照 → 事务日志 → 写入受管资源 → 提交 JSON → 回读验证 → 清理旧资源；失败回滚 JSON、清理新资源；启动时根据 journal 判断回滚或已提交清理（`full_backup.dart:627-1061`）。
- 孤儿扫描只读、不自动删除；清理前重新扫描并仅删除仍无引用的受管文件（`full_backup.dart:1066+`）。

但数据层仍有 **1 项 P0（宠物数据丢失，见 P0-03）**、**4 项 P1** 和若干 P2。主倒数 JSON 本身没有发现会静默损坏既有用户事件的高危漏洞。

## 2. 主存储链路审计

### 2.1 JSON 序列化 / 规范 JSON / SHA-256

| 检查点 | 结论 | 证据 |
|---|---|---|
| 规范 JSON 键排序是否递归 | 是 | `_canonicalJson` 对 List/Map 递归，Map 按 key 字典序排序（`countdown_store_codec.dart:152-175`） |
| 摘要覆盖范围 | 正确且文档一致 | `digestFor(rawEvents)` 只对 `events` 原始数组计算；`integrity.algorithm/digest` 与 `schemaVersion` 不在摘要内；`schemaVersion` 单独校验（`46-58, 117-142`） |
| 防篡改声明 | 表述准确 | README 明确：仅发现意外损坏/普通改动，不是数字签名，不阻止有意修改者重算摘要；不覆盖媒体/设置 |
| 摘要畸形处理 | 严格 | 要求 64 位小写 hex；不支持算法拒绝（`127-138`） |
| BOM 处理 | 有 | parseEnvelope 去除开头 `\uFEFF`（`69-72`） |
| `schemaVersion 1` 迁移 | 兼容且保守 | v1 可直接读取，拒绝携带 `integrity` 的 v1；下一次成功保存由 `encode` 写 v2（`90-98`、`repository.dart:34-38`） |
| 损坏摘要失败处理 | 符合设计 | `_load` 捕获 FormatException，如存在 `.bak` 则回退并标记 `_primaryNeedsRecovery`；无 `.bak` 则 `CountdownController` 进入只读错误态（`repository.dart:61-72`、`controller.dart:119-126`） |
| 旧文件名 | 合理保留 | `countdowns.v1.json` 实存 v2 schema；注释与文档说明为历史兼容名，不重命名以免丢旧数据（`repository.dart:40-43`） |

**风险/改进点**：

- **P1-07 与 `.cdbak` 校验**：`.cdbak` 内层事件 JSON 复用同一 codec，覆盖完整；但 `checksums.json` 只覆盖事件和资源文件，不覆盖 `manifest.json`/`checksums.json` 自身，无签名——这与文档“非数字签名、不防有意篡改”一致，不构成缺陷；问题是 ZIP 解压内存限制（见 4.2）。
- **P1-08 时区规范**：存储层保留 ISO 字符串经 `DateTime.toIso8601String()` 的本地或 UTC 表示；导入接受任意偏移并转为 UTC 实例，但显示层不统一 `.toLocal()`，属跨层语义问题，详见 `ARCHITECTURE_REVIEW.md` P1-08。
- **P1-09 事件 ID**：主 JSON 校验不约束 ID 字符集，与受管资源存储规则冲突，详见 5.1。
- 未发现“摘要通过但事件字段无效”可绕过：`decode` 先 `parseEnvelope`（含校验）再 `decodeEvents` 逐条 `fromJson` 校验必填字段/枚举/日期；导入还额外做 `validateEventFields`。

### 2.2 并发与原子写入

**已实现机制**：

- `JsonFileCountdownRepository` 的 `load`、`save`、`createBackupSnapshot` 全部经 `_enqueue`，前一个操作无论成功/失败完成后才执行下一个；启动加载与并发保存不会在 repository 内部竞争（`countdown_repository.dart:51-105`）。
- `MemoryCountdownRepository` 也使用相同队列，测试可在内存中复现顺序。
- `_write` 的恢复语义：
  - 写 `.tmp` 成功后才动 primary/backup；
  - 主文件存在且 `_primaryNeedsRecovery` 为真（上次 primary 损坏从 backup 读取）时直接删除损坏 primary，不把损坏版本再变成 backup；
  - 正常覆盖前删除旧 `.bak`，把上一版 primary 改名为 `.bak`，再把 `.tmp` 改名为 primary；
  - 任一环节失败：若 primary 不在而 backup 在则复制回 primary；删除本次 `.tmp`，避免下次启动把失败写入当成功恢复（`127-145`）。
- 备份快照写入同样先写 `.tmp`、回读并 `CountdownStoreCodec.decode` 验证、再 rename；按 reason 最多保留 10 个（`197-263`）。
- `CountdownController._mutationQueue` 把更高层的 add/update/delete/import/export/cleanup 全部串行化，避免“写事件”与“导入/清理”交错（`countdown_controller.dart:47, 572-616`）。

**未被主队列覆盖的写入路径（审计要点）**：

| 路径 | 是否受主队列保护 | 风险 |
|---|---|---|
| 宠物状态 `pet-companion.v1.json` | 否；独立 `JsonFilePetRepository._writeQueue`，且非原子 | P1-01/P1-02/P0-03 |
| 玻璃设置 `glass-settings.v1.json` | 否；自己有队列，非原子 | P2-06 |
| 自定义背景 `backgrounds/custom-background.*` | 否；自己有队列，先删后 rename | P2-07 |
| 受管封面/音频文件 | 各有独立队列；控制器在事件队列内顺序调用，完整备份在自身队列内调用 | 跨模块并发（如主界面在 `.cdbak` 导入期间编辑？`_mutationQueue` 会串行化业务，但 `inspectFullBackup` 不入队） |
| `.cdbak` 临时/事务文件 | 事务单独协调，journal 存在时拒绝再次导入 | 启动恢复与主 load 顺序由 controller 保证先 `recoverInterruptedImport` 再 `repository.load()`（`controller.dart:104-109`） |

**`schemaVersion` 1→2 升级**：v1 读取后仅在内存解析；下一次成功保存时 `CountdownStoreCodec.encode` 写 v2，旧 primary 转 `.bak`。若升级保存失败，旧 `.bak` 仍在，风险低。

**并发测试缺口**：已有 `countdown_repository_test.dart` 20 项覆盖并发 load/save、临时/备份恢复、失败注入等（历史测试数），但**没有宠物仓库原子写/写失败测试**，也没有“主存储并发写 + 完整备份导入”组合测试（P2-14）。

### 2.3 文件资源完整性（封面/音频/背景）

- **受管存储**：`ManagedFileStore`（`managed_blob_store.dart`）以 `<eventStorageId>.<ext>` 命名；事件写入 ID 由控制器生成含时间戳/序号；`FileCoverImageStore`/`FileAudioFileStore` 位于应用支持目录 `countdown_days/covers`、`countdown_days/sounds`。
- **封面**：
  - 选择器限制 10 MB（`countdown_editor_screen.dart:23, 48-51`）；但 `FileCoverImageStore`/`MemoryCoverImageStore` 构造时均未传 `maximumBytes`（`cover_image_store.dart:32-55`），而 `docs/ARCHITECTURE.md:66`、`docs/PRIVACY.md:18` 声称 10 MB 上限；`FileAudioFileStore` 正确设置了 50 MB（`audio_file_store.dart:27-38`）。→ **P2-04**。任何未来非编辑器调用 `controller.add/update(coverBytes:)` 可绕过 10 MB。
  - UI 缺失/损坏封面占位：`checkCoverFileStatus` 检查存在性/长度/文件头（PNG/JPEG/GIF/BMP/WebP），`Image.errorBuilder` 兜底解码失败；不会崩应用。
- **音频**：
  - 50 MB 限制；播放前校验存在且非空；编辑页区分未设置/丢失/损坏并给重新导入入口；Android 原生错误透传已在前序阶段完成（`AndroidPreviewAudioController.kt:76-162`）。
- **背景**：`FileAppBackgroundStore` 存 `backgrounds/custom-background.<ext>`，只允许 jpg/jpeg/png；无大小限制（P2-07），且先删除旧目标再 rename 新临时文件（非原子替换）；旧 `.tmp` 可能残留。
- **主数据与外部资源一致性**：
  - 普通 JSON 导入不会限制 `coverImagePath`/`soundPath` 为受管路径，保留绝对路径；同机恢复时可找回原媒体，但跨设备会指向不存在路径，且恶意文件可引用任意本地路径（P2-05）。
  - `.cdbak` 导入会检查每个事件引用的封面/音频是否在包内，失败即拒绝；导入前不解析图片/音频内容（仅校验大小、SHA-256），损坏媒体在展示时由 UI 占位/错误提示处理——设计可接受，但测试需覆盖“包内资源损坏但 SHA-256 正确”的显示退化。
  - 孤儿扫描仅 covers/sounds；背景、导出、快照、宠物文件不在扫描范围（P1-10 范围说明）。

## 3. `.cdbak` 完整备份格式与事务

### 3.1 格式复核

| 项 | 实现 | 结论 |
|---|---|---|
| 容器 | ZIP（`archive` 4.1.0） | 符合要求 |
| 文件 | `manifest.json`, `countdowns.json`, `checksums.json`, `assets/covers/*`, `assets/audio/*` | 必需文件缺失即拒绝（`full_backup.dart:526-530`） |
| manifest 字段 | 格式版本、应用名、创建时间、事件/图片/音频数量等；解析时校验格式/版本与数量一致 | 基本齐全；具体版本校验 `_parseManifest` 需逐字段单测，现有测试覆盖版本不支持情况（历史 15 项） |
| 路径重写 | 导出将设备绝对路径替换为包内相对资源标识；导入保存到受管目录后重写事件引用（`_resolveImportedEvent`） | 满足跨设备恢复；未修改既有字段语义 |
| SHA-256 | `checksums.json` 对 countdowns.json、每个封面、每个音频分别摘要；导入逐个验证，失败拒绝 | 设计正确；不防有意篡改已文档化 |
| 兼容 | 保留旧 JSON 导入导出与 schemaVersion 1/2；新增格式独立 `formatVersion: 1` | 满足兼容要求 |
| 安全解析 | 路径段校验、符号链接拒绝、重复条目、条目数 ≤5000、单文件 ≤上限、总解压 ≤512 MB、ZIP ≤256 MB | 规则全面，但大小限制时机有缺陷（P1-07） |

### 3.2 P1-07：ZIP 解压限制时机晚于实际解压，且 `verify: true` 未执行 CRC

**源码事实（`lib/features/countdowns/data/full_backup.dart:464-518`）**：

```dart
final decoder = ZipDecoder();
final archive = decoder.decodeBytes(bytes, verify: true); // 466-467
...
if (archive.length > maximumFullBackupEntries) { ... }    // 477
...
if (entry.size < 0 || entry.size > limit) { ... }          // 501-504，读取 ZIP 头部声明大小
final content = Uint8List.fromList(entry.content);        // 505-507，触发解压并返回全部字节
if (content.length > limit) { ... }                        // 511-513，解压后才检查实际长度
totalBytes += content.length;
if (totalBytes > maximumFullBackupUncompressedBytes) { ... } // 514-517
```

**上游 `archive 4.1.0` 核查**（pub.dev 包源码，`lib/src/codecs/zip_decoder.dart`）：

- `decodeStream` 构造 `ArchiveFile.file(filename, zf.uncompressedSize, zf)`，内容按需解压；**`verify` 参数对应代码块被注释掉**（原 CRC 校验代码不存在于执行路径），因此 `verify: true` 并不会校验 CRC。
- `front` 头部声明的 `uncompressedSize` 可被恶意构造；`entry.content` 读取时执行解压并一次性分配。攻击者可用高压缩比 ZIP（总压缩体积 ≤256 MB）使单条目实际解压到数 GB；由于实际长度检查在 `Uint8List.fromList(entry.content)` 之后，内存峰值可能远大于 512 MB 上限，在移动端直接 OOM/闪退。
- 同样，`archive.length` 在 `decodeBytes` 后判断，但 4.1.0 解码为按元数据构建条目（非全量解压）；主要风险是 `entry.content` 触发的大条目解压，以及符号链接条目在 `ZipDecoder` 读取 link 内容时提前解压。

**影响**：本地导入恶意/损坏 `.cdbak` 时可造成内存膨胀、卡死或 OOM；不会绕过 SHA-256 检查（SHA-256 在内容读入后校验），但属于不可信压缩包解析的资源耗尽风险。

**修复建议**：

1. 不直接读取 `entry.content`；使用流式解压并累计计数，超过 per-entry/总上限立刻中止并丢弃缓冲区；仅在真实字节数核对通过后构建 `Uint8List`。
2. 校验 CRC32（自行用 `archive` 提供 API 或读取流计算）或明确移除 `verify: true` 并更新文档，不宣称 ZIP CRC 已验证。
3. 将“ZIP 完整性”文档措辞改为“SHA-256 内容摘要校验 + 路径/结构限制”，与真实行为对齐。
4. 增加 ZIP bomb 测试：构造头部声明小但实际解压大的条目，断言在达到上限前拒绝且内存不失控（测试可断言异常类型与限制常量）。

**验证**：单元测试（伪造 ZIP 条目/高压缩比样本）、`flutter analyze`、`flutter test`；移动端低内存设备手工验证可选。

### 3.3 两阶段事务与启动恢复复核

**正确流程（`full_backup.dart:627-960`）**：

1. `parseArchive`（结构/校验/事件/资源引用）→ `inspectBackup` 复用同一解析，不可导入则显示错误；
2. 预检查拒绝空备份替换非空现有数据（`645-649`）；
3. 创建 workspace/staging/backups；若存在未恢复 journal 则拒绝新导入（`680-686`）；
4. `_prepareTransaction` 将包内资源写入 `staging/<txnId>/`，建立新资源引用关系；
5. `repository.createBackupSnapshot(previous, reason: 'pre-full-import')`，失败则清理暂存、不修改数据（`739-748`）；
6. 写 `backups/full-import-journal.json`（含 previousEvents 规范编码、plannedResources）；失败清理暂存（`750-771`）；
7. 逐个将暂存资源写入受管 store，得到 `savedPath`，重建事件列表；
8. `repository.save(finalEvents)` → `repository.load()` 回读规范化编码比对（`812-821`）；
9. 失败：回滚尝试 `repository.save(previous)` 并回读验证；回滚成功则删除本次新资源 + 清理 staging + 删日志，抛 `rolledBack`；回滚失败保留 journal 供启动恢复，抛 `rollbackFailed`（`822-860`）；
10. 成功后清理不再被引用的旧封面/音频，清理 staging 与 journal，失败仅记录 `cleanupWarnings`（`862-907`）；
11. 启动恢复：`recoverInterruptedImport` 在 `repository.load()` 前执行；无 journal 清理所有 staging；有 journal 先解析并校验路径越界，再根据 `current` 是否等于 `previousEncoded` 判定未提交（删除 plannedResources、保存 previous、验证、清理）或已提交（清理日志/staging）（`964-1061`）。

**已确认缺陷/风险**：

- **P2-02 暂存目录残留**：`_prepareTransaction` 在 `try` 内调用；若它抛错时 `transaction` 仍为 `null`，`cleanupStagedArtifacts()`（`693-702`）只能删 journal，无法删本次已创建的 `staging/<txnId>`，残留到下次启动无日志清理或下次导入清理所有 staging。虽不破坏数据，但磁盘残留且重启前重复导入占用空间。建议 `_prepareTransaction` 失败时自行清理本次 staging，或在调用前先生成 `transactionId` 并持有 `stagingDirectory` 引用便于 finally 清理。
- **P2-03 提交后清理阶段的异常边界（静态路径分析）**：JSON 已提交并验证后，代码先删除旧资源（`864-883`；单文件失败被捕获并记 warning），再清理 staging/journal（`885-895`，均返回 bool/quiet）。若在旧资源删除之后、返回之前出现未预期的非 `FullBackupException` 异常（例如内存不足、代码缺陷导致 `_collectReferencedPaths`/日志代码抛错），外层 `on Object`（`912-958`）会检测到磁盘不是 previous，于是 `repository.save(previous)` 回滚为旧 JSON，但旧封面/音频文件已被删除，回滚后的数据将引用不存在的资源。虽然正常路径已尽量捕获清理错误、触发概率低，但事务边界在“删除旧资源”后仍未固化。建议在删除旧资源前先把 journal 标记为 committed 或删除 journal（提交点），提交后异常不再回滚 JSON，只通过孤儿扫描处理残留。
- 事务导入失败回滚时调用 `repository.save(previous)` 会生成新 `.bak`（上一版是 finalEvents 吗？不，如果 first save 成功、回读失败触发 rollback，则 `.bak` 为 previous 之前版本；若 save 失败在写入前则 `.bak` 仍为原备份）；无论怎样 previous JSON 经 save 写回，媒体保留原文件因为新资源用独立 ID。逻辑正确。
- 若回滚成功但 `_cleanupStagedArtifacts` 中 `_deleteFileQuietly(journal)` 失败，外层不再抛错（返回 rolledBack）；journal 留在磁盘，下次启动 `recoverInterruptedImport` 会读取旧 journal，此时 current == previous → 判定未提交，删除 plannedResources（幂等，可能删除不存在文件）并再次 save previous/清理。安全但会额外写一次。
- **P1-10 范围**：`.cdbak` 不含宠物 `pet-companion.v1.json`、玻璃设置、`backgrounds/`、`exports/`、`backups/`。文档 `ARCHITECTURE.md`/`PRIVACY.md` 对范围有说明，但“完整备份”命名容易让用户误以为覆盖所有本机数据；若未来把宠物纳入，应升级 `formatVersion` 并保持旧版可读。孤儿扫描同样只扫 covers/sounds（`scanOrphanResources` 扫描目录固定为 covers/sounds）。

### 3.4 导入保留外部路径（P2-05）

- `parseArchive` 对 `.cdbak` 要求 `event.coverImagePath/soundPath` 指向包内 `assets/...`，随后重写为受管路径，安全。
- 普通 JSON 导入：`inspect` → `CountdownEvent.fromJson` 保留 `coverImagePath`/`soundPath` 字符串原值；合并/替换提交后，UI 的 `_CustomCoverGlassImage` / 音频播放器直接以该路径 `File(path)` 读取/播放。若导入来源不可信，可能让界面展示/播放本机任意已知路径的媒体（无法上传外传，但会造成隐私暴露/困惑），跨设备则普遍变成缺失资源。
- 建议：导入普通 JSON 时对不在应用受管目录的媒体路径做显式策略——清空并警告，或仅在“同机恢复”模式保留；至少让预览警告用户存在外部媒体引用。属于安全加固，不阻塞主数据。

## 4. 宠物与设置持久化（跨模块数据完整性）

### 4.1 宠物模块（P0-03 / P1-01 / P1-02）

| 问题 | 证据 | 影响 |
|---|---|---|
| `caredFor` 丢字段 | `pet_companion.dart:145-170` | 签到/邀请/创建奖励/完成 ID 每次照顾清空；可重复领奖；见 P0-03 |
| 先改内存后保存、失败不回滚 | `pet_controller.dart:137-152`（146-148 行先 `_companion = next; _notifySafely(); await repository.save`） | 保存失败时 UI 已显示新状态/已扣金币，提示失败；重试可能二次扣币/状态与磁盘不一致；后续成功保存才被动一致 |
| `initialize` 吞异常重置 | `pet_controller.dart:48-57` | 读取损坏/IO 错误时直接将 `_companion` 设为 starter 并 `_isLoading=false`，下次任意保存会覆盖损坏文件，丢失用户宠物；无备份恢复/只读状态 |
| 非原子写 | `pet_repository.dart:45-52` 直接 `file.writeAsString(..., flush:true)` | 进程崩溃/断电可能留下截断 JSON；下次 load 返回 null → starter，数据静默丢失 |
| 损坏静默 | `pet_repository.dart:31-41` 捕获 FormatException/FileSystemException 返回 null | 无法区分“首次使用”和“文件损坏”，不给用户提示/备份 |
| 文件名/版本混淆 | `_fileName = 'pet-companion.v1.json'`（19 行）但 `toJson` 写 `schemaVersion: 2`（`pet_companion.dart:210-226`），`fromJson` 完全不校验 schemaVersion | 维护误导；未来若按文件名做迁移逻辑会错；旧版/未来字段缺少版本守门 |
| UI 未捕获异常 | `pet_companion_sheet.dart:301-326`（rename/checkIn/invite）；`pet_desktop_overlay.dart:294-305` | 写失败时 Flutter 未处理异步异常/无用户反馈；`Clipboard.setData` 失败还会阻断领奖 |
| 初始化竞态 | `app.dart:171` `unawaited(_petController.initialize())`；`pet_desktop_overlay.dart:246-253` 动作按钮未检查 `isLoading`；`_care` 可在 load 完成前运行 | 初始化前点击可能基于 starter 修改并保存，与 load 结果竞争，load 返回后覆盖内存显示（磁盘与 UI 不一致） |

**建议统一持久化方案**：为宠物仓库复用主仓库原子写/备份/恢复模式（或统一工具类），`initialize` 区分“不存在→starter”与“读取/解析失败→错误态+保留文件”；`_mutate` 在保存成功后再更新内存状态并在失败时保持原状态。

### 4.2 玻璃设置（P2-06）

- `JsonFileGlassSettingsStore._fileName = 'glass-settings.v1.json'`（`glass_settings.dart:59`），实际写入 `{'schemaVersion': 2, ...existing}`（`220-223`），与宠物一样存在文件名 v1/schema v2 混淆；**不重命名**以免丢现有设置，但应在文档/代码注释中明确。
- `_update` 读取—合并—`file.writeAsString(flush: true)` 直接覆盖，无 `.tmp`/`.bak`；若写入中断会截断文件，后续 `_readSettingsFile` 捕获 `FormatException`/`FileSystemException` 返回空 Map，所有玻璃/背景/律动/卡片密度设置静默回默认值，无用户提示（`229-244`）。
- `_readSettings` 等待写队列后读，队列内写操作串行，单个实例无并发竞争；但读失败与首次启动不可区分。

### 4.3 自定义背景（P2-07）

- `FileAppBackgroundStore._save`：先写 `custom-background.<ext>.tmp`，若旧目标存在先 `delete()` 再 `rename()`（`app_background_store.dart:45-55`）。崩溃/杀进程在 delete 与 rename 之间会造成自定义背景文件丢失；Windows 上 rename 覆盖已存在文件可能失败是删除旧文件的原因，但应使用可用的替换策略（备份旧文件/先 rename 为 `.bak`，失败可恢复）并在启动时清理 `.tmp`。
- 未在 store 层限制图片大小/格式内容（扩展名白名单校验在 `_validateExtension`；内容由图片解码错误兜底），没有备份；与玻璃设置一样不在 `.cdbak` 内（范围说明）。

## 5. 校验与边界问题

### 5.1 P1-09：事件 ID 校验不一致

- `CountdownExchange.validateEventFields`（`countdown_exchange.dart:423-449`）只检查非空、无首尾空白；未限制字符集与长度，未校验标题最大长度、里程碑 label 空/长度（编辑器有 40 rune 标题限制，导入无）。
- `ManagedBlobStore._validatedEventId`（`managed_blob_store.dart:235-249`）严格 `^[A-Za-z0-9_-]+$` 且 ≤128。
- 具体复现路径（静态推导）：导入事件 `id: "a b"` → 成功；进入编辑页添加封面 → `CountdownController.update` 调用 `_nextCoverStorageId("a b")` → `FileCoverImageStore.save(eventId: "a b_cover_...")` → `ArgumentError` → 编辑保存失败。完整备份导入同样会保留原事件 ID（`_resolveImportedEvent` 只重写媒体路径，不改 id）。
- 建议：定义单一 `validateEventId`（或把受管存储 ID 规则放宽到导入允许的字符集并做好文件名转义/规范化），在导出、导入、控制器 `_validateImportedEvents` 与 `ManagedBlobStore` 共用；同时限制标题/里程碑/备注长度与里程碑空标签（导入预览给出明确错误）。

### 5.2 P2-04：封面上限与文档不一致

- `FileCoverImageStore({maximumBytes})` 与 `MemoryCoverImageStore`（`cover_image_store.dart:32-55`）默认未传上限；`FileAudioFileStore` 显式 `maximumAudioBytes = 50 MB`（`audio_file_store.dart:27-38`）。
- `countdown_editor_screen.dart:23, 48-51` 的选择器限制 10 MB，完整备份单封面上限 10 MB（`full_backup.dart:22`），但 `controller.add/update` 的 `coverBytes` 没有大小校验；任何直接调用控制器或未来新入口可绕过。
- 文档 `docs/ARCHITECTURE.md:66` 与 `docs/PRIVACY.md:18` 声称 10 MB 限制 → 需要代码与文档二选一对齐（建议 store 层强制 10 MB 并补测试）。

## 6. 数据层测试评价与建议

现有测试（历史基线 270 项）中数据层相关文件：

| 测试文件 | 项数（静态清点） | 已覆盖价值 | 缺口 |
|---|---:|---|---|
| `countdown_repository_test.dart` | 20 | 队列串行、原子写、备份恢复、失败注入、并发读写 | 无宠物/设置持久化仓库同级测试 |
| `full_backup_test.dart` | 15 | 导出/恢复、SHA-256、路径穿越、事务回滚、启动恢复、孤儿扫描 | ZIP bomb/actual-size 上限策略、暂存残留、P2-03 清理边界、损坏媒体在包内、宠物不含说明 |
| `countdown_exchange_test.dart` | 17 | schemaVersion 1/2、摘要、日期校验（含 `+15:00` 拒绝）、重复/合并替换 | 合法带偏移时间的显示/日历偏移；任意事件 ID 导入后再加媒体；标题/里程碑长度 |
| `countdown_data_transfer_test.dart` | 16 | 导入导出 UI、`.cdbak` 预览/确认/取消、篡改拒绝、大小上限 | 移动/桌面导出路径可达性（widget test 不验证真实 OS 保存）；macOS entitlement 无法单测 |
| `cover_image_store_test.dart` / `audio_file_store_test.dart` | 6 + 5 | 存储/删除/扩展名校验/大小上限（音频） | 封面大小上限未实现故无测试；缺失/损坏媒体 UI 集成 |
| `orphan_resource_scanner_test.dart` | 4 | 扫描/忽略/重扫/失败继续 | 背景/导出目录不在范围的行为断言 |
| `countdown_date_boundaries_test.dart` / `countdown_event_test.dart` | 14 + 18 | 闰年、月末、跨年、周/月/年重复、DST 名称测试 | 非 UTC 时区真实 DST 跳变未覆盖 |

**建议新增测试清单（按价值排序）**：

1. `.cdbak` 解压上限/高压缩比 ZIP 条目测试（验证在 materialize 前拒绝或受控失败）。
2. 带 `+08:00` / `-05:00` 偏移的 `targetAt`、`startAt`、`milestones` 导入后时间/日历/重复行为；全天事件偏移策略。
3. 非法/Unicode/超长事件 ID 导入校验与后续媒体保存（统一规则）。
4. 宠物 `caredFor` 全字段保持、写失败回滚、损坏文件不覆盖（见 `ARCHITECTURE_REVIEW.md` 第 6 节）。
5. `.cdbak` 准备阶段失败后暂存目录清理；提交后清理阶段注入异常不产生“旧 JSON + 已删旧资源”。
6. 封面 store 10 MB 上限；真实字节超限（不能仅信伪造的长度）。
7. 完整备份跨设备恢复带封面/音频事件，导入后缺失文件/损坏文件在首页与编辑页的明确状态。
8. 玻璃设置损坏/半写恢复（若实现原子写后）；背景保存失败不丢旧文件。

每项测试都应断言具体行为而非只追求覆盖率数字；当前 270 项的行覆盖率门槛不能发现 P0-03 这类字段丢失问题（`pet_controller_test.dart` 调用了 caredFor 但未断言保留字段，见 `TEST_COVERAGE_REVIEW.md`）。