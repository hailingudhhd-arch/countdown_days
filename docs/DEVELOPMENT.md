# 二次开发指南

本文件面向准备阅读源码、修复问题或扩展功能的开发者。项目使用 Flutter 单代码库，目标平台为 Windows、Linux、macOS、Android、iOS。

## 环境与工具链

- Flutter `3.47.1` / Dart `3.13.1`，版本固定记录在 `.fvmrc`。
- 依赖安装：

```powershell
flutter pub get
```

- 常用检查：

```powershell
dart format --output=none --set-exit-if-changed lib test
flutter analyze --no-pub
flutter test --no-pub
```

也可使用仓库脚本：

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

- 构建 Windows Release：

```powershell
flutter build windows --release
```

安装脚本位于 `installer/`，Windows 构建与 Inno Setup 的细节见该目录说明。不要在未确认的情况下覆盖用户真实数据目录。

## 目录结构

```text
lib/
  main.dart                  应用入口
  app/                       主题、液态玻璃、背景、交互动效、玻璃设置
  features/
    countdowns/
      domain/                事件模型、重复规则、日期状态计算
      application/           控制器：加载、增删改、持久化协调
      data/                  JSON 仓库、封面/音频文件存储、存储目录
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
docs/                        调研、开发与许可证说明
```

## 核心数据流

1. `CountdownEvent` 是不可变领域模型，负责状态计算、重复事件展开与 JSON 编解码。
2. `JsonFileCountdownRepository` 只负责文件读写、备份、恢复与完整性校验，不包含界面逻辑。
3. `CountdownController` 串行化用户操作，保存失败时回滚内存状态并清理新导入的媒体文件。
4. 界面通过控制器读取事件并发出新增/编辑/删除/置顶等意图。

修改业务规则时优先改 `domain` 并补测试，再改控制器与界面。不要在 Widget 内复制日期计算逻辑。

## 存储格式与恢复机制

当前写入 `countdowns.v1.json`（文件名保持历史兼容）：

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
- 读取 `schemaVersion: 1` 的旧文件时不要求校验字段；下一次成功保存会原子升级为 v2，旧主文件轮转为 `.bak`。
- 写入流程：写入 `.tmp` → 校验可用后把当前主文件轮转为 `.bak` → 将 `.tmp` 重命名为正式主文件。
- 启动加载顺序：若存在完整 `.tmp` 则提升；否则读取主文件；主文件损坏或校验失败时回退 `.bak`。若主文件不可信，下一次保存会先保留备份再修复主文件。
- 写入队列按调用顺序串行执行。不要绕过仓库直接写事件文件。
- 测试与开发调试请使用临时目录或 `MemoryCountdownRepository`，不要读写 `%LOCALAPPDATA%\countdown_days\countdowns.v1.json`。

新增字段时保持向后兼容：`fromJson` 对缺失字段提供默认值，`toJson` 仅追加可选字段；破坏性结构变更必须提升 `schemaVersion` 并提供旧版本迁移测试。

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
- 音频放进 `assets/audio/library/`，文件名与目录登记保持一致。

### 新增交互动效

- 通用效果放在 `lib/app/interaction_effects.dart`，使用现有 `ValueNotifier`/`CustomPainter` 思路，避免高频 `setState`。
- 必须响应系统“减少动画”和设置中的动态交互开关。
- 为可交互控件保留语义标签与键盘操作路径。

## 测试约定

- 每个缺陷修复至少补一项回归测试；日期相关改动补闰年、月末、跨年、跨午夜或 UTC 边界用例。
- 仓库测试使用 `Directory.systemTemp.createTemp` 并在 `tearDown` 删除目录。
- 组件测试优先使用内存仓库和确定性时间，不依赖真实时钟与网络。
- 测试数量与结果以实际运行为准，不把 CI 构建通过写成真机验证通过。

## 发布检查清单

1. 全仓格式、静态分析和测试通过。
2. 更新 `CHANGELOG.md` 与 `pubspec.yaml` 版本号。
3. 核对 `ROADMAP.md` 状态与已发布内容一致。
4. Windows 至少完成一次本地 release 构建与安装包冒烟；其他平台注明是否完成实机验证。
5. 检查第三方许可证与素材来源无遗漏。