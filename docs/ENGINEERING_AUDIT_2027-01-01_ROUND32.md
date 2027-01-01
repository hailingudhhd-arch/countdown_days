# 倒数日 · Round32 缺陷修复与零新增回归验收报告

日期：2027-01-01  
基线提交：`d769a6d`（`docs: record Round31 media deletion fix and gate evidence`）  
修复提交：`360b288`（`fix: restore background image when settings write fails`，4 files changed, 218 insertions(+), 2 deletions(-)）  
执行约束：只修复已确认、可复现的缺陷；单根因、最小修改；不新增功能、不改公共数据 schema、不改无关模块；不删除测试、不放宽断言、不跳过检查；未实际验证的项目明确标记为未验证。

## 1. 结论摘要

- 本轮只读复核 Round25–31 报告与相关代码后，发现并修复 **1 项新的已确认缺陷（D1：自定义背景替换时设置写入失败会导致旧背景文件丢失且新文件成为未引用孤儿）**。
- 新增 **3 项回归测试**；全量测试由 672 项增至 **675 项（674 通过 + 1 项 Windows-only 跳过）**，回归门禁比对 `newFailures=0`、`historicalFailures=0`。
- 修改前完成当前 HEAD 全量基线（672 项）、影响分析和失败复现；修改后定向/关联测试、全量门禁（格式、静态分析、全量测试、共享契约、兼容向量、架构审计）全部通过。
- 本轮未出现新增回归；没有为了通过而删除测试、弱化断言或跳过检查。
- 仅完成一个独立根因修复，**不声称 Round25 所有 P0/P1/P2 已关闭**；无法在本环境安全处理或属于新增功能的事项列入第 8 节。

## 2. 本轮发现的剩余缺陷

### D1（P1，文件/设置一致性与异常回滚）：背景图片替换后设置写入失败，旧背景丢失或留下未引用新图

#### 2.1 问题与复现

- 用户选择自定义背景时，`App._pickBackgroundNow` 先调用 `AppBackgroundStore.save` 写入/覆盖受管背景文件（`custom-background.<ext>`；若扩展名变化，store 会删除旧的另一扩展名文件），再调用 `GlassSettingsStore.saveBackgroundPath(path)` 持久化新路径。
- 若 `saveBackgroundPath` 因磁盘/权限/锁等写入失败抛错，旧实现只在最外层 `catch` 返回原来的 `_backgroundPath`，没有恢复已经被替换或删除的受管背景文件：
  - 已有自定义背景（如 `.png`）再选择另一扩展名（`.jpg`）且设置写入失败：旧 `.png` 已被 `save` 清理，新 `.jpg` 留在磁盘但设置仍指向旧 `.png`；界面状态仍为旧路径，重启后背景无法加载。
  - 首次从预设状态选择自定义背景且设置写入失败：设置仍为 `aurora_waves`，但新图片文件已经落盘且无事件/设置引用，成为孤儿文件。
- 修复前定向复现（新增测试在当前代码上运行）：

```text
failed settings write keeps the previous custom background image
  Expected: ['memory://custom-background.png']
  Actual:   ['memory://custom-background.jpg']

failed settings write on the first custom background leaves no orphan image
  Expected: empty
  Actual:   {'memory://custom-background.png': [137, 80, 78, 71]}
```

#### 2.2 根因

- `lib/app/app.dart` 的 `_pickBackgroundNow` 把“写入受管背景文件”和“持久化设置路径”当作一个事务，但失败时只回退内存里的 `_backgroundPath`，没有回滚前一步已生效的文件变更与图片缓存失效。
- `AppBackgroundStore` 没有读取当前受管背景字节的接口，调用方无法在设置写入失败时恢复旧图片，也无法区分首次选择与替换场景。

#### 2.3 修复内容

- `lib/app/app_background_store.dart`：
  - `AppBackgroundStore` 新增内部接口 `Future<Uint8List?> read(String path)`，注释明确用于设置写入失败后的恢复。
  - `FileAppBackgroundStore.read` 通过现有 `_managedFile` 校验路径必须位于受管 `backgrounds/` 目录且文件名为 `custom-background.(jpg|jpeg|png)`；非普通文件或缺失返回 `null`，合法文件返回字节。
  - `MemoryAppBackgroundStore.read` 对非当前受管路径抛 `ArgumentError`，合法当前路径返回字节副本，与 File 实现保持路径边界一致。
