import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('countdown milestones', () {
    CountdownEvent buildEvent({
      List<CountdownMilestone> milestones = const <CountdownMilestone>[],
      RepeatRule repeatRule = RepeatRule.none,
    }) {
      return CountdownEvent(
        id: 'milestones',
        title: '考试',
        targetAt: DateTime(2027, 1, 25),
        createdAt: DateTime(2026, 12, 1),
        repeatRule: repeatRule,
        milestones: milestones,
      );
    }

    test('sorts, finds the next milestone, and counts completed ones', () {
      final event = buildEvent(
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '冲刺', targetAt: DateTime(2027, 1, 13)),
          CountdownMilestone(label: '报名', targetAt: DateTime(2026, 12, 10)),
          CountdownMilestone(label: '基础复习', targetAt: DateTime(2027, 1, 2)),
        ],
      );
      final now = DateTime(2026, 12, 26, 23, 59);

      expect(
        event.sortedMilestones.map((milestone) => milestone.label),
        <String>['报名', '基础复习', '冲刺'],
      );
      final next = event.nextMilestoneAt(now);
      expect(next, isNotNull);
      expect(next!.label, '基础复习');
      expect(event.completedMilestoneCountAt(now), 1);
      expect(CountdownEvent.daysUntilMilestone(next, now), 7);
      expect(CountdownEvent.daysUntilMilestone(next, DateTime(2027, 1, 2)), 0);
    });

    test('all milestones completed returns null next and full count', () {
      final event = buildEvent(
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '报名', targetAt: DateTime(2026, 12, 10)),
        ],
      );
      final now = DateTime(2026, 12, 26);

      expect(event.nextMilestoneAt(now), isNull);
      expect(event.completedMilestoneCountAt(now), 1);
    });

    test('repeating events ignore attached milestones', () {
      final event = buildEvent(
        repeatRule: RepeatRule.yearly,
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '基础复习', targetAt: DateTime(2027, 1, 2)),
        ],
      );
      final now = DateTime(2026, 12, 26);

      expect(event.nextMilestoneAt(now), isNull);
      expect(event.completedMilestoneCountAt(now), 0);
    });

    test('round-trips milestones in JSON and keeps legacy events readable', () {
      final event = buildEvent(
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '基础复习', targetAt: DateTime(2027, 1, 2)),
          CountdownMilestone(label: '冲刺', targetAt: DateTime(2027, 1, 13)),
        ],
      );

      final decoded = CountdownEvent.fromJson(event.toJson());
      expect(decoded.milestones, event.milestones);
      expect(decoded, event);

      final legacy = Map<String, dynamic>.of(event.toJson())
        ..remove('milestones');
      final legacyEvent = CountdownEvent.fromJson(legacy);
      expect(legacyEvent.milestones, isEmpty);

      final emptyJson = buildEvent().toJson();
      expect(emptyJson.containsKey('milestones'), isFalse);
    });

    test('rejects malformed milestone JSON instead of dropping data', () {
      final base = buildEvent().toJson();
      expect(
        () => CountdownEvent.fromJson(<String, dynamic>{
          ...base,
          'milestones': 'not-a-list',
        }),
        throwsFormatException,
      );
      expect(
        () => CountdownEvent.fromJson(<String, dynamic>{
          ...base,
          'milestones': <Object?>[
            <String, Object?>{'label': '  ', 'targetAt': '2027-01-02'},
          ],
        }),
        throwsFormatException,
      );
      expect(
        () => CountdownEvent.fromJson(<String, dynamic>{
          ...base,
          'milestones': <Object?>[
            <String, Object?>{'label': '复习', 'targetAt': 'bad-date'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('copyWith preserves, replaces, and clears milestones immutably', () {
      final original = buildEvent(
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '基础复习', targetAt: DateTime(2027, 1, 2)),
        ],
      );
      final renamed = original.copyWith(title: '期末考');
      expect(renamed.milestones, original.milestones);

      final cleared = original.copyWith(milestones: <CountdownMilestone>[]);
      expect(cleared.milestones, isEmpty);
      expect(original.milestones, hasLength(1));

      final different = original.copyWith(
        milestones: <CountdownMilestone>[
          CountdownMilestone(label: '冲刺', targetAt: DateTime(2027, 1, 13)),
        ],
      );
      expect(different, isNot(original));
    });
  });
}
