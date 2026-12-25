import 'package:flutter/material.dart';

/// 桌面页面仅做短距离位移与透明度合成，不动画模糊半径或缩放整页玻璃。
/// child 保持原有实例，转场帧不重复创建表单、事件列表或图片。
class GlassPageTransitionsBuilder extends PageTransitionsBuilder {
  const GlassPageTransitionsBuilder();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);

  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 200);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final media = MediaQuery.maybeOf(context);
    if (route.isFirst ||
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false)) {
      return child;
    }
    final eased = animation.drive(CurveTween(curve: Curves.easeOutCubic));
    return FadeTransition(
      opacity: eased,
      child: SlideTransition(
        position: eased.drive(
          Tween<Offset>(begin: const Offset(0, 0.018), end: Offset.zero),
        ),
        child: child,
      ),
    );
  }
}

/// 只过渡显示层，不插值倒计时数值，因此跨零点、重复事件、后台恢复
/// 都继续显示领域模型计算的真实结果。无障碍树只朗读当前值一次。
class SmoothCountdownText extends StatelessWidget {
  const SmoothCountdownText(this.text, {required this.style, super.key});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.maybeOf(context);
    final reduced =
        (media?.disableAnimations ?? false) ||
        (media?.accessibleNavigation ?? false);
    final textWidget = Text(text, key: ValueKey(text), style: style);
    if (reduced) return textWidget;
    return Semantics(
      label: text,
      child: ExcludeSemantics(
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 180),
          reverseDuration: const Duration(milliseconds: 140),
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          layoutBuilder: (current, previous) => Stack(
            alignment: Alignment.centerLeft,
            children: [...previous, ?current],
          ),
          transitionBuilder: (child, animation) => FadeTransition(
            opacity: animation,
            child: SlideTransition(
              position: animation.drive(
                Tween<Offset>(begin: const Offset(0, 0.06), end: Offset.zero),
              ),
              child: child,
            ),
          ),
          child: textWidget,
        ),
      ),
    );
  }
}
