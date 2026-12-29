# HarmonyOS 原生工程可行性说明

## 结论

在现有 Flutter 五端工程之外独立建立 HarmonyOS Stage 模型 ArkTS/ArkUI 工程在**源码结构与原生构建链路上可行**：它不需要 Android 兼容层，不依赖 Flutter 引擎，可以用自己的原生服务实现事件存储、JSON 与 `.cdbak` 导入导出、音频播放、提醒与折叠窗口布局。

第九轮已用公开 **OpenHarmony 5.0.3.135 (API 15) 公共 SDK + hvigor 5.16.2** 实际编译 ArkTS 并产出未签名 `entry-default-unsigned.hap`。但这不是官方 HarmonyOS SDK 验收：**没有官方 HarmonyOS SDK（华为账号登录门控无法下载 Command Line Tools）、没有签名、没有安装到设备、没有启动与真机运行结果**，所以仍不能作为“鸿蒙已适配完成”的验收证据。

## 技术路线

| 关注点 | HarmonyOS 原生方案 | 与 Flutter 现有口径的关系 |
|---|---|---|
| UI | ArkUI `@Entry @Component`，Stage `EntryAbility` 加载 `pages/Index` | 演示级首页：列表、详情、rail、折叠间距、导入导出按钮；不复制或修改 Flutter Presentation 层 |
| 数据文件 | 应用沙箱 `context.filesDir + '/countdowns.json'` | 沿用 `schemaVersion=2` 包络与 v1 读取兼容 |
| 完整性 | `cryptoFramework` SHA-256 + 规范 JSON | 与 `shared_contracts` 的 canonical digest 定义一致，参考向量已对拍 |
| JSON 导入导出 | `DocumentViewPicker` 选择/保存文本文件，tmp+fsync+rename 写入 | 与 Flutter JSON 迁移协议保持一致 |
| 完整备份 | 新增 `CdbackArchiveService`：ZIP stored 写入/中央目录校验、v2 Manifest、`moduleRevisions`、资源哈希与引用校验、失败回滚 | 对齐 `.cdbak` `formatVersion=2`；只通过 ArkTS 编译，尚未设备运行或与 Flutter 真机双向验证；仅打包被引用资源 |
| 日期/重复 | `CountdownCalculator.ets` | 沿用全天/定时、月末钳制、去重签名规则 |
| 提醒 | `reminderAgentManager` 与通知接口 | 只申请 `PUBLISH_AGENT_REMINDER`；实际授权、点击跳转与唤醒仍需真机验证 |
| 音频 | `media.createAVPlayer` 状态机封装 | 仅实现本地文件播放/停止/释放骨架；尚未与系统音频焦点、后台音频策略联调 |
| 折叠 | `FoldableLayout.ets` + `FoldableCapabilityService.ets` 接入 `display` 折叠状态/折痕区域与窗口尺寸/避让区回调，`AppStorage` 发布快照给 ArkUI | 不写死分辨率；支持 API 12/15 双轴姿态枚举；`keyboardInsetVp` 仍为 0，未接软键盘避让；无折叠真机验证 |
| 设计 Token | `theme/DesignTokens.ets` 映射 35 数值 + 4 主题，与 `shared_contracts/contracts/design-tokens.json`、Flutter 侧测试对拍 | 数值一致；无 ArkUI 视觉检查 |

## 已完成的离线证据

1. `node harmony_app/scripts/verify_contract_logic.mjs`：以 `shared_contracts/fixtures/valid/countdown-store-v2.json` 为参考向量，验证字段排序、规范 JSON、SHA-256、去重签名、重复规则及原生服务文件存在。
2. `node harmony_app/scripts/verify_design_tokens.mjs`：对拍共享 `design-tokens.json` 与 ArkTS `DesignTokens.ets`，输出 `PASS design token parity: 35 numeric tokens, 4 themes`。
3. `python3 harmony_app/scripts/verify_project_layout.py`：验证 Stage 布局、`runtimeOS=HarmonyOS`、设备类型 phone/tablet/2in1、提醒权限、契约常量；新增 `foldable_layout`（窗口/折叠/避让回调与 `FoldableLayoutPlanner`）、`full_backup_cdbak`（ZIP codec、`zlib.decompressFile`、`moduleRevisions`、`snapshotAttempt`、references）与 `design_tokens` 检查。
4. `python3 shared_contracts/scripts/verify_contracts.py`：验证共享 Schema、常量与 5 个合法 / 4 个非法参考向量。
5. **OpenHarmony 原生预检**：`harmony_app/scripts/run_openharmony_preflight.sh` 在临时副本中把 SDK 设为 OpenHarmony API 15、`deviceTypes` 设为 `default/tablet`，用 hvigor `5.16.2` 执行 `assembleHap`；最终一轮 `BUILD SUCCESSFUL`，产出 326KB 未签名 HAP（SHA-256 `5c5975dd...f4a66e8`）及 `preflight.txt`（`signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false`）。
6. `tool/ci/data-contract-workflow.yml`：与 Flutter 五平台 CI 分离的独立工作流模板，含 `contracts`、手动触发 `harmony-openharmony-preflight` 与 `if: false` 的 `harmony-official-device` 占位；因 GitHub 推送凭据缺少 `workflow` scope 尚未推送到 `.github/workflows/`，模板 job 未在 Actions 实跑。

