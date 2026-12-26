import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/material.dart';

/// Localized short weekday label such as `周五`.
String countdownWeekdayLabel(DateTime date) {
  const labels = <String>['周一', '周二', '周三', '周四', '周五', '周六', '周日'];
  return labels[date.weekday - 1];
}

/// Month grid shown in calendar view with event dots and tappable dates.
class CountdownCalendarCard extends StatelessWidget {
  const CountdownCalendarCard({
    required this.month,
    required this.eventsByDay,
    required this.today,
    required this.selectedDay,
    required this.onSelectDay,
    required this.onPreviousMonth,
    required this.onNextMonth,
    required this.onToday,
    super.key,
  });

  final DateTime month;
  final Map<int, List<CountdownEvent>> eventsByDay;
  final DateTime today;
  final DateTime? selectedDay;
  final ValueChanged<DateTime> onSelectDay;
  final VoidCallback onPreviousMonth;
  final VoidCallback onNextMonth;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final leadingBlanks = DateTime(month.year, month.month, 1).weekday - 1;
    const weekdayLabels = <String>['一', '二', '三', '四', '五', '六', '日'];

    return LiquidGlassSurface(
      key: const ValueKey('countdown-calendar'),
      borderRadius: BorderRadius.circular(26),
      elevation: 0.56,
      interactive: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _CalendarNavButton(
                  key: const ValueKey('calendar-prev-month'),
                  icon: Icons.chevron_left_rounded,
                  tooltip: '上个月',
                  onPressed: onPreviousMonth,
                ),
                Expanded(
                  child: Text(
                    '${month.year}年${month.month}月',
                    key: const ValueKey('calendar-month-title'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.25,
                    ),
                  ),
                ),
                _CalendarNavButton(
                  key: const ValueKey('calendar-next-month'),
                  icon: Icons.chevron_right_rounded,
                  tooltip: '下个月',
                  onPressed: onNextMonth,
                ),
                const SizedBox(width: 5),
                Tooltip(
                  message: '回到今天',
                  child: JellyButton(
                    pressedScale: 0.94,
                    child: LiquidGlassCapsule(
                      elevation: 0.12,
                      child: TextButton(
                        key: const ValueKey('calendar-today-button'),
                        onPressed: onToday,
                        style: TextButton.styleFrom(
                          foregroundColor: colors.onSurface,
                          minimumSize: const Size(0, 34),
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          textStyle: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        child: const Text('今天'),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                for (var index = 0; index < weekdayLabels.length; index++)
                  Expanded(
                    child: Center(
                      child: Text(
                        weekdayLabels[index],
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: index >= 5
                              ? colors.primary.withValues(alpha: 0.86)
                              : colors.onSurfaceVariant.withValues(alpha: 0.82),
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            for (var row = 0; row < 6; row++) ...[
              if (row > 0) const SizedBox(height: 2),
              SizedBox(
                height: 34,
                child: Row(
                  children: [
                    for (var column = 0; column < 7; column++)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1.5),
                          child: _buildDayCell(
                            context,
                            row * 7 + column - leadingBlanks + 1,
                            daysInMonth,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDayCell(BuildContext context, int dayNumber, int daysInMonth) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (dayNumber < 1 || dayNumber > daysInMonth) {
      return const SizedBox.expand();
    }

    final date = DateTime(month.year, month.month, dayNumber);
    final events = eventsByDay[dayNumber] ?? const <CountdownEvent>[];
    final isSelected =
        selectedDay != null && _sameCalendarDay(selectedDay!, date);
    final isToday = _sameCalendarDay(today, date);
    final summary = events.isEmpty ? '' : '，${events.length} 个倒数日';
    final monthText = month.month.toString().padLeft(2, '0');
    final dayText = dayNumber.toString().padLeft(2, '0');
    final weekend = date.weekday >= DateTime.saturday;
    final dayColor = isSelected || isToday
        ? colors.onSurface
        : weekend
        ? colors.onSurfaceVariant
        : colors.onSurface;
    final background = isSelected
        ? colors.primary.withValues(alpha: 0.22)
        : isToday
        ? colors.primary.withValues(alpha: 0.09)
        : Colors.transparent;
    final borderColor = isSelected
        ? colors.primary.withValues(alpha: 0.62)
        : isToday
        ? colors.primary.withValues(alpha: 0.4)
        : Colors.transparent;

    return Tooltip(
      message:
          '${month.month}月$dayNumber日 ${countdownWeekdayLabel(date)}$summary',
      waitDuration: const Duration(milliseconds: 350),
      child: Semantics(
        button: true,
        selected: isSelected,
        label:
            '${month.month}月$dayNumber日 ${countdownWeekdayLabel(date)}$summary',
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: ValueKey('calendar-day-${date.year}-$monthText-$dayText'),
            borderRadius: BorderRadius.circular(11),
            onTap: () => onSelectDay(date),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: background,
                borderRadius: BorderRadius.circular(11),
                border: Border.all(color: borderColor, width: 1.1),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Text(
                    '$dayNumber',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: dayColor,
                      fontSize: 13.5,
                      fontWeight: isSelected || isToday
                          ? FontWeight.w800
                          : FontWeight.w600,
                      height: 1.1,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  if (events.isNotEmpty)
                    Positioned(
                      bottom: 3.5,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final event in events.take(3))
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 1.1,
                              ),
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(event.colorValue),
                                  border: Border.all(
                                    color: colors.surface.withValues(
                                      alpha: 0.72,
                                    ),
                                    width: 0.6,
                                  ),
                                ),
                                child: const SizedBox.square(dimension: 5),
                              ),
                            ),
                          if (events.length > 3)
                            Padding(
                              padding: const EdgeInsets.only(left: 1),
                              child: Text(
                                '+${events.length - 3}',
                                style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 7.5,
                                  fontWeight: FontWeight.w800,
                                  height: 1,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static bool _sameCalendarDay(DateTime left, DateTime right) {
    return left.year == right.year &&
        left.month == right.month &&
        left.day == right.day;
  }
}

class _CalendarNavButton extends StatelessWidget {
  const _CalendarNavButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return JellyButton(
      pressedScale: 0.92,
      child: LiquidGlassCapsule(
        elevation: 0.12,
        child: IconButton(
          tooltip: tooltip,
          onPressed: onPressed,
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
          iconSize: 20,
          icon: Icon(icon),
        ),
      ),
    );
  }
}
