# Countdown Days 仓库快照（供 ChatGPT 查阅）

- 仓库：https://github.com/hailingudhhd-arch/countdown_days
- 分支/提交：`main` / `22f0c935b5e39cd1e1ef5394c738330f0b745327`
- 同步状态：本地 `main` = `origin/main`，工作区干净
- 版本：`0.1.2+3`
- 最新验证基线：666 项测试（665 通过 + 1 项 Windows-only 跳过），覆盖率核心 91.42% / 存储 86.16% / 导入导出 86.76% / 整体 86.95%
- 最新远端 CI：Cross-platform CI `53073708063` success；Data Contract and HarmonyOS Native CI `53073708056` success
- 当前状态：正式 RC 仍为 No-Go；O1（v1 journal 观察项）、Round25 P0-3 与其余 P1/P2 待办、五平台 L2/L3/L4 真机/模拟器及正式签名、Wear OS/官方 HarmonyOS 运行验收仍未完成

## 最近提交

```
22f0c93 docs: record Round30 defect repair and CI verification
e765086 fix: protect unsupported schema data and correct health diagnostics
0572138 docs: record Round29 stability debt cleanup report
7cc37ad fix: verify committed recovery resources and tick ledger cache identity
9d34eda docs: record Round28 full-project defect cleanup report
f5967ea fix: close defect cleanup gaps in recovery, dates, media and a11y
e639df3 docs: align release checklist and platform baselines with Round27
135de66 docs: record Round27 P0-2 remediation and CI results
1552db5 fix: enforce storage consistency and schema version safety
3fd916e docs: record Round26 P0-1 remediation and CI results
da51b6d fix: harden data repair with safety snapshots and atomic commit
160c3bf docs: record Round25 audit CI results
b55d464 docs: add Round25 48-item engineering audit and staged remediation plan
7fc74e1 docs: record Round24 audit CI results
8b83bd6 test: add Round24 P0 audit guards and docs
be7a804 docs: add README feature navigation map
c3af30e Record Round22 audio cleanup CI results
b6e7114 Remove legacy bundled audio library completely
2c2bedd docs: record Round21 CI verification results
4ed1889 test: add dense list and keyboard editor golden baselines (Round21)
b47e69f docs: record Round20 CI verification results
4fa264d feat: harden cdbak preflight, add recovery source picker and golden baselines (Round20)
2fb3d85 docs: restructure README product-first and archive history (Round19)
ce33ab4 docs: reconcile code, tests, docs and release status (Round18)
5eb602e docs: record PR 6 merge and green main CI
```

## 文件清单（tracked files）