- `lib/app/app.dart`：
  - `_pickBackgroundNow` 在选择新图前读取旧背景路径与字节（读取失败/缺失时按无旧字节处理）。
  - 记录 `savedPath` 与 `settingsSaved`；仅当新图已保存且 `saveBackgroundPath` 未成功时调用 `_restoreBackgroundAfterFailedPick`。
  - `_restoreBackgroundAfterFailedPick`：有旧字节则用原扩展名重新保存旧图并恢复受管路径；无旧背景或旧字节不可得则删除未持久化的新图；最后尽力驱逐新旧路径的图片缓存。回滚失败不掩盖原始失败，保留既有“选择失败保持原状态”的行为。
  - 不改变成功路径、不改变设置 schema、不增加新的 UI 入口或用户可见交互。
- 测试：
  - `test/app/background_presets_test.dart` 新增 2 项 Widget 回归测试（替换旧图失败、首次选择失败）。
  - `test/app/app_background_store_test.dart` 新增 `reads only managed background bytes for rollback`，覆盖托管路径读取、外部路径拒绝、缺失返回 `null`。

## 3. 修改影响分析

- 命令：`dart tool/audit/change_impact.dart --base origin/main --files lib/app/app.dart,lib/app/app_background_store.dart`
- 变更文件 2 个；受影响 production 文件 3 个（含传递依赖 `lib/main.dart`）；关联测试文件 21 个。
- 受影响测试包括：`app_background_store_test.dart`、`appearance_settings_test.dart`、`background_image_cache_test.dart`、`background_presets_test.dart`、`first_run_onboarding_test.dart`、`interaction_effects_test.dart`、`app_test.dart`、`countdown_ui_stability_test.dart`、`device_golden_test.dart` 等。
- 跨平台影响：Flutter 五平台共享 Dart 逻辑（Android/iOS/macOS/Windows/Linux）；未修改原生工程、备份格式、事件数据模型或共享契约。

## 4. 修改文件清单

| 文件 | 具体修改 |
| --- | --- |
| `lib/app/app.dart` | `_pickBackgroundNow` 增加旧背景快照与失败回滚分支；新增 `_restoreBackgroundAfterFailedPick` 恢复旧图或清理新图并驱逐缓存 |
| `lib/app/app_background_store.dart` | `AppBackgroundStore` 增加 `read`；File/Memory 两个实现按受管路径约束实现读取 |
| `test/app/background_presets_test.dart` | 新增 2 项失败注入 Widget 测试，覆盖替换与首次选择两种场景 |
| `test/app/app_background_store_test.dart` | 新增 1 项受管背景读取边界测试 |

未改动：事件 schema、完整备份格式、`GlassSettingsStore` 文件格式、其他设置/宠物/倒数日模块、原生平台工程、依赖与 CI 配置。

## 5. 修复前后测试对比

| 阶段 | 命令/范围 | 结果 |
| --- | --- | --- |
| 修改前基线（`d769a6d`） | `dart tool/regression_gate.dart baseline --label round32-pre-fix` | PASS：format/analyze/tests/contracts/compat_vectors/architecture 全部通过；tests **672 项（671 通过 + 1 跳过）** |
| 修复前定向复现 | `flutter test --no-pub test/app/background_presets_test.dart` | 既有 3 项通过；新增 2 项按预期失败（旧图被替换、首次选择留下孤儿图） |
| 修复后定向/关联测试 | `flutter test --no-pub test/app/background_presets_test.dart test/app/app_background_store_test.dart test/app/background_image_cache_test.dart` | **17 项全部通过** |
| 修复后全量门禁 | `dart tool/regression_gate.dart verify --baseline .dart_tool/regression_gate/baseline.json --base origin/main --report .dart_tool/regression_gate/round32-verify-report.json` | PASS：tests **675 项（674 通过 + 1 跳过）**；`newFailures=[]`、`historicalFailures=[]`、`resolvedFailures=[]` |
| 格式检查（门禁内） | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 191 files (0 changed)`，退出码 0 |
| 静态分析（门禁内） | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 共享契约（门禁内） | `python3 shared_contracts/scripts/verify_contracts.py` | PASS（9 valid / 8 invalid fixtures） |
| 兼容向量（门禁内） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS（15 checks） |
| 架构审计（门禁内） | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`，PASS |
| 覆盖率 | 本地本轮未单独运行 `--coverage` | 由推送后 Cross-platform CI 的 `Format, analyze, test and coverage` job 执行；本地不将未运行项记为已通过 |

## 6. 本轮新增回归测试及验证结果

