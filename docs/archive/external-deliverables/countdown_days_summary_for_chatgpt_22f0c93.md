# Countdown Days 项目摘要（提交 22f0c93，2027-01-01）

仓库：https://github.com/hailingudhhd-arch/countdown_days
分支：main；本地与远端同步，工作区干净；版本：0.1.2+3
最新提交：`22f0c935b5e39cd1e1ef5394c738330f0b745327`（docs: record Round30 defect repair and CI verification）

## 当前基线
- 全量测试：666 项（665 通过 + 1 项 Windows-only 跳过），0 失败
- 覆盖率：核心 91.42%（1108/1212）、存储与文件读写 86.16%（3604/4183）、JSON 导入导出 86.76%（1723/1986）、全部 lib 86.95%（15246/17534）
- 格式/静态分析：187 个文件 0 改动；`flutter analyze --fatal-infos --fatal-warnings` 0 问题
- 共享契约：9 valid + 8 invalid 通过；Python 兼容向量 15 checks 通过
- 架构审计：75 文件、217 imports、0 违规、2 个既有白名单循环、0 新增循环
- 最新远端 CI：Cross-platform CI run 53073708063 success；Data Contract and HarmonyOS Native CI run 53073708056 success

## 最近完成轮次
- Round26 `da51b6d`：修复 Round25 唯一 P0-1 数据恢复问题——恢复前独立安全快照（备份目录 repair-snapshots，SHA-256/字节校验，写失败拒绝修复，保留 10 份轮转）、journal v2 提交点、启动自动回滚未提交事务/归档已提交事务、POSIX 原子 rename + Windows `.replace.bak` 回退。
- Round27 `1552db5`：存储一致性 P0-2——未知字段拒绝、未来 schema fail-closed、写入回读、备份恢复测试。
- Round28 `f5967ea`：10 项已确认缺陷清理——v2 恢复提交判定摘要、媒体/导出写入回读、定时事件跨午夜缓存、UTC 全天事件本地日历边界、Wear 读取错误不发布删除、共享契约字符串约束与空媒体字段归一化、背景图缓存清除、编辑器远日期选择器范围、首次启动引导语义阻断；新增 13 项测试。
- Round29 `7cc37ad`：D1 tick index 结清缓存绑定完成台账列表实例，避免等长替换漏发奖励；D2 v2 已提交恢复分支校验 plannedResources 存在性与摘要，不通过则保留日志与暂存且不回滚已提交数据；新增 2 项测试。复核 Round25 P0 专项 33 项通过。
- Round30 `e765086`：D1 数据健康检查/修复保护不受支持 schemaVersion 的主文件与 `.bak` 不被旧数据覆盖或归档；D2 完整备份导出/解析拒绝宠物非整数 schemaVersion；D3 备份快照损坏/超限诊断指向实际快照路径；新增 4 项测试。

## 未关闭事项与风险
1. Round28 O1（P3 观察）：v1 旧格式 journal 在无资源且事件 JSON 与恢复前完全相同的成功恢复残留日志时走回滚分支并返回 rolledBack=true；写入相同字节无数据损失，保留旧格式兼容未改。
2. Round25 P0-3 与其余 P1/P2 审计/测试缺口：媒体资源与数据关联系统性只读审计、Android 导出回写与系统分享、Android 闹钟/通知测试与真机、Kotlin/ArkTS 运行时对拍、Wear/HarmonyOS 原生编译运行、2k/真实墙钟 soak、生命周期直接 Widget 回归、修复历史 UI、ENOSPC 注入、发布文档债务等尚未完成。
3. 平台验收：五平台 L2 模拟器/桌面运行、L3 真机运行、L4 正式签名/公证均未验证；Wear OS 与官方 HarmonyOS SDK/真机未验证；现有 CI 仅属 L1 构建与 L0 主机测试，不能替代真机验收。Windows `.replace.bak`/文件锁/杀毒占用未在 Windows 真机验证。
4. 正式 RC：No-Go。

## 关键文档路径
- README.md
- docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md（最新报告）
- docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md
- docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md
- docs/ENGINEERING_AUDIT_2026-12-31_ROUND27.md
- docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md
- docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md
- docs/STORAGE_CONSISTENCY.md
- docs/TEST_REPORT.md
- docs/PLATFORM_ACCEPTANCE.md