```
.editorconfig
.fvmrc
.gitattributes
.github/ISSUE_TEMPLATE/bug_report.yml
.github/ISSUE_TEMPLATE/config.yml
.github/ISSUE_TEMPLATE/feature_request.yml
.github/PULL_REQUEST_TEMPLATE.md
.github/actions/dependency-audit/action.yml
.github/actions/setup-toolchain/action.yml
.github/dependabot.yml
.github/workflows/ci.yml
.github/workflows/data-contract.yml
.github/workflows/dependency-audit.yml
.github/workflows/release.yml
.gitignore
.metadata
CHANGELOG.md
CONTRIBUTING.md
LICENSE
README.md
ROADMAP.md
SECURITY.md
analysis_options.yaml
android/.gitignore
android/app/build.gradle.kts
android/app/src/debug/AndroidManifest.xml
android/app/src/main/AndroidManifest.xml
android/app/src/main/jniLibs/README.md
android/app/src/main/jniLibs/arm64-v8a/libmediakitandroidhelper.so
android/app/src/main/jniLibs/arm64-v8a/libmpv.so
android/app/src/main/jniLibs/armeabi-v7a/libmediakitandroidhelper.so
android/app/src/main/jniLibs/armeabi-v7a/libmpv.so
android/app/src/main/jniLibs/x86_64/libmediakitandroidhelper.so
android/app/src/main/jniLibs/x86_64/libmpv.so
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/AndroidPreviewAudioController.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/CountdownAlarmPayload.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/CountdownAlarmReceiver.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/CountdownAlarmScheduler.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/CountdownNotification.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/CountdownSoundService.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/MainActivity.kt
android/app/src/main/kotlin/io/github/hailingudhhd/countdown_days/WearPhoneSyncBridge.kt
android/app/src/main/res/drawable-v21/launch_background.xml
android/app/src/main/res/drawable/ic_launcher_foreground.xml
android/app/src/main/res/drawable/launch_background.xml
android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml
android/app/src/main/res/mipmap-anydpi-v26/ic_launcher_round.xml
android/app/src/main/res/mipmap-anydpi/ic_launcher_round.xml
android/app/src/main/res/mipmap-hdpi/ic_launcher.png
android/app/src/main/res/mipmap-mdpi/ic_launcher.png
android/app/src/main/res/mipmap-xhdpi/ic_launcher.png
android/app/src/main/res/mipmap-xxhdpi/ic_launcher.png
android/app/src/main/res/mipmap-xxxhdpi/ic_launcher.png
android/app/src/main/res/values-night/styles.xml
android/app/src/main/res/values/colors.xml
android/app/src/main/res/values/styles.xml
android/app/src/profile/AndroidManifest.xml
android/build.gradle.kts
android/gradle.properties
android/gradle/wrapper/gradle-wrapper.properties
android/key.properties.example
android/settings.gradle.kts
assets/audio/library/.gitkeep
assets/audio/library/sample_chime.wav
assets/images/backgrounds/aurora_waves.jpg
assets/images/backgrounds/cloud_tower.jpg
assets/images/backgrounds/confetti_geometry.jpg
assets/images/backgrounds/desert_glow.jpg
assets/images/backgrounds/forest_traveler.jpg
assets/images/backgrounds/glacier_lake.jpg
assets/images/backgrounds/minimal_dots.jpg
assets/images/backgrounds/mist_fluid.jpg
assets/images/backgrounds/moonlit_mountains.jpg
assets/images/backgrounds/painted_coast.jpg
assets/images/backgrounds/pink_fluid.jpg
assets/images/backgrounds/planet_rings.jpg
assets/images/backgrounds/sunset_lake.jpg
assets/images/backgrounds/violet_mountains.jpg
assets/images/default_background.png
assets/licenses/AESTHETIC-WALLPAPERS-MIT.txt
assets/licenses/ANUERO-MIT.txt
assets/licenses/AUDIO-NOTICES.md
assets/licenses/BACKGROUNDS-NOTICES.md
assets/licenses/DRACULA-WALLPAPER-MIT.txt
assets/licenses/HAZE-APACHE-2.0.txt
assets/licenses/LIQUID-GLASS-EASY-MIT.txt
assets/licenses/LIQUID-GLASS-WIDGETS-MIT.txt
assets/licenses/LIQUID-GLASS-WIDGETS-NOTICES.txt
assets/licenses/NORDIC-WALLPAPERS-MIT.txt
assets/licenses/ROSE-PINE-WALLPAPERS-CC0-1.0.txt
docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md
docs/ANDROID_RELEASE_SIGNING.md
docs/ARCHITECTURE.md
docs/ARCHITECTURE_DEPENDENCIES.md
docs/ARCHITECTURE_GOVERNANCE.md
docs/ARCHITECTURE_REVIEW.md
docs/CONSISTENCY_AUDIT_2026-12-31.md
docs/COUNTDOWN_DAYS_SHOWCASE.pdf
docs/CROSS_PLATFORM_REVIEW.md
docs/DATA_INTEGRITY_REVIEW.md
docs/DATA_LIFECYCLE_MATRIX.md
docs/DESIGN_TOKENS.md
docs/DEVELOPMENT.md
docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md
docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md
docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md
docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md
docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md
docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md
docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md
docs/IMPROVEMENT_ROADMAP.md
docs/MAINTENANCE_REPORT_2026-12-28.md
docs/MAINTENANCE_REPORT_2026-12-28_ROUND2.md
docs/MAINTENANCE_REPORT_2026-12-28_ROUND3.md
docs/MAINTENANCE_REPORT_2026-12-28_ROUND4.md
docs/MAINTENANCE_REPORT_2026-12-28_ROUND5.md
docs/MAINTENANCE_REPORT_2026-12-29_ROUND10.md
docs/MAINTENANCE_REPORT_2026-12-29_ROUND6.md
docs/MAINTENANCE_REPORT_2026-12-29_ROUND7.md
docs/MAINTENANCE_REPORT_2026-12-29_ROUND8.md
docs/MAINTENANCE_REPORT_2026-12-29_ROUND9.md
docs/MAINTENANCE_REPORT_2026-12-30_ROUND11.md
docs/MAINTENANCE_REPORT_2026-12-30_ROUND12.md
docs/MAINTENANCE_REPORT_2026-12-30_ROUND13.md
docs/MAINTENANCE_REPORT_2026-12-30_ROUND14.md
docs/MAINTENANCE_REPORT_2026-12-30_ROUND16.md
docs/PERFORMANCE_REVIEW.md
docs/PLATFORM_ACCEPTANCE.md
docs/PLATFORM_COMPATIBILITY.md
docs/PRIVACY.md
docs/PRODUCT_MATURITY_AUDIT.md
docs/PROJECT_AUDIT.md
docs/PROJECT_HISTORY.md
docs/RELEASE_CHECKLIST.md
docs/RELEASE_FREEZE_CHECKLIST.md
docs/RESPONSIVE_UI_ARCHITECTURE.md
docs/ROUND17_RELEASE_CLOSEOUT.md
docs/SECURITY_AND_DEPENDENCY_REVIEW.md
docs/STABILITY_BASELINE.md
docs/STORAGE_CONSISTENCY.md
docs/TEST_COVERAGE_REVIEW.md
docs/TEST_HISTORY.md
docs/TEST_REPORT.md
docs/THIRD_PARTY_NOTICES.md
docs/TROUBLESHOOTING.md
docs/UPGRADE_MIGRATION.md
docs/benchmarks/round11/compat_lab_report.json
docs/benchmarks/round11/memory_curve.json
docs/benchmarks/round11/memory_curve.md
docs/benchmarks/round13/backup_roundtrip.json
docs/benchmarks/round13/backup_roundtrip.md
docs/benchmarks/round13/event_stress_benchmark.json
docs/benchmarks/round13/event_stress_benchmark.md
docs/benchmarks/round13/memory_curve.json
docs/benchmarks/round13/memory_curve.md
docs/benchmarks/round13/regression_gate.md
docs/benchmarks/round13/widget_stress_benchmark.json
docs/benchmarks/round13/widget_stress_benchmark.md
docs/benchmarks/round14/backup_roundtrip.json
docs/benchmarks/round14/backup_roundtrip.md
docs/benchmarks/round14/event_stress_benchmark.json
docs/benchmarks/round14/event_stress_benchmark.md
docs/benchmarks/round14/memory_curve.json
docs/benchmarks/round14/memory_curve.md
docs/benchmarks/round14/regression_gate.md
docs/benchmarks/round14/widget_stress_benchmark.json
docs/benchmarks/round14/widget_stress_benchmark.md
docs/evidence/runtime/host-vm-2026-12-30/environment.txt
docs/evidence/runtime/host-vm-2026-12-30/flutter_doctor.txt
docs/evidence/runtime/host-vm-2026-12-30/linux_build_attempt.log
docs/evidence/runtime/host-vm-2026-12-30/manifest.json
docs/github-interaction-effects-audit.md
docs/liquid-glass-open-source-audit.md
harmony_app/AppScope/app.json5
harmony_app/AppScope/resources/base/element/string.json
harmony_app/AppScope/resources/base/media/app_icon.png
harmony_app/README.md
harmony_app/build-profile.json5
harmony_app/docs/FEASIBILITY.md
harmony_app/entry/build-profile.json5
harmony_app/entry/hvigorfile.ts
harmony_app/entry/obfuscation-rules.txt
harmony_app/entry/oh-package.json5
harmony_app/entry/src/main/ets/contract/CanonicalJson.ets
harmony_app/entry/src/main/ets/contract/ContractModels.ets
harmony_app/entry/src/main/ets/contract/CryptoUtil.ets
harmony_app/entry/src/main/ets/contract/ZipStoreCodec.ets
harmony_app/entry/src/main/ets/domain/CountdownCalculator.ets
harmony_app/entry/src/main/ets/domain/FoldableLayout.ets
harmony_app/entry/src/main/ets/entryability/EntryAbility.ets
harmony_app/entry/src/main/ets/pages/Index.ets
harmony_app/entry/src/main/ets/services/AudioService.ets
harmony_app/entry/src/main/ets/services/CdbackArchiveService.ets
harmony_app/entry/src/main/ets/services/DataExchangeService.ets
harmony_app/entry/src/main/ets/services/FoldableCapabilityService.ets
harmony_app/entry/src/main/ets/services/ReminderService.ets
harmony_app/entry/src/main/ets/services/StorageService.ets
harmony_app/entry/src/main/ets/theme/DesignTokens.ets
harmony_app/entry/src/main/module.json5
harmony_app/entry/src/main/resources/base/element/color.json
harmony_app/entry/src/main/resources/base/element/string.json
harmony_app/entry/src/main/resources/base/media/start_icon.png
harmony_app/entry/src/main/resources/base/profile/main_pages.json
harmony_app/hvigor/hvigor-config.json5
harmony_app/hvigorfile.ts
harmony_app/oh-package.json5
harmony_app/scripts/run_openharmony_preflight.sh
harmony_app/scripts/verify_compat_vectors.mjs
harmony_app/scripts/verify_contract_logic.mjs
harmony_app/scripts/verify_design_tokens.mjs
harmony_app/scripts/verify_project_layout.py
installer/ChineseSimplified.isl
installer/countdown_days.iss
ios/.gitignore
ios/Flutter/AppFrameworkInfo.plist
ios/Flutter/Debug.xcconfig
ios/Flutter/Release.xcconfig
ios/Runner.xcodeproj/project.pbxproj
ios/Runner.xcodeproj/project.xcworkspace/contents.xcworkspacedata
ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/IDEWorkspaceChecks.plist
ios/Runner.xcodeproj/project.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings
ios/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme
ios/Runner.xcworkspace/contents.xcworkspacedata
ios/Runner.xcworkspace/xcshareddata/IDEWorkspaceChecks.plist
ios/Runner.xcworkspace/xcshareddata/WorkspaceSettings.xcsettings
ios/Runner/AppDelegate.swift
ios/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-1024x1024@1x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@1x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@2x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-20x20@3x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@1x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@2x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-29x29@3x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@1x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@2x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-40x40@3x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@2x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-60x60@3x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@1x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-76x76@2x.png
ios/Runner/Assets.xcassets/AppIcon.appiconset/Icon-App-83.5x83.5@2x.png
ios/Runner/Assets.xcassets/LaunchImage.imageset/Contents.json
ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage.png
ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@2x.png
ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage@3x.png
ios/Runner/Assets.xcassets/LaunchImage.imageset/README.md
ios/Runner/Base.lproj/LaunchScreen.storyboard
ios/Runner/Base.lproj/Main.storyboard
ios/Runner/Info.plist
ios/Runner/Runner-Bridging-Header.h
ios/Runner/SceneDelegate.swift
ios/RunnerTests/RunnerTests.swift
lib/app/adaptive_display_engine.dart
lib/app/app.dart
lib/app/app_background_store.dart
lib/app/app_error_feedback.dart
lib/app/app_theme.dart
lib/app/background_catalog.dart
lib/app/device_capability.dart
lib/app/device_capability_snapshot.dart
lib/app/device_design_tokens.dart
lib/app/display_topology.dart
lib/app/first_run_onboarding.dart
lib/app/foldable_capability.dart
lib/app/glass_environment.dart
lib/app/glass_motion.dart
lib/app/glass_settings.dart
lib/app/hover_lens.dart
lib/app/interaction_effects.dart
lib/app/jelly_button.dart
lib/app/launch_at_startup_service.dart
lib/app/launch_at_startup_service_io.dart
lib/app/liquid_glass.dart
lib/app/liquid_glass_controls.dart
lib/app/liquid_glass_design.dart
lib/app/liquid_glass_material.dart
lib/app/liquid_glass_sampled.dart
lib/app/memory_safe_image.dart
lib/app/package_glass_style.dart
lib/app/performance_diagnostics.dart
lib/app/performance_diagnostics_page.dart
lib/app/platform_file_image.dart
lib/app/platform_file_image_io.dart
lib/app/responsive_layout.dart
lib/app/unified_design_tokens.dart
lib/app/wide_slab_layout.dart
lib/app/windows_background_bridge.dart
lib/features/countdowns/application/countdown_controller.dart
lib/features/countdowns/data/audio_file_store.dart
lib/features/countdowns/data/countdown_exchange.dart
lib/features/countdowns/data/countdown_repository.dart
lib/features/countdowns/data/countdown_store_codec.dart
lib/features/countdowns/data/cover_image_store.dart
lib/features/countdowns/data/data_health_check.dart
lib/features/countdowns/data/data_health_repair.dart
lib/features/countdowns/data/full_backup.dart
lib/features/countdowns/data/managed_blob_store.dart
lib/features/countdowns/data/storage_directory.dart
lib/features/countdowns/domain/countdown_event.dart
lib/features/countdowns/domain/countdown_tick_index.dart
lib/features/countdowns/domain/event_lifecycle_tracker.dart
lib/features/countdowns/domain/event_paging.dart
lib/features/countdowns/presentation/bundled_sound_catalog.dart
lib/features/countdowns/presentation/countdown_audio_backend_io.dart
lib/features/countdowns/presentation/countdown_audio_player.dart
lib/features/countdowns/presentation/countdown_calendar.dart
lib/features/countdowns/presentation/countdown_data_health_dialog.dart
lib/features/countdowns/presentation/countdown_data_transfer_dialogs.dart
lib/features/countdowns/presentation/countdown_editor_screen.dart
lib/features/countdowns/presentation/countdown_home_screen.dart
lib/features/countdowns/presentation/countdown_overview_sheet.dart
lib/features/countdowns/presentation/countdown_templates.dart
lib/features/countdowns/presentation/media_file_checks.dart
lib/features/countdowns/presentation/music_waveform.dart
lib/features/countdowns/presentation/startup_media_check.dart
lib/features/pet/application/pet_controller.dart
lib/features/pet/data/pet_repository.dart
lib/features/pet/domain/pet_companion.dart
lib/features/pet/presentation/pet_companion_sheet.dart
lib/features/pet/presentation/pet_desktop_overlay.dart
lib/main.dart
lib/platform/android_countdown_alarm_bridge.dart
lib/platform/atomic_file_cleanup.dart
lib/platform/mobile_file_export.dart
lib/platform/platform_io.dart
lib/sync/cross_device_sync.dart
lib/sync/wear_sync_binding.dart
linux/.gitignore
linux/CMakeLists.txt
linux/flutter/CMakeLists.txt
linux/flutter/generated_plugin_registrant.cc
linux/flutter/generated_plugin_registrant.h
linux/flutter/generated_plugins.cmake
linux/runner/CMakeLists.txt
linux/runner/main.cc
linux/runner/my_application.cc
linux/runner/my_application.h
macos/.gitignore
macos/Flutter/Flutter-Debug.xcconfig
macos/Flutter/Flutter-Release.xcconfig
macos/Flutter/GeneratedPluginRegistrant.swift
macos/Runner.xcodeproj/project.pbxproj
macos/Runner.xcodeproj/project.xcworkspace/xcshareddata/IDEWorkspaceChecks.plist
macos/Runner.xcodeproj/xcshareddata/xcschemes/Runner.xcscheme
macos/Runner.xcworkspace/contents.xcworkspacedata
macos/Runner.xcworkspace/xcshareddata/IDEWorkspaceChecks.plist
macos/Runner/AppDelegate.swift
macos/Runner/Assets.xcassets/AppIcon.appiconset/Contents.json
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_1024.png
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_128.png
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_16.png
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_256.png
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_32.png
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_512.png
macos/Runner/Assets.xcassets/AppIcon.appiconset/app_icon_64.png
macos/Runner/Base.lproj/MainMenu.xib
macos/Runner/Configs/AppInfo.xcconfig
macos/Runner/Configs/Debug.xcconfig
macos/Runner/Configs/Release.xcconfig
macos/Runner/Configs/Warnings.xcconfig
macos/Runner/DebugProfile.entitlements
macos/Runner/Info.plist
macos/Runner/MainFlutterWindow.swift
macos/Runner/Release.entitlements
macos/RunnerTests/RunnerTests.swift
pubspec.lock
pubspec.yaml
scripts/audit_project.ps1
scripts/bootstrap.ps1
scripts/bootstrap.sh
scripts/check.ps1
scripts/check.sh
scripts/doctor.ps1
scripts/doctor.sh
scripts/package_windows.ps1
scripts/verify_windows_dwm.ps1
shaders/anuero_specular.glsl
shaders/easy_edge_refraction.glsl
shaders/haze_edge_refraction.glsl
shaders/liquid_glass.frag
shaders/liquid_glass_core.glsl
shared_contracts/README.md
shared_contracts/contracts/design-tokens.json
shared_contracts/contracts/platform-contract.json
shared_contracts/fixtures/compat/canonical-unicode.json
shared_contracts/fixtures/compat/vectors.json
shared_contracts/fixtures/invalid/event-bad-repeat.json
shared_contracts/fixtures/invalid/manifest-v2-missing-datafiles.json
shared_contracts/fixtures/invalid/store-bad-digest.json
shared_contracts/fixtures/invalid/store-v1-with-integrity.json
shared_contracts/fixtures/invalid/sync-envelope-bad-chunk.json
shared_contracts/fixtures/invalid/sync-envelope-bad-digest.json
shared_contracts/fixtures/invalid/sync-envelope-bad-platform.json
shared_contracts/fixtures/invalid/sync-envelope-revision-regression.json
shared_contracts/fixtures/valid/countdown-event-allday-utc.json
shared_contracts/fixtures/valid/countdown-event-timed-offset.json
shared_contracts/fixtures/valid/countdown-event-with-milestones.json
shared_contracts/fixtures/valid/countdown-store-v1.json
shared_contracts/fixtures/valid/countdown-store-v2.json
shared_contracts/fixtures/valid/full-backup-manifest.json
shared_contracts/fixtures/valid/sync-envelope-incremental.json
shared_contracts/fixtures/valid/sync-envelope-legacy-v1.json
shared_contracts/fixtures/valid/sync-envelope-wear-offline-queue.json
shared_contracts/schemas/countdown-event.schema.json
shared_contracts/schemas/countdown-store.schema.json
shared_contracts/schemas/full-backup-manifest.schema.json
shared_contracts/schemas/sync-envelope.schema.json
shared_contracts/scripts/generate_compat_vectors.py
shared_contracts/scripts/verify_compat_vectors.py
shared_contracts/scripts/verify_contracts.py
test/app/adaptive_device_platform_test.dart
test/app/app_background_store_test.dart
test/app/app_error_feedback_test.dart
test/app/appearance_settings_test.dart
test/app/background_image_cache_test.dart
test/app/background_presets_test.dart
test/app/design_tokens_device_test.dart
test/app/device_capability_arbiter_test.dart
test/app/device_capability_host_test.dart
test/app/device_capability_keyboard_test.dart
test/app/extreme_transparency_regression_test.dart
test/app/first_run_onboarding_test.dart
test/app/foldable_capability_test.dart
test/app/glass_environment_test.dart
test/app/glass_motion_test.dart
test/app/glass_settings_test.dart
test/app/hover_lens_test.dart
test/app/interaction_effects_test.dart
test/app/liquid_glass_controls_test.dart
test/app/liquid_glass_test.dart
test/app/performance_diagnostics_integration_test.dart
test/app/performance_diagnostics_page_test.dart
test/app/performance_diagnostics_test.dart
test/app/platform_file_image_test.dart
test/app/responsive_layout_test.dart
test/app/unified_design_tokens_test.dart
test/app_test.dart
test/contracts/cross_language_compat_test.dart
test/contracts/design_tokens_contract_test.dart
test/contracts/shared_data_contract_test.dart
test/features/countdowns/application/countdown_controller_concurrency_test.dart
test/features/countdowns/application/countdown_controller_import_test.dart
test/features/countdowns/application/countdown_controller_test.dart
test/features/countdowns/application/countdown_id_lifecycle_test.dart
test/features/countdowns/application/countdown_milestones_test.dart
test/features/countdowns/application/countdown_notes_and_duplicate_test.dart
test/features/countdowns/application/countdown_sort_cache_test.dart
test/features/countdowns/application/countdown_start_date_test.dart
test/features/countdowns/application/countdown_undo_test.dart
test/features/countdowns/application/event_lifecycle_test.dart
test/features/countdowns/data/audio_file_store_test.dart
test/features/countdowns/data/audio_resource_lifecycle_test.dart
test/features/countdowns/data/countdown_exchange_test.dart
test/features/countdowns/data/countdown_repository_concurrency_test.dart
test/features/countdowns/data/countdown_repository_test.dart
test/features/countdowns/data/cover_image_store_test.dart
test/features/countdowns/data/data_compatibility_matrix_test.dart
test/features/countdowns/data/data_health_check_test.dart
test/features/countdowns/data/data_health_repair_test.dart
test/features/countdowns/data/data_recovery_safety_test.dart
test/features/countdowns/data/full_backup_test.dart
test/features/countdowns/data/orphan_resource_scanner_test.dart
test/features/countdowns/data/storage_consistency_test.dart
test/features/countdowns/domain/countdown_date_boundaries_test.dart
test/features/countdowns/domain/countdown_event_test.dart
test/features/countdowns/domain/countdown_milestones_test.dart
test/features/countdowns/domain/countdown_progress_calendar_test.dart
test/features/countdowns/domain/countdown_tick_index_test.dart
test/features/countdowns/domain/event_paging_test.dart
test/features/countdowns/presentation/adaptive_display_widget_test.dart
test/features/countdowns/presentation/bundled_sound_catalog_test.dart
test/features/countdowns/presentation/countdown_audio_session_test.dart
test/features/countdowns/presentation/countdown_calendar_overview_test.dart
test/features/countdowns/presentation/countdown_data_health_test.dart
test/features/countdowns/presentation/countdown_data_transfer_test.dart
test/features/countdowns/presentation/countdown_delete_undo_test.dart
test/features/countdowns/presentation/countdown_milestones_templates_test.dart
test/features/countdowns/presentation/countdown_organizer_test.dart
test/features/countdowns/presentation/countdown_resource_cleanup_test.dart
test/features/countdowns/presentation/countdown_responsive_matrix_test.dart
test/features/countdowns/presentation/countdown_runtime_resources_test.dart
test/features/countdowns/presentation/countdown_templates_test.dart
test/features/countdowns/presentation/countdown_ui_stability_test.dart
test/features/countdowns/presentation/data_health_repair_ui_test.dart
test/features/countdowns/presentation/media_file_checks_test.dart
test/features/pet/application/pet_controller_test.dart
test/features/pet/data/pet_repository_test.dart
test/features/pet/presentation/cross_module_reward_consistency_test.dart
test/features/pet/presentation/pet_completion_reward_batch_test.dart
test/features/pet/presentation/pet_error_handling_test.dart
test/migration/legacy_upgrade_compatibility_test.dart
test/platform/atomic_file_cleanup_test.dart
test/platform/mobile_file_export_test.dart
test/sync/cross_device_sync_test.dart
test/sync/sync_conflict_resolution_test.dart
test/sync/sync_fault_injection_test.dart
test/sync/wear_sync_binding_test.dart
test/tooling/architecture_rules_test.dart
test/tooling/release_manifest_test.dart
test/tooling_config_test.dart
test/visual/device_golden_test.dart
test/visual/goldens/accessibility_text_scale_1_3_430x932.png
test/visual/goldens/large_fold_dual_panel_1200x900.png
test/visual/goldens/phone_calendar_month_390x844.png
test/visual/goldens/phone_dense_list_scrolled_390x844.png
test/visual/goldens/phone_editor_390x844.png
test/visual/goldens/phone_editor_keyboard_390x844.png
test/visual/goldens/phone_overview_sheet_390x844.png
test/visual/goldens/phone_pet_companion_390x844.png
test/visual/goldens/reduced_motion_home_390x844.png
test/visual/goldens/standard_phone_landscape_844x390.png
test/visual/goldens/standard_phone_portrait_390x844.png
test/visual/goldens/theme_ocean_home_390x844.png
test/visual/goldens/theme_sunset_home_390x844.png
test/visual/goldens/triple_fold_three_panel_1600x900.png
test/visual/goldens/wide_slab_landscape_706x440.png
test/visual/goldens/wide_slab_portrait_440x706.png
third_party/liquid_glass/THIRD_PARTY_NOTICES.md
third_party/liquid_glass_widgets/AGENTS.md
third_party/liquid_glass_widgets/CHANGELOG.md
third_party/liquid_glass_widgets/COUNTDOWN_ADAPTATION.md
third_party/liquid_glass_widgets/LICENSE
third_party/liquid_glass_widgets/README.md
third_party/liquid_glass_widgets/THIRD_PARTY_NOTICES
third_party/liquid_glass_widgets/analysis_options.yaml
third_party/liquid_glass_widgets/lib/constants/glass_defaults.dart
third_party/liquid_glass_widgets/lib/constants/glass_shadow.dart
third_party/liquid_glass_widgets/lib/liquid_glass_setup.dart
third_party/liquid_glass_widgets/lib/liquid_glass_widgets.dart
third_party/liquid_glass_widgets/lib/src/engine/ATTRIBUTION.md
third_party/liquid_glass_widgets/lib/src/engine/LICENSE
third_party/liquid_glass_widgets/lib/src/engine/glass_drag_builder.dart
third_party/liquid_glass_widgets/lib/src/engine/glass_glow.dart
third_party/liquid_glass_widgets/lib/src/engine/internal/transform_tracking_repaint_boundary_mixin.dart
third_party/liquid_glass_widgets/lib/src/engine/liquid_glass.dart
third_party/liquid_glass_widgets/lib/src/engine/liquid_glass_blend_group.dart
third_party/liquid_glass_widgets/lib/src/engine/liquid_glass_layer.dart
third_party/liquid_glass_widgets/lib/src/engine/liquid_glass_render_scope.dart
third_party/liquid_glass_widgets/lib/src/engine/liquid_glass_settings.dart
third_party/liquid_glass_widgets/lib/src/engine/liquid_shape.dart
third_party/liquid_glass_widgets/lib/src/engine/multi_shader_builder.dart
third_party/liquid_glass_widgets/lib/src/engine/render_liquid_glass_geometry.dart
third_party/liquid_glass_widgets/lib/src/engine/rendering/liquid_glass_render_object.dart
third_party/liquid_glass_widgets/lib/src/engine/shaders.dart
third_party/liquid_glass_widgets/lib/src/engine/snap_rect_to_pixels.dart
third_party/liquid_glass_widgets/lib/src/engine/stretch.dart
third_party/liquid_glass_widgets/lib/src/renderer/_env_io.dart
third_party/liquid_glass_widgets/lib/src/renderer/_env_web.dart
third_party/liquid_glass_widgets/lib/src/renderer/fragment_shader_extensions.dart
third_party/liquid_glass_widgets/lib/src/renderer/glass_materialize_scope.dart
third_party/liquid_glass_widgets/lib/src/renderer/liquid_glass_push_back_scope.dart
third_party/liquid_glass_widgets/lib/src/renderer/liquid_glass_renderer.dart
third_party/liquid_glass_widgets/lib/src/renderer/liquid_glass_self_scale_scope.dart
third_party/liquid_glass_widgets/lib/src/types/glass_interaction_behavior.dart
third_party/liquid_glass_widgets/lib/src/widgets/interactive/scrollable_segment_content.dart
third_party/liquid_glass_widgets/lib/src/widgets/interactive/segmented_control_internal.dart
third_party/liquid_glass_widgets/lib/src/widgets/overlays/glass_sheet_defaults.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/dynamic_preferred_size.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_bottom_internal.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_bottom_layout.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_drag_gesture_mixin.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_layout_utils.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_searchable_internal.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_searchable_layout.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/tab_bar_vertical_layout.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/vertical_bar_background.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/vertical_bar_presentation.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/vertical_bar_reservation.dart
third_party/liquid_glass_widgets/lib/src/widgets/surfaces/vertical_bar_title_row.dart
third_party/liquid_glass_widgets/lib/theme/glass_interaction_settings.dart
third_party/liquid_glass_widgets/lib/theme/glass_theme.dart
third_party/liquid_glass_widgets/lib/theme/glass_theme_data.dart
third_party/liquid_glass_widgets/lib/theme/glass_theme_helpers.dart
third_party/liquid_glass_widgets/lib/theme/glass_theme_settings.dart
third_party/liquid_glass_widgets/lib/types/glass_button_style.dart
third_party/liquid_glass_widgets/lib/types/glass_quality.dart
third_party/liquid_glass_widgets/lib/types/glass_quality_change_reason.dart
third_party/liquid_glass_widgets/lib/types/glass_specular_sharpness.dart
third_party/liquid_glass_widgets/lib/types/interaction_notification.dart
third_party/liquid_glass_widgets/lib/utils/accessibility_config.dart
third_party/liquid_glass_widgets/lib/utils/draggable_indicator_physics.dart
third_party/liquid_glass_widgets/lib/utils/glass_brightness.dart
third_party/liquid_glass_widgets/lib/utils/glass_morph_controller.dart
third_party/liquid_glass_widgets/lib/utils/glass_performance_monitor.dart
third_party/liquid_glass_widgets/lib/utils/glass_quality_adapter.dart
third_party/liquid_glass_widgets/lib/utils/glass_spring.dart
third_party/liquid_glass_widgets/lib/utils/liquid_morph_physics.dart
third_party/liquid_glass_widgets/lib/widgets/containers/glass_card.dart
third_party/liquid_glass_widgets/lib/widgets/containers/glass_container.dart
third_party/liquid_glass_widgets/lib/widgets/containers/glass_divider.dart
third_party/liquid_glass_widgets/lib/widgets/containers/glass_grouped_section.dart
third_party/liquid_glass_widgets/lib/widgets/containers/glass_list_tile.dart
third_party/liquid_glass_widgets/lib/widgets/containers/glass_stepper.dart
third_party/liquid_glass_widgets/lib/widgets/effects/glass_materialize.dart
third_party/liquid_glass_widgets/lib/widgets/effects/progressive_blur.dart
third_party/liquid_glass_widgets/lib/widgets/effects/shared/glass_materialize_effect.dart
third_party/liquid_glass_widgets/lib/widgets/feedback/glass_progress_indicator.dart
third_party/liquid_glass_widgets/lib/widgets/input/glass_form_field.dart
third_party/liquid_glass_widgets/lib/widgets/input/glass_password_field.dart
third_party/liquid_glass_widgets/lib/widgets/input/glass_picker.dart
third_party/liquid_glass_widgets/lib/widgets/input/glass_search_bar.dart
third_party/liquid_glass_widgets/lib/widgets/input/glass_text_area.dart
third_party/liquid_glass_widgets/lib/widgets/input/glass_text_field.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_badge.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_button.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_button_group.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_chip.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_icon_button.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_page_control.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_pull_down_button.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_segmented_control.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_slider.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/glass_switch.dart
third_party/liquid_glass_widgets/lib/widgets/interactive/liquid_glass_scope.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_action_sheet.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_dialog.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_menu.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_menu_item.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_modal_sheet.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_popover.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_sheet.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/glass_toast.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/shared/glass_menu_internal.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/shared/glass_modal_sheet_internal.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/shared/glass_modal_sheet_mechanics.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/shared/glass_modal_sheet_morph.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/shared/glass_modal_sheet_state.dart
third_party/liquid_glass_widgets/lib/widgets/overlays/shared/glass_popover_internal.dart
third_party/liquid_glass_widgets/lib/widgets/shared/adaptive_glass.dart
third_party/liquid_glass_widgets/lib/widgets/shared/adaptive_liquid_glass_layer.dart
third_party/liquid_glass_widgets/lib/widgets/shared/animated_glass_indicator.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_accessibility_scope.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_adaptive_scope.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_content_aware_scope.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_effect.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_focus_region.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_focus_ring_painter.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_interaction_state_mixin.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_isolation_scope.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_motion_scope.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_page.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_rendering_override.dart
third_party/liquid_glass_widgets/lib/widgets/shared/glass_scroll_edge_effect.dart
third_party/liquid_glass_widgets/lib/widgets/shared/inherited_liquid_glass.dart
third_party/liquid_glass_widgets/lib/widgets/shared/lightweight_liquid_glass.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_app_bar.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_bar_item.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_large_title.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_navigation_shell.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_pinned_bar_chrome.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_scaffold.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_tab_bar.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_toolbar.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/glass_vertical_bar.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/glass_bar_minimize_behavior.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/glass_nav_pinned_host.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/glass_search_bar_config.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/tab_bar_accessory_placement.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/tab_bar_extra_button.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/tab_bar_minimize_controller.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/tab_bar_searchable_controller.dart
third_party/liquid_glass_widgets/lib/widgets/surfaces/shared/tab_bar_types.dart
third_party/liquid_glass_widgets/pubspec.yaml
third_party/liquid_glass_widgets/shaders/countdown_control_sdf.glsl
third_party/liquid_glass_widgets/shaders/countdown_glass_geometry.frag
third_party/liquid_glass_widgets/shaders/countdown_glass_render.frag
third_party/liquid_glass_widgets/shaders/displacement_encoding.glsl
third_party/liquid_glass_widgets/shaders/gles_compat.glsl
third_party/liquid_glass_widgets/shaders/interactive_indicator.frag
third_party/liquid_glass_widgets/shaders/lightweight_glass.frag
third_party/liquid_glass_widgets/shaders/liquid_glass_geometry_blended.frag
third_party/liquid_glass_widgets/shaders/liquid_glass_render.frag
third_party/liquid_glass_widgets/shaders/progressive_blur.frag
third_party/liquid_glass_widgets/shaders/render.glsl
third_party/liquid_glass_widgets/shaders/sdf.glsl
third_party/media_kit_libs_android_audio/LICENSE
third_party/media_kit_libs_android_audio/README.md
third_party/media_kit_libs_android_audio/android/build.gradle
third_party/media_kit_libs_android_audio/android/settings.gradle
third_party/media_kit_libs_android_audio/android/src/main/AndroidManifest.xml
third_party/media_kit_libs_android_audio/android/src/main/java/com/alexmercerind/media_kit_libs_android_audio/MediaKitLibsAndroidAudioPlugin.java
third_party/media_kit_libs_android_audio/pubspec.yaml
tool/application_glass_validation.dart
tool/audio_playback_probe.dart
tool/audit/architecture_audit.dart
tool/audit/architecture_rules.dart
tool/benchmarks/backup_roundtrip_benchmark_test.dart
tool/benchmarks/baselines/round10_baseline.json
tool/benchmarks/baselines/round5_baseline.json
tool/benchmarks/baselines/round6_baseline.json
tool/benchmarks/check_regression.dart
tool/benchmarks/event_scale_benchmark_test.dart
tool/benchmarks/memory_curve_benchmark_test.dart
tool/benchmarks/run_backup_roundtrip.py
tool/benchmarks/run_isolated_benchmarks.dart
tool/benchmarks/run_memory_curve.py
tool/benchmarks/tick_refresh_benchmark_test.dart
tool/benchmarks/widget_scale_benchmark_test.dart
tool/ci/compat-lab-workflow.yml
tool/ci/device-wear-workflow.yml
tool/ci/runtime-five-platform-workflow.yml
tool/compat/run_compat_lab.py
tool/coverage_report.dart
tool/create_user_manual.py
tool/glass_runtime_validation.dart
tool/interactive_glass_validation.dart
tool/liquid_glass_integration_probe.dart
tool/package_glass_validation.dart
tool/release_check.dart
tool/release_manifest.dart
tool/showcase/assets/app_icon_alpha.png
tool/showcase/assets/cover_bg.jpg
tool/showcase/assets/light_bg.jpg
tool/showcase/assets/shot_003.jpg
tool/showcase/assets/shot_007.jpg
tool/showcase/assets/shot_008.jpg
tool/showcase/assets/shot_010.jpg
tool/showcase/assets/shot_011.jpg
tool/showcase/assets/shot_013.jpg
tool/showcase/assets/shot_014.jpg
tool/showcase/assets/shot_016.jpg
tool/showcase/assets/shot_017.jpg
tool/showcase/assets/shot_019.jpg
tool/showcase/assets/shot_020.jpg
tool/showcase/build_showcase_pdf.py
tool/soak/memory_growth_soak_test.dart
tool/soak/soak_stability_test.dart
tool/verification/README.md
tool/verification/assemble_manifest.py
tool/verification/runtime_evidence.py
tool/verify_toolchain.dart
toolchain_versions.json
wear_app/README.md
wear_app/app/build.gradle.kts
wear_app/app/src/androidTest/java/io/github/hailingudhhd/countdown_days/wear/WearScreenshotTest.kt
wear_app/app/src/main/AndroidManifest.xml
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/MainActivity.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/data/WearCacheStore.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/data/WearRepository.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/model/WearModels.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/model/WearTime.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/notify/WearNotificationController.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/sync/WearSyncClient.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/sync/WearSyncEngine.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/sync/WearSyncProtocol.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/ui/WearLayoutPolicy.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/ui/WearScreens.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/ui/WearTheme.kt
wear_app/app/src/main/java/io/github/hailingudhhd/countdown_days/wear/worker/WearRefreshWorker.kt
wear_app/app/src/main/res/values/strings.xml
wear_app/app/src/test/java/io/github/hailingudhhd/countdown_days/wear/WearCacheStoreTest.kt
wear_app/app/src/test/java/io/github/hailingudhhd/countdown_days/wear/WearCompatVectorsTest.kt
wear_app/app/src/test/java/io/github/hailingudhhd/countdown_days/wear/WearProtocolTest.kt
wear_app/app/src/test/java/io/github/hailingudhhd/countdown_days/wear/WearTimeAndLayoutTest.kt
wear_app/build.gradle.kts
wear_app/gradle.properties
wear_app/gradle/wrapper/gradle-wrapper.jar
wear_app/gradle/wrapper/gradle-wrapper.properties
wear_app/gradlew
wear_app/gradlew.bat
wear_app/settings.gradle.kts
windows/.gitignore
windows/CMakeLists.txt
windows/flutter/CMakeLists.txt
windows/flutter/generated_plugin_registrant.cc
windows/flutter/generated_plugin_registrant.h
windows/flutter/generated_plugins.cmake
windows/runner/CMakeLists.txt
windows/runner/Runner.rc
windows/runner/flutter_window.cpp
windows/runner/flutter_window.h
windows/runner/main.cpp
windows/runner/renderer_selection.cpp
windows/runner/renderer_selection.h
windows/runner/resource.h
windows/runner/resources/app_icon.ico
windows/runner/runner.exe.manifest
windows/runner/utils.cpp
windows/runner/utils.h
windows/runner/win32_window.cpp
windows/runner/win32_window.h
```


