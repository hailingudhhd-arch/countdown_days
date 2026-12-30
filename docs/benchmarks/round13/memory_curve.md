# Countdown Days 1k/10k/25k/50k Memory Curve

| Events | RSS before | First half avg | Second half avg | Sustained delta | Linear slope/cycle | Search P95 | Sort P95 | Filter P95 |
| ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |
| 1000 | 85.91 MB | 86.068 MB | 86.714 MB | 0.646 MB | 0.144 MB | 0.97 ms | 0.043 ms | 5.118 ms |
| 10000 | 93.215 MB | 95.822 MB | 102.699 MB | 6.877 MB | 1.563 MB | 5.952 ms | 0.238 ms | 10.501 ms |
| 25000 | 108.48 MB | 110.366 MB | 109.891 MB | -0.476 MB | -0.156 MB | 16.162 ms | 0.87 ms | 32.33 ms |
| 50000 | 120.387 MB | 123.242 MB | 124.391 MB | 1.148 MB | 0.241 MB | 22.529 ms | 1.231 ms | 47.989 ms |

执行方式：每个规模独立 `flutter test` 进程，避免 RSS 交叉污染。
数据来源为 Linux 主机 `ProcessInfo.currentRss`，不是 Android/iOS 真机 PSS。
`sustainedDelta` 为后半段平均值减前半段平均值；`linearSlope` 为全周期线性回归斜率。
事件生命周期统计见每行 JSON 的 `eventLifecycle` / `controllerLifecycle` 字段。
