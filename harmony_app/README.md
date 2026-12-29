# Countdown Days — HarmonyOS 独立原生工程（可行性阶段）

这是与仓库根目录 Flutter 五端工程并列、互不依赖的 HarmonyOS **Stage 模型**原生工程，包名 `com.aetherimofic.countdowndays`，面向 `phone`、`tablet`、`2in1` 设备。它不使用 Android 兼容层、APK、Android Manifest 或 AOSP 依赖；现有 Flutter 工程的 `lib/`、`pubspec.yaml`、`android/`、`ios/`、`windows/`、`linux/`、`macos/` 不引用本目录，也不会因本目录存在而改变五平台构建与发布。

> 状态说明：本目录已完成工程骨架、ArkTS 业务/服务源码与离线校验，**当前执行环境没有 HarmonyOS SDK / DevEco Studio / hdc 真机，未执行 hvigor 编译，也未在真机或模拟器运行**。本目录不能宣称“已编译”或“已完成鸿蒙适配”，详见 [可行性说明](docs/FEASIBILITY.md)。

## 目录结构

```text
harmony_app/
  AppScope/                       应用级配置与图标
  build-profile.json5             Stage 产品配置（compatibleSdkVersion 5.0.0(12), runtimeOS HarmonyOS）
  hvigorfile.ts / oh-package.json5
  entry/
    build-profile.json5
    src/main/module.json5          EntryAbility、phone/tablet/2in1、提醒权限
    src/main/ets/
      contract/ContractModels.ets  契约常量与 JSON 数据结构
      contract/CanonicalJson.ets   与 Flutter 一致的字段顺序规范 JSON
      contract/CryptoUtil.ets      SHA-256（cryptoFramework）
      domain/CountdownCalculator.ets  日期/重复规则/状态/签名/导入归一化
      services/DataExchangeService.ets 存储包络解析校验、合并、导入导出
      services/StorageService.ets  应用沙箱 countdowns.json 读写
      services/AudioService.ets    AVPlayer 音频播放封装
      services/ReminderService.ets 提醒代理与本地通知封装
      entryability/EntryAbility.ets 窗口入口
      pages/Index.ets             ArkUI 首页示例（列表、示例事件、导入/导出）
    src/main/resources/base/     页面清单、字符串、颜色、图标
  scripts/
    verify_contract_logic.mjs     Node 离线参考向量校验
    verify_project_layout.py      工程静态约束校验
```

## 已实现范围（源码级）

- **数据契约**：`contract/` 与 `shared_contracts/contracts/platform-contract.json` 保持同一份常量来源；支持存储 `schemaVersion=2` 的规范 JSON SHA-256、v1 兼容读取、v2 摘要校验、去重签名与合并/替换规则。
- **事件计算**：`CountdownCalculator` 覆盖全天与定时时间解析、带偏移导入换算本地、本地无偏移时间保留、周/月/年重复、月末与闰年钳制及到期状态。
- **JSON 导入导出**：通过系统 `DocumentViewPicker` 选择/保存文本文件，先校验再合并或替换；写入使用临时文件 + fsync + 原子改名。
- **沙箱存储、音频与提醒**：分别调用 `@kit.CoreFileKit`、`@kit.MediaKit`（`AVPlayer`）与 `@kit.BackgroundTasksKit` / notification 能力；这些 API 调用属于源码级可行性实现，需在真实 SDK 版本上编译核对。
- **ArkUI 首页**：最小可运行界面，显示事件卡片、`statusAt` 文本、创建示例事件、导入/导出按钮。

## 离线校验（无需 HarmonyOS SDK）

在仓库根目录执行：

```bash
node harmony_app/scripts/verify_contract_logic.mjs
python3 harmony_app/scripts/verify_project_layout.py
python3 shared_contracts/scripts/verify_contracts.py
```

当前三项均通过。独立 CI 工作流模板 `tool/ci/data-contract-workflow.yml` 会运行它们（因当前 GitHub 推送凭据缺少 `workflow` scope，模板尚未推送到 `.github/workflows/data-contract.yml`；激活方式见 `tool/ci/data-contract-workflow.yml` 文件头注释）；该工作流只做契约/静态可行性检查，不冒充 HarmonyOS 编译或真机验收。

## 在具备工具链的机器上编译（待执行）

1. 安装 DevEco Studio 5.0 或兼容版本，安装 HarmonyOS SDK API 12（`compatibleSdkVersion 5.0.0(12)`）及对应 Node/ohpm/hvigor。
2. 在 DevEco Studio 中打开 `harmony_app/`，配置签名（工程当前 `signingConfigs` 为空）。
3. 执行 `ohpm install`，再执行 `hvigorw assembleHap --mode module -p product=default -p module=entry@default`，或在 DevEco Studio Build Hap(s)。
4. 用 `hdc install` 安装到 HarmonyOS 真机或模拟器，按 `docs/FEASIBILITY.md` 的验证清单逐项记录结果。

编译后若 SDK 对 ArkTS 严格类型或 API 签名有差异，以 SDK 报错为准修正并在验证记录中注明；不得把本轮离线校验写成已编译或已完成真机适配。
