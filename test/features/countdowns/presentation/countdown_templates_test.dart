import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/features/countdowns/presentation/countdown_templates.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('countdown templates', () {
    final now = DateTime(2026, 12, 26, 10, 30);

    CountdownTemplate templateById(String id) {
      return countdownTemplates.singleWhere((template) => template.id == id);
    }

    test('ids and labels are unique and cover common starting points', () {
      final ids = countdownTemplates.map((template) => template.id).toSet();
      final labels = countdownTemplates
          .map((template) => template.label)
          .toSet();
      expect(ids, hasLength(countdownTemplates.length));
      expect(labels, hasLength(countdownTemplates.length));
      expect(ids, containsAll(<String>['birthday', 'exam', 'trip']));
    });

    test('exam template resolves dates, progress start, and milestones', () {
      final exam = templateById('exam');
      expect(exam.resolveTarget(now), DateTime(2027, 1, 25));
      expect(exam.resolveStartAt(now), DateTime(2026, 12, 26));
      expect(exam.resolveMilestones(now), <CountdownMilestone>[
        CountdownMilestone(label: '基础复习', targetAt: DateTime(2027, 1, 2)),
        CountdownMilestone(label: '模拟冲刺', targetAt: DateTime(2027, 1, 13)),
        CountdownMilestone(label: '考前检查', targetAt: DateTime(2027, 1, 22)),
      ]);
    });

    test('weekly review keeps a timed target without a start date', () {
      final weekly = templateById('weekly_review');
      expect(weekly.resolveTarget(now), DateTime(2027, 1, 2, 20));
      expect(weekly.resolveStartAt(now), isNull);
      expect(weekly.repeatRule, RepeatRule.weekly);
      expect(weekly.resolveMilestones(now), isEmpty);
    });

    test('birthday template repeats yearly without milestones', () {
      final birthday = templateById('birthday');
      expect(birthday.repeatRule, RepeatRule.yearly);
      expect(birthday.allDay, isTrue);
      expect(birthday.resolveMilestones(now), isEmpty);
      expect(birthday.resolveTarget(now), DateTime(2027, 1, 25));
    });
  });
}
