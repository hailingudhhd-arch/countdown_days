import 'dart:async';

import 'package:countdown_days/platform/platform_io.dart';
import 'package:flutter/services.dart';

/// Receives the native Windows runner's hide-to-tray signal.
///
/// Keeping this tiny bridge in the app avoids a desktop-plugin dependency for
/// one lifecycle event and lets the background path release resources before
/// the window becomes invisible.
class WindowsBackgroundBridge {
  WindowsBackgroundBridge._();

  static const _channel = MethodChannel('countdown_days/window');

  static void initialize({
    required FutureOr<void> Function() onWindowHidden,
    FutureOr<void> Function()? onRenderStateChanged,
  }) {
    if (!Platform.isWindows) {
      return;
    }
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'hidden') {
        await onWindowHidden();
      } else if (call.method == 'renderStateChanged') {
        await onRenderStateChanged?.call();
      }
    });
  }

  static Future<WindowsDwmState?> loadDwmState() async {
    if (!Platform.isWindows) {
      return null;
    }
    try {
      final values = await _channel.invokeMapMethod<Object?, Object?>(
        'dwmDiagnostics',
      );
      return values == null ? null : WindowsDwmState.fromMap(values);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}

class WindowsDwmState {
  const WindowsDwmState({
    required this.backdropHresult,
    required this.backdropReadHresult,
    required this.frameHresult,
    required this.redirectionAlphaHresult,
    required this.nativeBackdropActive,
    this.impellerActive,
    this.legacyIntelCompatibility = false,
  });

  factory WindowsDwmState.fromMap(Map<Object?, Object?> values) {
    int integer(String key) => values[key] as int? ?? -1;
    return WindowsDwmState(
      backdropHresult: integer('backdropHresult'),
      backdropReadHresult: integer('backdropReadHresult'),
      frameHresult: integer('frameHresult'),
      redirectionAlphaHresult: integer('redirectionAlphaHresult'),
      nativeBackdropActive: values['nativeBackdropActive'] as bool? ?? false,
      impellerActive: values['impellerActive'] as bool?,
      legacyIntelCompatibility:
          values['legacyIntelCompatibility'] as bool? ?? false,
    );
  }

  final int backdropHresult;
  final int backdropReadHresult;
  final int frameHresult;
  final int redirectionAlphaHresult;
  final bool nativeBackdropActive;
  // Null for an older runner: never infer the backend from a shader flag.
  final bool? impellerActive;
  final bool legacyIntelCompatibility;

  String get failureSummary {
    String hex(int value) =>
        '0x${value.toUnsigned(32).toRadixString(16).padLeft(8, '0')}';
    return 'backdrop=${hex(backdropHresult)}, '
        'read=${hex(backdropReadHresult)}, frame=${hex(frameHresult)}, '
        'redirectionAlpha=${hex(redirectionAlphaHresult)}';
  }
}
