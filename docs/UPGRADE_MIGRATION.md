# 升级与数据迁移说明

> 适用版本：当前 `0.1.2+3`（仓库 Round16，用户提出的“第十二轮”产品成熟度收尾轮）。  
> 目标：说明从旧版本升级时哪些数据会被保留、schemaVersion 如何迁移、升级前如何备份、升级后如何核验，以及哪些回退边界不可承诺。

## 1. 升级兼容范围

| 数据 | 旧格式 | 当前处理 | 自动化证据 |
|---|---|---|---|
| 倒数日事件 | `schemaVersion: 1` | 启动读取后可用；下一次成功保存原子升级为 `schemaVersion: 2`（写入规范 JSON 的 SHA-256 完整性摘要），旧文件保留为 `.bak` | `test/migration/legacy_upgrade_compatibility_test.dart`、`test/features/countdowns/data/data_compatibility_matrix_test.dart` |
| 倒数日事件 | `schemaVersion: 2` | 直接读取；主文件损坏/摘要不一致时回退有效 `.bak`/`.tmp` 或保护性停止，不空覆盖 | `countdown_repository_test.dart`、`data_compatibility_matrix_test.dart` |
| JSON 导入导出 | 旧 v1 JSON | 可导入并提示无摘要；跨设备仅事件 JSON 不包含封面/音频文件 | `countdown_data_transfer_test.dart`、`countdown_exchange_test.dart` |
| 完整备份 | `.cdbak` formatVersion 1 | 可检查/合并或替换导入事件及事件引用资源；再次导出升级为 v2 | `full_backup_test.dart`、`data_compatibility_matrix_test.dart` |
| 完整备份 | `.cdbak` formatVersion 2 | 覆盖事件、宠物、Liquid Glass/设置、背景、封面、音频与独立音频；校验 Manifest/引用/SHA-256/CRC/解压上限；失败回滚或启动恢复 | `full_backup_test.dart`、`data_health_*`、`test/migration/legacy_upgrade_compatibility_test.dart` |
| 液态玻璃设置 | `glass-settings.v1.json` 旧 schemaVersion 1 | 读取并保留已有字段；下一次保存写入 `schemaVersion: 2`；主文件损坏回退 `.bak`，损坏主文件归档 `.corrupt` | `glass_settings_test.dart`、`test/migration/legacy_upgrade_compatibility_test.dart` |
| 背景 | `custom-background.<ext>`（含 `.bak`/`.tmp` 恢复文件） | 主文件缺失或为空时从有效 `.bak` 恢复；恢复失败不覆盖有效主文件；失效偏好清理 | `app_background_store_test.dart`、`legacy_upgrade_compatibility_test.dart` |
| 宠物存档 | `pet-companion.v1.json` | 旧存档读取并可升级保存；损坏回退 `.bak`；奖励与事件保存解耦 | `pet_controller_test.dart`、`pet_repository_test.dart`、`cross_module_reward_consistency_test.dart` |
| 封面/音频 | 私有受管目录旧文件 | 受管路径与扩展名校验；升级不移动或清空旧资源；`.cdbak` 引用资源逐一校验后恢复 | `cover_image_store_test.dart`、`audio_file_store_test.dart`、`audio_resource_lifecycle_test.dart` |
| 首次启动引导状态 | 旧版本无该字段 | 旧设置文件缺少 `onboardingCompleted` 时按“未完成”展示一次引导；完成后写入设置文件，不阻断启动 | `first_run_onboarding_test.dart`、`glass_settings_test.dart` |

## 2. 升级前建议

1. **先备份**：在「液态玻璃设置 → 数据迁移与备份」导出完整备份 `.cdbak`（v2 同时覆盖事件、宠物、设置、背景、封面和音频），并保存到应用私有目录之外可访问的位置；桌面端使用系统保存对话框，Android/iOS 使用系统文件选择器。
2. **记录版本**：保留当前安装包版本与平台信息；Windows 安装升级前可保留旧安装目录或安装包，便于问题定位。
3. **确认存储位置**：事件保存在系统标准应用数据目录的 `countdown_days/` 下；不要手工移动或改名 `countdowns.v1.json`、`glass-settings.v1.json`、`covers/`、`sounds/`、`backups/` 等受管文件。
4. **关闭应用后替换安装包**：桌面端避免两个窗口同时写入；Windows 安装程序升级会保留应用数据目录。

## 3. 升级步骤

1. 运行新版本安装包/构建（Windows、Android、iOS、macOS、Linux 使用各平台既有构建流程）。
2. 首次启动若出现三页引导，可阅读后点击「开始使用」或「跳过」；引导只记录本地偏好，不会上传数据。Android 通知权限在引导完成后才会请求。
3. 打开首页确认事件列表、置顶、重复、备注、里程碑、封面与音频可读取；首次启动会自动执行只读数据健康检查。
4. 进入「液态玻璃设置」确认主题、透明度、背景图库与声音设置；如果旧设置文件损坏，应用会从 `.bak` 回退或保持默认外观，不阻塞首页。
5. 如需验证完整迁移：升级后导出一份新的 `.cdbak`（会自动写 v2 格式），在干净测试环境（或测试账号/临时目录）导入并核对事件数量、媒体数量与摘要。

## 4. 升级后核验

| 检查 | 期望 |
|---|---|
| 事件数量与字段 | 标题、目标时间、全天、重复规则、Emoji/颜色、置顶、备注、起始日期、里程碑与旧版一致 |
| 媒体 | 事件引用封面和音频可显示/播放；缺失或损坏时健康检查报告，不自动删除有效数据 |
| 设置 | 透明度、主题、卡片色调/密度、按钮回弹、背景、性能选项保留；旧字段缺省时使用默认值 |
| 备份 | 旧 `.cdbak` 可检查并导入；新导出为 v2，Manifest 含事件/宠物/设置/背景/封面/音频记录 |
| 数据健康 | 首页首帧后的只读检查无错误；发现异常时按报告处理，先备份再修复 |

## 5. 回退与不承诺边界

- **不支持旧版本客户端写入读取过的 v2 新数据**：升级后的 `schemaVersion: 2` 事件文件与 `.cdbak` v2 包含旧版本不认识的字段/摘要。若必须回退到旧版本，应先从升级前备份恢复，或由新版本导出旧格式 JSON；不要直接用旧版本覆盖写入当前数据。
- **完整备份不是数字签名**：`.cdbak` 的 SHA-256 用于发现损坏和不一致，不防有意篡改；请只从可信位置导入。
- **应用退出/中断中的恢复**：完整备份导入中断依赖 `backups/full-import-journal.json` 在下次启动回滚；不要手工删除该日志或 `staging` 目录。
- **真机验收边界**：移动端系统保存面板、五平台真实安装启动、Wear OS 与官方 HarmonyOS 的真机迁移仍待对应设备验收；本说明的自动化证据只代表 Linux 主机测试与 CI 构建，不代表真机签收。

## 6. 可复现验证命令

```bash
export PATH=/home/user/sdk/flutter/bin:$PATH
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub --fatal-infos --fatal-warnings
flutter test --no-pub test/migration/legacy_upgrade_compatibility_test.dart
flutter test --no-pub test/features/countdowns/data/data_compatibility_matrix_test.dart
flutter test --no-pub test/features/countdowns/data/full_backup_test.dart
```

相关文档：`docs/DATA_LIFECYCLE_MATRIX.md`、`docs/ARCHITECTURE.md`、`docs/DEVELOPMENT.md`、`docs/PRODUCT_MATURITY_AUDIT.md`。