---

## README.md

# 倒数日

[![Cross-platform CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml/badge.svg?branch=main)](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml)
[![Data Contract and HarmonyOS Native CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/data-contract.yml/badge.svg?branch=main)](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/data-contract.yml)

「倒数日」是一款 **本地优先、跨平台**的倒数日与里程碑管理应用：记录重要日期、查看月历与数据概览、管理工作与学习里程碑，并用液态玻璃界面、电子宠物和数据备份让日常使用更顺手。事件与媒体保存在本机，不需要账号，也不依赖云端服务。

- 当前版本：`0.1.2+3`（**预发布 / 源码构建阶段**，尚未发布正式签名 Release）
- 工程：Flutter 单代码库（Windows / Linux / macOS / Android / iOS）+ 共享数据契约 + 独立 HarmonyOS / Wear OS 实验工程
- 当前验证：本地 **666 项测试（665 通过 + 1 项 Windows-only 跳过）**；Round30 修复 3 项已确认缺陷：数据恢复中心不再把不受支持版本的主文件/`.bak` 当普通损坏覆盖（健康报告标记不可自动修复、计划为空且显式恢复源被拒绝），完整备份导出/解析对宠物非整数 `schemaVersion` 与宠物仓储判定对齐，健康检查备份快照诊断路径改指向实际出错快照（提交 `e765086`，新增 4 项测试；Cross-platform CI run `53072354025` 与 Data Contract CI run `53072354097` 均 success）；覆盖率核心 91.42%、存储 86.16%、导入导出 86.76%、整体 86.95%；Round29 复核 Round25 P0 数据恢复并修复 O2/O3（提交 `7cc37ad`，新增 2 项测试），Round27 P0-2 存储一致性（提交 `1552db5`，新增 13 项测试）与 Round28 缺陷清理（提交 `f5967ea`，新增 13 项测试）报告见 [Round28 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md)、[Round29 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md)、[Round30 报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md)；Round26 P0-1 见 [Round26 报告](docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md)，存储协议见 [存储一致性](docs/STORAGE_CONSISTENCY.md)；仅代表主机 L0，不代表真机验收，P0-3 与 P1/P2 尚未逐项整改，正式 RC 仍 No-Go
- 快速跳转：[功能导航图](#功能导航图) · [核心功能](#核心功能) · [平台支持](#平台支持) · [界面预览](#界面预览) · [下载与安装](#下载与安装) · [技术架构](#技术架构) · [开发文档](#开发文档)

> 本项目自 Round14 起处于发布准备冻结：只接受发布阻断修复、验收证据补充与文档纠错，不再扩张功能。当前状态、测试数字与发布前缺口分别见 [TEST_REPORT.md](docs/TEST_REPORT.md)、[ROADMAP.md](ROADMAP.md) 与 [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md)。

## 产品介绍

「倒数日」面向 Windows、Linux、macOS、Android、iOS 五个平台，使用同一套 Flutter 代码和业务规则：

- **记录**：支持全天或精确到时分秒的目标时间、每周/每月/每年重复、起始日期进度条、最多 240 字备注、Emoji/颜色/自定义封面/自定义提示音，以及里程碑阶段、快速模板和“复制一份”。
- **查看**：首页列表与月历视图、搜索与快捷筛选、五种排序、数据概览（总数/今天/已过去/置顶/下一个倒数日/未来 12 个月分布）、三栏与折叠屏自适应布局。
- **个性化**：液态玻璃视觉、4 套主题、14 张内置背景与自传照片、卡片色调与密度、按钮回弹/磁吸/粒子/倾斜/错峰入场等交互效果；全部动效尊重系统“减少动画”，也可整体关闭。
- **陪伴**：电子宠物“团子”可改名、喂食、玩耍、休息、每日签到；倒数事件完成后的成长奖励采用批量事务保存，宠物存档失败不会影响倒数日事件。
- **数据安全**：本地 JSON 主文件 + `.bak` 原子备份 + `.tmp` 崩溃恢复、只读保护、JSON 导入导出、带媒体的 `.cdbak` 完整备份、只读数据健康检查、需用户确认的修复计划、孤儿资源手动清理。
- **跨端数据**：`shared_contracts/` 固化事件 JSON Schema、存储 v1/v2 校验、SHA-256 规范 JSON、时区/重复规则、`.cdbak` 清单与同步 v2 契约，Flutter 与实验工程共用参考向量。

里程碑目前支持展示、搜索与按日期自动统计已完成阶段数量；**用户手动标记阶段完成、完成进度交互与年度时间轴尚未实现**，已列入后续候选，不在当前冻结范围内。

## 功能导航图

按“我想做什么 → 去哪里找”快速定位入口。GitHub 会直接渲染下面的流程图；如果当前客户端不显示 Mermaid，可继续阅读下一节“核心功能”的文字说明。

```mermaid
flowchart LR
  Goal["我想…"] --> Add["记录倒数日"]
  Goal --> View["查看与规划"]
  Goal --> Find["查找与整理"]
  Goal --> Safe["备份与恢复"]
  Goal --> Look["外观与陪伴"]
  Goal --> Plat["提醒与平台"]
  Goal --> Dev["开发与发布"]

  Add --> Add1["首页「新建倒数日」<br/>模板：生日 / 纪念日 / 考试 / 旅行 / 每周复盘"]
  Add --> Add2["编辑页<br/>时间、重复、起始日期与进度、备注、封面、提示音、里程碑"]

  View --> View1["首页「列表 / 月历」<br/>切月、选日、在这天新建"]
  View --> View2["首页「数据概览」<br/>总数、今天、已过去、置顶、未来 12 个月分布"]

  Find --> Find1["首页搜索框与快捷筛选<br/>五种排序、置顶、复制一份"]
  Find --> Find2["复制摘要<br/>把当前倒数状态复制为可分享文本"]

  Safe --> Safe1["液态玻璃设置 → 数据迁移与备份<br/>导出 JSON、完整备份 .cdbak、导入完整备份"]
  Safe --> Safe2["检查数据健康<br/>选择恢复源 → 查看修复计划 → 确认执行 → 自动复验"]
  Safe --> Safe3["扫描无用资源<br/>只读预览 → 确认后删除"]

  Look --> Look1["液态玻璃设置<br/>4 套主题、背景图库、自定义背景、动效开关"]
  Look --> Look2["首页「团子」<br/>改名、喂食、玩耍、休息、每日签到"]

  Plat --> Plat1["Android<br/>本地到期通知、闹钟、首次启动三页引导"]
  Plat --> Plat2["Windows<br/>安装包、开机自启动、单实例保护"]

  Dev --> Dev1["技术架构 / 开发文档 / 测试报告<br/>ROADMAP / CHANGELOG / 平台验收"]
```

## 核心功能

### 事件、月历与里程碑

- 创建、编辑、删除、置顶、复制倒数日；支持全天/精确时间、重复规则、起始日期时间进度、封面上传（JPG/JPEG/PNG，单张 ≤ 10 MB）与声音导入（MP3/WAV/M4A/AAC/OGG，≤ 50 MB）。
- 搜索支持名称、备注、日期、重复周期和里程碑名称，多关键词空格分隔；提供「全部 / 进行中 / 今天 / 已过去 / 置顶」筛选与实时计数。
- 月历周一开头，支持上月/下月/今天、彩色圆点与 `+N`、按天查看与“在这天新建”，重复事件按实际发生日标注并处理月末/闰日。
- 里程碑规划：单次倒数日可添加阶段目标与日期，卡片显示下一个里程碑、已完成数量和剩余天数，数据概览展示最近里程碑；重复事件不参与里程碑展示。
- 快速模板：生日 / 纪念日 / 考试 / 旅行 / 每周复盘；一键填充后可继续编辑，保存前不写入数据。
- 复制摘要：把当前倒数状态复制为可分享文本。

### 界面与适配

- **手机（`<600dp`）**：底部导航、单列列表、日历与事件上下堆叠、可拖动详情面板、独立编辑页。
- **平板/桌面（`>=600dp`）**：侧边导航、分栏日历、滑入式编辑侧栏；`>=840dp` 三栏（导航 + 列表 + 常驻详情）；`>=1360dp` 双列网格。
- **阔直板 / 双折叠 / 三折叠**：由设备能力快照与窗口尺寸推导布局，不写死品牌或机型；横竖屏、软键盘、多窗口与折叠变化均有布局回退；真机/折叠屏视觉验收仍待执行。
- **视觉系统**：开源 SDF 折射液态玻璃、Fresnel 与动态高光、卡片渐变徽章与果冻回弹；4 套主题（极光 / 海湾 / 落日 / 薄荷）、14 张开源背景、自定义背景、卡片色调与密度；桌面端 Intel HD 4000 等设备自动使用兼容渲染器并保留基础玻璃回退。
- **动效偏好**：系统“减少动画”与设置内“按钮回弹与动态交互”开关统一控制磁吸、粒子、倾斜、错峰入场、滑动吸附与校验抖动。

### 数据、备份与恢复

- **本地存储**：事件存于各平台标准应用数据目录，`schemaVersion: 2` 主文件附带规范 JSON 的 SHA-256 完整性摘要（仅发现意外损坏，**不是防篡改签名**），保留 `.bak` 并自动恢复有效 `.tmp`；读取失败进入保护性只读状态，不用空列表覆盖原文件；Round27 起拒绝未声明的 JSON 字段、未来 `schemaVersion` 统一 fail-closed，事件/宠物/背景/设置/导入日志写入后回读校验（详见 [存储一致性](docs/STORAGE_CONSISTENCY.md)）。
- **JSON 导入导出**：可导出全部/置顶/重复/单次或指定日期范围事件；导入前显示校验与重复统计预览，确认后先写 `backups/pre-import-*.json` 快照，失败自动回滚；纯 JSON 不包含媒体文件，跨设备迁移建议用 `.cdbak`。
- **完整备份 `.cdbak`**：ZIP 内含 `manifest.json`、`countdowns.json`、`checksums.json`、封面与音频，逐文件 SHA-256；解析时拒绝路径穿越、重复条目、符号链接/加密条目、CRC 不符、声明大小不符与超限条目，采用“暂存 → 校验 → 快照 → 事务日志 → 提交 → 回读验证 → 清理”两阶段提交，启动时可回滚中断导入。
- **数据健康检查与修复**：只读核对主文件、`.bak`/`.tmp`、快照、导入事务日志、暂存目录、媒体引用与孤儿资源；可修复问题时可从通过完整性校验的 `.tmp`、`.bak` 或 `backups/` 历史快照中**选择恢复源**，再按“查看修复计划 → 用户确认 → 执行 → 自动复验”处理，失败自动回滚并保留 `.corrupt` 归档；不会静默自动修复。
- **无用资源扫描**：只读预览无引用封面/音频，用户确认后才删除，删除前重新扫描，取消不修改任何文件。
- **移动端导出**：Android 使用 `ACTION_CREATE_DOCUMENT`、iOS 使用 `UIDocumentPickerViewController(forExporting:asCopy:true)` 调起系统保存面板；只有缺少该通道的旧原生壳才回退到应用私有 `exports/` 目录。移动端原生面板**尚未在真机/模拟器点按验证**。

### 系统集成与隐私

- 数据仅保存在本机应用数据目录，不联网同步、不需要账号；隐私说明见 [PRIVACY.md](docs/PRIVACY.md)。
- Windows 提供标准安装程序与“开机自启动”开关（默认关闭）；Windows/Linux 桌面端限制单实例避免旧快照互相覆盖。
- Android 已接入本地到期通知、`AlarmManager` 到期闹钟与自定义声音前台播放服务（需要通知权限，缺少精确闹钟权限会提示）；其他平台尚未接入系统级后台通知。
- Windows/Linux/macOS 窗口隐藏或最小化后继续保留倒数刷新；Android/iOS 回到前台按真实时间重新计算，不会跳停。

## 平台支持

下表只记录有可追溯证据的状态；**CI 编译通过不等于模拟器运行或真实设备验收**。逐项验收步骤见 [PLATFORM_ACCEPTANCE.md](docs/PLATFORM_ACCEPTANCE.md)，配置细节见 [PLATFORM_COMPATIBILITY.md](docs/PLATFORM_COMPATIBILITY.md)。

| 平台 | Debug 编译 | Release 构建 | 模拟器/桌面运行 | 真实设备 | 说明 |
|---|---|---|---|---|---|
| Windows | 未单独复核 | 是（CI + 本地） | 不适用（桌面平台） | 是（本机运行） | CI 构建 Release ZIP/安装包；本机 Windows 运行 `countdown_days.exe` 并截图（0.1.2 周期） |
| Android | 未单独复核 | 是（CI Release APK，当前回退 debug 签名） | 未验证 | 未验证 | CI 执行 `flutter build apk --release`；正式签名配置入口见 [ANDROID_RELEASE_SIGNING.md](docs/ANDROID_RELEASE_SIGNING.md) |
| iOS | 是（CI 模拟器 Debug 编译） | 未验证 | 未验证（仅构建，未启动模拟器） | 未验证 | CI 执行 `flutter build ios --simulator --debug --no-codesign` |
| Linux | 未单独复核 | 是（CI `tar.gz`） | 不适用（桌面平台） | 未验证 | 未在 Linux 桌面环境启动验证 |
| macOS | 未单独复核 | 是（CI ZIP，未签名/未公证） | 不适用（桌面平台） | 未验证 | 未在 Mac 真机运行 |
| HarmonyOS（独立实验工程） | 未验证 | 未验证 | 未验证 | 未验证 | 仅使用 OpenHarmony 5.0.3 公共 SDK 预检编译出未签名 HAP；无官方 HarmonyOS SDK、签名、安装或真机验证，不阻塞 Flutter 五平台发布 |
| Wear OS（独立手表工程） | 源码完成 | 未编译 | 未验证 | 未验证 | 仅有 `wear_app/` 源码；未 Gradle 编译、未安装/启动、未真实配对同步、未运行截图测试，不阻塞 Flutter 五平台发布 |

当前远端 CI（`.github/workflows/ci.yml`）包含 8 个 job：格式/分析/测试与覆盖率、依赖安全审计、Android APK、Linux `tar.gz`、Windows ZIP/安装包、macOS ZIP、iOS 模拟器构建与汇总。独立工作流 `.github/workflows/data-contract.yml` 校验共享契约、设计 Token 与 HarmonyOS 静态可行性（官方设备 job 保持 `if: false`）。

**正式发布前仍阻塞的事项**：Android 正式 keystore 与签名验证、Apple 签名/公证、Windows 代码签名、五平台真实设备/模拟器运行与导出点按、Wear OS 编译/运行、官方 HarmonyOS SDK/签名/真机、真机无障碍/内存验收，以及 GitHub 私密漏洞报告启用（当前核验为 `enabled=false`）。详见 [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) 第 10 节。

## 界面预览

以下截图来自 Windows x64 真实运行（Round14 展示册素材，非 AI 生成界面图）：

| 首页 | 月历视图 | 数据概览 |
|---|---|---|
| ![首页](tool/showcase/assets/shot_003.jpg) | ![月历视图](tool/showcase/assets/shot_016.jpg) | ![数据概览](tool/showcase/assets/shot_017.jpg) |

当前 `main` 已在该基线之上继续迭代（包括首次启动引导与删除撤销），上述截图用于展示主界面和核心入口，新引导页尚未重新截图。完整视觉与功能说明书见 [COUNTDOWN_DAYS_SHOWCASE.pdf](docs/COUNTDOWN_DAYS_SHOWCASE.pdf)。

## 下载与安装

**当前尚未发布正式的 `v*.*.*` GitHub Release 或签名安装包。** 现阶段可通过以下方式获取或构建：

### 1. 下载 CI 构建产物（临时验证）

打开 [Cross-platform CI](https://github.com/hailingudhhd-arch/countdown_days/actions/workflows/ci.yml)，选择成功的 `main` 运行，在对应 job 的 Artifacts 中下载最近构建产物（保留 30 天）：

- Windows：Release ZIP 与 Inno Setup 安装包
- Android：Release APK（当前回退 debug 签名，不能用于正式分发）
- Linux：`tar.gz`；macOS：x86_64 ZIP；iOS：模拟器包

### 2. 从源码构建 Windows 安装包

需要 Git、Visual Studio 2022（Desktop development with C++）与 [Inno Setup 6](https://jrsoftware.org/isinfo.php)：

```powershell
.\scripts\bootstrap.ps1
.\work\toolchains\flutter\bin\flutter.bat build windows --release
& "$env:LOCALAPPDATA\Programs\Inno Setup 6\ISCC.exe" .\installer\countdown_days.iss
```

生成的安装程序位于 `outputs/installer/倒数日-安装包.exe`，默认按当前用户权限安装并创建开始菜单入口。Windows 安装包会把构建产物里的完整运行目录、音频解码器与内置音频一并安装（仅包含自著 CC0 示例提示音 `sample_chime.wav`，旧内置曲库已彻底移除）。

### 3. 从源码构建其他平台

构建主机要求：

| 目标 | 本地构建主机 | 关键工具 |
|---|---|---|
| Android | Windows、Linux 或 macOS | Android Studio、Android SDK、JDK |
| Windows | Windows | Visual Studio 2022、Desktop development with C++ |
| Linux | Linux | Clang、CMake、Ninja、GTK 3 开发包 |
| macOS | macOS | Xcode、CocoaPods |
| iOS | macOS | Xcode、CocoaPods；真机/发布还需 Apple 签名配置 |

各平台初始化、运行与打包步骤见 [开发文档](#开发文档) 与 [PLATFORM_COMPATIBILITY.md](docs/PLATFORM_COMPATIBILITY.md)。

### 数据存放位置

| 平台 | 应用数据位置 |
|---|---|
| Windows | `%LOCALAPPDATA%\countdown_days\`（事件文件 `countdowns.v1.json` 为历史兼容名，当前内容为 `schemaVersion: 2`） |
| Linux | `$XDG_DATA_HOME/countdown_days/` 或 `~/.local/share/countdown_days/` |
| macOS / iOS | Application Support 下的应用数据目录 |
| Android | 应用私有文件目录 |

自定义封面存于 `covers/`，自定义声音存于 `sounds/`；**不要在应用运行时手工编辑主文件或媒体目录**。应用内“液态玻璃设置 → 数据迁移与备份”提供导出、完整备份、健康检查与清理入口。

## 数据备份与恢复

- **日常备份**：设置 →「数据迁移与备份」→ 导出 JSON 或完整备份（`.cdbak`）；推荐跨设备迁移使用 `.cdbak`，它会一并打包封面和声音。
- **导入**：先预览校验与重复统计，再选择合并或替换；确认前不改数据，确认后先写 `backups/pre-import-*.json` 快照，失败自动回滚。
- **异常恢复**：启动时读取失败会进入保护性只读状态并回退 `.bak`；完整备份导入使用事务日志，中途退出会在下次启动回滚未完成的导入；应用不会用空列表覆盖原文件。
- **健康检查**：设置 →「检查数据健康」只读展示问题与建议；可修复项需点击“查看修复计划”并确认后执行，单步失败自动回滚并保留 `.corrupt` 归档，完成后自动复验。Round26 起执行前先在 `backups/repair-snapshots/` 写入并校验独立安全快照，事务日志 v2 记录提交点；修复中途退出时，下次启动会自动从未提交快照回滚，或归档已提交事务，若发现外部新内容则拒绝覆盖并暂停编辑以保护现场。
- **指定恢复源**：健康检查报告可点击“选择恢复源”，从通过完整性校验的 `.tmp`、`.bak` 或 `backups/` 历史快照中选择来源；执行前重新校验路径边界与 SHA-256，指纹变化会拒绝旧计划，所选快照只读且原主文件保留为 `.corrupt` 归档。也可使用默认修复计划或 `.cdbak` 完整备份导入。升级与回退规则见 [UPGRADE_MIGRATION.md](docs/UPGRADE_MIGRATION.md) 与 [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)。

## 技术架构

- **技术栈**：Flutter `3.47.1` / Dart `3.13.1`；五平台原生目录（`android/`、`ios/`、`windows/`、`linux/`、`macos/`）随仓库提交，不依赖云端 SDK。
- **代码分层**：`lib/app/`（主题、液态玻璃、设备能力、诊断、首次启动引导）；`lib/features/countdowns/` 与 `lib/features/pet/` 按 application / data / domain / presentation 分层；`lib/platform/` 封装平台通道与文件适配。
- **跨端契约**：`shared_contracts/` 提供语言无关的 JSON Schema、兼容向量、存储/同步/`.cdbak` 规范，Flutter 测试与独立工程对拍；`harmony_app/`、`wear_app/` 为独立实验工程，不进入 Flutter 依赖图。
- **本地数据**：事件 JSON v2（SHA-256 完整性摘要 + `.bak` + `.tmp` 恢复）、`.cdbak` 事务式导入、受管媒体目录与移动平台保存通道。
- **质量体系**：666 项自动化测试、16 张 Golden 基线（设备形态、大字体、月历、编辑页、键盘弹出编辑页、大量事件列表、数据概览、宠物、主题与减少动画）、架构依赖审计、覆盖率门槛、50k 事件主机侧性能基线、跨平台 CI 与独立数据契约 CI。
- 完整源码映射、状态流、存储与导入时序见 [ARCHITECTURE.md](docs/ARCHITECTURE.md)；响应式与自适应布局见 [RESPONSIVE_UI_ARCHITECTURE.md](docs/RESPONSIVE_UI_ARCHITECTURE.md) 与 [ADAPTIVE_DISPLAY_ARCHITECTURE.md](docs/ADAPTIVE_DISPLAY_ARCHITECTURE.md)；模块边界见 [ARCHITECTURE_GOVERNANCE.md](docs/ARCHITECTURE_GOVERNANCE.md)。

## 开发文档

### 环境初始化

**Windows**（需先安装 Git for Windows、Visual Studio C++ 工作负载与 Android Studio/SDK）：

```powershell
.\scripts\bootstrap.ps1
.\work\toolchains\flutter\bin\flutter.bat doctor --android-licenses
```

**macOS**（需 Git、Xcode、CocoaPods，按需 Android Studio）：

```bash
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

**Linux（Debian/Ubuntu）**：

```bash
sudo apt-get update
sudo apt-get install -y git clang cmake ninja-build pkg-config libgtk-3-dev libstdc++-12-dev
chmod +x scripts/*.sh
./scripts/bootstrap.sh
```

### 日常检查与运行

```bash
# 格式、静态分析、带覆盖率测试与覆盖率门槛
./scripts/check.sh

# 运行（Windows 用 .\work\toolchains\flutter\bin\flutter.bat run -d windows）
./work/toolchains/flutter/bin/flutter run
```

提交前请确保 `dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze --no-pub --fatal-infos --fatal-warnings` 与 `flutter test --no-pub` 全部通过；当前测试基线、覆盖率与跳过项以 [TEST_REPORT.md](docs/TEST_REPORT.md) 为唯一入口。

### 性能基准

```bash
python3 tool/benchmarks/run_memory_curve.py
python3 tool/benchmarks/run_backup_roundtrip.py
COUNTDOWN_BENCH_SCALES=1000,10000,25000,50000 COUNTDOWN_INCLUDE_STRESS=1 dart tool/benchmarks/run_isolated_benchmarks.dart
dart tool/benchmarks/check_regression.dart --current build/benchmarks --baseline tool/benchmarks/baselines/round10_baseline.json
```

主机侧 1k/10k/25k/50k 基线归档在 [docs/benchmarks/round14](docs/benchmarks/round14/)；50k 备份导入约 15.3 s，属于发布前观察项。Widget 基准使用无 GPU 软件渲染器，不代表真机帧率或移动端内存。

### 测试与发布工作流

- `.github/workflows/ci.yml`：质量与覆盖率、依赖审计、五平台 L1 构建与汇总。
- `.github/workflows/data-contract.yml`：共享契约/兼容向量/设计 Token 校验与 HarmonyOS 静态检查（OpenHarmony 预检手动触发，官方设备 job 占位）。
- `.github/workflows/release.yml`：推送 `v*.*.*` 标签时校验版本、复用 CI、生成带 SHA-256 的发布物清单并发布 GitHub Release（尚未首次触发）。
- 发布密钥、签名证书与商店配置不得提交到 Git；发布前检查见 [RELEASE_CHECKLIST.md](docs/RELEASE_CHECKLIST.md) 与 [RELEASE_FREEZE_CHECKLIST.md](docs/RELEASE_FREEZE_CHECKLIST.md)。

更详细的二次开发、存储格式、测试编写与排障见 [DEVELOPMENT.md](docs/DEVELOPMENT.md)、[CONTRIBUTING.md](CONTRIBUTING.md) 与 [TROUBLESHOOTING.md](docs/TROUBLESHOOTING.md)。

## 项目状态与文档索引

- [更新日志](CHANGELOG.md) · [项目路线图](ROADMAP.md) · [测试报告与质量基线](docs/TEST_REPORT.md)
- [项目发展记录（历史阶段与验证证据）](docs/PROJECT_HISTORY.md) · [逐日历史测试记录](docs/TEST_HISTORY.md) · [Round18 一致性审计](docs/CONSISTENCY_AUDIT_2026-12-31.md) · [Round24 工程质量审计](docs/ENGINEERING_AUDIT_2026-12-31_ROUND24.md) · [Round25 48 项审计与验收表](docs/ENGINEERING_AUDIT_2026-12-31_ROUND25.md) · [Round26 P0-1 数据恢复整改报告](docs/ENGINEERING_AUDIT_2026-12-31_ROUND26.md) · [Round27 P0-2 整改报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND27.md) · [Round28 缺陷清理报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND28.md) · [Round29 稳定性债务清理报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND29.md) · [Round30 全项目缺陷修复报告](docs/ENGINEERING_AUDIT_2027-01-01_ROUND30.md)
- [产品成熟度审计](docs/PRODUCT_MATURITY_AUDIT.md) · [升级与数据迁移说明](docs/UPGRADE_MIGRATION.md) · [功能冻结检查单](docs/RELEASE_FREEZE_CHECKLIST.md)
- [发布检查清单](docs/RELEASE_CHECKLIST.md) · [Android 正式签名说明](docs/ANDROID_RELEASE_SIGNING.md) · [五平台验收表](docs/PLATFORM_ACCEPTANCE.md)
- [隐私政策](docs/PRIVACY.md) · [安全策略与漏洞报告](SECURITY.md) · [贡献指南](CONTRIBUTING.md) · [第三方开源组件与素材](docs/THIRD_PARTY_NOTICES.md)
- [内置音频与示例音频说明](assets/licenses/AUDIO-NOTICES.md) · [背景素材许可](assets/licenses/BACKGROUNDS-NOTICES.md) · [项目视觉与功能说明书（PDF）](docs/COUNTDOWN_DAYS_SHOWCASE.pdf)

## 许可证

项目代码采用 [MIT License](LICENSE)。第三方组件、音频与背景素材的许可证分别在 `third_party/`、`assets/licenses/` 与 [THIRD_PARTY_NOTICES.md](docs/THIRD_PARTY_NOTICES.md) 中列明；请只导入你有权使用的图片与音频。


---

## Round30 报告

# 倒数日 · Round30 全项目 Bug 修复与稳定性治理报告

审计日期：2027-01-01  
基线提交：`0572138`（`docs: record Round29 stability debt cleanup report`）  
代码提交：`e765086`（`fix: protect unsupported schema data and correct health diagnostics`，6 files changed, 251 insertions(+), 18 deletions(-)）  
执行约束：只修复已确认、可复现的缺陷，不新增功能、不改变交互设计、不修改公共接口与共享数据格式、不删除测试、不放宽断言、不跳过失败项；不把未验证项标记为已通过。

## 1. 结论摘要

- 实际确认并修复 **3 项缺陷**（其中 D1 覆盖主文件与 `.bak` 两个可复现路径，共 4 个定向场景）。
- 新增 **4 项回归测试**，全量测试由 662 项增至 **666 项（665 通过 + 1 项 Windows-only 跳过）**，无既有测试失败或减少。
- 本地 L0 全部门槛通过：格式、静态分析、全量测试、覆盖率、共享契约、兼容向量、架构审计。
- 本环境无法运行的五平台 L2/L3/L4、Wear OS、官方 HarmonyOS SDK、正式签名与 Windows 真机分支仍明确标记为 **未验证/阻塞**，正式 RC 仍为 **No-Go**。

## 2. 已确认并修复的缺陷

| 编号 | 严重程度 | 领域 | 问题 | 处理 |
| --- | --- | --- | --- | --- |
| D1 | P1（数据保护，潜在数据丢失） | 数据健康修复 / 未来版本兼容 | 修复服务的文件探测把所有解码失败统一归为 `corrupt`，健康检查把不受支持版本（如 `schemaVersion: 99` 或非整数版本）的主文件/`.bak` 报告为可自动恢复；`buildPlan` 因此可生成用旧 `.bak` 覆盖更高版本主文件（旧主文件被归档为 `.corrupt`）、或用旧主文件重建覆盖更高版本 `.bak` 的计划，`executeRepair` 会实际执行，违背仓储层“未来版本 fail-closed、不覆盖不归档”的保护策略 | 已修复 |
| D2 | P1（备份一致性） | 完整备份 `.cdbak` 宠物模块 | 导出与解析对宠物存档 `schemaVersion` 只拒绝“整数且越界”，对非整数（如 `"99"`）漏检；而 `PetCompanion.fromJson` 忽略该字段、宠物仓储读取时明确拒绝非整数版本，导致可导出/解析出恢复后宠物无法加载的备份 | 已修复 |
| D3 | P2（诊断定位） | 数据健康检查 | 备份目录遍历发现损坏或超限快照时，`backup_file_corrupt` 与 `backup_unchecked_too_large` 的 `filePath` 写成主 `.bak` 路径，而非实际出错的快照文件路径，影响诊断报告定位 | 已修复 |

### 2.1 D1 根因、影响面与修复

- 根因：`data_health_repair.dart` 的 `_probe` 捕获全部 `Object`，没有区分 `FormatException('Unsupported countdown schema version ...')` 与普通 JSON/摘要损坏；`data_health_check.dart` 的 `primary_corrupt` / `backup_corrupt` 使用默认 `recoverable=true`；`buildPlan` 的恢复分支把所有非有效/非不可读状态当作可覆盖损坏，重建备份分支也把未来版本 `.bak` 当作损坏 `.bak`。
- 影响链：`DataHealthCheckService.check` → `DataHealthIssue` → `DataHealthRepairService.buildPlan`（默认来源或显式选择恢复源）→ `executeRepair`。修复前复现：主文件为 `schemaVersion: 99`、`.bak` 为旧有效版本时，报告 `primary_corrupt` 且 `recoverable=true`，计划可执行并实际把主文件替换为旧事件、未来版本原文件被归档为 `.corrupt`；主文件有效但 `.bak` 为未来版本时，计划会重建 `.bak` 并覆盖它。
- 修复：
  - `data_health_repair.dart` 新增私有探测状态 `_ProbeState.unsupportedVersion`，`_probe` 通过 `CountdownStoreCodec.isUnsupportedSchemaVersionError` 单独识别“不支持的数据版本”并保留摘要与修改时间；`buildPlan` 在主文件为该状态时即使指定 `recoverySource` 也抛出 `DataHealthRepairException`，默认计划只对 `corrupt`/`missing` 主文件生成步骤，`.bak` 重建仅限 `corrupt`；`dataFingerprint` 含状态名，计划生成后文件变为受保护版本会触发旧计划失效。
  - `data_health_check.dart` 对 `dataVersionCompatibility` 分类的主文件/备份异常改用明确的版本提示文案、`recoverable: false` 与不可自动修复说明，不再引导用户用旧备份覆盖。
  - 不改变公开恢复 API、不改变 `.corrupt` 归档与其他损坏恢复流程；未来版本文件保持原位不变。
- 行为对比：修复前，未来版本主文件可被旧 `.bak` 覆盖并归档；修复后，健康报告标记不可自动修复，`buildPlan` 返回空可执行步骤且显式恢复源被拒绝，原文件字节与路径保持不变。未来版本 `.bak` 同理不再被重建覆盖。

### 2.2 D2 根因与修复

- 根因：`full_backup.dart` 中 `_validatePetBytes`（导出）与 `_verifyV2ManifestFiles` 内联宠物校验（解析）使用 `version is int && (version < 1 || version > 2)`，`version` 为 `String`/`double` 等非整数时条件为假；`PetCompanion.fromJson` 不读取 `schemaVersion`，因此校验通过，但宠物仓储 `_decode` 的判定为 `version != null && (version is! int || version < 1 || version > 2)`，恢复写入后的宠物文件会被拒绝读取。
- 修复：两处条件改为与宠物仓储一致的 `version != null && (version is! int || version < 1 || version > 2)`；`null` 仍按旧数据兼容允许，整数 1/2 允许，越界或非整数拒绝。
- 行为对比：修复前，宠物文件 `schemaVersion: "99"` 可成功导出为 `.cdbak`，也能通过归档解析；修复后，导出抛 `FullBackupException('宠物存档无法解析…unsupported pet schema version')`，解析抛 `FullBackupException('备份包中的宠物存档无效…unsupported pet schema version')`。

### 2.3 D3 根因与修复

- 根因：`data_health_check.dart` 备份目录 `await for (final entity in backupsDirectory.list(...))` 循环内两处诊断误用循环外的 `backup.path`（主 `.bak`）作为 `filePath`，与 `detail` 中的 `$name`（实际快照名）不一致。
- 修复：两处改为 `entity.path`，诊断文本与 JSON `location` 均指向实际损坏或超限的快照文件。

## 3. 修改文件与具体内容

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/data/data_health_check.dart` | 主文件/备份版本不受支持时输出专用标题/说明/建议，设置 `recoverable: false` 与不可自动修复来源；备份快照 `backup_unchecked_too_large`、`backup_file_corrupt` 的 `filePath` 改指实际 `entity.path` |
| `lib/features/countdowns/data/data_health_repair.dart` | 新增 `_ProbeState.unsupportedVersion`；`_probe` 识别 `isUnsupportedSchemaVersionError`；`buildPlan` 拒绝覆盖受保护主文件与重建受保护 `.bak`，仅对 `corrupt`/`missing` 主文件生成恢复步骤 |
| `lib/features/countdowns/data/full_backup.dart` | `_validatePetBytes` 与归档解析内联宠物校验对非整数 `schemaVersion` 与仓储判定对齐 |
| `test/features/countdowns/data/data_health_repair_test.dart` | 新增 2 项回归测试：未来版本主文件不被修复覆盖/归档且显式恢复源被拒绝；未来版本 `.bak` 不被重建覆盖 |
| `test/features/countdowns/data/data_health_check_test.dart` | 新增 1 项回归测试：损坏/超限快照诊断 `filePath` 与 JSON `location` 指向实际快照文件而非主 `.bak` |
| `test/features/countdowns/data/full_backup_test.dart` | 新增 1 项回归测试：宠物非整数 `schemaVersion` 在导出与归档解析时都被拒绝 |

未改动：公共接口、schema/共享契约、事件模型与业务日期逻辑、UI 交互、Pet 仓储、平台原生工程、依赖与 CI 配置。

## 4. 新增回归测试

| 测试文件 | 测试内容 | 覆盖缺陷 |
| --- | --- | --- |
| `data_health_repair_test.dart` | `future schema primary is protected from repair and never overwritten or archived`：断言分类、不可恢复、计划为空、显式恢复源异常、主文件与 `.bak` 字节不变、无 `.corrupt` 生成 | D1 |
| `data_health_repair_test.dart` | `future schema backup is protected from rebuild plan`：断言备份版本异常不可恢复、计划为空且不重建、主文件与备份不变、无 `.bak.corrupt` | D1 |
| `data_health_check_test.dart` | `backup snapshot diagnostics point at the failing snapshot file`：断言损坏与超限快照的 `filePath` 及 JSON `location` 均指向实际快照文件 | D3 |
| `full_backup_test.dart` | `宠物存档的非整数 schemaVersion 在导出与解析时都被拒绝`：断言导出与解析均抛出含 `unsupported pet schema version` 的错误 | D2 |

既有测试未删除、未降低断言、未跳过。

## 5. 完整测试执行结果

执行环境：Linux x64 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1，主机时区 UTC+8；无 Android SDK/模拟器、无 Xcode/Windows/GTK 桌面、无官方 HarmonyOS SDK、无 Wear 设备。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 187 files (0 changed)`，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 目标回归测试 | `flutter test --no-pub test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/data/data_health_check_test.dart test/features/countdowns/data/full_backup_test.dart` | 67 项全部通过 |
| 关联回归测试 | `data_recovery_safety_test.dart`、`storage_consistency_test.dart`、`data_compatibility_matrix_test.dart`、`countdown_data_health_test.dart`、`data_health_repair_ui_test.dart`、`test/features/pet/` | 69 项全部通过 |
| 全量测试（含覆盖率） | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | `+665 ~1: All tests passed!`，共 666 项（665 通过 + 1 项 Windows-only 跳过；基线 662 项 + 本轮新增 4 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部通过：核心业务 1108/1212=91.42%（≥90%）；存储与文件读写 3604/4183=86.16%（≥83%）；JSON 导入导出 1723/1986=86.76%（≥84%）；全部 `lib/` 15246/17534=86.95%（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked` |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | `PASS compat vectors (python): 15 checks` |
| 架构依赖审计 | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`（2 个均为既有白名单循环） |

## 6. 跨平台构建与验证结果

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 本地 L0（格式/分析/测试/覆盖率/契约/架构） | 通过 | 见第 5 节 |
| Round30 代码提交远端 CI（L1） | 通过 | 代码提交 `e765086` 已推送 `origin/main`：Cross-platform CI run `53072354025` `completed / success`（8 个 job 全部 success：质量与覆盖率、依赖安全审计、Linux、Windows、Android、iOS、macOS、summary）；Data Contract and HarmonyOS Native CI run `53072354097` `completed / success` |
| 上一轮 Round29 远端 CI | 通过（历史提交 `0572138`） | Cross-platform CI run `53070290201` success；Data Contract and HarmonyOS Native CI run `53070290136` success |
| Android / iOS / macOS / Windows / Linux 构建 | L1 CI 通过（见上）；本地真机/模拟器运行 **未验证** | 本机无对应工具链/环境；不使用 CI 构建或静态分析代替真机或模拟器验证 |
| Wear OS / 官方 HarmonyOS 工程运行 | **未验证 / 阻塞** | 无 JDK 17/Android SDK、无官方 HarmonyOS SDK/设备；仅保持既有共享契约静态检查 |
| Windows `.replace.bak` 与文件锁/杀毒占用场景 | **未验证** | 仅在 Linux 主机通过单测注入验证逻辑 |
| 正式签名与发布验收（L4） | **未验证 / 阻塞** | 无签名密钥与平台环境，正式 RC 仍 **No-Go** |

本轮改动仅涉及 Dart 逻辑与测试；未用静态检查或 CI 构建替代真机/模拟器运行验收。

## 7. 未解决问题与原因

1. **Round28 O1（P3 观察）**：v1 旧格式 journal 在“无资源且事件 JSON 与恢复前完全相同”的成功恢复残留日志场景会走回滚分支并返回 `rolledBack=true`。数据写入相同字节、语义无损；精确判定需扩展 v1 journal 字段，与保持 v1 旧格式兼容的既定约束冲突，本轮不修改。
2. **Round25 P0-3 与 P1/P2 其余事项**：包括媒体资源与数据关联的系统性只读审计、Android 导出写入后原生回读与系统分享入口、Android 闹钟/通知测试与真机验收、Kotlin/ArkTS 运行时对拍、Wear/HarmonyOS 原生编译运行、2k 基准/真实墙钟 soak/帧耗时、生命周期直接 Widget 回归、修复历史 UI、ENOSPC 注入、发布文档债务等：属于未完成审计/测试缺口、环境阻塞或产品功能范围，非本轮已确认可复现代码缺陷；按“只修已确认 Bug、不新增功能”约束不扩大修改，继续保留为待办。
3. **平台消失/安装包签名**：Formal RC No-Go，需真实设备与签名环境补齐，原因同第 6 节。

### 7.1 已排查但未判定为缺陷的候选

- `JsonFileGlassSettingsStore` 读取未来版本设置时会回退 `.bak`/默认值：现有 `test/app/glass_settings_test.dart` 明确将该行为作为“接近 fail-closed、主文件保持不被覆盖”的既有设计断言，且写路径 `_ensureNoFutureSchemaVersion` 阻止覆盖；不属于本轮新缺陷，不改动。
- 封面状态路径缓存 `checkCoverFileStatusCached` 无生产清理入口：核查控制器/导入/恢复路径确认受管封面与音频均使用新生成的存储 ID 路径（常规编辑、撤销删除、完整备份恢复均生成新路径），旧缺失路径不会被新文件复用；既有测试也明确断言缓存按路径稳定，不构成可复现页面错误，仅作为内存条目累积观察记录，不扩大改动。

## 8. 可能风险

1. D1 只保护事件主文件与 `.bak` 的不支持版本；`backups/` 目录中的未来版本快照在 `listRecoverySources` 中因探测状态非 `valid` 不会被列为恢复源，但用户手动恢复仍应升级应用处理。
2. D2 仅对齐宠物模块的版本校验；其他模块（事件、设置、背景）已有独立版本检查，仍建议未来版本变更时统一共享校验函数，避免重复逻辑漂移。
3. D3 仅修正健康诊断路径；备份快照损坏内容本身仍需用户保留现场或使用其他备份恢复，不由健康检查自动修复。

## 9. 最终验收声明

- 本轮确认的 3 项缺陷均有复现证据、最小源码修复、定向回归测试、关联回归与全量测试通过记录；既有测试全部保留且断言未放宽。
- 全量 666 项（665 通过 + 1 项 Windows-only 跳过）通过，覆盖率门槛、共享契约、兼容向量、架构审计通过；未新增产品功能、未修改共享契约与 `schemaVersion`。
- 未实际运行的五平台 L2/L3/L4、Wear OS、官方 HarmonyOS、正式签名与 Windows 真机场景均如实列为未验证/阻塞，正式 RC 仍为 **No-Go**。


---

## Round29 报告

# 倒数日 · Round29 稳定性债务清理报告（Round25 P0 复核 + 已确认缺陷 O2/O3）

审计日期：2027-01-01  
基线提交：`9d34eda`（`docs: record Round28 full-project defect cleanup report`）  
代码提交：`7cc37ad`（`fix: verify committed recovery resources and tick ledger cache identity`，5 files changed, 183 insertions(+), 3 deletions(-)）  
执行约束：只修复已确认缺陷，不新增功能、不改共享数据格式与 `schemaVersion`、不改无关模块；先复核 Round25 P0 数据恢复问题，再按严重程度处理 Round28 已登记的未修复观察项；不删除测试、不放宽断言、不跳过失败项；未实际验证的项目明确标记为未验证。

## 1. Round25 P0 数据恢复问题复核

Round25 唯一未收口的 P0 为 **P0-1 数据恢复中心**（缺少恢复前独立安全快照、修复写入先删后改名窗口），已在 Round26 代码提交 `da51b6d` 修复：恢复前写入并回读校验独立安全快照（`backups/repair-snapshots/`），journal v2 提交点先落盘再清理，未提交崩溃由启动恢复从快照回滚、已提交只归档不回滚，POSIX 使用同目录临时文件 rename 覆盖，Windows 走 `.replace.bak` 回退；Round27/28 又补齐未来 `schemaVersion` fail-closed、写入回读与恢复判定（F1/F2/F3）。

本轮在基线 `9d34eda` 上复跑数据恢复专项，未发现 Round25 P0-1 重新出现或退化：

| 检查项 | 命令 | 结果 |
| --- | --- | --- |
| 数据恢复专项（Round26 安全 + 数据健康修复 + Round27 存储一致性） | `flutter test --no-pub test/features/countdowns/data/data_recovery_safety_test.dart test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/data/storage_consistency_test.dart` | 33 项全部通过（含 `data_recovery_safety_test.dart` 的 12 项修复安全专项） |

结论：**Round25 P0 数据恢复主链路在本轮基线上仍未收口缺陷 0 项**；本轮不对 `data_health_repair.dart` 做任何修改，避免重复修复或无关重构。

## 2. 本轮已确认并修复的缺陷

| 编号 | 严重程度 | 来源 | 问题 | 处理 |
| --- | --- | --- | --- | --- |
| D1 | P2 | Round28 §1.2 O2 / §8 O2 | `CountdownTickIndex.hasUnprocessedCompleted` 的已结清缓存只用“完成前缀数量 + 已完成 ID 数量”判断命中；同一 index 与同一事件列表下，如果宠物完成台账被替换为**等长的另一个列表**（完整备份恢复/导入/同步等），缓存仍命中并返回“无未处理完成事件”，会漏发完成奖励 | 已修复 |
| D2 | P2 | Round28 §1.2 O3 / §8 O3 | 完整备份 v2 **已提交**恢复分支在识别提交后直接删除事务日志并清理暂存，不复核 `plannedResources` 的受管文件是否存在或内容是否仍匹配；若提交成功后、日志清理前中断且资源随后缺失/损坏，日志会被静默清除，恢复不再报告异常 | 已修复 |

### 2.1 D1 根因与修复

- 根因：`_settledCompletedIdCount` 只记录结清时的 `completedIds.length`，命中条件为 `completedCount <= _settledPrefixCount && completedIds.length >= _settledCompletedIdCount`。PetController 在恢复/导入/同步后会生成新的完成台账列表，长度可能与旧台账相同但缺少某个已完成事件 ID，数量比较无法区分，导致 `hasUnprocessedCompleted` 返回 `false`。
- 修复（`lib/features/countdowns/domain/countdown_tick_index.dart`）：
  - 新增 `List<String>? _settledCompletedIdsSource`；
  - 缓存命中条件增加 `identical(completedIds, _settledCompletedIdsSource)`，只对同一台账实例且长度不减的稳态走快路径；
  - 台账实例被替换时重新扫描，并把新实例记录为新的结清来源；
  - 不改变事件列表 identity 复用条件、不改变公开 API、不触碰事件排序与 50k 热路径结构。
- 行为对比：修复前，结清 `['done-1','done-2']` 后传入等长新台账 `['done-1','other']` 返回 `false`（漏报）；修复后返回 `true`，并持续返回 `true` 直到新台账包含 `done-2`。

### 2.2 D2 根因与修复

- 根因：`_ImportJournalV2.plannedResources` 只记录 `kind` 与受管 `path`，没有内容摘要；`_recoverInterruptedImportV2` 的 `currentIsNew && allModulesNew` 分支确认事件与模块已提交后直接清理日志与暂存，未检查受管资源是否完整。
- 修复（`lib/features/countdowns/data/full_backup.dart`）：
  - `_PlannedResource` 新增 `digest`（由归档内对应资源字节计算，与提交阶段同一来源）；
  - `_JournalResource` 新增可选 `sha256`；v2 写入时记录 `plannedResources[].sha256`，v1 日志格式保持不变；
  - `_parseJournalV2` 兼容旧日志：`sha256` 可缺省，存在时必须为 64 位十六进制，否则按无效日志拒绝且不修改数据；
  - v2 已提交恢复分支在清理日志前校验每个 `plannedResources` 受管文件：必须存在；有 `sha256` 时逐字节回读摘要必须一致（旧日志仅校验存在性）；
  - 校验失败时**不回滚已提交的事件/模块数据**，也不删除事务日志与暂存目录，保留现场，交由既有数据健康检查报告（`import_journal_pending` 与 `missing_cover_references` / `missing_audio_references`）；校验通过时保持原有清理与返回行为；
  - `data_health_check.dart` 中 `import_journal_pending` 建议文案补充“检查封面/音频资源是否缺失或损坏”，不新增诊断码、不新增修复能力。
- 行为对比：修复前，已提交日志残留且封面缺失/被等长改写时，恢复删除日志并返回成功，证据丢失；修复后，返回 `handled=true, rolledBack=false`，已提交数据保持不变，日志与暂存保留，健康检查可持续报告。

## 3. 修改文件与具体修改内容

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/domain/countdown_tick_index.dart` | 已结清缓存绑定完成台账列表实例，命中条件增加 `identical`，台账被替换后重新扫描并更新来源 |
| `lib/features/countdowns/data/full_backup.dart` | `_PlannedResource.digest`；`_JournalResource.sha256`（可选）；v2 journal 写入/解析资源摘要并校验格式；已提交恢复分支校验资源存在与摘要，不通过时保留日志与暂存且不回滚已提交数据 |
| `lib/features/countdowns/data/data_health_check.dart` | `import_journal_pending` 建议文案补充资源完整性检查提示（仅文案） |
| `test/features/countdowns/domain/countdown_tick_index_test.dart` | 新增 1 项：等长替换完成台账后不会命中旧缓存，持续报告未处理直到新台账包含缺失 ID |
| `test/features/countdowns/data/full_backup_test.dart` | 新增 1 项（循环两种变体）：已提交恢复在封面缺失、封面内容被等长篡改两种情况下保留日志、不回滚事件与宠物数据 |

未改动的文件：`data_health_repair.dart`、存储仓库、schema/共享契约、模型与 UI、平台工程、CI workflow、依赖。

## 4. 完整测试执行结果

执行环境：Linux x64 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1（按 `.fvmrc` 与 `toolchain_versions.json` 安装），主机时区 UTC+8；无 Android SDK/模拟器、无 Xcode/Windows/GTK 桌面环境。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 187 files (0 changed)`，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 数据恢复专项 | `flutter test --no-pub test/features/countdowns/data/data_recovery_safety_test.dart test/features/countdowns/data/data_health_repair_test.dart test/features/countdowns/data/storage_consistency_test.dart` | 33 项全部通过 |
| 完整备份与健康检查目标测试 | `flutter test --no-pub test/features/countdowns/data/full_backup_test.dart test/features/countdowns/data/data_health_check_test.dart` | 49 项全部通过 |
| 全量测试（含覆盖率） | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | `+661 ~1: All tests passed!`，共 662 项（661 通过 + 1 项 Windows-only 跳过；基线 660 项 + 本轮新增 2 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部通过：核心业务 1108/1212=91.42%（≥90%）；存储与文件读写 3588/4171=86.02%（≥83%）；JSON 导入导出 1723/1986=86.76%（≥84%）；全部 `lib/` 15230/17522=86.92%（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked` |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | `PASS compat vectors (python): 15 checks` |
| 架构依赖审计 | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`（2 个均为既有白名单循环） |

## 5. 平台构建与验证结果（诚实标注）

后续状态（推送后核验）：Round29 代码提交 `7cc37ad` 与文档提交 `0572138` 已推送 `origin/main`；远端 Cross-platform CI run `53070290201` 为 `completed / success`，Data Contract and HarmonyOS Native CI run `53070290136` 为 `completed / success`。以下表格保留提交完成时的本地验证记录，并更新远端 CI 状态；CI 仅属 L1 构建与契约检查，不代表真机/模拟器验收：

| 项目 | 状态 | 说明 |
| --- | --- | --- |
| 本地 L0（format/analyze/test/coverage/契约/架构） | 通过 | 见第 4 节实际输出 |
| 远端 CI（Cross-platform / Data Contract） | 通过（L1，后续推送核验） | Cross-platform CI run `53070290201` success；Data Contract and HarmonyOS Native CI run `53070290136` success |
| Android / iOS / macOS / Windows / Linux 构建 | 通过（L1，后续推送核验） | Cross-platform CI run `53070290201` 包含五平台构建 job 且全部 success；仍不等于 L2/L3/L4 真机验收 |
| 五平台 L2/L3/L4 与 Wear OS / HarmonyOS 真机、正式签名 | **未验证 / 阻塞** | 当前 Linux 主机无 Android SDK/模拟器、Xcode、Windows、GTK、官方 HarmonyOS SDK、Wear 设备与签名密钥 |
| Windows `.replace.bak` / rename 回退分支 | **未验证** | 仅在 Linux 主机通过单测与注入钩子验证逻辑，未在 Windows 真机运行 |

## 6. 未修改事项及原因

1. **O1（Round28，P3 观察）**：v1 旧格式 journal 在“无资源且事件 JSON 与恢复前完全相同”的成功恢复残留日志场景仍走回滚分支并返回 `rolledBack=true`。数据写入相同字节、语义无损；精确判定需为 v1 journal 新增目标摘要字段，与 Round28“保持 v1 旧日志格式兼容”的决定冲突，本轮不修改。
2. **O4（发布阻断）**：五平台 L2/L3/L4、Wear OS/HarmonyOS 真机与正式签名未执行，保持未验证；远端 CI 已在后续推送后核验通过（见第 5 节）。
3. **P0-3（媒体资源与数据关联）**：Round27 计划的第三批只读审计尚未执行；本轮不把未审计内容当作已确认缺陷修改，保持原计划待办。

## 7. 剩余风险

1. D1 的缓存快路径依赖“完成台账列表实例不可变、增长时生成新实例”的既有约定（`PetCompanion` 复制/恢复均生成新列表）；若未来出现原地改写同一列表且长度不变的路径，仍需改为内容指纹。
2. D2 只覆盖 v2 journal 且仅对带 `sha256` 的新日志做摘要校验；旧日志仅校验存在性。校验失败时保留日志，应用每次启动都会重复校验并保留现场，需要用户根据数据健康检查提示处理资源或使用完整备份恢复，本轮未新增自动修复资源能力。
3. 本轮只跑了 Linux 主机 L0；Windows 真机文件锁/杀毒占用、断电元数据丢失等场景仍无法在本环境复现。

## 8. 最终验收声明

- D1、D2 均有源码修改、定向测试与全量回归证据；D1 修复前可复现“等长台账替换被旧缓存掩盖”，D2 修复前可复现“已提交日志残留时资源缺失被静默清理日志”。
- 全量 662 项（661 通过 + 1 项 Windows-only 跳过）通过，覆盖率门槛、共享契约、兼容向量、架构审计通过；既有测试未删除、未放宽断言、未跳过。
- 本轮未新增产品功能，未改共享数据格式与 `schemaVersion`，未将以环境阻塞的真机/签名项目标记为通过；远端 CI 在后续推送后实际通过（见第 5 节）；正式 RC 仍为 **No-Go**。


---

## Round28 报告

# Countdown Days Round28 全项目缺陷清理与回归治理报告

审计日期：2027-01-01  
基线提交：`e639df3`（`docs: align release checklist and platform baselines with Round27`，本地与远端 `origin/main` 一致）  
代码提交：`f5967ea`（`fix: close defect cleanup gaps in recovery, dates, media and a11y`，23 files changed, 998 insertions(+), 42 deletions(-)）  
执行依据：用户新下发的《Countdown Days 全项目缺陷清理与回归治理任务》附件；本轮只做缺陷修复与回归治理，不新增产品功能，不改变共享数据格式/schemaVersion，不删除测试、不降低断言、不屏蔽日志。

## 1. 全部发现的问题及严重程度

### 1.1 本轮已确认并修复的问题（10 项）

| 编号 | 严重程度 | 领域 | 问题 | 处理 |
| --- | --- | --- | --- | --- |
| F1 | P0/P1 | 备份恢复/事务 | `.cdbak` v2 恢复 journal 只用“当前事件 != 恢复前事件”判断是否已提交；恢复只改宠物/设置/背景或事件与恢复前完全相同时，已提交数据会被误判为未提交并回滚/删除新资源；同时 `newEventsDigest` 对归档相对路径计算，未对保存后的受管路径计算 | 已修复 |
| F2 | P0/P1 | 媒体存储 | `ManagedFileStore.save`（封面/音频共用）写临时文件并改名后不回读目标字节；截断/损坏/被干扰文件可被当作成功保存返回，且失败时可能留下损坏新文件 | 已修复 |
| F3 | P1 | 导出文件 | `writeCountdownExportFile`/`writeCountdownExportBytes` 改名后不回读导出文件；截断的 JSON/备份可被报告为导出成功 | 已修复 |
| F4 | P1 | 日期/缓存 | 已过期的定时事件在本地午夜前 `isToday` 仍为 true，但 `CountdownController.events` 排序缓存跳过所有 `isPast` 事件，缓存有效期拖到更远未来边界；首页按事件列表 identity 缓存的“今天/已结束”计数与筛选跨午夜陈旧 | 已修复 |
| F5 | P1 | 日期/时区 | UTC 标记的全天事件在 `CountdownTickIndex` 和首页声音边界中使用 `DateTime.utc(...)` 计算本地日历边界，非 UTC 设备上完成边界偏移 UTC 偏移量（例如 UTC+8 早/晚 8 小时）；与 `CountdownEvent.isCompletedAt` 的字段日历语义不一致 | 已修复 |
| F6 | P1 | 跨设备同步 | Wear 同步在 controller 重载/修复回读失败（`hasReadError=true`、内存事件为空）时仍向手表发布全量删除差分，可能清空手表侧事件 | 已修复 |
| F7 | P1 | 共享契约/导入 | 导入/字段校验未执行 `countdown-event.schema.json` 的字符串约束（id≤128、title≤240、emoji 1–32、可选媒体字符串非空、里程碑 label 非空）；旧数据中 `coverImagePath/soundPath/soundName` 为空字符串时读取后再次序列化会写回 `""` 违反 schema | 已修复 |
| F8 | P1 | 媒体/主题缓存 | 背景图同扩展名替换复用固定文件名，而 `FileImage` 缓存键只含路径+scale；全屏背景与 128px 设置缩略图继续显示旧图 | 已修复 |
| F9 | P1/P2 | 编辑器/状态生命周期 | 导入事件可合法使用 0001–9999 年；编辑器日期选择器固定 `1900..2200`，编辑 2200 年以后或 1900 年以前事件时 `showDatePicker` 范围断言/初始日期越界，开始日期还可能 `lastDate < firstDate` | 已修复 |
| F10 | P2 | 无障碍 | 首次启动引导覆盖首页但未阻断下层语义树，屏幕阅读器仍能聚焦视觉上被遮挡的首页按钮/卡片 | 已修复 |

### 1.2 已观察但本轮未修改的事项（详见第 8 节）

| 编号 | 严重程度 | 事项 | 结论 |
| --- | --- | --- | --- |
| O1 | P3（观察） | v1 旧格式 journal 在“无资源且事件 JSON 与恢复前完全相同”的成功恢复残留日志时会走回滚分支并返回 `rolledBack=true` | v1 事务只涉及事件与事件引用资源；有资源时解析后路径必变化，无资源时回滚写入相同字节为安全 no-op；保持 v1 journal 字段兼容不扩展 |
| O2 | P2（边界） | `CountdownTickIndex.hasUnprocessedCompleted` 的已结清缓存只用数量判断 `completedIds.length >= _settledCompletedIdCount` | 当前应用仅有“全量恢复同时替换事件并失效排序缓存 → 新 tick index”路径；未发现无事件替换的宠物 ledger 换集合路径。已记录下一轮指纹化加固 |
| O3 | P2（边界） | v2 已提交恢复分支（journal 残留清理）不重新校验 `plannedResources` 文件存在/摘要 | 成功提交前已做完整资源/模块最终回读校验；仅“提交成功校验后、日志清理前崩掉且资源随后损坏/丢失”时不会在恢复分支报告；启动数据健康检查可发现缺失资源，不自动改数据 |
| O4 | 发布阻断 | 五平台 L2/L3/L4 与 Wear OS/HarmonyOS 真机、正式签名验收未完成 | 当前 Linux 主机无 Android SDK/模拟器、Xcode、Windows 桌面、GTK 开发环境、Wear/HarmonyOS 设备；保持“未验证/阻塞”，详见第 7 节 |

## 2. 根因分析

1. **F1 事务提交判定依据不充分**：恢复流程先写 journal 再保存事件/模块/资源；旧恢复代码把“当前事件字符串与恢复前不同”当作提交标志，但 v2 恢复可能保留相同事件而只改其他模块，且摘要曾按归档内相对路径计算，与实际持久化事件（已解析为受管路径）不一致。修复为在写 journal 前基于 `prepared.resources.expectedManagedPath` 解析出预期事件列表并计算 `newEventsDigest`；恢复时计算当前事件摘要，只有 `currentIsNew && allModulesNew` 才视为已提交，回滚条件仍按 `!currentIsPrevious` 判断。
2. **F2/F3 把“rename 成功”等同于“内容落盘正确”**：文件系统重命名只保证目录项变化，不保证临时文件写入完整或目标未被截断；旧代码在 rename 后直接删除 `.bak` 并返回成功。统一在 rename 后逐字节回读目标，失败时删除本次已替换的目标并从 `.bak` 恢复原版本，再删除临时文件。
3. **F4 列表缓存边界集合不完整**：事件状态既有 `isPast` 又有 `isToday` 两个独立维度；排序缓存只处理未来边界，遗漏“已过期但仍在今天”的定时事件到本地午夜的边界。补上该边界后缓存会在午夜失效并生成新列表 identity，首页既有 identity 缓存即可刷新。
4. **F5 日历日期被当作 UTC 瞬间**：全天语义在模型中是“写出字段的日历日期”（`isCompletedAt` 按字段比较），但 tick index/首页声音调度对带 UTC 标记的历史/导入值用 UTC 午夜比较，产生本地时区偏移。统一按 `DateTime(target.year, target.month, target.day + 1)` / `DateTime(occurrence.year, occurrence.month, occurrence.day)` 本地日历边界处理。
5. **F6 读取错误被当作“用户删除了全部事件”**：controller 读取失败时保留磁盘但内存 `_events` 清空并置 `hasReadError`；同步层只跳过 `isLoading`，于是空列表与上次同步快照差分出全量 delete。读取错误期间直接跳过发布，保留上一次成功同步状态，恢复后正常差分。
6. **F7 契约只落在 JSON Schema**：Dart 校验器只覆盖空 id/标题/颜色/日期；`fromJson` 又把空媒体字符串原样保留并在 `toJson` 输出。导入校验补齐 schema 同源字符串约束；读取端把旧数据中的空可选媒体字符串归一化为 `null`（序列化省略字段），保持旧数据可读兼容。
7. **F8 图片缓存键不含文件内容**：背景保存固定文件名导致同扩展名替换路径不变，Flutter `FileImage`/`ResizeImage` 缓存键只由路径、scale 组成，必须显式 `evict`。新增共享 `evictBackgroundImageCache`，在选新图、重置背景、切预设、完整备份恢复后调用，分别清理 1024×640 与 128×128 两个 provider key。
8. **F9 日期选择器范围假设过窄**：编辑器默认假定导入/新建日期在 1900–2200；事件模型和导入校验却支持 0001–9999。按当前 `_date` 动态扩展 `firstDate/lastDate`，开始日期对 1900 前目标扩展到公元 1 年并使用日历构造避免 DST 偏差。
9. **F10 视觉遮挡不等于语义遮挡**：`FirstRunOnboarding` 的 `Material`/`Column` 只覆盖自身绘制区域，Stack 另一兄弟节点仍在语义树中。用 `BlockSemantics` 包住引导层，阻断下层屏幕的语义焦点；实测点击原本已被拦截，回归测试同时验证点击拦截与语义隐藏。

## 3. 修改文件与具体修改内容

| 文件 | 具体修改 |
| --- | --- |
| `lib/features/countdowns/data/full_backup.dart` | v2 journal 写入前按预期受管路径解析事件并计算 `newEventsDigest`；`_recoverInterruptedImportV2` 改为摘要比对 `currentIsNew && allModulesNew` 判提交，回滚仅 `!currentIsPrevious` 恢复事件，`restoredEventCount` 使用实际当前事件数 |
| `lib/features/countdowns/data/managed_blob_store.dart` | rename 后强制回读目标字节并精确比较；失败时删除本次已替换目标、从 `.bak` 恢复上一版；新增仅用于测试的 `afterTargetReplaced` 注入点（默认 null，不改变生产行为/数据格式） |
| `lib/features/countdowns/presentation/countdown_data_transfer_dialogs.dart` | `writeCountdownExportBytes` 增加可选测试钩子 `afterTargetReplaced`，rename 后精确回读目标；失败时恢复 `.bak`（无旧文件则删除损坏新文件）并清理 `.tmp` |
| `lib/features/countdowns/application/countdown_controller.dart` | 排序缓存边界：`status.isPast && !allDay && status.isToday` 的定时事件在下一个本地午夜过期（若边界不晚于当前则当前+1μs），生成新列表 identity 使首页计数/筛选刷新 |
| `lib/features/countdowns/domain/countdown_tick_index.dart` | 全天完成边界不再区分 `isUtc`，统一按字段构造本地日历次日零点 |
| `lib/features/countdowns/presentation/countdown_home_screen.dart` | `_completionBoundaryFor` 对全天事件统一返回本地日历日期零点，去掉 UTC 偏移分支 |
| `lib/sync/wear_sync_binding.dart` | `_syncFromController` 在 `isLoading` 跳过之后增加 `if (_controller.hasReadError) return;`，读取错误期间不发布快照/删除差分 |
| `lib/features/countdowns/data/countdown_exchange.dart` | `validateEventFields` 新增 id/title/emoji runes 长度约束、emoji 非空、媒体字符串非空、里程碑 label 非空校验及中文错误文案 |
| `lib/features/countdowns/domain/countdown_event.dart` | 新增 `_readOptionalMediaString`，`fromJson` 将 `coverImagePath/soundPath/soundName` 空字符串归一化为 null，`toJson` 不再写出空字符串字段 |
| `lib/app/memory_safe_image.dart` | 新增 `evictBackgroundImageCache(path)`，按 1024×640 与 128×128 两个 `memorySafeImageProvider` 缓存键逐项 `evict` |
| `lib/app/app.dart` | 选背景保存后、重置/切预设删除旧背景后、完整备份恢复设置后调用背景缓存清理；首次启动引导外层加 `BlockSemantics` |
| `lib/features/countdowns/presentation/countdown_editor_screen.dart` | `_pickDate` 动态包含当前 `_date` 的 `firstDate/lastDate`；`_pickStartDate` 对 1900 前目标扩展下界到公元 1 年、用日历构造计算前一天并保证 `lastDate >= firstDate` |
| `docs/ARCHITECTURE_DEPENDENCIES.md` | 架构审计自动更新：新增 1 条 `app -> app` 内部 import（`memory_safe_image` 引用 `platform_file_image`），扫描 75 文件/217 imports/0 违规/2 已知循环 |

## 4. 修复前后行为对比

| 编号 | 修复前 | 修复后 |
| --- | --- | --- |
| F1 | 已提交 v2 恢复残留 journal 时，若事件列表与恢复前相同（仅宠物/设置/背景变化）会被当未提交，回滚宠物/设置/背景并删除新资源；再次恢复可能因 staging 已清理失败 | 摘要识别已提交状态，`handled=true, rolledBack=false`，宠物/设置/新事件与资源均保持；事件变化+资源恢复同样保持新事件与封面 |
| F2 | 封面/音频 rename 后即使目标字节错误也返回成功并删除 `.bak` | 回读不一致抛 `FileSystemException('封面/音频/… 写入回读校验失败。')`，恢复旧文件，清理 `.tmp`；新文件场景删除损坏目标 |
| F3 | 导出 JSON/`.cdbak` 可静默写出截断文件并提示成功 | 导出 rename 后回读失败会报错，恢复原导出文件（无旧文件则删除损坏目标），不删除 `.bak` 直到校验通过 |
| F4 | 已过期定时事件跨午夜后 `controller.events` 返回同一 list identity，首页“今天/已结束”计数和筛选保持旧值 | 午夜边界触发新列表 identity，`isToday=false`，计数/筛选刷新 |
| F5 | UTC 标记全天事件在 UTC+8 设备上 `completedCountAt` 与 `isCompletedAt` 相差 8 小时，首页声音可能在错误时间播放 | 与模型日历日期语义一致，按本地零点切换完成状态/播放提醒 |
| F6 | 存储读取失败重载后 Wear 收到全量 `delete` 操作，手表事件被清空 | 读取错误期间保留上次成功同步快照（revision/事件不变），恢复成功后仅发送变更 upsert |
| F7 | 导入可接受 129 字符 id、241 字符标题、33 字符 emoji；旧空媒体字段再次导出写出 `""` 违反 schema | 导入预览/字段校验拒绝违例并给出中文错误；空媒体字段读取归一化为 null 且不再输出，兼容旧数据 |
| F8 | 同扩展名换背景图后全屏和设置缩略图继续显示旧图 | 保存/重置/预设/恢复路径主动清除解码缓存，下一帧加载新图 |
| F9 | 打开 2300 年事件点日期按钮触发范围断言；打开 1800 年事件点开始日期按钮范围反置 | 两个日期选择器正常打开，无异常且保留远未来/远过去日期 |
| F10 | 引导打开时屏幕阅读器仍可聚焦被遮挡的首页卡片/更多按钮 | `BlockSemantics` 阻断下层语义，仅暴露引导层语义；点击仍被遮挡 |

## 5. 新增及修改的测试

本轮新增 13 项回归测试（均完整纳入全量测试集，无删除/弱化既有断言）：

| 测试文件 | 新增/修改内容 |
| --- | --- |
| `test/features/countdowns/data/full_backup_test.dart` | 新增 2 项：`v2 已提交恢复即使事件未变化也不会被恢复日志误回滚`、`v2 已提交的资源恢复在日志残留时保持新事件与资源`；`_BlockingSaveRepository` 新增 `releaseBlockedSave()` |
| `test/features/countdowns/data/cover_image_store_test.dart` | 新增 1 项：`verifies managed bytes after rename and restores the previous cover on corruption`（介质回读、旧图恢复、新图清理） |
| `test/features/countdowns/presentation/countdown_data_transfer_test.dart` | 新增 1 项：`export write verifies read-back and restores the previous file`（导出回读、旧文件恢复、新文件清理） |
| `test/features/countdowns/application/countdown_sort_cache_test.dart` | 新增 1 项：`expires the sorted cache at midnight for a past timed event still marked today` |
| `test/features/countdowns/domain/countdown_tick_index_test.dart` | 新增 1 项：`treats UTC-flagged all-day events as local calendar dates`，并把 UTC 全天事件加入原有穷举一致性用例 |
| `test/sync/wear_sync_binding_test.dart` | 新增 1 项：`read-error reload does not publish deletion ops to the wrist`；`_MemoryRepository` 增加 `failLoad` |
| `test/features/countdowns/data/countdown_exchange_test.dart` | 新增 2 项：`enforces shared schema string limits and normalizes legacy empty media fields`、`validateEventFields reports empty fields on constructed events` |
| `test/app/background_image_cache_test.dart` | 新建 1 项：`same-extension background replacement keeps the same FileImage cache key until evicted`（路径相同、key 相同、evict 清除全屏与缩略图缓存） |
| `test/features/countdowns/presentation/countdown_ui_stability_test.dart` | 新增 2 项：`editing an imported far-future event opens the target date picker`、`editing an imported far-past event opens the start date picker` |
| `test/app/first_run_onboarding_test.dart` | 新增 1 项：`onboarding overlay blocks taps to the home controls underneath`（同时验证点击拦截与 `BlockSemantics` 隐藏下层语义） |

## 6. 完整测试执行结果

执行环境：Linux 云主机 `vm`，Flutter 3.47.1 / Dart 3.13.1（Linux x64，主机时区 UTC+8），无 Android SDK/模拟器、无 Xcode/Windows/GTK 桌面环境。

| 检查项 | 命令 | 实际结果 |
| --- | --- | --- |
| 格式检查 | `dart format --output=none --set-exit-if-changed lib test tool` | `Formatted 187 files (0 changed)`，退出码 0 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | `No issues found!`，退出码 0 |
| 全量测试（含覆盖率） | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | `+659 ~1: All tests passed!`，退出码 0（共 660 项：659 通过 + 1 项 Windows-only 跳过；基线 647 项 + 本轮新增 13 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 全部通过：核心业务 1106/1210=91.40%（≥90%）；存储与文件读写 3574/4157=85.98%（≥83%）；JSON 导入导出 1723/1986=86.76%（≥84%）；全部 `lib/` 15213/17506=86.90%（≥82%） |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | `PASS shared contracts: schemas aligned, 9 valid fixtures and 8 invalid fixtures checked` |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | `PASS compat vectors (python): 15 checks` |
| 架构依赖审计 | `dart tool/audit/architecture_audit.dart` | `files=75 imports=217 violations=0 cycles=2 newCycles=0`（2 个均为既有白名单循环） |
| HarmonyOS 静态契约/设计检查 | `node harmony_app/scripts/verify_contract_logic.mjs`、`node harmony_app/scripts/verify_compat_vectors.mjs`、`node harmony_app/scripts/verify_design_tokens.mjs`、`python3 harmony_app/scripts/verify_project_layout.py` | 全部 PASS：参考契约向量、JS/ArkTS 兼容向量 16 项、89 个设计 token/4 主题、Stage 布局与 `.cdbak` 静态检查 |

## 7. 各平台构建和验证结果

验证等级严格按项目 `docs/PLATFORM_ACCEPTANCE.md` 定义：L0 静态检查与自动化测试；L1 CI 构建产物；L2 模拟器/桌面运行；L3 真机运行；L4 正式签名与发布。未实际执行的项目不标记通过。

**本轮代码提交 CI 结果（`f5967ea`）**：
- Cross-platform CI run `53058801388`：`completed / success`，8 个 job 全部 success（Dependency security audit、Format/analyze/test/coverage、iOS simulator build、Linux release build、Android release APK、Windows release build and installer、macOS release build、CI summary）：https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53058801388
- Data Contract and HarmonyOS Native CI run `53058801311`：`completed / success`：https://github.com/hailingudhhd-arch/countdown_days/actions/runs/53058801311

上述 CI 只属于 L1 构建与静态契约检查，不等于 L2/L3/L4 运行或签名验收。

| 平台/工程 | L0 静态与单测 | L1 CI 构建 | L2 模拟器/桌面 | L3 真机 | L4 签名/发布 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| Dart/Flutter 公共层（Linux 主机） | 通过（格式/分析/660 项测试/覆盖率/契约/架构） | 通过（run 53058801388：Format/analyze/test/coverage 3m29s；Dependency security audit success） | 不适用（本机无桌面会话） | 不适用 | 不适用 | 覆盖数据模型、存储、备份恢复、媒体、日期、同步、宠物、UI/无障碍、主题/响应式等单元与 Widget 测试 |
| Android | 本机无 Android SDK/JDK 工具链，未执行 | 通过（run 53058801388：Android release APK，3m46s） | 未验证 | 未验证 | 未验证（无正式 keystore） | 原生闹钟/通知/音频/导出通道仅保持源码检查与 Dart 侧测试，不宣称实机通过；Android release 在无 `key.properties` 时仍回退 debug 签名 |
| iOS | 本机无 Xcode，未执行 | 通过（run 53058801388：iOS simulator build，7m42s） | 未验证 | 未验证 | 未验证（未签名） | 仅模拟器 Debug 编译（CI），无真机/模拟器运行验收 |
| macOS | 本机无 macOS 环境，未执行 | 通过（run 53058801388：macOS release build，5m29s） | 未验证 | 未验证 | 未验证（未签名/公证） | 沙盒权限、保存面板、原生通信未实测 |
| Windows | 本机无 Windows 环境，未执行 | 通过（run 53058801388：Windows release build and installer，4m0s） | 未验证 | 未验证 | 未验证（未签名） | 窗口生命周期、托盘、安装包升级未实测；共享 DART 存储测试已在 Linux 覆盖跨平台逻辑与 `.replace.bak` 分支单测 |
| Linux 桌面 | 本机无 GTK/显示环境，未构建运行 | 通过（run 53058801388：Linux release build，1m57s） | 未验证 | 未验证 | 不适用 | 不能把 Linux 主机上的 `flutter test` 当作 Linux 桌面运行通过 |
| Wear OS 独立工程 | 共享 compat 向量（Python/JS）通过；本机无 Gradle/Android SDK，未编译 | CI 未包含 Wear 工程构建 | 未验证 | 未验证 | 未验证 | 手表同步协议、配对、离线缓存、圆屏/方屏交互未运行验证 |
| HarmonyOS 独立工程 | 4 个静态脚本通过；本机无官方 HarmonyOS SDK/Hvigor/设备 | CI Data Contract run `53058801311` success（OpenHarmony 公共 SDK 未签名预检） | 未验证 | 未验证 | 未验证（未签名） | 官方 HarmonyOS SDK 编译、HAP 签名安装、Stage 生命周期、通知/音频/折叠状态未实测；OpenHarmony 公共 SDK 预检不代表官方验收 |

## 8. 尚未解决的问题及原因

1. **O1 v1 旧 journal 相同事件恢复状态判定（P3 观察，未改代码）**：v1 旧格式不恢复宠物/设置/背景，仅恢复事件和事件引用资源；资源恢复会解析出新的受管路径从而使事件变化，只有无资源且事件完全相同的情况会回滚并返回 `rolledBack=true`，但写入的是相同字节，数据语义无损。为保持旧 journal schema 兼容不新增字段；若未来仍保留 v1 导入路径，可在下一轮做格式升级或显式 no-op 判定。
2. **O2 tick index 已结清缓存按数量判断（P2 边界，未改代码）**：当前唯一替换宠物台账的路径（完整备份恢复）紧接着会替换事件并令排序缓存失效，从而重建 tick index；未发现独立宠物恢复路径。若未来增加“只恢复宠物”入口，需在 ledger 恢复后强制重建 index 或缓存台账指纹。本轮已通过代码路径核查，无当前可复现数据丢失。
3. **O3 v2 已提交日志残留分支不复核资源摘要（P2 边界，未改代码）**：完整恢复在声明成功前已逐一回读事件、模块、资源摘要；journal 残留清理分支只负责确认提交态并清理日志。如果成功校验后进程在清理前中断且资源随后被外部损坏，恢复不会修复该资源，需依赖数据健康检查/孤儿扫描提示；下一轮可在 commit 恢复分支增加资源存在/摘要校验并报警。
4. **O4 五平台 L2/L3/L4 与 Wear/HarmonyOS 真机验证（发布阻断）**：当前环境为无 Android SDK/adb/模拟器、无 Xcode、无 Windows、无 GTK 桌面、无官方 HarmonyOS SDK、无 Wear 设备的 Linux 云主机；按附件要求不得用静态检查/CI 构建代填真机或模拟器通过。Android 正式签名仍缺真实 keystore，macOS/Windows/iOS 正式签名/公证未配置。
5. **审计深度边界**：本轮对数据模型/存储/备份恢复/媒体写入/日期时区/控制器缓存/同步/编辑器/启动引导/契约/架构依赖做了源码级检查并补回归；`countdown_home_screen.dart`、`countdown_editor_screen.dart`、`data_health_repair.dart` 等 2000+ 行巨型文件采用历史回归测试 + 定向缺陷路径审计，未声称逐行全量复审；平台原生 Kotlin/ArkTS/Kotlin Wear 工程仅做静态抽查与脚本验证，未进行平台编译和运行。

## 9. 可能存在的剩余回归风险

1. **F2/F3 写入回读新增 I/O 开销**：大封面（上限 10 MB）或大导出文件保存后会多一次完整回读，低速存储设备上 UI 保存耗时增加；当前均在异步文件操作内执行，不阻塞主线程，但需要在真机大文件导出/导入场景观察耗时。
2. **F8 缓存清除只针对两个已知 provider 尺寸**：若未来新增其他尺寸的背景缩略图或 `ImageProvider` 包装，需要同步加入 `evictBackgroundImageCache` 的尺寸列表，否则同路径替换可能局部残留旧图。
3. **F4/F5 边界测试使用主机时区 UTC+8**：已覆盖 UTC 标记与本地日界线；对夏令时切换（23/25 小时日）、`DateTime` UTC 与本地混用、系统时钟回拨的极端组合仍依赖既有日期测试与下一轮增加多时区向量（如 `TZ=America/New_York`、`Europe/Berlin` 的 CI 子任务）。
4. **F7 校验严格化与历史数据**：空媒体字符串已做读取归一化兼容，但若存在更早期版本写入的超长 id/title/emoji 或空 emoji，导入/编辑时会进入错误提示路径而非静默保存；属于契约对齐后的预期行为，但真机旧数据升级前建议用数据健康检查先扫描。
5. **F1/O3 仅覆盖逻辑崩溃路径**：Windows 文件锁、杀毒软件占用导致 rename/replace 失败、电源掉电导致文件系统元数据丢失等靠单测注入无法完全复现，仍需 Windows/Android 真机中断恢复验收。
6. **平台原生差异**：Android 闹钟/通知、HarmonyOS ReminderService、Wear 同步/缓存、iOS/macOS 音频会话与沙盒文件访问仅通过静态审查/共享契约，未在对应平台运行，不能排除平台 API 行为差异。

## 10. 下一轮稳定性改进计划

1. **P1：完成平台端到端验收补齐**：在可用真机/模拟器上按 `docs/PLATFORM_ACCEPTANCE.md` 逐项执行五平台 L2/L3/L4；优先 Android 中断恢复/通知/导出、Windows 安装升级/文件锁恢复、iOS/macOS 沙盒保存/音频会话。
2. **P1：多时区与 DST 回归**：增加 `TZ=UTC`、`America/New_York`（DST 春/秋切换日）、`Europe/Berlin` 的测试矩阵，覆盖全天 UTC 标记、排序缓存午夜边界、重复事件月末/闰年/夏令时；补充首页声音边界 widget 级验证。
3. **P2：O2/O3 加固**：为 `CountdownTickIndex` 增加已完成 ID 集合指纹（或在 PetController restore 后主动重置 index）；v2 已提交残留 journal 恢复分支校验 `plannedResources` 存在性与摘要，不匹配时保留日志并提示数据健康检查而不静默清理。
4. **P2：v1 兼容路径清理**：明确 v1 旧备份导入的长期兼容窗口；在保持旧数据可读的前提下评估统一 journal 版本或为相同事件恢复返回准确状态。
5. **P2：补充跨平台 IO/大文件测试**：为 `ManagedFileStore`、导出写入增加大文件、并发保存、低磁盘/只读目录、Windows 文件被占用等故障注入；覆盖 `storage_directory.dart`、`android_countdown_alarm_bridge.dart`、`windows_background_bridge.dart` 等低覆盖率平台 IO 文件。
6. **P3：真机性能与资源观察**：在真机测量 10 MB 封面/完整备份导出回读耗时、背景缓存清理后的解码内存峰值，并记录基准对比；继续禁止扩大产品功能范围。

---

**最终验收声明**：本轮所有已确认并修复的 10 项问题均有对应源码修改、定向回归测试和全量测试证据；全量 660 项测试（659 通过 + 1 项 Windows-only 跳过）通过，覆盖率门槛通过，共享契约与架构审计通过；未修复观察项与未验证平台已如实列出，不宣称全平台验收完成或正式发布就绪。


---

## TEST_REPORT.md

# 测试报告与质量基线

最后更新：2027-01-01（Round30 全项目缺陷修复：修复 3 项已确认缺陷——数据恢复中心保护不受支持版本的主文件/`.bak` 不被旧备份覆盖或重建、完整备份宠物模块拒绝非整数 `schemaVersion`、健康检查备份快照诊断路径指向实际快照；新增 4 项测试，覆盖 `test/features/countdowns/data/data_health_repair_test.dart`、`data_health_check_test.dart` 与 `full_backup_test.dart`。当前基线 **666 项：665 通过 + 1 项 Windows-only 跳过**，覆盖率核心 91.42%、存储 86.16%、导入导出 86.76%、整体 86.95%；详见 [Round30 报告](ENGINEERING_AUDIT_2027-01-01_ROUND30.md)。Round29 稳定性债务清理（提交 `7cc37ad`，本地 662 项，远端 Cross-platform CI run `53070290201` 与 Data Contract CI run `53070290136` 均 success）见 [Round29 报告](ENGINEERING_AUDIT_2027-01-01_ROUND29.md)；Round28 缺陷清理（提交 `f5967ea`，本地 660 项）见 [Round28 报告](ENGINEERING_AUDIT_2027-01-01_ROUND28.md)；Round27 P0-2 见 [Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)，Round26 P0-1 见 [Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)，Round25 48 项全仓审计见 [Round25 报告](ENGINEERING_AUDIT_2026-12-31_ROUND25.md)；O1 与 P0-3/P1/P2 尚未整改，五平台真机/签名未验证，正式 RC 仍 No-Go）。
本文件是当前测试数量、跳过项、覆盖率与兼容检查的唯一汇总入口；README、CONTRIBUTING、DEVELOPMENT、RELEASE_CHECKLIST 中的当前状态以本文件为准，历史轮次报告中的数字保留为历史记录，不再当作当前基线。

## 1. 本轮实际运行结果（Linux 主机 `vm`）

环境：Linux x64 云主机，Flutter `3.47.1` / Dart `3.13.1`；无 Android SDK/adb/模拟器/JDK 17、无 Xcode/Windows、缺 `clang++`/GTK3。以下均为主机 L0 证据，不代表真机运行。Round24 提交 `8b83bd6` 的 Cross-platform CI run `52963378084` **8/8 success**、Data Contract CI run `52963378042` **success**；Round25 审计提交 `b55d464` 首次 macOS job 因 CocoaPods CDN DNS 环境失败、重跑 attempt 2 后 8/8 success，Data Contract CI run `52977821451` success（详见 [Round25 报告](ENGINEERING_AUDIT_2026-12-31_ROUND25.md)）；Round26 代码提交 `da51b6d` 的远端 CI 结果见 [Round26 报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)，Round27 代码提交 `1552db5` 的远端 CI 结果见 [Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)。这些仅代表对应提交的 L1 构建与静态契约检查，不等于设备运行验收。本表以 Round27 本地实测复验为准。

| 检查 | 命令 | 结果 |
|---|---|---|
| 格式 | `dart format lib test tool`（本地）；CI `--output=none --set-exit-if-changed` | 通过，187 个文件 0 改动 |
| 静态分析 | `flutter analyze --no-pub --fatal-infos --fatal-warnings` | 通过，0 问题 |
| 单元/组件测试 | `flutter test --no-pub --coverage --coverage-path=coverage/lcov.info --timeout 5m` | **666 项：665 通过，1 项跳过**（基线 662 项 + Round30 新增 4 项） |
| 覆盖率门槛 | `dart tool/coverage_report.dart --enforce` | 通过 |
| 架构审计 | `dart tool/audit/architecture_audit.dart` | 75 文件、217 内部 import、0 分层违规、2 个已知循环、0 新增循环 |
| 共享契约 | `python3 shared_contracts/scripts/verify_contracts.py` | PASS，9 合法 / 8 非法 fixture |
| 兼容向量（Python） | `python3 shared_contracts/scripts/verify_compat_vectors.py` | PASS，15 checks |
| 兼容向量（JS/ArkTS） | `node harmony_app/scripts/verify_compat_vectors.mjs` | PASS，16 checks |
| 兼容向量（Dart） | `flutter test --no-pub test/contracts` | 本轮全量测试中包含并通过 |
| Harmony 契约逻辑 / 设计 Token / 布局静态检查 | `node harmony_app/scripts/verify_contract_logic.mjs`、`verify_design_tokens.mjs`、`python3 harmony_app/scripts/verify_project_layout.py` | PASS（89 数值 Token、4 主题） |
| 兼容实验室 | `python3 tool/compat/run_compat_lab.py` | 4/4 语言侧 PASS；Kotlin 侧 `not-run` |
| 运行时证据校验 | `python3 tool/verification/runtime_evidence.py docs/evidence/runtime/host-vm-2026-12-30/manifest.json` | PASS，`{'blocked': 5}` |
| 50k 回归门槛 | `dart tool/benchmarks/check_regression.dart --current build/benchmarks_round14/core --baseline tool/benchmarks/baselines/round10_baseline.json --output build/benchmarks_round14/core/regression_gate.md` | 沿用 Round14 同主机基线 38/38；Round20 未改事件排序/存储/首页热路径，未重跑 50k 采样 |

> 覆盖率与平台运行限制：覆盖率是 Flutter 主机行覆盖率；平台专用文件在 Linux 主机无法被真实执行，因而文件覆盖率低不等于对应平台逻辑已验收。五平台构建与真机运行不因本表主机测试通过而自动通过。

Round25 审计复验（2026-12-31）：未新增/删除测试，全量 622 项（621 通过 + 1 跳过）；`verify_contracts.py` 9 valid/8 invalid、`verify_compat_vectors.py` 15 checks、架构审计 0 违规；审计提交 `b55d464` 的 Cross-platform CI run `52977821506` 重跑 attempt 2 后 8/8 success、Data Contract CI run `52977821451` success。

Round26 P0-1 复验（2026-12-31，提交 `da51b6d`）：新增 12 项数据恢复专项测试（全量 622 → **634**：633 通过 + 1 Windows-only 跳过），既有数据健康修复 14 项与修复 UI 4 项测试无回归；格式 185 文件 0 改动、静态分析 0 问题、覆盖率四项较 Round25 均上升、契约 9 valid/8 invalid 与 15 checks 通过、架构 75 文件/216 imports/0 违规/2 已知循环/0 新增循环；逐项证据、快照/提交点/恢复流程与未完成边界见 [Round26 P0-1 整改报告](ENGINEERING_AUDIT_2026-12-31_ROUND26.md)。

Round27 P0-2 复验（2027-01-01，提交 `1552db5`）：新增 13 项存储一致性测试（全量 634 → **647**：646 通过 + 1 Windows-only 跳过），定向测试 52 + 40 + 68 项等全部通过；格式 186 文件 0 改动、静态分析 0 问题、覆盖率四项较 Round26 均上升、契约 9 valid/8 invalid 与 15 checks 通过、架构 75 文件/216 imports/0 违规/2 已知循环/0 新增循环；远端 Cross-platform CI run `53006367519` 8/8 success（quality 日志 `646 passed + 1 skipped`、覆盖率门槛通过，CI 报告全部 `lib/` 15120/17430 = 86.75%，与本地差 1 行为平台条件行差异）、Data Contract CI run `53006367563` success；逐项证据见 [Round27 P0-2 整改报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md) 与 [存储一致性](STORAGE_CONSISTENCY.md)。

Round28 缺陷清理复验（2027-01-01，代码提交 `f5967ea`）：修复 F1–F10 共 10 项（v2 恢复提交判定、媒体与导出写入回读恢复、跨午夜排序缓存、UTC 全天事件本地日历边界、读取错误期间 Wear 同步、共享 schema 字符串约束与旧空媒体字段归一化、背景图缓存清除、日期选择器范围、引导层语义阻断），新增 13 项测试，本地全量 660 项（659 通过 + 1 Windows-only 跳过）；远端 Cross-platform CI run `53058801388` 8/8 success、Data Contract CI run `53058801311` success；详见 [Round28 报告](ENGINEERING_AUDIT_2027-01-01_ROUND28.md)。

Round29 稳定性债务清理复验（2027-01-01，代码提交 `7cc37ad`）：复核 Round25 P0 数据恢复（修复安全/数据健康修复/存储一致性合并专项 33 项通过）；修复 D1（tick 索引已结清缓存绑定台账实例）与 D2（v2 已提交恢复校验受管资源存在与摘要，异常时保留日志与暂存）；新增 2 项测试（全量 660 → **662**：661 通过 + 1 Windows-only 跳过）；格式 187 文件 0 改动、静态分析 0 问题、契约 9 valid/8 invalid 与 15 checks、架构 75 文件/217 imports/0 违规/2 既有循环/0 新增循环；提交后续已推送远端，Cross-platform CI run `53070290201` success、Data Contract and HarmonyOS Native CI run `53070290136` success；详见 [Round29 报告](ENGINEERING_AUDIT_2027-01-01_ROUND29.md)。

Round30 全项目缺陷修复复验（2027-01-01，代码提交 `e765086`）：修复 D1（数据恢复中心保护不受支持版本的主文件/`.bak`，健康报告不可自动修复、计划为空且显式恢复源被拒绝）、D2（完整备份宠物模块拒绝非整数 `schemaVersion`）、D3（备份快照诊断 `filePath` 指向实际快照）；新增 4 项测试（全量 662 → **666**：665 通过 + 1 Windows-only 跳过）；目标测试 67 项、关联回归 69 项通过；格式 187 文件 0 改动、静态分析 0 问题、覆盖率核心 91.42%/存储 86.16%/导入导出 86.76%/整体 86.95%、契约 9 valid/8 invalid 与 15 checks、架构 75 文件/217 imports/0 违规/2 既有循环/0 新增循环；远端 Cross-platform CI run `53072354025` 8/8 success、Data Contract and HarmonyOS Native CI run `53072354097` success（L1）；详见 [Round30 报告](ENGINEERING_AUDIT_2027-01-01_ROUND30.md)。

## 2. 覆盖率明细

| 分组 | 已覆盖 / 总行数 | 行覆盖率 | 最低要求 | 结果 |
|---|---:|---:|---:|---|
| 核心业务（领域模型 + 控制器） | 1108 / 1212 | 91.42% | 90% | 通过 |
| 存储与文件读写 | 3588 / 4171 | 86.02% | 83% | 通过 |
| JSON 导入导出链路 | 1723 / 1986 | 86.76% | 84% | 通过 |
| 全部 `lib/` 代码 | 15230 / 17522 | 86.92% | 82% | 通过 |

Round30 修改/新增关注文件：`lib/features/countdowns/data/data_health_check.dart`、`lib/features/countdowns/data/data_health_repair.dart`、`lib/features/countdowns/data/full_backup.dart`，新增 `test/features/countdowns/data/data_health_repair_test.dart` 2 项、`data_health_check_test.dart` 1 项与 `full_backup_test.dart` 1 项。Round29 修改/新增关注文件：`lib/features/countdowns/domain/countdown_tick_index.dart`、`lib/features/countdowns/data/full_backup.dart`、`lib/features/countdowns/data/data_health_check.dart`（仅文案），新增 `test/features/countdowns/domain/countdown_tick_index_test.dart` 1 项与 `test/features/countdowns/data/full_backup_test.dart` 1 项。Round27 存储一致性关注文件见 [Round27 报告](ENGINEERING_AUDIT_2027-01-01_ROUND27.md)，Round28 关注文件见 [Round28 报告](ENGINEERING_AUDIT_2027-01-01_ROUND28.md)。完整逐文件表由 `dart tool/coverage_report.dart` 生成。

## 3. 跳过项清单（唯一长期跳过）

| 测试 | 位置 | 适用平台 | 原因 | 重新启用条件 |
|---|---|---|---|---|
| “Windows low-memory mode defaults on and Impeller remains a restart choice” | `test/app_test.dart`（`skip: !Platform.isWindows`） | Windows 桌面 | 用例依赖 Windows 低内存模式/Impeller 默认值分支；Linux 主机按非 Windows 分支运行会得到不同默认值 | 在 Windows runner 执行该测试文件，或在 CI 增加 Windows 测试任务；在此之前不得把它计为通过 |
| 基准脚本（`tool/benchmarks/**`） | 位于 `tool/`，不在 `test/` | 主机 | 按需性能采样，不进入常规全量测试，避免耗时与阈值波动阻断功能回归 | 由性能专项手动/独立任务执行并归档结果 |
| Kotlin / Wear JVM 单测源码 | `wear_app/app/src/test/**` | Android/JDK17 | 当前 Linux 主机无 JDK 17 / Android SDK / 模拟器，`run_compat_lab.py` 标为 `not-run` | 在带 JDK17 + Android SDK 的构建环境执行 Gradle 测试与模拟器验收 |

Round27 新增 13 项通过测试（全量 634 → **647**；646 通过 + 1 Windows-only 跳过）：`storage_consistency_test.dart` 7 项（未知字段拒绝与导入预览、未来版本主文件 fail-closed、未来备份/临时阻止保存、未来主文件不被有效 `.tmp` 提升、临时回读失败保留主/备、改名后回读失败归档并恢复上一版）、宠物仓库 +2 项（未来主文件 fail-closed、未来备份/临时阻止保存）、玻璃设置 +2 项（未来版本写入拒绝、连续损坏分别归档 `.corrupt`/`.corrupt.1`）、背景仓库 +2 项（同长度篡改临时文件被逐字节校验拦截、目标回读失败从备份恢复）。Round26 新增 12 项通过测试（全量 622 → **634**；633 通过 + 1 Windows-only 跳过）：独立数据恢复安全专项测试，覆盖快照失败零修改、快照内容/SHA 校验、步骤后崩溃回滚、临时来源恢复、提交点后不回滚、历史写入失败收尾、快照篡改/外部新内容拒绝覆盖、固定时钟快照轮转与控制器启动自动恢复/只读保护。Round24 新增 2 项通过测试（全量 620 → **622**；621 通过 + 1 Windows-only 跳过）：`test/tooling_config_test.dart` 新增 CI #46 配置守卫（macOS/iOS 固定 `macos-15-intel`、45 分钟超时、禁止 `continue-on-error`、summary `if: always()` 且 needs 全部 7 个 job）与文档测试基线守卫（README/ROADMAP/TEST_REPORT 当前基线互相一致）。Round23 为纯文档更新，测试数量保持 620 项；Round22 未新增或跳过测试，测试数量保持 620 项；删除了针对旧可选曲目的动态分支，选择器目录断言固定为 1 项示例提示音。Round21 新增 2 项通过测试（全量 618 → **620**；619 通过 + 1 Windows-only 跳过）：手机 36 条事件列表滚动中段、键盘 `viewInsets.bottom=320` 的编辑页 Golden。Round20 新增 13 项通过测试（全量 605 → **618**；617 通过 + 1 Windows-only 跳过），无新增跳过：`.cdbak` 符号链接拒绝与多条目累计声明解压大小超限 2 项；恢复源选择服务集成测试 2 项（历史快照选源恢复且快照只读、越界路径拒绝）、选源文件变更后拒绝旧计划 1 项、恢复源选择对话框 UI 1 项；Golden 基线新增 7 张（月历、编辑页、数据概览、宠物面板、海洋主题、落日主题、减少动画首页）。Round16 新增 11 项（594 → 605）、第十五轮 3 项（591 → 594）与第十四轮 16 项（575 → 591）保留记录。

## 4. 本轮测试质量落点

- **Round27 P0-2 存储一致性**：事件库/事件/里程碑拒绝 JSON Schema 未声明的未知字段，导入预览与完整备份校验给出中文错误；事件/宠物/设置存储未来 `schemaVersion` 统一 fail-closed（不回退旧备份、不覆盖/不归档、不提升 `.tmp`）；事件与宠物写后精确回读、改名后失败归档损坏主文件并从备份恢复；背景图临时/目标逐字节校验及备份恢复；完整备份导入 journal v1/v2 清理 stale `.tmp` 并回读；玻璃设置损坏连续归档使用 `.corrupt`/`.corrupt.1`；新增 13 项测试。
- **Round26 P0-1 数据恢复与事务安全**：恢复前独立安全快照（`backups/repair-snapshots/`，含原主文件与提升 `.tmp` 来源字节，写入后回读校验 SHA-256）；journal v2 提交点（验证通过后先持久化 committed，再写历史/清日志）；未提交中断启动自动回滚、已提交中断只归档不回滚；快照或日志损坏让恢复抛错并保留现场且暂停编辑；POSIX rename 原子覆盖不再先删后改名，Windows fallback 使用 `.replace.bak`；新增 `data_recovery_safety_test.dart` 12 项。
- **Round22 早期内置曲库彻底清理**：`bundled_sound_catalog.dart` 仅保留自著 CC0 `sample_chime.wav`；移除最后一个可选旧曲目条目、`.gitignore` 旧 `.ogg` 规则及全仓库文档/脚本/PDF 中旧曲库数量与曲目名引用；资源目录仅 `.gitkeep` 与 `sample_chime.wav`，本地音频导入与静音降级路径保留。
- **Round21 Golden 补充**：新增手机大量事件列表（36 条事件、固定排序、滚动 520 px 后中段）与键盘弹出编辑页（`viewInsets.bottom=320`）两张主机测试渲染器基线，覆盖列表密度、滚动截断与键盘约束布局；不代表真机输入法与软键盘像素。
- **Round20 `.cdbak` 预检补强**：`ZipDirectory.read()` 之后、真正解压前遍历全部非目录条目累加声明解压大小，超过 512 MiB 立即拒绝；显式拒绝 Unix 符号链接条目；原有逐条解压后累计检查、中央目录越界/过大/条目数不符/ZIP64、5000 条目上限、截断/随机字节/重复条目、CRC、路径穿越继续通过。
- **Round20 恢复源选择**：健康检查报告新增“选择恢复源”，只读罗列有效 `.tmp`、`.bak` 与 `backups/*.json` 历史快照（排除事务/修复日志）；选源后生成 `restore-primary-from-selected-source` 计划，要求在 workspace 内且仅匹配受管路径，执行前重新探测并校验 SHA-256，变化则报 `DataHealthRepairStalePlanException`；执行后归档 `.corrupt`、不修改或删除所选快照，失败回滚并自动复验。
- **Round20 Golden 扩展**：由 7 张扩展到 14 张，新增手机月历、独立编辑页、数据概览面板、宠物面板、海洋主题、落日主题与系统减少动画首页；均为主机测试渲染器基线，不代表真机像素或帧率。

- **Round16 首次启动与删除撤销**：三页引导可跳过、带语义标签与减少动画跳页；完成状态写入 `glass-settings.v1.json`，Android 通知权限延后到引导完成后；删除撤销保存受管媒体字节，提示条关闭/新删除/导入/完整恢复使令牌失效，撤销保存失败回滚恢复媒体并保留重试。
- **Round16 错误反馈**：`AppErrorFeedback` 将校验失败、只读保护、不支持媒体撤销与未知错误映射为稳定错误码与文案，首页变更失败未知错误提供“重试”入口。
- **Round15 ZIP 中央目录预检**：在解析中央目录前读取 EOCD 并校验中央目录大小/偏移/条目数上限、分卷与 ZIP64 特例；越界、过大、声明条目不符或 ZIP64 包在 `ZipDirectory.read()` 前即被拒绝，不进入全量条目对象分配。
- **Round15 发布物清单**：`buildReleaseManifest` 生成 release-manifest.json，校验 tag/commit/版本/工具链/锁文件摘要/测试报告摘要/CI run 链接与五类资产平台/架构/字节数/SHA-256，忽略 `SHA256SUMS.txt` 与清单自身；`.github/workflows/release.yml` 已接入发布清单生成与 `SHA256SUMS.txt` 摘要追加；`.github/workflows/data-contract.yml` 已启用，`test/tooling_config_test.dart` 同时断言两条 workflow 的关键步骤、固定 action SHA 与官方设备包名；实际标签发布尚未触发。
- **Round15 身份与版本一致性**：HarmonyOS `bundleName/versionName/versionCode` 纳入 `release_check.dart`、项目静态检查与 `tooling_config_test.dart`，与根 `pubspec.yaml` 的 `0.1.2+3` 对齐；README/DEVELOPMENT/ARCHITECTURE/PRIVACY 清除过时的移动端导出与内置音频描述，旧审计文档标注历史快照。
- **ZIP 解压故障注入**：截断包、随机字节、重复条目、超过 5000 条目、单文件声明超限全部明确拒绝；既有 CRC、路径穿越、符号链接、假解压大小、导入中断恢复继续通过。
- **导入事务**：事务日志写入失败不改旧数据/资源/暂存；提交后回读不一致会回滚事件、资源与 v2 宠物/设置/背景；既有提交前失败、清理失败警告与异常退出恢复继续通过。
- **事件缓存一致性**：时钟回拨、跨日、时区/UTC 签名变化均触发重算；热缓存复用仍保留。
- **设置与背景恢复**：schemaVersion 1 旧设置保存升级为 2 且保留字段；背景主文件缺失/为空从 `.bak` 恢复；主备均缺失时启动清除失效偏好；写入失败保留当前图与备份。
- **升级兼容性**：旧版本安装（事件 schema v1、设置 schema v1、背景/封面/音频、旧 v1 `.cdbak`）升级到新版本后逐项保留；升级后导出 v2 完整备份并在干净环境恢复成功。
- **移动端导出**：Android 系统保存面板（`ACTION_CREATE_DOCUMENT`）与 iOS `UIDocumentPickerViewController` 通道已实现；Dart 参数/取消/错误/文案通过测试，旧原生壳回退私有目录；真机与模拟器尚未验证。
- **性能门禁**：Round14 四档基准归档 `docs/benchmarks/round14/`，50k 回归对比 Round10 基线 38/38 通过；首次运行宿主机基础 RSS 漂移与重跑通过在报告第 6 节披露，不隐藏；50k 备份导入约 15 s 仍为发布前观察项。

## 5. 性能与资源基线（主机侧，非真机）

- 四档完整矩阵：`docs/benchmarks/round14/{memory_curve,backup_roundtrip,event_stress_benchmark,widget_stress_benchmark}.{md,json}`。
- 50k 回归门槛：`docs/benchmarks/round14/regression_gate.md`，38 项检查全部通过（对比 Round10 基线；不同主机绝对耗时仅作同环境对照）。
- 50k 关键值：事件编码 1149.9 ms、解码 1357.2 ms、保存 1984.7 ms、加载 1671.2 ms、控制器初始化 1665.2 ms；Widget 冷/热首帧 2929.4/1173.0 ms、搜索 745.6 ms（重建 2033 Element）、冷/热首页 RSS 260.4/288.1 MB。
- 50k 完整备份往返：导出 2026.9 ms、导入 15329.2 ms（无媒体），导入耗时较 Round13 复测值上升，未改主链路，列发布前持续观察/优化项，不宣称通过历史目标。

## 6. 未验证与阻塞范围（不得误写为通过）

1. **移动端导出真机/模拟器**：Android 系统保存面板与 iOS 文件保存面板未实机点按；只完成 Dart 测试与远端 CI 构建。
2. **五平台真实运行**（Windows / Android / iOS / macOS / Linux L2/L3/L4）：当前仅 Linux 主机测试与 GitHub Actions L1 构建，`docs/evidence/runtime/host-vm-2026-12-30/manifest.json` 五个平台均 `blocked`。
3. **Wear OS**：只有源码与测试向量，未 Gradle 编译、未模拟器安装/运行、未表冠/触摸/配对同步实测。
4. **HarmonyOS**：只有 OpenHarmony 5.0.3.135 公共 SDK 未签名 HAP 预检；官方 SDK 编译、HAP 签名安装、Stage 生命周期、通知、AVPlayer 音频焦点、折叠与 `.cdbak` 真机执行仍阻塞。
5. **真机内存分项**：PSS / Dart Heap / Native Heap 仍需真机或 VM Service；主机诊断中心标 `host-rss-only`，不冒充分项。
6. **无障碍真机**：VoiceOver/TalkBack 读屏、系统字体 1.3 倍以上全页面、键盘全程、高对比、减少动画与低端设备帧率/功耗未执行；现有语义埋点与布局测试仅属于主机 L0。
7. **产品性能**：50k 完整备份导入仍明显慢；Round14 复测约 15.3 s，后续需定位 ZIP/校验/写盘占比并评估后台 isolate/分阶段进度反馈。

## 7. 历史轮次记录索引

当前基线为 **666 项（665 通过 + 1 跳过）** 与上述覆盖率；此前 Round29 为 662（661+1）、Round28 为 660（659+1）、Round27 为 647（646+1）、Round26 为 634（633+1）、Round25 为 622（621+1）、Round22–23 为 620（619+1）、Round20 为 618（617+1）、Round16–19 为 605（604+1）、Round15 为 594（593+1）、Round14 为 591（590+1）、Round13 为 575（574+1）、Round12 为 567（566+1）、Round11 为 558（557+1）、Round10 为 520（519+1）。历史数字仅代表对应提交；若与旧文档冲突，以本文件和对应提交的 `git log` / CI artifact 为准。

