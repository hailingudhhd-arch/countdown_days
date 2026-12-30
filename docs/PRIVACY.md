# 隐私政策

**生效日期：2026-12-27**  
**适用版本：倒数日（Countdown Days）`0.1.2+3` 及本仓库当前 `main` 分支实现**  
**维护者：倒数日开源项目维护者（GitHub：[@hailingudhhd-arch](https://github.com/hailingudhhd-arch)）**

本政策依据仓库当前实际代码与权限配置编写。倒数日是一款本地优先的倒数日与电子宠物应用：**不要求注册账号，不包含统计/广告/崩溃上报 SDK，不向任何服务器上传用户数据，也没有云同步功能**。

## 1. 我们处理哪些数据

所有数据均由用户在本机输入或选择，并保存在设备本地应用私有目录中：

| 数据类型 | 具体内容 | 保存位置 | 触发方式 |
|---|---|---|---|
| 倒数事件 | 标题、emoji、目标时间、全天标记、重复规则、备注、开始时间、里程碑、置顶状态、颜色、创建时间；封面/声音的本地路径与显示名 | `countdown_days/countdowns.v1.json`、`.bak`、临时 `.tmp` | 用户创建/编辑事件 |
| 导入前备份 | 与主事件文件结构相同的快照（`schemaVersion: 2` + SHA-256）；完整备份导入另写一份同结构快照 | `countdown_days/backups/pre-import-*.json`、`countdown_days/backups/pre-full-import-*.json`（按原因各保留最新 10 份） | 用户确认导入时自动创建 |
| 完整备份导入事务数据 | 事务日志（导入前事件快照、暂存目录与计划资源路径）与暂存资源副本；导入成功或回滚后清理 | `countdown_days/backups/full-import-journal.json`、`countdown_days/staging/` | 用户确认导入 `.cdbak` 期间临时生成；应用中途退出时下次启动用于自动恢复 |
| 自定义封面 | 用户选择的 JPG/JPEG/PNG 副本（≤ 10 MB） | `countdown_days/covers/` | 用户在编辑页选择封面 |
| 自定义声音 | 用户导入的 MP3/WAV/M4A/AAC/OGG 副本（≤ 50 MB） | `countdown_days/sounds/` | 用户导入本地声音 |
| 全局背景 | 用户选择的 JPG/JPEG/PNG 副本 | `countdown_days/backgrounds/custom-background.*` | 用户设置自定义背景 |
| 界面与交互设置 | 玻璃透明度/透镜强度、主题、卡片色调/密度、按钮回弹、动态交互、背景图库选择、音乐律动条、重型 GPU 开关等 | `countdown_days/glass-settings.v1.json` | 用户调整设置 |
| 电子宠物状态 | 名字、等级、经验、积分、心情、精力、签到/邀请/任务奖励与互动时间 | `countdown_days/pet-companion.v1.json` | 与团子互动或应用自动保存 |
| 导出文件 | 用户主动导出的 JSON（全部或筛选事件，含 SHA-256）；完整备份 `.cdbak`（事件 JSON、封面与音频副本及各自 SHA-256 清单） | 桌面端由用户通过系统保存对话框选择；Android/iOS 写入 `countdown_days/exports/` | 用户点击导出 JSON 或完整备份 |
| Android 到期闹钟注册表 | 事件 ID、标题、emoji、目标时间、全天/重复规则、声音路径与名称、通知 ID、下次触发时间等紧凑字段 | Android 私有 `SharedPreferences`：`countdown_alarm_registry_v1` | 事件变化后同步 Android 闹钟 |
| 临时音频预览 | 预览用临时音频文件 | 系统临时目录 `countdown_days/preview/preview_*` | 试听声音时生成，下次启动清理 |
| 剪贴板文本 | 用户主动点击分享/邀请时复制的摘要或邀请文案 | 系统剪贴板 | 用户明确触发；应用不读取剪贴板 |

以下数据**不会**被应用收集：通讯录、精确位置、相机、麦克风、设备标识符、广告 ID、IP/网络日志、崩溃统计、使用行为分析、账号 credentials。

## 2. 权限与系统能力

### Android

清单仅声明以下与本地提醒/媒体相关的权限：

- `POST_NOTIFICATIONS`：Android 13+ 显示到期通知（首次启动请求，拒绝后可在系统设置开启）。
- `SCHEDULE_EXACT_ALARM`：Android 12+ 准点触发到期闹钟（缺失时应用提示并打开系统设置）。
- `RECEIVE_BOOT_COMPLETED`：设备重启后重建已保存的提醒。
- `WAKE_LOCK`、`FOREGROUND_SERVICE`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`：到期时播放用户选择的声音并显示可停止的通知。

应用**没有声明 `INTERNET` 权限**，因此 Android 端无法直接访问网络。通知在锁屏上使用 `VISIBILITY_PUBLIC`，**通知标题会显示事件 emoji 与标题、声音名称**；如果事件内容敏感，请在系统通知设置中调整锁屏通知显示方式。

### iOS / macOS

- 文件选择通过 `file_selector` 的系统文档选择器完成；封面/背景/声音/JSON 导入只读取用户明确选择的文件，不扫描整个磁盘，不访问相册/麦克风/相机。
- macOS 启用 App Sandbox：`Debug/Profile` 含用户所选文件读写权限 `com.apple.security.files.user-selected.read-write`、JIT 与 Flutter 调试所需 `network.server`；`Release` 只包含 `app-sandbox` 与 `com.apple.security.files.user-selected.read-write`。应用代码本身不发起网络请求。
- iOS/macOS 当前未接入系统通知或后台音频能力。

### Windows / Linux

- 应用读取当前用户环境变量解析数据目录；Windows 提供“开机自启动”开关（默认关闭），只有用户主动开启时 `launch_at_startup` 插件才为当前 Windows 用户写入启动项，关闭时移除，无需管理员权限。
- Windows 单实例互斥量用于防止多个实例互相覆盖数据，不包含个人信息。

## 3. 数据如何使用与共享

- 所有事件、媒体与设置只用于在本机展示倒数、计算日期、播放本地音频、运行液态玻璃与电子宠物等应用内功能。
- **不向维护者、广告商、分析服务或任何第三方出售、出租或共享数据**。
- 应用没有服务端接口、遥测、崩溃上报或自动更新检查。若用户通过系统浏览器打开 GitHub 等外部链接，将离开本应用并受对应网站隐私政策约束；本应用不会自动打开外部链接或后台上传任何信息。
- 第三方开源库（Flutter、`liquid_glass_widgets`、`media_kit`、`file_selector`、`launch_at_startup`、`crypto` 等）在本地运行，不附带追踪 SDK；清单与许可证见 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md) 及 `assets/licenses/`。
- 应用默认内置自著 CC0 示例提示音 `sample_chime.wav`；可选曲目《暮春.ogg》不随 Git 仓库分发，缺失时不会显示或加载。用户自行导入的音频只保存在本机，应用不会从网络下载或上传歌曲。

## 4. 数据存储、完整性与保留期限

- 本地事件使用 `schemaVersion: 2` JSON，SHA-256 摘要只覆盖 `events` 规范 JSON（用于完整性检查，不防有意篡改）；主文件轮转 `.bak`，异常退出可通过 `.tmp` 恢复，导入前写快照并支持失败回滚。完整机制见 [ARCHITECTURE.md](ARCHITECTURE.md)。
- 数据保留期限由用户控制：事件、封面、音频、设置与宠物状态持续保存在本机，直到用户在应用内删除、清除应用数据或卸载应用。
- “扫描无用资源”仅在本机读取 `covers/` 与 `sounds/` 的文件名、大小与修改时间，并与当前事件引用比较；不会上传任何文件信息。只有用户在清理预览中明确点击确认后，应用才会删除没有事件引用的受管封面/音频，取消不会改动文件；临时文件、备份文件、未知扩展名和子目录不会被该功能删除。
- 卸载应用/清除应用数据会删除应用私有目录中的文件（包括 `backups/` 与旧壳回退使用的 `exports/`）。**用户通过桌面保存对话框或 Android/iOS 系统保存面板导出到其他位置的文件、以及 Windows 已开启的开机启动项，不会随卸载自动清除**，需用户自行删除或先在应用内关闭开机启动。
- 导出 JSON 与导入前备份包含事件元数据及媒体文件的本机路径字符串，**不包含封面/音频二进制内容**；请妥善保管导出的 JSON，因为其中可能包含个人日程、备注、里程碑等信息。
- **完整备份 `.cdbak` 会包含封面与自定义音频的完整副本**（以及事件元数据），文件本身未加密、未签名；接收或保管时应按与原始照片/音频同等的敏感级别处理。`.cdbak` 内的 SHA-256 清单用于发现损坏或普通改动，不防有意篡改；导入时也不会上传到任何服务器。

## 5. 本地安全说明

- 应用私有目录受操作系统账户/沙盒权限保护，但**事件 JSON 与媒体文件在本地不以应用级加密存储**。能够访问已解锁设备、同一系统账户或设备备份的人可能读取这些文件；如需更强保护，请依赖系统磁盘加密、账户锁屏与设备访问控制。
- JSON 的 SHA-256 仅覆盖事件数组，用于检测损坏或普通改动；它不是数字签名，不能阻止有意篡改（修改者可重新计算摘要），也不覆盖封面、音频或其他文件，不能替代设备安全。完整备份 `.cdbak` 虽然为事件 JSON、封面和音频分别记录 SHA-256，但同样不是数字签名，不能阻止有意篡改或伪造备份包。
- Android 通知在锁屏公开显示事件标题；Windows/macOS/Linux 导出的 ZIP/安装包为未签名产物（详见 [PLATFORM_COMPATIBILITY.md](PLATFORM_COMPATIBILITY.md)），请只从本仓库 Release 或可信来源获取。

## 6. 未成年人

应用不面向儿童定向收集个人信息，也不包含广告、社交或账号系统。由于不收集任何可识别个人身份的数据，应用不会主动收集未成年人信息；监护人仍应注意设备本地事件与导出文件的保管。

## 7. 用户权利与删除方式

由于数据完全在本地且维护者无法访问，用户可直接通过以下方式行使访问、更正、导出和删除权：

- 在应用内查看/编辑/删除事件、封面、声音，或导出全部/筛选事件 JSON 或完整备份 `.cdbak`，或通过“扫描无用资源”预览并确认删除不再被任何事件引用的受管封面/音频。
- 关闭 Windows 开机自启动开关。
- 卸载应用或清除应用数据以删除应用私有目录；手动删除已导出的 JSON 文件。
- 如对隐私实现有疑问，请通过 GitHub 仓库的 Issues 或 Security Advisories 联系维护者（不要在其中附带真实敏感数据）。

## 8. 政策变更

若未来版本新增云同步、系统通知（Android 以外平台）、统计或其他联网能力，本政策与相关文档必须在发布前更新，并在 `CHANGELOG.md` 中明确说明数据处理变化。本政策不构成对未实现功能的承诺。

## 9. 联系方式

- 项目仓库：<https://github.com/hailingudhhd-arch/countdown_days>
- 一般问题：仓库 Issues
- 安全/隐私漏洞：按 [SECURITY.md](../SECURITY.md) 的私下报告渠道提交，避免公开敏感细节。