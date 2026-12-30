# Countdown Days 1k/10k/50k Memory Curve

| Events | RSS before | First half avg | Second half avg | Sustained delta | Linear slope/cycle | Search P95 | Sort P95 | Filter P95 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1000 | 85.578 MB | 85.956 MB | 87.949 MB | 1.994 MB | 0.249 MB | 0.942 ms | 0.018 ms | 3.024 ms |
| 10000 | 92.793 MB | 99.089 MB | 102.811 MB | 3.721 MB | 0.541 MB | 2.308 ms | 0.178 ms | 9.627 ms |
| 50000 | 120.309 MB | 123.908 MB | 125.942 MB | 2.034 MB | 0.236 MB | 6.837 ms | 0.654 ms | 29.204 ms |

执行方式：每个规模独立 `flutter test` 进程，避免 RSS 交叉污染。
数据来源为 Linux 主机 `ProcessInfo.currentRss`，不是 Android/iOS 真机 PSS。
`sustainedDelta` 为后半段平均值减前半段平均值；`linearSlope` 为全周期线性回归斜率。
事件生命周期统计见每行 JSON 的 `eventLifecycle` / `controllerLifecycle` 字段。
