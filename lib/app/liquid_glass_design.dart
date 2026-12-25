import 'package:flutter/material.dart';

/// Selectable interface colour themes. Each preset carries its own seed colour
/// and layered app-icon gradient while keeping the same optical shader core.
enum GlassVisualTheme {
  aurora(
    label: '极光',
    caption: '梦幻紫粉',
    seedColor: Color(0xFF6558F5),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Color(0xFF6558F5), Color(0xFF9A6BFF), Color(0xFFFF8DB8)],
      stops: <double>[0, 0.52, 1],
    ),
  ),
  ocean(
    label: '海湾',
    caption: '清透天蓝',
    seedColor: Color(0xFF0077D9),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Color(0xFF0068C9), Color(0xFF27A8FF), Color(0xFF7BE8F2)],
      stops: <double>[0, 0.54, 1],
    ),
  ),
  sunset(
    label: '落日',
    caption: '暖橙琥珀',
    seedColor: Color(0xFFD95F2B),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Color(0xFFE2552B), Color(0xFFFF914D), Color(0xFFFFD36E)],
      stops: <double>[0, 0.55, 1],
    ),
  ),
  mint(
    label: '薄荷',
    caption: '森林青绿',
    seedColor: Color(0xFF008F70),
    gradient: LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: <Color>[Color(0xFF008A6C), Color(0xFF2AC7A0), Color(0xFFB6F2D9)],
      stops: <double>[0, 0.55, 1],
    ),
  );

  const GlassVisualTheme({
    required this.label,
    required this.caption,
    required this.seedColor,
    required this.gradient,
  });

  final String label;
  final String caption;
  final Color seedColor;
  final LinearGradient gradient;

  static GlassVisualTheme fromName(Object? raw) {
    for (final candidate in values) {
      if (candidate.name == raw) {
        return candidate;
      }
    }
    return GlassVisualTheme.aurora;
  }
}

/// Controls how strongly event colours tint each countdown glass card.
enum CardToneMode {
  vivid(label: '多彩', caption: '保留事件色光晕'),
  clear(label: '清透', caption: '淡雅玻璃本色');

  const CardToneMode({required this.label, required this.caption});

  final String label;
  final String caption;

  static CardToneMode fromName(Object? raw) {
    for (final candidate in values) {
      if (candidate.name == raw) {
        return candidate;
      }
    }
    return CardToneMode.vivid;
  }
}

/// Controls the spacing and vertical rhythm of countdown cards.
enum GlassCardDensity {
  comfortable(label: '舒展', caption: '留白更轻松'),
  compact(label: '紧凑', caption: '一屏看更多');

  const GlassCardDensity({required this.label, required this.caption});

  final String label;
  final String caption;

  static GlassCardDensity fromName(Object? raw) {
    for (final candidate in values) {
      if (candidate.name == raw) {
        return candidate;
      }
    }
    return GlassCardDensity.comfortable;
  }
}

/// Visual tokens for the iOS 26/27 Liquid Glass-inspired interface.
///
/// The optical core stays on the vendored [sdegenaar/liquid_glass_widgets]
/// renderer. These tokens distill layout, typography and material guidance
/// reviewed from high-star open-source references documented in
/// `docs/liquid-glass-open-source-audit.md`.
abstract final class GlassDesign {
  /// A comfortable reading column on wide desktop windows; narrow windows use
  /// the full available width.
  static const double pageMaxWidth = 760;

  /// Below this inner width the header drops the subtitle and tightens gaps.
  static const double compactBreakpoint = 300;

  static const Radius pillRadius = Radius.circular(999);
  static const BorderRadius headerRadius = BorderRadius.all(Radius.circular(30));
  static const BorderRadius cardRadius = BorderRadius.all(Radius.circular(30));
  static const BorderRadius badgeRadius = BorderRadius.all(Radius.circular(15));

  static const EdgeInsets pagePadding = EdgeInsets.symmetric(horizontal: 20);
  static const EdgeInsets cardPadding = EdgeInsets.fromLTRB(16, 16, 16, 16);

  static const Duration pressDuration = Duration(milliseconds: 140);
  static const Duration hoverDuration = Duration(milliseconds: 180);

  /// Layered app-icon gradient used by the brand mark, primary call-to-action
  /// and the empty-state illustration.
  static const LinearGradient brandGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[
      Color(0xFF6558F5),
      Color(0xFF9A6BFF),
      Color(0xFFFF8DB8),
    ],
    stops: <double>[0, 0.52, 1],
  );

  static const LinearGradient brandHighlight = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: <Color>[Color(0x66FFFFFF), Color(0x00FFFFFF)],
  );

  /// Deepens an event accent so large numerals keep AA-ish contrast over the
  /// clear glass body, while still preserving the event's hue.
  static Color accentInk(Color color, ColorScheme scheme) {
    return Color.lerp(color, scheme.onSurface, 0.32)!;
  }

  /// Soft inner rim used by small pills that should not allocate another glass
  /// shader pass.
  static BoxDecoration softPill({
    required Color foreground,
    Color? tint,
  }) {
    return BoxDecoration(
      color: (tint ?? foreground).withValues(alpha: 0.085),
      borderRadius: BorderRadius.circular(999),
      border: Border.all(
        color: foreground.withValues(alpha: 0.12),
        width: 0.75,
      ),
    );
  }
}

/// Layered app-icon badge: gradient body, glass highlight and soft colour glow.
class GlassBrandBadge extends StatelessWidget {
  const GlassBrandBadge({
    this.size = 44,
    this.icon = Icons.hourglass_bottom_rounded,
    this.gradient = GlassDesign.brandGradient,
    this.glowColor = const Color(0xFF6558F5),
    super.key,
  });

  final double size;
  final IconData icon;
  final LinearGradient gradient;
  final Color glowColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(size * 0.32);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        gradient: gradient,
        border: Border.all(
          color: Colors.white.withValues(alpha: 0.46),
          width: 0.8,
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: glowColor.withValues(alpha: 0.34),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SizedBox.square(
        dimension: size,
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                gradient: GlassDesign.brandHighlight,
              ),
            ),
            Center(
              child: Icon(icon, color: Colors.white, size: size * 0.50),
            ),
          ],
        ),
      ),
    );
  }
}