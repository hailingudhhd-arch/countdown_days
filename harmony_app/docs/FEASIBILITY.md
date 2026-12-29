# HarmonyOS 原生工程可行性说明

## 结论

在现有 Flutter 五端工程之外独立建立 HarmonyOS Stage 模型 ArkTS/ArkUI 工程在**源码结构上可行**：它不需要 Android 兼容层，不依赖 Flutter 引擎，可以用自己的原生服务实现事件存储、JSON 导入导出、音频播放与提醒。当前完成的是工程骨架与源码级可行性验证，**尚未经过 HarmonyOS SDK 编译，也没有真机运行结果**，因此不能作为“鸿蒙已适配完成”的验收证据。

## 技术路线

| 关注点 | HarmonyOS 原生方案 | 与 Flutter 现有口径的关系 |
|---|---|---|
| UI | ArkUI `@Entry @Component`，Stage `EntryAbility` 加载 `pages/Index` | 只复刻最小首页验证数据流；不复制或修改 Flutter Presentation 层 |
| 数据文件 | 应用沙箱 `context.filesDir + '/countdowns.json'` | 沿用 `schemaVersion=2` 包络与 v1 读取兼容 |
| 完整性 | `cryptoFramework` SHA-256 + 规范 JSON | 与 `shared_contracts` 的 canonical digest 定义一致，参考向量已对拍 |
| 导入导出 | `DocumentViewPicker` 选择/保存文件，tmp+fsync+rename 写入 | 与 Flutter JSON 迁移协议保持一致；`.cdbak` 完整备份原生暂未实现 |
| 日期/重复 | `CountdownCalculator.ets` | 沿用全天/定时、月末钳制、去重签名规则 |
| 提醒 | `reminderAgentManager` 与通知接口 | 只申请 `PUBLISH_AGENT_REMINDER`；实际授权、点击跳转与唤醒仍需真机验证 |
| 音频 | `media.createAVPlayer` 状态机封装 | 仅实现本地文件播放/停止/释放骨架；尚未与系统音频焦点、后台音频策略联调 |
| 折叠 | 共享契约已定义姿态/形态枚举与面板推导策略 | HarmonyOS 折叠几何/窗口回调尚未接入，不能宣称三折叠适配完成 |

## 已完成的离线证据

1. `node harmony_app/scripts/verify_contract_logic.mjs`：以 `shared_contracts/fixtures/valid/countdown-store-v2.json` 为参考向量，验证字段排序、规范 JSON、SHA-256、去重签名、重复规则及原生服务文件存在。
2. `python3 harmony_app/scripts/verify_project_layout.py`：验证 Stage 布局、`runtimeOS=HarmonyOS`、设备类型 phone/tablet/2in1、提醒权限、`ContractModels.ets` 常量与 `platform-contract.json` 一致、无 Android/AOSP/APK 依赖引用。
3. `python3 shared_contracts/scripts/verify_contracts.py`：验证共享 Schema、常量与 5 个合法 / 4 个非法参考向量。
4. `tool/ci/data-contract-workflow.yml`：与 Flutter 五平台 CI 分离的独立工作流模板，执行上述三项检查；当前 GitHub 推送凭据缺少 `workflow` scope，尚未推送到 `.github/workflows/data-contract.yml`。

## 风险与未验证项

| 等级 | 风险/缺口 | 说明与下一步 |
|---|---|---|
| 高 | ArkTS 严格类型与系统 Kit API 签名未经 SDK 编译器核对 | `cryptoFramework.updateSync`、`util.TextEncoder`、`picker`、`media`、`reminderAgentManager` 等调用均需在 API 12 SDK 下实际编译修正 |
| 高 | 没有 DevEco/hvigor 编译产物与真机运行 | 尚无 HAP、安装、启动、导入导出、音频、通知截图或录屏 |
| 高 | `.cdbak` 完整备份 v2 尚未在 HarmonyOS 实现 | 当前只有 `countdowns.json` JSON 交换；媒体资源与宠物/设置/背景双向迁移未完成 |
| 中 | 折叠设备能力未接入原生窗口几何 | 共享契约已有姿态枚举，但 ArkUI 端未读取折叠/窗口变化事件 |
| 中 | 音频焦点、后台提醒、通知权限行为未验证 | 需要真机验证授权拒绝、重启、后台与锁屏场景 |
| 中 | 性能未测 | 不能用 Flutter 主机基准代替鸿蒙真机首帧、列表滚动与帧时间 |

## 真机/SDK 验证清单（工具链就绪后执行）

- [ ] DevEco Studio / hvigor 编译 Debug 与 Release HAP，记录 SDK 与插件版本。
- [ ] 手机、平板、2in1 分别安装启动，检查字体、触控、输入法与横竖屏缩放。
- [ ] 用 `shared_contracts/fixtures/valid/` 与 `invalid/` 做导入：合法 v2/v1 成功、坏摘要/坏 repeatRule 拒绝、时区与全天日期一致。
- [ ] 导出 JSON 后在 Flutter 端导入，再从 Flutter 导入鸿蒙，核对事件字段、状态和去重结果一致。
- [ ] 验证提醒授权、通知展示、音频播放/停止/切换、进程重启后的数据持久化。
- [ ] 在真实三折叠/折叠设备上验证面板识别、姿态切换和铰链半折叠布局；无折叠设备时确认自动退化。
- [ ] 记录首屏、列表滚动与导入导出的真机性能，与 Flutter 性能数据分表呈现。

## 对现有五端发布的影响

本目录是增量实验工程，不进入现有 Flutter 五平台的依赖图，不修改五平台构建、存储格式或发布流程；`ci.yml` 的五平台构建不因本目录未完成而阻塞。只有上述编译、真机与数据互操作验收全部通过后，才能把 HarmonyOS 从“源码级可行性”提升为“已适配”。
