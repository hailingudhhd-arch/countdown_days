# Countdown Days 修改影响分析与自动回归验证机制

本机制用于落实“回归零新增”原则：每次修改前先建立基线并分析影响范围，修改后运行完整回归与基线比对，任何新增测试失败、静态分析错误、格式问题、测试删除或新增跳过都必须失败阻断，不能混入历史失败。

## 1. 修改前：建立影响范围

```bash
dart tool/audit/change_impact.dart --base origin/main
```

输出内容：

- 变更文件列表（含未提交改动与未跟踪文件）
- 当前修改模块直接调用的内部 Dart 模块（正向依赖）
- 受影响 production 文件（修改文件 + 所有直接/传递依赖它的模块）
- 受影响测试文件（导入受影响调用链的测试，供先跑定向回归）
- 共享同一逻辑的平台范围（Flutter 五平台共享逻辑、Android/iOS/macOS/Windows/Linux/HarmonyOS、Wear OS 同步、共享契约、工具链）
- 建议执行的定向测试、全量测试、契约/兼容向量、架构审计与回归门禁命令

支持 `--json` 输出机器可读结果，`--files a.dart,b.dart` 在非 Git 场景手工指定文件。

## 2. 修改前：建立基线

```bash
dart tool/regression_gate.dart baseline --label pre-fix
```

默认写入 `.dart_tool/regression_gate/baseline.json`（已被 Git 忽略）。基线记录：

- 当前 `git rev-parse HEAD`
- `dart format --output=none --set-exit-if-changed lib test tool`
- `flutter analyze --no-pub --fatal-infos --fatal-warnings`
- `flutter test --no-pub --machine --timeout 5m` 的全部测试计数、跳过数、失败测试稳定 ID（`suitePath::testName`）
- 共享契约校验、兼容向量、架构审计
- 可选 `--coverage`：追加覆盖率收集与 `dart tool/coverage_report.dart --enforce`

基线中原本存在的失败会原样记录，供后续作为“历史失败”单独列出；不会自动被当作通过，也不会掩盖本轮新增失败。

## 3. 修改阶段约束

1. 一次修改只处理一个明确根因；不同根因分批提交，每个提交保持独立可回滚边界。
2. 修改前先看影响分析报告，确认正向依赖、反向依赖、共享平台与关联测试。
3. 不做顺手重构、不扩大产品功能、不修改与根因无关的数据模型/存储/UI。
4. 每次修改后立即运行受影响测试，再运行完整门禁；发现新增失败时停止继续修改，先定位、修复或回滚本次改动。
5. 不删除测试、不放宽断言、不跳过失败测试。

## 4. 修改后：自动回归门禁

```bash
dart tool/regression_gate.dart verify \
  --baseline .dart_tool/regression_gate/baseline.json \
  --base origin/main
```

`verify` 会先重新计算修改影响范围，再运行与基线相同的检查，并生成 `.dart_tool/regression_gate/verify-report.json`。判定规则：

- **新增失败（newFailures）**：任一项非空即 `FAIL`（退出码 1）
  - 基线通过的检查（format/analyze/contracts/compat_vectors/architecture/coverage）变为失败
  - 基线未包含的新检查失败
  - 出现基线中不存在的失败测试 ID
  - 测试执行失败但没有可解析的逐项结果（例如编译失败/进程崩溃）
  - 测试总数低于基线（防止删除测试）
  - 跳过测试数量高于基线（防止新增跳过）
  - 基线包含的检查在当前快照缺失
- **历史失败（historicalFailures）**：基线已失败且当前仍失败的测试/检查，单独列出，不混入新增失败
- **已恢复（resolvedFailures）**：基线失败但当前通过的测试/检查
- 只有 `newFailures` 为空才返回成功；返回 0 不代表历史失败已修复，历史失败仍需独立登记处理

## 5. 跨平台与构建检查边界

本地 Linux 主机可执行的 L0 检查已由门禁自动覆盖；五平台（Android/iOS/macOS/Windows/Linux）构建属于远端 CI 的 L1 检查，Wear OS、官方 HarmonyOS、真机与正式签名属于 L2–L4，本机没有对应工具链时必须如实标记为未验证，不能用本地 `flutter test` 或 CI 构建冒充真机通过。影响分析会把 `lib/` 修改标记为“Flutter 五平台共享 Dart 逻辑”，提示需要同时核对跨平台 CI 结果。

## 6. 推荐工作流

```bash
# 1) 修改前：影响分析 + 基线
dart tool/audit/change_impact.dart --base origin/main
dart tool/regression_gate.dart baseline --label pre-fix

# 2) 只做最小修复并补回归测试

# 3) 先跑定向测试，再跑门禁
flutter test --no-pub <受影响测试文件>
dart tool/regression_gate.dart verify \
  --baseline .dart_tool/regression_gate/baseline.json \
  --base origin/main

# 4) 门禁 PASS 后单独提交；推送后核对远端 CI
```

## 7. 当前不替代的事项

- 该门禁是修改影响与回归控制工具，不新增产品功能，不修改应用运行时代码或共享数据格式。
- 它不能替代真机/模拟器、Wear OS、官方 HarmonyOS 与正式签名验收；这些项目仍按 `docs/PLATFORM_ACCEPTANCE.md` 单独记录真实证据。