| 测试 | 验证内容 | 修复前 | 修复后 |
| --- | --- | --- | --- |
| `failed settings write keeps the previous custom background image` | 已有 PNG 自定义背景，再选 JPG 且 `saveBackgroundPath` 失败后：设置路径仍为原 PNG，受管存储仅保留原 PNG 与原字节，旧图恢复 | 失败：旧 PNG 被删除，存储只剩新 JPG | 通过 |
| `failed settings write on the first custom background leaves no orphan image` | 初始为预设背景，首次选择 PNG 且设置写入失败后：设置路径仍为空、预设仍为 `aurora_waves`、受管存储无孤儿图片 | 失败：存储残留未引用的新 PNG | 通过 |
| `reads only managed background bytes for rollback` | File store 仅允许读取受管目录内合法背景名；外部路径抛 `ArgumentError`；合法保存后返回原始字节；文件删除后返回 `null` | 新接口测试（随修复新增） | 通过 |

## 7. 提交后 CI 与构建结果

- 修复提交 `360b288` 已推送 `origin/main`。
- Data Contract and HarmonyOS Native CI run `53163728789`：**success**。
- Cross-platform CI run `53163728788`：**completed / success（8 个 job 全部 success：Format, analyze, test and coverage；Dependency security audit；Windows release build and installer；Linux release build；macOS release build；Android release APK；iOS simulator build；CI summary）**。

## 8. 尚未解决的问题及原因

1. **Round25 P1-1（移动端导出）**：
   - 系统分享入口属于新增交互/产品功能，违反本轮“禁止新增功能/扩大需求”，不实施。
   - Android `ACTION_CREATE_DOCUMENT` 写入后原生回读校验、iOS 导出临时文件回读校验是已确认缺口，但当前 Linux 主机无 Android SDK/JDK、无 Xcode/iOS 模拟器，无法运行原生目标测试或验证 SAF/UIDocumentPicker 真实行为；按“宁可保留无法安全修复的已知问题”原则，本轮不做未经运行验证的原生改动，继续标记未验证。
2. **Round25 P1-2（Android 闹钟/通知原生自动化测试与真机验收）**：无 Android SDK/模拟器/真机，保持阻塞。
3. **Round25 P1-3（Kotlin/ArkTS 运行时对拍、Wear OS、HarmonyOS 官方 SDK、五平台 L2/L3/L4）**：环境阻塞，保持未验证。
4. **Round25 P1-4（2k 基准归档、真实墙钟 soak、真机帧耗时/内存分项）**：属于性能基线/真机验收缺口，无新增已确认代码缺陷证据，不扩大修改。
5. **Round25 P2-1/P2-3（生命周期 Widget 测试、ENOSPC 故障注入）**：属于测试证据缺口，非本轮已复现的产品缺陷；本轮未改动相关模块，避免扩大范围。
6. **Round25 P2-2（恢复历史 UI 查看/导出）**：新增界面与交互，违反“禁止新增功能”，不实施。
7. **Round25 P2-4 / #46 / #48（签名、公证、发布产物、展示 PDF 与文档基线）**：无签名密钥与真机环境，正式 RC 仍 **No-Go**；本轮不调整发布文档，避免无关修改。
8. **Round25 P0-3（媒体资源与数据关联）**：本轮只读复核了完整备份导出/恢复资源映射、数据健康检查、孤儿扫描与控制器删除/更新/撤销路径，未发现新的可安全复现的 P0 级数据丢失缺陷；本轮修复的是背景文件/设置一致性问题。P0-3 其余审计点仍未全部关闭，不以本轮通过宣称整体完成。
9. **Round28 O1（P3 观察）**：v1 旧 journal 在无资源且事件完全相同的成功恢复场景返回 `rolledBack=true`，数据无损；为保持 v1 兼容不扩展格式，本轮不改。
10. **平台真机/模拟器验证**：本轮仅修改共享 Dart 逻辑；本地 Linux 测试、门禁与 CI 构建不能替代真机或模拟器点按验证，涉及背景选择/回滚的界面行为未在真实设备上验证。

## 9. 零新增回归结论

- 修改前在 `d769a6d` 建立全量基线（672 项，0 失败）；修改后同一套门禁全量 675 项（674 通过 + 1 项既有 Windows-only 跳过），`newFailures=0`、静态分析 0 问题、格式 0 变更；既有失败为 0，本轮没有把新增失败归为历史问题。
- 修复前新增的 2 项测试失败属于**预期的缺陷复现失败**，不是本轮引入的回归；修复后已全部通过。
- **最终满足“零新增回归”原则**：没有本轮新增的测试失败、静态分析错误或构建失败；代码提交 `360b288` 的本地门禁与远端 CI 双流水线（`53163728789`、`53163728788`，8/8 job）均已通过；未验证的真机/原生行为已明确标注未验证，未夸大为全平台验收通过。
