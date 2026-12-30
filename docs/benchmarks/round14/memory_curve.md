# Countdown Days 1k/10k/25k/50k Memory Curve

| Events | RSS before | First half avg | Second half avg | Sustained delta | Linear slope/cycle | Search P95 | Sort P95 | Filter P95 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1000 | 133.539 MB | 134.231 MB | 134.381 MB | 0.149 MB | 0.017 MB | 1.35 ms | 0.069 ms | 7.439 ms |
| 10000 | 140.98 MB | 143.638 MB | 150.625 MB | 6.987 MB | 1.58 MB | 6.325 ms | 0.449 ms | 12.708 ms |
| 25000 | 157.152 MB | 158.599 MB | 158.074 MB | -0.524 MB | -0.173 MB | 20.509 ms | 0.926 ms | 50.511 ms |
| 50000 | 168.063 MB | 170.868 MB | 172.313 MB | 1.444 MB | 0.326 MB | 29.276 ms | 1.312 ms | 62.656 ms |

执行方式：每个规模独立 `flutter test` 进程，避免 RSS 交叉污染。
数据来源为 Linux 主机 `ProcessInfo.currentRss`，不是 Android/iOS 真机 PSS。
`sustainedDelta` 为后半段平均值减前半段平均值；`linearSlope` 为全周期线性回归斜率。
事件生命周期统计见每行 JSON 的 `eventLifecycle` / `controllerLifecycle` 字段。
