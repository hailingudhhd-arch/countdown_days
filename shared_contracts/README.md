# 跨平台数据契约（shared_contracts）

本目录是 Flutter 五端工程与独立 HarmonyOS 原生工程共同遵守的数据协议，不是某一个客户端的私有实现。当前版本 `contractVersion = 1`，对应事件存储 `schemaVersion = 2`（兼容旧版 `schemaVersion = 1`）与完整备份 `.cdbak` `formatVersion = 2`（兼容 `formatVersion = 1`）。

## 目录

| 路径 | 作用 |
|---|---|
| `contracts/platform-contract.json` | 跨平台协议常量：事件字段、重复规则、时间语义、完整性摘要、备份格式与上限、折叠姿态枚举 |
| `contracts/design-tokens.json` | 第九轮新增：35 个数值设计 Token（圆角/间距/排版/断点/动效）、4 套主题色值与 stops、品牌高光；与 Flutter 和 ArkTS 数值对拍 |
| `schemas/countdown-event.schema.json` | 单条事件 JSON Schema（Draft 2020-12） |
| `schemas/countdown-store.schema.json` | `countdowns.json` 存储包络 v1/v2 JSON Schema |
| `schemas/full-backup-manifest.schema.json` | `.cdbak` 的 `manifest.json` JSON Schema |
| `fixtures/valid/` | 5 个合法参考向量：v2 存储、v1 存储、带偏移事件、全天 UTC 事件、v2 备份 Manifest |
| `fixtures/invalid/` | 4 个必须被拒绝的样例：摘要不匹配、v1 携带 integrity、非法 repeatRule、v2 备份缺少 dataFiles |
| `scripts/verify_contracts.py` | Schema 校验、常量对齐、合法/非法参考向量与摘要验算 |

## 协议要点

- **完整性**：v2 的 `integrity.digest` 是 `events` 数组的规范 JSON（递归按键排序、紧凑分隔符、UTF-8）的 SHA-256 小写十六进制。`integrity` 只用于发现意外损坏，不是防篡改签名；v1 数据禁止包含 `integrity` 字段。
- **时间**：带 `Z` 或数字偏移的定时事件导入时换算为设备本地时刻；全天事件保留写入方的日历日期与时间，不受时区偏移改变。周一为一周起点，月/年重复按目标月份真实月末钳制。
- **去重**：`title.trim().toLowerCase()|targetAt.microsecondsSinceEpoch|allDay|repeatRule`。合并导入遇到相同 `id` 或相同签名时跳过传入项；替换模式先校验全部传入项再整体替换。
- **备份**：`format = countdown-days-full-backup`、`.cdbak`，必需文件为 `manifest.json`、`countdowns.json`、`pet-companion.v1.json`、`glass-settings.v1.json`；上限为归档 256 MB、解压总计 512 MB、条目 5000、单个 JSON 20 MB、封面 10 MB、音频 50 MB、背景 10 MB；导出快照最多重试 5 次。
- **折叠设备**：姿态枚举 `flat / halfOpened / folded / tent / unknown`，形态 `single / dualScreen / triFold / multiPanel`；必须由 `DisplayFeature`/窗口几何推导面板，不得写死设备型号或分辨率；不支持的原生平台退化为常规响应式布局。

## 验证

```bash
python3 -m pip install jsonschema   # 或使用已有含 jsonschema 的 Python 环境
python3 shared_contracts/scripts/verify_contracts.py
```

本机结果：`PASS shared contracts: schemas aligned, 5 valid fixtures and 4 invalid fixtures checked`。设计 Token 对拍：`node harmony_app/scripts/verify_design_tokens.mjs` 输出 `PASS design token parity: 35 numeric tokens, 4 themes`。Flutter 侧由 `test/contracts/shared_data_contract_test.dart` 读取相同常量与 fixture 做实现对照，`test/contracts/design_tokens_contract_test.dart` 对拍设计 Token；HarmonyOS 侧由 `harmony_app/scripts/verify_contract_logic.mjs`、`verify_design_tokens.mjs` 与 `verify_project_layout.py` 做离线对照；独立 CI 工作流模板为 `tool/ci/data-contract-workflow.yml`；当前 GitHub 推送凭据缺少 `workflow` scope，尚未激活到 `.github/workflows/data-contract.yml`。

## 兼容边界

- `shared_contracts/` 只是协议与参考向量，不存放用户数据，也不依赖 Flutter、Dart 或 HarmonyOS SDK。
- 现有 Flutter 五端（Android、iOS、Windows、Linux、macOS）的存储文件名、摘要算法与 `.cdbak` 语义保持不变；本轮只把既有实现固化为可跨端验证的契约，不修改事件 `schemaVersion=2`、宠物字段或用户数据。
- HarmonyOS 原生工程对该契约的实现已通过离线参考向量、静态检查与 OpenHarmony 5.0.3 公共 SDK 的 ArkTS 编译预检（未签名 HAP，非官方 HarmonyOS SDK），`.cdbak` v2 与折叠窗口代码已实现但尚未在设备运行或与 Flutter 真机双向导入验证；详见 `harmony_app/docs/FEASIBILITY.md`。
