import 'package:countdown_days/app/launch_at_startup_service_io.dart'
    as platform;

/// Provides the Windows per-user startup entry used by the settings screen.
abstract interface class LaunchAtStartupService {
  bool get isSupported;

  Future<bool> isEnabled();

  Future<void> setEnabled(bool enabled);
}

class SystemLaunchAtStartupService implements LaunchAtStartupService {
  SystemLaunchAtStartupService({String appName = '倒数日', String? executablePath})
    : _delegate = platform.SystemLaunchAtStartupDelegate(
        appName: appName,
        executablePath: executablePath,
      );

  final platform.SystemLaunchAtStartupDelegate _delegate;

  @override
  bool get isSupported => _delegate.isSupported;

  @override
  Future<bool> isEnabled() => _delegate.isEnabled();

  @override
  Future<void> setEnabled(bool enabled) => _delegate.setEnabled(enabled);
}

class MemoryLaunchAtStartupService implements LaunchAtStartupService {
  MemoryLaunchAtStartupService({
    this.isSupported = true,
    bool initialEnabled = false,
  }) : _isEnabled = initialEnabled;

  @override
  final bool isSupported;

  bool _isEnabled;

  @override
  Future<bool> isEnabled() async => _isEnabled;

  @override
  Future<void> setEnabled(bool enabled) async {
    if (isSupported) {
      _isEnabled = enabled;
    }
  }
}
