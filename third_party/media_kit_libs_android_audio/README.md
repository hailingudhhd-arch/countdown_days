# Offline Android media adapter

`media_kit_libs_audio` is retained for Windows, macOS, Linux, and iOS. Its
upstream Android package downloads libmpv from GitHub during Gradle
configuration, which makes clean APK builds depend on the network.

The countdown app uses Android's framework `MediaPlayer` through
`countdown_days/android_audio`, so this package only preserves Flutter plugin
registration and intentionally contains no Android native binary.
