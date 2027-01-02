# 外部交付物归档

本目录用于把此前通过聊天附件、飞书或临时直链交付过的独立产物统一收回 GitHub 仓库。

已存在于 `docs/`、`harmony_app/docs/`、`shared_contracts/` 的正式文档原本就已纳入版本控制，此处不重复复制；只归档此前只存在于仓库外部、未进入版本树的文件。

| 文件 | 原交付内容 | SHA-256 |
| --- | --- | --- |
| `countdown_days-main.zip` | 2026-12-27 导出的仓库源码压缩包（main @ 9f57f41 时期） | `44504af65bfd77bf5d2b2b4ffeb7022594d3bf3108ee650cd577f096e1816918` |
| `countdown_days_snapshot_22f0c93.zip` | 2027-01-01 导出的仓库快照压缩包（main @ 22f0c93） | `9ae5502e2fab0148484edfb9ab0952963c508536831c8c85acd02949c3122fca` |
| `countdown_days_handoff_22f0c93.md` | 2027-01-01 仓库交接文档（提交列表、文件清单、README、Round28–30 报告） | `e4ce9189dd0a0e059a0317a223b6a9f50f1f0fdf82ff03f5f39f2847c0550cc8` |
| `countdown_days_summary_for_chatgpt_22f0c93.md` | 2027-01-01 给外部评审端使用的项目摘要（main @ 22f0c93） | `778de50bfed1992f2dfb7d42fbce44b665123d395d5a10974f81a9fe1dbaad59` |
| `countdown_days-audit-remediation-batch1.patch` | 2026-12-28 导出的审计整改第一批 3 个提交补丁 | `35f5229aafe236a6a5c4ba9e53076db6231d731accd9ad2b6d1dd1e55bced21b` |
| `event_scale_benchmark_2026-12-28.md` | 2026-12-28 外部交付过一次的主机侧数据规模基准结果（原生成路径 `build/benchmarks/event_scale_benchmark.md`，`build/` 不纳入版本控制） | `acfb8bce3268a3fc5c137d8e3aac7185c069fbc0edaa852106531a2098349d15` |

说明：

- 这些文件是历史交付快照，只用于追溯当时发给外部评审端的内容，不代表当前 `main` 的测试数量或发布状态。
- 当前项目状态、测试基线与未关闭事项以 `docs/ENGINEERING_AUDIT_*`、`docs/TEST_REPORT.md` 与仓库最新提交为准。
- 后续报告与产物直接提交到本仓库，不再单独上传到聊天或飞书。
