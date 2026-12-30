import 'package:flutter/services.dart';

const MethodChannel countdownMobileExportChannel = MethodChannel(
  'countdown_days/export',
);

/// Marker returned by the iOS document picker after the system confirms the
/// export. The picker does not expose one canonical destination path.
const String countdownMobileExportedToFilesLabel = '系统“文件”应用';

/// Opens the native save panel on Android/iOS and returns a destination URI,
/// a platform marker, or `null` when the user cancels.
Future<String?> saveCountdownMobileExportFile({
  required String suggestedName,
  required Uint8List bytes,
  required String mimeType,
}) async {
  final name = suggestedName.trim();
  if (name.isEmpty) {
    throw ArgumentError.value(
      suggestedName,
      'suggestedName',
      'Export file name cannot be empty.',
    );
  }
  return countdownMobileExportChannel.invokeMethod<String>(
    'saveFile',
    <String, Object>{
      'suggestedName': name,
      'bytes': bytes,
      'mimeType': mimeType,
    },
  );
}

/// Converts platform-specific destinations into a short user-facing label
/// while preserving real filesystem paths on desktop and in tests.
String describeCountdownExportLocation(String path) {
  if (path == countdownMobileExportedToFilesLabel) {
    return '系统“文件”应用所选位置';
  }
  if (path.startsWith('content://')) {
    return '系统文件选择器所选位置';
  }
  return path;
}
