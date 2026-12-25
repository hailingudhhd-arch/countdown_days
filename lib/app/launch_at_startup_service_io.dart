import 'dart:io';

import 'package:launch_at_startup/launch_at_startup.dart';

class SystemLaunchAtStartupDelegate {
  SystemLaunchAtStartupDelegate({required this.appName, this.executablePath});

  final String appName;
  final String? executablePath;
  bool _isConfigured = false;

  bool get isSupported => Platform.isWindows;

  Future<bool> isEnabled() async {
    if (!isSupported) {
      return false;
    }
    _setup();
    return launchAtStartup.isEnabled();
  }

  Future<void> setEnabled(bool enabled) async {
    if (!isSupported) {
      return;
    }
    _setup();
    if (enabled) {
      await launchAtStartup.enable();
    } else {
      await launchAtStartup.disable();
    }
  }

  void _setup() {
    if (_isConfigured) {
      return;
    }
    launchAtStartup.setup(
      appName: appName,
      appPath: '"${executablePath ?? Platform.resolvedExecutable}"',
    );
    _isConfigured = true;
  }
}
