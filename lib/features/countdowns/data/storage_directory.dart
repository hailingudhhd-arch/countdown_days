import 'package:countdown_days/platform/platform_io.dart';
import 'package:flutter/services.dart';

const _storageChannel = MethodChannel('countdown_days/storage');

Future<Directory> getCountdownApplicationSupportDirectory() async {
  if (Platform.isAndroid) {
    final path = await _storageChannel.invokeMethod<String>(
      'getApplicationSupportDirectory',
    );
    if (path == null || path.isEmpty) {
      throw StateError('Android did not provide an application data path.');
    }
    return Directory(path);
  }

  final environment = Platform.environment;
  if (Platform.isWindows) {
    final path = environment['LOCALAPPDATA'] ?? environment['APPDATA'];
    return Directory(_requiredPath(path, 'Windows application data'));
  }
  if (Platform.isMacOS || Platform.isIOS) {
    final home = _requiredPath(environment['HOME'], 'Apple home directory');
    return Directory(
      '$home${Platform.pathSeparator}Library'
      '${Platform.pathSeparator}Application Support',
    );
  }
  if (Platform.isLinux) {
    final xdgDataHome = environment['XDG_DATA_HOME'];
    if (xdgDataHome != null && xdgDataHome.isNotEmpty) {
      return Directory(xdgDataHome);
    }
    final home = _requiredPath(environment['HOME'], 'Linux home directory');
    return Directory(
      '$home${Platform.pathSeparator}.local'
      '${Platform.pathSeparator}share',
    );
  }

  throw UnsupportedError(
    'Countdown storage is not configured for ${Platform.operatingSystem}.',
  );
}

String _requiredPath(String? path, String description) {
  if (path == null || path.isEmpty) {
    throw StateError('$description is unavailable.');
  }
  return path;
}
