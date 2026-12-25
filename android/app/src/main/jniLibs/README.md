# Android media runtime

This directory holds a recovery copy of the previous Android libmpv runtime.
The current APK uses Android's framework `MediaPlayer` and excludes these files
through `android/app/build.gradle.kts`, so they add neither APK size nor runtime
memory. They remain available only for an explicit future rollback.

- Runtime source: `media_kit_libs_android_audio 1.3.8`
- Upstream libmpv build: `libmpv-android-audio-build v1.1.8`
- Architectures: `arm64-v8a`, `armeabi-v7a`, `x86_64`
- Files: `libmpv.so`, `libmediakitandroidhelper.so`

These exact libraries were recovered from the last locally verified APK made
by this project. The no-download plugin override prevents Gradle from contacting
GitHub; desktop targets retain the normal `media_kit_libs_audio` dependencies.
