import 'package:countdown_days/app/jelly_button.dart';
import 'package:countdown_days/app/liquid_glass.dart';
import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter/material.dart';

/// Glass sheet summarizing upcoming countdowns, totals, and the next 12 months.
class CountdownOverviewSheet extends StatelessWidget {
  const CountdownOverviewSheet({
    required this.events,
    required this.now,
    required this.onClose,
    super.key,
  });

  final List<CountdownEvent> events;
  final DateTime now;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    var upcoming = 0;
    var today = 0;
    var past = 0;
    var pinned = 0;
    CountdownEvent? nextEvent;
    CountdownStatus? nextStatus;
    CountdownEvent? nextMilestoneEvent;
    CountdownMilestone? nextMilestone;
    final monthCounts = List<int>.filled(12, 0);
    final monthStart = DateTime(now.year, now.month);

    for (final event in events) {
      final status = event.statusAt(now);
      if (status.isPast) {
        past += 1;
      } else {
        upcoming += 1;
        if (nextStatus == null || status.target.isBefore(nextStatus.target)) {
          nextEvent = event;
          nextStatus = status;
        }
        final monthOffset =
            (status.target.year - monthStart.year) * 12 +
            status.target.month -
            monthStart.month;
        if (monthOffset >= 0 && monthOffset < monthCounts.length) {
          monthCounts[monthOffset] += 1;
        }
      }
      if (status.isToday) {
        today += 1;
      }
      if (event.isPinned) {
        pinned += 1;
      }
      final milestone = event.nextMilestoneAt(now);
      if (milestone != null &&
          (nextMilestone == null ||
              milestone.targetAt.isBefore(nextMilestone.targetAt))) {
        nextMilestoneEvent = event;
        nextMilestone = milestone;
      }
    }
    final monthsWithUpcoming = monthCounts.fold<int>(
      0,
      (sum, count) => sum + count,
    );

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.84,
        ),
        child: SingleChildScrollView(
          key: const ValueKey('countdown-overview-scroll'),
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: colors.primary.withValues(alpha: 0.16),
                      border: Border.all(
                        color: colors.primary.withValues(alpha: 0.22),
                      ),
                    ),
                    child: SizedBox.square(
                      dimension: 40,
                      child: Icon(
                        Icons.insights_rounded,
                        size: 21,
                        color: colors.primary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '倒数日概览',
                          style: theme.textTheme.titleLarge?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '共 ${events.length} 个倒数日 · 置顶 $pinned 个',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontSize: 11.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                  JellyButton(
                    child: LiquidGlassCapsule(
                      elevation: 0.12,
                      child: IconButton(
                        key: const ValueKey('close-countdown-overview'),
                        tooltip: '关闭概览',
                        onPressed: onClose,
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _NextCountdownSpotlight(
                key: const ValueKey('countdown-overview-next'),
                event: nextEvent,
                status: nextStatus,
              ),
              if (nextMilestoneEvent != null && nextMilestone != null) ...[
                const SizedBox(height: 12),
                _NextMilestoneSpotlight(
                  key: const ValueKey('countdown-overview-next-milestone'),
                  event: nextMilestoneEvent,
                  milestone: nextMilestone,
                  daysRemaining: CountdownEvent.daysUntilMilestone(
                    nextMilestone,
                    now,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              _StatsGrid(
                key: const ValueKey('countdown-overview-stats'),
                total: events.length,
                upcoming: upcoming,
                today: today,
                past: past,
              ),
              const SizedBox(height: 12),
              _MonthDistributionCard(
                key: const ValueKey('countdown-overview-chart'),
                monthStart: monthStart,
                monthCounts: monthCounts,
                monthsWithUpcoming: monthsWithUpcoming,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NextMilestoneSpotlight extends StatelessWidget {
  const _NextMilestoneSpotlight({
    required this.event,
    required this.milestone,
    required this.daysRemaining,
    super.key,
  });

  final CountdownEvent event;
  final CountdownMilestone milestone;
  final int daysRemaining;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final eventTitle = event.title.trim().isEmpty
        ? '未命名倒数日'
        : event.title.trim();
    final isToday = daysRemaining <= 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        color: colors.surface.withValues(alpha: 0.34),
        border: Border.all(color: colors.primary.withValues(alpha: 0.18)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primary.withValues(alpha: 0.14),
              ),
              child: SizedBox.square(
                dimension: 36,
                child: Icon(
                  Icons.flag_rounded,
                  size: 18,
                  color: colors.primary,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '最近里程碑 · ${event.emoji} $eventTitle',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    milestone.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  isToday ? '就是今天' : '还有 $daysRemaining 天',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${milestone.targetAt.month}月${milestone.targetAt.day}日',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _NextCountdownSpotlight extends StatelessWidget {
  const _NextCountdownSpotlight({
    required this.event,
    required this.status,
    super.key,
  });

  final CountdownEvent? event;
  final CountdownStatus? status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final event = this.event;
    final status = this.status;
    if (event == null || status == null) {
      return DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: colors.primary.withValues(alpha: 0.1),
          border: Border.all(color: colors.primary.withValues(alpha: 0.18)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.event_available_rounded, color: colors.primary),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '暂时没有进行中的倒数日，先新建一个值得期待的日子吧。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final title = event.title.trim().isEmpty ? '未命名倒数日' : event.title;
    final targetLabel = _formatOverviewDate(status.target, event.allDay);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            colors.primary.withValues(alpha: 0.2),
            colors.primary.withValues(alpha: 0.08),
          ],
        ),
        border: Border.all(color: colors.primary.withValues(alpha: 0.22)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
        child: Row(
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(15),
                color: colors.surface.withValues(alpha: 0.55),
                border: Border.all(
                  color: colors.primary.withValues(alpha: 0.2),
                ),
              ),
              child: SizedBox.square(
                dimension: 46,
                child: Center(
                  child: Text(
                    event.emoji,
                    style: const TextStyle(fontSize: 23),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '下一个倒数日',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    targetLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (status.isToday)
              Text(
                '就是今天',
                style: theme.textTheme.titleMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w800,
                ),
              )
            else
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    status.prefix,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '${status.value}',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w800,
                          height: 1,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                      const SizedBox(width: 3),
                      Text(
                        status.unit,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _StatsGrid extends StatelessWidget {
  const _StatsGrid({
    required this.total,
    required this.upcoming,
    required this.today,
    required this.past,
    super.key,
  });

  final int total;
  final int upcoming;
  final int today;
  final int past;

  @override
  Widget build(BuildContext context) {
    final entries = <({String id, String label, int value, IconData icon})>[
      (
        id: 'total',
        label: '全部倒数日',
        value: total,
        icon: Icons.calendar_month_rounded,
      ),
      (
        id: 'upcoming',
        label: '进行中',
        value: upcoming,
        icon: Icons.hourglass_top_rounded,
      ),
      (id: 'today', label: '今天', value: today, icon: Icons.wb_sunny_outlined),
      (id: 'past', label: '已过去', value: past, icon: Icons.history_rounded),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 480 ? 4 : 2;
        final spacing = 9.0;
        final tileWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final entry in entries)
              SizedBox(
                width: tileWidth,
                child: _StatTile(
                  key: ValueKey('countdown-overview-stat-${entry.id}'),
                  label: entry.label,
                  value: entry.value,
                  icon: entry.icon,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.icon,
    super.key,
  });

  final String label;
  final int value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: colors.onSurface.withValues(alpha: 0.055),
        border: Border.all(color: colors.onSurface.withValues(alpha: 0.09)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 10, 11, 10),
        child: Row(
          children: [
            Icon(icon, size: 18, color: colors.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '$value',
                    style: theme.textTheme.titleLarge?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w800,
                      height: 1.05,
                      fontFeatures: const <FontFeature>[
                        FontFeature.tabularFigures(),
                      ],
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthDistributionCard extends StatelessWidget {
  const _MonthDistributionCard({
    required this.monthStart,
    required this.monthCounts,
    required this.monthsWithUpcoming,
    super.key,
  });

  final DateTime monthStart;
  final List<int> monthCounts;
  final int monthsWithUpcoming;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final maxCount = monthCounts.fold<int>(
      1,
      (current, count) => count > current ? count : current,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        color: colors.onSurface.withValues(alpha: 0.05),
        border: Border.all(color: colors.onSurface.withValues(alpha: 0.08)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Text(
                  '未来 12 个月',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const Spacer(),
                Text(
                  '共 $monthsWithUpcoming 个期待',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (monthsWithUpcoming == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 14),
                child: Text(
                  '未来 12 个月暂时没有安排倒数日。',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var index = 0; index < monthCounts.length; index++)
                    Expanded(
                      child: _MonthBar(
                        month: DateTime(
                          monthStart.year,
                          monthStart.month + index,
                        ),
                        count: monthCounts[index],
                        maxCount: maxCount,
                        isCurrentMonth: index == 0,
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _MonthBar extends StatelessWidget {
  const _MonthBar({
    required this.month,
    required this.count,
    required this.maxCount,
    required this.isCurrentMonth,
  });

  final DateTime month;
  final int count;
  final int maxCount;
  final bool isCurrentMonth;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final barHeight = count == 0 ? 3.0 : 8.0 + 42.0 * (count / maxCount);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 13,
          child: Text(
            count > 0 ? '$count' : '',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              height: 1,
            ),
          ),
        ),
        const SizedBox(height: 2),
        Center(
          child: SizedBox(
            width: 20,
            height: barHeight,
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                gradient: count == 0
                    ? null
                    : LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: <Color>[
                          colors.primary.withValues(alpha: 0.52),
                          colors.primary.withValues(alpha: 0.92),
                        ],
                      ),
                color: count == 0
                    ? colors.onSurface.withValues(alpha: 0.1)
                    : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${month.month}月',
          maxLines: 1,
          style: theme.textTheme.labelSmall?.copyWith(
            color: isCurrentMonth
                ? colors.onSurface
                : colors.onSurfaceVariant.withValues(alpha: 0.82),
            fontSize: 9.5,
            fontWeight: isCurrentMonth ? FontWeight.w800 : FontWeight.w600,
            height: 1,
          ),
        ),
      ],
    );
  }
}

String _formatOverviewDate(DateTime date, bool allDay) {
  final month = date.month.toString().padLeft(2, '0');
  final day = date.day.toString().padLeft(2, '0');
  final datePart = '${date.year}-$month-$day';
  if (allDay) {
    return datePart;
  }
  final hour = date.hour.toString().padLeft(2, '0');
  final minute = date.minute.toString().padLeft(2, '0');
  return '$datePart $hour:$minute';
}