## 风险与未验证项

| 等级 | 风险/缺口 | 说明与下一步 |
|---|---|---|
| 高 | 官方 HarmonyOS SDK（含 `hms` 组件）未取得 | 华为账号登录门控；当前仅 OpenHarmony 公共 SDK 5.0.3 API 15 预检。仓库目标配置为 HarmonyOS API 12，官方 SDK 下 ArkTS/Kit 签名与资源合并仍可能不同 |
| 高 | 无签名、无安装、无启动 | HAP 为 `entry-default-unsigned.hap`，未用 HDC 安装或启动，无任何真机/模拟器截图或录屏 |
| 高 | `.cdbak` 运行时行为未执行 | ZIP 解压、picker、文件 IO、失败回滚与模块写入只通过编译；需要在设备上与 Flutter 端做双向导入导出核对 |
| 高 | 折叠真机未验证 | 折痕位置、姿态变化、连续展开状态保持、悬停布局、轨道宽度与页面切换只有代码与静态策略检查，无真实三折叠/双屏设备证据 |
| 中 | `keyboardInsetVp=0` | 当前只避让 `TYPE_SYSTEM` 系统区域；未接软键盘高度与输入法变化 |
| 中 | 音频焦点、后台提醒、通知权限行为未验证 | 需要真机验证授权拒绝、重启、后台与锁屏场景 |
| 中 | 资源打包范围有限 | `.cdbak` 导出只收集事件引用封面/音频与设置背景，不扫描全部 managed 音频/未被引用资源 |
| 中 | 性能未测 | 不能用 Flutter 主机基准代替鸿蒙真机首帧、列表滚动与帧时间 |

## 真机/SDK 验证清单（工具链就绪后执行）

- [ ] 在具备华为账号/官方 HarmonyOS Command Line Tools 或 DevEco Studio 的环境，用仓库原配置（API 12 / `runtimeOS=HarmonyOS` / `phone,tablet,2in1`）执行 `ohpm install` + `hvigorw assembleHap`，记录 SDK、插件与修错误差分。
- [ ] 配置签名，生成签名 HAP，用 `hdc install` 安装到手机、平板、2in1 并启动，检查字体、触控、输入法与横竖屏缩放。
- [ ] 用 `shared_contracts/fixtures/valid/` 与 `invalid/` 做 JSON 导入：合法 v2/v1 成功、坏摘要/坏 repeatRule 拒绝、时区与全天日期一致。
- [ ] 在设备上测试 `.cdbak` v2 导出→Flutter 导入→Flutter 再导出→鸿蒙导入，核对事件/宠物/设置/背景/引用资源与 `moduleRevisions`，以及中断/非法归档回滚。
- [ ] 验证提醒授权、通知展示、音频播放/停止/切换、进程重启后的数据持久化。
- [ ] 在真实三折叠/折叠设备上验证面板识别、姿态切换、折痕避让、连续展开状态保持与半折叠布局；无折叠设备确认自动退化。
- [ ] 验证软键盘弹起时布局不溢出（当前 `keyboardInsetVp=0`）。
- [ ] 记录首屏、列表滚动与导入导出的真机性能，与 Flutter 性能数据分表呈现。

## 对现有五端发布的影响

本目录是增量实验工程，不进入现有 Flutter 五平台的依赖图，不修改五平台构建、存储格式或发布流程；`ci.yml` 的五平台构建不因本目录未完成而阻塞。只有官方 HarmonyOS SDK 编译、签名安装、真机运行与双向数据互操作验收全部通过后，才能把 HarmonyOS 从“OpenHarmony 编译预检通过 / 官方 SDK 与真机未验收”提升为“已适配”。