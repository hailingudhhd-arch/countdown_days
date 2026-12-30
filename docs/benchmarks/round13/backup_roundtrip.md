# Countdown Days 1k/10k/25k/50k 完整备份导出/导入基线

| Events | Archive | Export | Import | Restored | RSS after import |
| ---: | ---: | ---: | ---: | ---: | ---: |
| 1000 | 0.0 MB | 72.9 ms | 364.9 ms | 1000 | 109.3 MB |
| 10000 | 0.2 MB | 355.2 ms | 2687.9 ms | 10000 | 151.8 MB |
| 25000 | 0.4 MB | 801.5 ms | 6046.6 ms | 25000 | 230.2 MB |
| 50000 | 0.8 MB | 1593.7 ms | 12112.1 ms | 50000 | 377.7 MB |

每个规模独立 `flutter test` 进程；仅事件 JSON 与 manifest/ZIP 事务，不含封面/音频资源。
数据来自 Linux 主机，不能替代 Android/iOS 真机存储与低内存设备基线。
