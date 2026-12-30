# Countdown Days — HarmonyOS 独立原生工程（原生编译预检阶段）

这是与仓库根目录 Flutter 五端工程并列、互不依赖的 HarmonyOS **Stage 模型**原生工程，包名 `io.github.hailingudhhd.countdown_days`（与 Android/Linux/Windows 应用标识一致，版本号跟随根 `pubspec.yaml`），面向 `phone`、`tablet`、`2in1` 设备。它不使用 Android 兼容层、APK、Android Manifest 或 AOSP 依赖；现有 Flutter 工程的 `lib/`、`pubspec.yaml`、`android/`、`ios/`、`windows/`、`linux/`、`macos/` 不引用本目录，也不会因本目录存在而改变五平台构建与发布。

> 状态说明：第九轮已用公开 **OpenHarmony 5.0.3.135 (API 15) 公共 SDK + hvigor 5.16.2** 在临时副本中真实编译 ArkTS 并产出未签名 `entry-default-unsigned.hap`。**这不是官方 HarmonyOS SDK 验收**：当前没有官方 HarmonyOS SDK（华为账号门控）、没有签名、没有 HDC 设备安装/启动，也没有真机或模拟器运行结果。不能宣称“已完成鸿蒙适配”。详见 [可行性说明](docs/FEASIBILITY.md)。

## 目录结构

```text
harmony_app/
  AppScope/                       应用级配置与图标
  build-profile.json5             Stage 产品配置（compatibleSdkVersion 5.0.0(12), runtimeOS HarmonyOS）
  hvigorfile.ts / oh-package.json5
  hvigor/hvigor-config.json5      hvigor 版本与配置
  entry/
    build-profile.json5
    src/main/module.json5          EntryAbility、phone/tablet/2in1、提醒权限
    src/main/ets/
      contract/ContractModels.ets  契约常量与 JSON 数据结构
      contract/CanonicalJson.ets   与 Flutter 一致的字段顺序规范 JSON
      contract/CryptoUtil.ets      SHA-256（cryptoFramework，含字节数组入口）
      contract/ZipStoreCodec.ets   确定性 stored ZIP 写入与中央目录安全解析
      domain/CountdownCalculator.ets  日期/重复规则/状态/签名/导入归一化
      domain/FoldableLayout.ets    折叠姿态/面板推导/布局计划（不写死分辨率）
      services/DataExchangeService.ets 存储包络解析校验、合并、导入导出
      services/CdbackArchiveService.ets  .cdbak v2 原生导出/导入、校验与回滚
      services/FoldableCapabilityService.ets  窗口/折叠/避让区/折痕监听并发布快照
      services/StorageService.ets  应用沙箱 countdowns.json 读写
      services/AudioService.ets    AVPlayer 音频播放封装
      services/ReminderService.ets 提醒代理与本地通知封装
      theme/DesignTokens.ets       ArkUI 设计 Token（与 shared_contracts 对拍）
      entryability/EntryAbility.ets 窗口入口与折叠服务生命周期
      pages/Index.ets             ArkUI 首页示例（列表、详情、rail、折叠间距、JSON/备份按钮）
    src/main/resources/base/     页面清单、字符串、颜色、图标
  scripts/
    verify_contract_logic.mjs     Node 离线参考向量校验
    verify_design_tokens.mjs      共享 Token JSON 与 ArkTS 常量对拍
    verify_project_layout.py      工程静态约束与能力检查
    run_openharmony_preflight.sh  OpenHarmony 公共 SDK 原生编译预检
  docs/FEASIBILITY.md             可行性、证据边界与真机验收清单
```

## 已实现范围

- **数据契约与事件计算**：存储 `schemaVersion=2` 规范 JSON SHA-256、v1 兼容读取、去重签名、合并/替换、全天/定时、带偏移导入、周/月/年重复与月末闰年钳制。
- **JSON 导入导出**：`DocumentViewPicker` 选择/保存，先校验再写入；临时文件 + fsync + 原子改名。
- **`.cdbak` v2**：原生生成/读取完整备份归档，含事件、宠物、设置、引用封面/音频/背景，v2 `manifest.json`、`moduleRevisions`、资源大小与 SHA-256、引用一致性校验及失败回滚；只打包被事件/设置引用的资源，不扫描全部受管音频。
- **折叠窗口**：`FoldableCapabilityService` 读取真实窗口尺寸、系统避让区、`display` 折叠状态与折痕区域，`FoldableLayoutPlanner` 推导面板数/rail/常驻详情/折痕间距并发布到 `AppStorage` 供 `Index.ets` 使用；`keyboardInsetVp` 目前为 0，未接软键盘避让。
- **设计 Token**：`DesignTokens.ets` 映射 35 个数值 Token、4 套主题与标题字重/品牌高光，与共享 JSON 和 Flutter 测试对拍。
- **沙箱存储、音频与提醒**：`@kit.CoreFileKit`、`@kit.MediaKit`（AVPlayer）、`@kit.BackgroundTasksKit` / notification；运行时与真机行为未验证。
- **ArkUI 首页**：演示级页面，显示事件卡片、状态、创建示例事件、JSON 导入导出、`.cdbak` 导入导出与布局/姿态信息；不是完整 Flutter 功能复刻。

## 离线与原生预检

在仓库根目录执行：

```bash
node harmony_app/scripts/verify_contract_logic.mjs
node harmony_app/scripts/verify_design_tokens.mjs
python3 harmony_app/scripts/verify_project_layout.py
python3 shared_contracts/scripts/verify_contracts.py
```

以上均通过。原生预检（需先在本机安装 hvigor clt 5.0.11 与 OpenHarmony 5.0.3 公共 SDK）：

```bash
cd harmony_app
PATH=/opt/nodejs/22/bin:$PATH DEVECO_NODE_HOME=/opt/nodejs/22 \
DEVECO_SDK_HOME=/home/user/harmony_tools/sdk OHOS_BASE_SDK_HOME=/home/user/harmony_tools/sdk \
HVIGORW=/home/user/harmony_tools/clt-5.0.11/bin/hvigorw \
./scripts/run_openharmony_preflight.sh
```

脚本只在临时副本中把 `runtimeOS` 改为 `OpenHarmony`、SDK 降为 API 15、`deviceTypes` 改为 `default/tablet`，仓库配置保持不变；输出 `build/harmony-preview/entry-default-unsigned.hap` 与 `preflight.txt`（`signed=false`、`deviceRun=not-run`、`officialHarmonyOSAcceptance=false`）。

独立 CI 工作流模板 `tool/ci/data-contract-workflow.yml` 含 `contracts` 与手动 `harmony-openharmony-preflight` job；因当前 GitHub 推送凭据缺少 `workflow` scope，尚未激活到 `.github/workflows/`，该模板 job 未在 Actions 实跑。

## 在官方工具链与真机上验收（待执行）

1. 在具备官方 HarmonyOS Command Line Tools / DevEco Studio 与签名证书的环境，用仓库原配置（API 12 / `runtimeOS=HarmonyOS` / `phone,tablet,2in1`）执行 `ohpm install` + `hvigorw assembleHap`；若官方 SDK 报 ArkTS/Kit 签名差异，以实际报错修正并记录。
2. 配置签名生成签名 HAP，用 `hdc install` 安装到 HarmonyOS 真机或模拟器并启动。
3. 按 `docs/FEASIBILITY.md` 的验证清单逐项记录：启动、字体/触控/输入法、JSON 与 `.cdbak` 双向互操作、音频、提醒、三折叠/双屏/半折叠与软键盘避免。不得把 OpenHarmony 编译预检写成官方 SDK 编译或真机验收通过。