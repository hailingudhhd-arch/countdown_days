# Countdown Days 模块依赖审计（自动生成）

- 扫描 Dart 文件：75
- 内部 import：215
- 分层违规：0
- 文件级循环依赖：2（已知/白名单 2，新增 0）
- 布局决策入口：3 处
- 界面层平台分支：7 处（仅审计清单，不用于设备形态判断）

## 分层依赖

| 来源层 | 目标层 | import 数 |
| --- | --- | ---: |
| `app` | `app` | 50 |
| `app` | `features/application` | 2 |
| `app` | `features/data` | 10 |
| `app` | `features/presentation` | 3 |
| `app` | `platform` | 8 |
| `app` | `sync` | 1 |
| `features/application` | `app` | 1 |
| `features/application` | `features/data` | 6 |
| `features/application` | `features/domain` | 3 |
| `features/data` | `features/data` | 21 |
| `features/data` | `features/domain` | 8 |
| `features/data` | `platform` | 13 |
| `features/domain` | `features/domain` | 1 |
| `features/presentation` | `app` | 31 |
| `features/presentation` | `features/application` | 6 |
| `features/presentation` | `features/data` | 8 |
| `features/presentation` | `features/domain` | 10 |
| `features/presentation` | `features/presentation` | 18 |
| `features/presentation` | `platform` | 5 |
| `main` | `app` | 4 |
| `main` | `features/presentation` | 2 |
| `platform` | `features/domain` | 1 |
| `platform` | `platform` | 1 |
| `sync` | `features/application` | 1 |
| `sync` | `sync` | 1 |

## 分层规则

- `domain` 只能依赖同层文件，不依赖数据、应用、界面或平台代码。
- `data` 只能依赖数据层/领域层（含跨功能领域模型，供完整备份聚合使用）与 `platform` 文件适配。
- `application` 只能依赖领域、数据、同层与共享基础设施（`lib/app` 下的诊断/设置等），不得依赖界面。
- `presentation` 可依赖应用/数据/领域/共享基础设施，界面之间允许同层组合。
- `platform` 只依赖同层与领域模型，不依赖界面或应用。
- `sync` 只依赖同步协议与事件应用层。
- `app` 是应用壳/共享基础设施与装配根，可装配 features；features 不得反向依赖 `app.dart` 装配入口。

## 循环依赖

- `app/liquid_glass.dart ↔ app/liquid_glass_sampled.dart` — 已知（见治理文档）
- `features/countdowns/presentation/countdown_audio_backend_io.dart ↔ features/countdowns/presentation/countdown_audio_player.dart` — 已知（见治理文档）

## 设备形态/布局决策入口清单

- `features/countdowns/presentation/countdown_home_screen.dart:2322: final layout = AdaptiveDisplayEngine.resolve(`
- `features/countdowns/presentation/countdown_home_screen.dart:429: ? AdaptiveDisplayEngine.resolveFromSnapshot(capabilitySnapshot)`
- `features/countdowns/presentation/countdown_home_screen.dart:430: : AdaptiveDisplayEngine.resolve(`

## 界面层平台分支审计清单

- `features/countdowns/presentation/countdown_audio_backend_io.dart:34: if (Platform.isAndroid) {`
- `features/countdowns/presentation/countdown_data_transfer_dialogs.dart:153: if (Platform.isAndroid || Platform.isIOS) {`
- `features/countdowns/presentation/countdown_data_transfer_dialogs.dart:182: if (Platform.isAndroid || Platform.isIOS) {`
- `features/countdowns/presentation/countdown_home_screen.dart:1231: if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {`
- `features/countdowns/presentation/countdown_home_screen.dart:317: } else if (Platform.isAndroid &&`
- `features/countdowns/presentation/countdown_home_screen.dart:5952: Platform.isWindows &&`
- `features/countdowns/presentation/countdown_home_screen.dart:6223: if (Platform.isWindows) ...[`
