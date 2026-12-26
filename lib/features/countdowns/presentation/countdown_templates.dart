import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';

/// A relative milestone bundled with a quick-start template.
class CountdownTemplateMilestone {
  const CountdownTemplateMilestone({
    required this.label,
    required this.dayOffset,
  });

  final String label;

  /// Days after "today" when the template is applied.
  final int dayOffset;
}

/// Curated starting points shown on the new-countdown screen.
///
/// Templates only pre-fill editable fields; nothing is saved until the user
/// reviews the form and taps 保存.
class CountdownTemplate {
  const CountdownTemplate({
    required this.id,
    required this.label,
    required this.title,
    required this.emoji,
    required this.colorValue,
    required this.targetOffsetDays,
    required this.repeatRule,
    required this.allDay,
    required this.note,
    this.targetHour = 9,
    this.targetMinute = 0,
    this.usesStartDate = false,
    this.milestoneTemplates = const <CountdownTemplateMilestone>[],
  });

  final String id;
  final String label;
  final String title;
  final String emoji;
  final int colorValue;
  final int targetOffsetDays;
  final RepeatRule repeatRule;
  final bool allDay;
  final String note;
  final int targetHour;
  final int targetMinute;

  /// Whether to anchor the progress bar at today's date.
  final bool usesStartDate;
  final List<CountdownTemplateMilestone> milestoneTemplates;

  DateTime resolveTarget(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final day = DateTime(today.year, today.month, today.day + targetOffsetDays);
    return allDay
        ? day
        : DateTime(day.year, day.month, day.day, targetHour, targetMinute);
  }

  DateTime? resolveStartAt(DateTime now) {
    if (!usesStartDate) {
      return null;
    }
    return DateTime(now.year, now.month, now.day);
  }

  List<CountdownMilestone> resolveMilestones(DateTime now) {
    if (milestoneTemplates.isEmpty) {
      return const <CountdownMilestone>[];
    }
    final today = DateTime(now.year, now.month, now.day);
    return List<CountdownMilestone>.unmodifiable(
      milestoneTemplates.map((template) {
        return CountdownMilestone(
          label: template.label,
          targetAt: DateTime(
            today.year,
            today.month,
            today.day + template.dayOffset,
          ),
        );
      }),
    );
  }
}

const List<CountdownTemplate> countdownTemplates = <CountdownTemplate>[
  CountdownTemplate(
    id: 'birthday',
    label: '生日',
    title: '生日',
    emoji: '🎂',
    colorValue: 0xFF8C4A60,
    targetOffsetDays: 30,
    repeatRule: RepeatRule.yearly,
    allDay: true,
    note: '准备礼物、蛋糕和想说的话',
  ),
  CountdownTemplate(
    id: 'anniversary',
    label: '纪念日',
    title: '纪念日',
    emoji: '💞',
    colorValue: 0xFF8C4A60,
    targetOffsetDays: 14,
    repeatRule: RepeatRule.yearly,
    allDay: true,
    note: '记录一起走过的日子，记得准备小惊喜',
  ),
  CountdownTemplate(
    id: 'exam',
    label: '考试',
    title: '考试',
    emoji: '📝',
    colorValue: 0xFF0061A4,
    targetOffsetDays: 30,
    repeatRule: RepeatRule.none,
    allDay: true,
    usesStartDate: true,
    note: '整理复习计划、准考证与考场信息',
    milestoneTemplates: <CountdownTemplateMilestone>[
      CountdownTemplateMilestone(label: '基础复习', dayOffset: 7),
      CountdownTemplateMilestone(label: '模拟冲刺', dayOffset: 18),
      CountdownTemplateMilestone(label: '考前检查', dayOffset: 27),
    ],
  ),
  CountdownTemplate(
    id: 'trip',
    label: '旅行',
    title: '旅行',
    emoji: '✈️',
    colorValue: 0xFF8B5000,
    targetOffsetDays: 14,
    repeatRule: RepeatRule.none,
    allDay: true,
    usesStartDate: true,
    note: '确认车票、证件与行李清单',
    milestoneTemplates: <CountdownTemplateMilestone>[
      CountdownTemplateMilestone(label: '订票与住宿', dayOffset: 4),
      CountdownTemplateMilestone(label: '收拾行李', dayOffset: 10),
      CountdownTemplateMilestone(label: '确认出发', dayOffset: 13),
    ],
  ),
  CountdownTemplate(
    id: 'weekly_review',
    label: '每周复盘',
    title: '每周复盘',
    emoji: '🗓️',
    colorValue: 0xFF006C4C,
    targetOffsetDays: 7,
    repeatRule: RepeatRule.weekly,
    allDay: false,
    targetHour: 20,
    targetMinute: 0,
    note: '回顾本周完成的事，安排下周重点',
  ),
];
