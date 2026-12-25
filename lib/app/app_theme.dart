import 'package:countdown_days/app/glass_motion.dart';
import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';

final ColorScheme _glassColorScheme = ColorScheme.fromSeed(
  seedColor: const Color(0xFF65558F),
);

/// Built once per process. [MaterialApp] is rebuilt for every glass-slider
/// drag tick and background change; constructing [ColorScheme.fromSeed] and a
/// full [ThemeData] on each of those rebuilds was pure UI-thread overhead.
final ThemeData glassAppTheme = ThemeData(
  pageTransitionsTheme: const PageTransitionsTheme(
    builders: {
      TargetPlatform.windows: GlassPageTransitionsBuilder(),
      TargetPlatform.linux: GlassPageTransitionsBuilder(),
      TargetPlatform.fuchsia: GlassPageTransitionsBuilder(),
      // 保留手机系统的预测返回和 iOS 侧滑返回手势。
      TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
      TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      TargetPlatform.macOS: CupertinoPageTransitionsBuilder(),
    },
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    surfaceTintColor: Colors.transparent,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: Colors.transparent,
    modalBackgroundColor: Colors.transparent,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
    ),
  ),
  cardTheme: const CardThemeData(
    color: Colors.transparent,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(24)),
    ),
  ),
  colorScheme: _glassColorScheme,
  dialogTheme: const DialogThemeData(
    backgroundColor: Colors.transparent,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(28)),
    ),
  ),
  filledButtonTheme: FilledButtonThemeData(
    style: FilledButton.styleFrom(
      backgroundColor: Colors.transparent,
      foregroundColor: _glassColorScheme.onSurface,
      disabledBackgroundColor: Colors.transparent,
      side: BorderSide.none,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
  ),
  iconButtonTheme: IconButtonThemeData(
    style: IconButton.styleFrom(
      backgroundColor: Colors.transparent,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
    ),
  ),
  floatingActionButtonTheme: FloatingActionButtonThemeData(
    backgroundColor: Colors.transparent,
    foregroundColor: _glassColorScheme.onSurface,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
  ),
  inputDecorationTheme: InputDecorationTheme(
    border: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(999)),
      borderSide: BorderSide.none,
    ),
    enabledBorder: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(999)),
      borderSide: BorderSide.none,
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(999),
      borderSide: BorderSide(
        color: _glassColorScheme.primary.withValues(alpha: 0.32),
        width: 0.75,
      ),
    ),
    filled: true,
    fillColor: Colors.transparent,
  ),
  listTileTheme: const ListTileThemeData(
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(18)),
    ),
  ),
  popupMenuTheme: const PopupMenuThemeData(
    color: Colors.transparent,
    elevation: 0,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
  ),
  scaffoldBackgroundColor: Colors.transparent,
  snackBarTheme: SnackBarThemeData(
    backgroundColor: _glassColorScheme.inverseSurface.withValues(alpha: 0.88),
    behavior: SnackBarBehavior.floating,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(18)),
    ),
  ),
  sliderTheme: SliderThemeData(
    activeTrackColor: _glassColorScheme.primary.withValues(alpha: 0.88),
    inactiveTrackColor: _glassColorScheme.onSurface.withValues(alpha: 0.16),
    thumbColor: _glassColorScheme.primary,
  ),
  useMaterial3: true,
);