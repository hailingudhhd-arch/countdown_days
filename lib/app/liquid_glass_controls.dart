import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart' as glass;

/// Drop-in Material API with the upstream continuous input, spring, jelly and
/// thumb implementation. Existing callbacks, keys and fractional values remain
/// usable by the application; drawing is supplied by the shared optical core.
class LiquidGlassSlider extends Slider {
  const LiquidGlassSlider({
    required super.value,
    required super.onChanged,
    super.onChangeStart,
    super.onChangeEnd,
    super.min,
    super.max,
    super.divisions,
    super.label,
    super.activeColor,
    super.inactiveColor,
    super.semanticFormatterCallback,
    super.focusNode,
    super.autofocus,
    super.key,
  });

  @override
  State<LiquidGlassSlider> createState() => _LiquidGlassSliderState();
}

class _LiquidGlassSliderState extends State<LiquidGlassSlider> {
  void _adjust(double fraction) {
    final next = (widget.value + (widget.max - widget.min) * fraction).clamp(
      widget.min,
      widget.max,
    );
    widget.onChangeStart?.call(widget.value);
    widget.onChanged?.call(next);
    widget.onChangeEnd?.call(next);
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
    // Native pointer/touch remains upstream. These commands add predictable
    // desktop increments and Shift fine adjustment without quantizing storage.
    bindings: widget.onChanged == null
        ? const {}
        : {
            const SingleActivator(LogicalKeyboardKey.arrowRight): () =>
                _adjust(.01),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _adjust(.01),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () =>
                _adjust(-.01),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _adjust(-.01),
            const SingleActivator(
              LogicalKeyboardKey.arrowRight,
              shift: true,
            ): () =>
                _adjust(.0001),
            const SingleActivator(
              LogicalKeyboardKey.arrowLeft,
              shift: true,
            ): () =>
                _adjust(-.0001),
          },
    child: Padding(
      // Preserve the app's established 24px endpoint gutter: the upstream
      // thumb contributes 15px and this outer inset contributes the other 9.
      padding: const EdgeInsets.symmetric(horizontal: 9),
      child: glass.GlassSlider(
        value: widget.value,
        min: widget.min,
        max: widget.max,
        onChanged: widget.onChanged,
        onChangeStart: widget.onChangeStart,
        onChangeEnd: widget.onChangeEnd,
        divisions: widget.divisions,
        label:
            widget.semanticFormatterCallback?.call(widget.value) ??
            widget.label,
        activeColor:
            widget.activeColor ?? Theme.of(context).colorScheme.primary,
        inactiveColor: widget.inactiveColor,
        focusNode: widget.focusNode,
        autofocus: widget.autofocus,
      ),
    ),
  );
}

/// Keep the original tile API and semantics while using the upstream draggable
/// glass switch. The row itself is not wrapped in a second refractive platter.
class LiquidGlassSwitchTile extends SwitchListTile {
  const LiquidGlassSwitchTile({
    required super.value,
    required super.onChanged,
    super.title,
    super.subtitle,
    super.secondary,
    super.contentPadding,
    super.activeTrackColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final label = title is Text ? (title as Text).data : null;
    return ListTile(
      contentPadding: contentPadding,
      leading: secondary,
      title: title,
      subtitle: subtitle,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged!(!value),
      trailing: Semantics(
        enabled: onChanged != null,
        child: ExcludeFocus(
          excluding: onChanged == null,
          child: IgnorePointer(
            ignoring: onChanged == null,
            child: glass.GlassSwitch(
              value: value,
              onChanged: (next) => onChanged?.call(next),
              activeColor:
                  activeTrackColor ?? Theme.of(context).colorScheme.primary,
              semanticLabel: label,
            ),
          ),
        ),
      ),
    );
  }
}
