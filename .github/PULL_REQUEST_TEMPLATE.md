## 改动说明

<!-- 这个 PR 解决什么问题？实现思路是什么？ -->

## 用户可见变化

<!-- 界面、交互、数据格式或行为有什么变化？没有可填“无”。 -->

## 验证

- [ ] `dart format --output=none --set-exit-if-changed lib test tool` 通过（或已说明未格式化文件）
- [ ] `flutter analyze --no-pub --fatal-infos --fatal-warnings` 通过
- [ ] `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info` 通过，且覆盖率门槛 `tool/coverage_report.dart --enforce` 达标（或已说明未覆盖部分）
- [ ] 已注明真实设备/模拟器运行验证的平台：<!-- Windows / Android / Linux / macOS / iOS；没有请写“未做真机验证” -->
- [ ] 界面改动已附截图或录屏（真实运行截图，非 AI 生成界面）

## 数据与兼容性

- [ ] 不涉及持久化格式变化
- [ ] 已提升 `schemaVersion` 并保留旧版本读取/迁移测试
- [ ] 已验证无需覆盖或破坏用户已有备份

## 其他说明

<!-- 未验证的平台、已知限制、后续计划、关联 Issue 等。 -->