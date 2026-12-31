enum RepeatRule { none, weekly, monthly, yearly }

const Object _startAtNotProvided = Object();
const Object _coverImagePathNotProvided = Object();
const Object _soundPathNotProvided = Object();
const Object _soundNameNotProvided = Object();
const Object _milestonesNotProvided = Object();

// Mirrors shared_contracts/schemas/countdown-event.schema.json: the contract
// forbids additional properties, so silently dropping unknown fields on load
// would make a read/save round-trip lossy.
const Set<String> _eventJsonFields = <String>{
  'id',
  'title',
  'targetAt',
  'allDay',
  'repeatRule',
  'emoji',
  'colorValue',
  'isPinned',
  'createdAt',
  'note',
  'startAt',
  'coverImagePath',
  'soundPath',
  'soundName',
  'milestones',
};
const Set<String> _milestoneJsonFields = <String>{'label', 'targetAt'};

void _rejectUnknownJsonFields(
  Map<String, dynamic> json,
  Set<String> allowedFields,
  String owner,
) {
  for (final key in json.keys) {
    if (!allowedFields.contains(key)) {
      throw FormatException('$owner contains unknown field: $key');
    }
  }
}

/// A dated checkpoint on the way to a one-off countdown's target.
///
/// Milestones are intentionally small plain values so they serialize cleanly
/// and stay immutable alongside their parent [CountdownEvent].
class CountdownMilestone {
  const CountdownMilestone({required this.label, required this.targetAt});

  factory CountdownMilestone.fromJson(
    Map<String, dynamic> json, {
    bool allDay = false,
    bool normalizeTimeZone = false,
  }) {
    _rejectUnknownJsonFields(json, _milestoneJsonFields, 'Countdown milestone');
    final rawLabel = json['label'];
    if (rawLabel is! String) {
      throw const FormatException('milestone label must be a string');
    }
    final label = rawLabel.trim();
    if (label.isEmpty) {
      throw const FormatException('milestone label must not be empty');
    }
    final rawTarget = json['targetAt'];
    final parsedTarget = rawTarget is String
        ? DateTime.tryParse(rawTarget)
        : null;
    if (parsedTarget == null || rawTarget is! String) {
      throw const FormatException(
        'milestone targetAt must be an ISO-8601 date-time',
      );
    }
    return CountdownMilestone(
      label: label,
      targetAt: normalizeTimeZone
          ? _normalizeImportedDateTime(rawTarget, parsedTarget, allDay: allDay)
          : parsedTarget,
    );
  }

  final String label;
  final DateTime targetAt;

  Map<String, Object> toJson() {
    return <String, Object>{
      'label': label,
      'targetAt': targetAt.toIso8601String(),
    };
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CountdownMilestone &&
            label == other.label &&
            targetAt == other.targetAt;
  }

  @override
  int get hashCode => Object.hash(label, targetAt);
}

bool _sameMilestones(
  List<CountdownMilestone> left,
  List<CountdownMilestone> right,
) {
  if (identical(left, right)) {
    return true;
  }
  if (left.length != right.length) {
    return false;
  }
  for (var index = 0; index < left.length; index++) {
    if (left[index] != right[index]) {
      return false;
    }
  }
  return true;
}

List<CountdownMilestone> _readMilestones(
  Map<String, dynamic> json, {
  required bool allDay,
  required bool normalizeTimeZone,
}) {
  final raw = json['milestones'];
  if (raw == null) {
    return const <CountdownMilestone>[];
  }
  if (raw is! List) {
    throw const FormatException('milestones must be a list');
  }
  return raw
      .map<CountdownMilestone>((item) {
        if (item is! Map) {
          throw const FormatException('milestone must be an object');
        }
        return CountdownMilestone.fromJson(
          Map<String, dynamic>.from(item),
          allDay: allDay,
          normalizeTimeZone: normalizeTimeZone,
        );
      })
      .toList(growable: false);
}

final RegExp _writtenLocalDateTimePattern = RegExp(
  r'^(\d{4})-(\d{2})-(\d{2})(?:[T ](\d{2}):(\d{2})(?::(\d{2}))?)?',
);

/// Converts imported ISO-8601 values with `Z` or numeric offsets into the
/// device's local time so display and calendar calculations stay aligned.
///
/// All-day events are calendar dates rather than instants: their written local
/// date/time is preserved regardless of the device time zone, matching the
/// existing behavior for local all-day timestamps without offsets.
DateTime _normalizeImportedDateTime(
  String raw,
  DateTime parsed, {
  required bool allDay,
}) {
  if (allDay) {
    final match = _writtenLocalDateTimePattern.firstMatch(raw);
    if (match != null) {
      return DateTime(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
        int.parse(match[4] ?? '0'),
        int.parse(match[5] ?? '0'),
        int.parse(match[6] ?? '0'),
      );
    }
  }
  return parsed.isUtc ? parsed.toLocal() : parsed;
}

/// A user-facing snapshot of an event relative to a point in time.
class CountdownStatus {
  const CountdownStatus({
    required this.value,
    required this.unit,
    required this.prefix,
    required this.target,
    required this.isPast,
    required this.isToday,
    this.days = 0,
    this.hours = 0,
    this.minutes = 0,
    this.seconds = 0,
  });

  /// The absolute amount to display. [prefix] communicates its direction.
  final int value;

  /// A localized unit suitable for direct display.
  final String unit;

  /// A localized phrase such as “还有”、“已经” or “就是今天”.
  final String prefix;

  /// The occurrence used to calculate this status.
  final DateTime target;

  final bool isPast;
  final bool isToday;

  /// Absolute, clock-style parts for a timed event.
  ///
  /// All-day statuses leave these values at zero and continue to use [value]
  /// and [unit].
  final int days;
  final int hours;
  final int minutes;
  final int seconds;
}

class CountdownEvent {
  const CountdownEvent({
    required this.id,
    required this.title,
    required this.targetAt,
    required this.createdAt,
    this.allDay = true,
    this.repeatRule = RepeatRule.none,
    this.emoji = '📅',
    this.colorValue = 0xFF6750A4,
    this.isPinned = false,
    this.note = '',
    this.startAt,
    this.coverImagePath,
    this.soundPath,
    this.soundName,
    this.milestones = const <CountdownMilestone>[],
  });

  factory CountdownEvent.fromJson(Map<String, dynamic> json) {
    return CountdownEvent._fromJson(json, normalizeTimeZone: false);
  }

  /// Decodes a JSON event that is being imported from another device or file.
  ///
  /// Timed values carrying `Z` or numeric timezone offsets are converted to the
  /// local time zone so previews, calendars and card labels show the intended
  /// local instant instead of raw UTC fields. All-day values keep the calendar
  /// date written in the import file. Persistent repository loads continue to
  /// use [fromJson] so existing stored payloads round-trip byte-for-byte.
  factory CountdownEvent.fromImportedJson(Map<String, dynamic> json) {
    return CountdownEvent._fromJson(json, normalizeTimeZone: true);
  }

  static CountdownEvent _fromJson(
    Map<String, dynamic> json, {
    required bool normalizeTimeZone,
  }) {
    _rejectUnknownJsonFields(json, _eventJsonFields, 'Countdown event');
    final repeatRuleName = _readString(json, 'repeatRule');
    final RepeatRule repeatRule;
    try {
      repeatRule = RepeatRule.values.byName(repeatRuleName);
    } on ArgumentError {
      throw FormatException('Unknown repeatRule: $repeatRuleName');
    }

    final allDay = _readBool(json, 'allDay');
    return CountdownEvent(
      id: _readString(json, 'id'),
      title: _readString(json, 'title'),
      targetAt: _readTargetAt(
        json,
        'targetAt',
        allDay: allDay,
        normalizeTimeZone: normalizeTimeZone,
      ),
      createdAt: _readDateTime(
        json,
        'createdAt',
        normalizeTimeZone: normalizeTimeZone,
      ),
      allDay: allDay,
      repeatRule: repeatRule,
      emoji: _readString(json, 'emoji'),
      colorValue: _readInt(json, 'colorValue'),
      isPinned: _readBool(json, 'isPinned'),
      note: _readNullableString(json, 'note') ?? '',
      startAt: _readNullableDateTime(
        json,
        'startAt',
        allDay: allDay,
        normalizeTimeZone: normalizeTimeZone,
      ),
      coverImagePath: _readOptionalMediaString(json, 'coverImagePath'),
      soundPath: _readOptionalMediaString(json, 'soundPath'),
      soundName: _readOptionalMediaString(json, 'soundName'),
      milestones: _readMilestones(
        json,
        allDay: allDay,
        normalizeTimeZone: normalizeTimeZone,
      ),
    );
  }

  final String id;
  final String title;
  final DateTime targetAt;
  final bool allDay;
  final RepeatRule repeatRule;
  final String emoji;
  final int colorValue;
  final bool isPinned;

  /// Optional free-form note shown on the card and matched by search.
  final String note;

  /// Optional starting point used to draw a completion bar for non-repeating
  /// events. Older JSON files do not contain this field.
  final DateTime? startAt;
  final String? coverImagePath;
  final String? soundPath;
  final String? soundName;
  final DateTime createdAt;

  /// Optional dated checkpoints reserved for one-off countdowns.
  ///
  /// Repeating events keep the field readable in older JSON, but milestone
  /// helpers ignore it because a rolling occurrence has no fixed finish line.
  final List<CountdownMilestone> milestones;

  CountdownEvent copyWith({
    String? id,
    String? title,
    DateTime? targetAt,
    bool? allDay,
    RepeatRule? repeatRule,
    String? emoji,
    int? colorValue,
    bool? isPinned,
    String? note,
    Object? startAt = _startAtNotProvided,
    DateTime? createdAt,
    Object? coverImagePath = _coverImagePathNotProvided,
    Object? soundPath = _soundPathNotProvided,
    Object? soundName = _soundNameNotProvided,
    Object? milestones = _milestonesNotProvided,
  }) {
    return CountdownEvent(
      id: id ?? this.id,
      title: title ?? this.title,
      targetAt: targetAt ?? this.targetAt,
      allDay: allDay ?? this.allDay,
      repeatRule: repeatRule ?? this.repeatRule,
      emoji: emoji ?? this.emoji,
      colorValue: colorValue ?? this.colorValue,
      isPinned: isPinned ?? this.isPinned,
      note: note ?? this.note,
      startAt: identical(startAt, _startAtNotProvided)
          ? this.startAt
          : startAt as DateTime?,
      createdAt: createdAt ?? this.createdAt,
      coverImagePath: identical(coverImagePath, _coverImagePathNotProvided)
          ? this.coverImagePath
          : coverImagePath as String?,
      soundPath: identical(soundPath, _soundPathNotProvided)
          ? this.soundPath
          : soundPath as String?,
      soundName: identical(soundName, _soundNameNotProvided)
          ? this.soundName
          : soundName as String?,
      milestones: identical(milestones, _milestonesNotProvided)
          ? this.milestones
          : milestones as List<CountdownMilestone>,
    );
  }

  /// Milestones ordered by date, then label, without mutating [milestones].
  List<CountdownMilestone> get sortedMilestones {
    final sorted = List<CountdownMilestone>.of(milestones);
    sorted.sort((left, right) {
      final byDate = _calendarDate(left.targetAt)
          .compareTo(_calendarDate(right.targetAt));
      return byDate != 0 ? byDate : left.label.compareTo(right.label);
    });
    return List<CountdownMilestone>.unmodifiable(sorted);
  }

  /// The earliest milestone that is today or still ahead, or `null` when the
  /// event repeats, has no milestones, or has completed all of them.
  CountdownMilestone? nextMilestoneAt(DateTime now) {
    if (repeatRule != RepeatRule.none) {
      return null;
    }
    final today = _calendarDate(now);
    for (final milestone in sortedMilestones) {
      if (!_calendarDate(milestone.targetAt).isBefore(today)) {
        return milestone;
      }
    }
    return null;
  }

  /// Number of dated milestones whose calendar day is before [now].
  int completedMilestoneCountAt(DateTime now) {
    if (repeatRule != RepeatRule.none || milestones.isEmpty) {
      return 0;
    }
    final today = _calendarDate(now);
    var completed = 0;
    for (final milestone in milestones) {
      if (_calendarDate(milestone.targetAt).isBefore(today)) {
        completed += 1;
      }
    }
    return completed;
  }

  /// Whole calendar days from [now] to [milestone], negative once overdue.
  static int daysUntilMilestone(CountdownMilestone milestone, DateTime now) {
    return _calendarDate(milestone.targetAt)
        .difference(_calendarDate(now))
        .inDays;
  }

  Map<String, Object> toJson() {
    return <String, Object>{
      'id': id,
      'title': title,
      'targetAt': targetAt.toIso8601String(),
      'allDay': allDay,
      'repeatRule': repeatRule.name,
      'emoji': emoji,
      'colorValue': colorValue,
      'isPinned': isPinned,
      'createdAt': createdAt.toIso8601String(),
      if (note.isNotEmpty) 'note': note,
      if (startAt != null) 'startAt': startAt!.toIso8601String(),
      'coverImagePath': ?coverImagePath,
      'soundPath': ?soundPath,
      'soundName': ?soundName,
      if (milestones.isNotEmpty)
        'milestones': milestones
            .map((milestone) => milestone.toJson())
            .toList(growable: false),
    };
  }

  /// Returns the occurrence relevant at [now].
  ///
  /// A recurring event never produces an occurrence before [targetAt]. An
  /// all-day occurrence remains current for its entire calendar day.
  DateTime effectiveTargetAt(DateTime now) {
    if (repeatRule == RepeatRule.none || !_hasPassed(targetAt, now)) {
      return targetAt;
    }

    return switch (repeatRule) {
      RepeatRule.none => targetAt,
      RepeatRule.weekly => _weeklyTargetAt(now),
      RepeatRule.monthly => _monthlyTargetAt(now),
      RepeatRule.yearly => _yearlyTargetAt(now),
    };
  }

  CountdownStatus statusAt(DateTime now) {
    final target = effectiveTargetAt(now);
    return allDay
        ? _allDayStatus(target: target, now: now)
        : _timedStatus(target: target, now: now);
  }

  /// Whether this event has a completed (past) occurrence at [now] without
  /// allocating a full [CountdownStatus] presentation snapshot.
  ///
  /// Recurring events always resolve to a current or future occurrence, so
  /// only one-off events can be completed. All-day events complete when their
  /// calendar day has passed; timed events complete once their instant is
  /// strictly before [now]. This matches [statusAt]`.isPast` while giving
  /// per-second reward and timer scans a cheap scalar fast path.
  bool isCompletedAt(DateTime now) {
    if (repeatRule != RepeatRule.none) {
      return false;
    }
    if (allDay) {
      return _calendarDate(targetAt).isBefore(_calendarDate(now));
    }
    return targetAt.isBefore(now);
  }

  /// Completion ratio from [startAt] to [targetAt], or `null` when a progress
  /// bar does not apply.
  ///
  /// Progress is only shown for one-off events with an explicit start date
  /// earlier than the target, so repeating events never jump backwards after
  /// rolling over to their next occurrence.
  double? progressAt(DateTime now) {
    final start = startAt;
    if (start == null ||
        repeatRule != RepeatRule.none ||
        !start.isBefore(targetAt)) {
      return null;
    }
    final totalMicros = targetAt.difference(start).inMicroseconds;
    if (totalMicros <= 0) {
      return null;
    }
    final elapsedMicros = now.difference(start).inMicroseconds;
    return (elapsedMicros / totalMicros).clamp(0.0, 1.0).toDouble();
  }

  /// Returns the occurrence on [day]'s calendar date, or `null` if this event
  /// does not fall on that date.
  ///
  /// Used by the month calendar to mark every recurring occurrence, including
  /// occurrences that are further in the future than the next one shown on the
  /// card. Monthly and yearly events clamp to the last day of shorter months,
  /// so a 31st-of-the-month event also falls on February 28/29.
  DateTime? occurrenceOn(DateTime day) {
    final targetDate = _calendarDate(targetAt);
    final candidateDate = _calendarDate(day);
    if (candidateDate.isBefore(targetDate)) {
      return null;
    }

    final matches = switch (repeatRule) {
      RepeatRule.none => candidateDate == targetDate,
      RepeatRule.weekly => candidateDate.weekday == targetDate.weekday,
      RepeatRule.monthly =>
        candidateDate.day ==
            targetAt.day.clamp(
              1,
              _daysInMonth(candidateDate.year, candidateDate.month),
            ),
      RepeatRule.yearly =>
        candidateDate.month == targetAt.month &&
            candidateDate.day ==
                targetAt.day.clamp(
                  1,
                  _daysInMonth(candidateDate.year, candidateDate.month),
                ),
    };
    if (!matches) {
      return null;
    }
    return _withDate(
      targetAt,
      year: candidateDate.year,
      month: candidateDate.month,
      day: candidateDate.day,
    );
  }

  DateTime _weeklyTargetAt(DateTime now) {
    final elapsedCalendarDays = _calendarDate(now)
        .difference(_calendarDate(targetAt))
        .inDays;
    var elapsedWeeks = elapsedCalendarDays ~/ DateTime.daysPerWeek;
    var candidate = _withCalendarDayOffset(
      targetAt,
      elapsedWeeks * DateTime.daysPerWeek,
    );

    if (_hasPassed(candidate, now)) {
      elapsedWeeks += 1;
      candidate = _withCalendarDayOffset(
        targetAt,
        elapsedWeeks * DateTime.daysPerWeek,
      );
    }
    return candidate;
  }

  DateTime _monthlyTargetAt(DateTime now) {
    var elapsedMonths =
        (now.year - targetAt.year) * DateTime.monthsPerYear +
        now.month -
        targetAt.month;
    var candidate = _monthlyOccurrence(elapsedMonths);

    if (_hasPassed(candidate, now)) {
      elapsedMonths += 1;
      candidate = _monthlyOccurrence(elapsedMonths);
    }
    return candidate;
  }

  DateTime _yearlyTargetAt(DateTime now) {
    var elapsedYears = now.year - targetAt.year;
    var candidate = _yearlyOccurrence(elapsedYears);

    if (_hasPassed(candidate, now)) {
      elapsedYears += 1;
      candidate = _yearlyOccurrence(elapsedYears);
    }
    return candidate;
  }

  DateTime _monthlyOccurrence(int monthOffset) {
    final monthIndex =
        targetAt.year * DateTime.monthsPerYear +
        targetAt.month -
        1 +
        monthOffset;
    final year = monthIndex ~/ DateTime.monthsPerYear;
    final month = monthIndex % DateTime.monthsPerYear + 1;
    final day = targetAt.day.clamp(1, _daysInMonth(year, month));
    return _withDate(targetAt, year: year, month: month, day: day);
  }

  DateTime _yearlyOccurrence(int yearOffset) {
    final year = targetAt.year + yearOffset;
    final day = targetAt.day.clamp(1, _daysInMonth(year, targetAt.month));
    return _withDate(targetAt, year: year, month: targetAt.month, day: day);
  }

  bool _hasPassed(DateTime candidate, DateTime now) {
    if (allDay) {
      return _calendarDate(candidate).isBefore(_calendarDate(now));
    }
    return candidate.isBefore(now);
  }

  CountdownStatus _allDayStatus({
    required DateTime target,
    required DateTime now,
  }) {
    final difference = _calendarDate(target)
        .difference(_calendarDate(now))
        .inDays;
    final isPast = difference < 0;
    final isToday = difference == 0;
    return CountdownStatus(
      value: difference.abs(),
      unit: '天',
      prefix: isToday ? '就是今天' : (isPast ? '已经' : '还有'),
      target: target,
      isPast: isPast,
      isToday: isToday,
    );
  }

  CountdownStatus _timedStatus({
    required DateTime target,
    required DateTime now,
  }) {
    final difference = target.difference(now);
    final isPast = difference.isNegative;
    final absoluteDifference = difference.abs();
    final (value, unit) = _displayDuration(absoluteDifference);
    final days = absoluteDifference.inDays;
    final hours = absoluteDifference.inHours.remainder(Duration.hoursPerDay);
    final minutes = absoluteDifference.inMinutes.remainder(
      Duration.minutesPerHour,
    );
    final seconds = absoluteDifference.inSeconds.remainder(
      Duration.secondsPerMinute,
    );
    final isNow = difference == Duration.zero;
    return CountdownStatus(
      value: value,
      unit: unit,
      prefix: isNow ? '就是现在' : (isPast ? '已经' : '还有'),
      target: target,
      isPast: isPast,
      isToday: _calendarDate(target) == _calendarDate(now),
      days: days,
      hours: hours,
      minutes: minutes,
      seconds: seconds,
    );
  }

  static (int, String) _displayDuration(Duration duration) {
    if (duration >= const Duration(days: 1)) {
      return (duration.inDays, '天');
    }
    if (duration >= const Duration(hours: 1)) {
      return (duration.inHours, '小时');
    }
    if (duration >= const Duration(minutes: 1)) {
      return (duration.inMinutes, '分钟');
    }
    return (duration.inSeconds, '秒');
  }

  static DateTime _calendarDate(DateTime value) {
    return DateTime.utc(value.year, value.month, value.day);
  }

  static DateTime _withCalendarDayOffset(DateTime source, int dayOffset) {
    return _withDate(
      source,
      year: source.year,
      month: source.month,
      day: source.day + dayOffset,
    );
  }

  static DateTime _withDate(
    DateTime source, {
    required int year,
    required int month,
    required int day,
  }) {
    if (source.isUtc) {
      return DateTime.utc(
        year,
        month,
        day,
        source.hour,
        source.minute,
        source.second,
        source.millisecond,
        source.microsecond,
      );
    }
    return DateTime(
      year,
      month,
      day,
      source.hour,
      source.minute,
      source.second,
      source.millisecond,
      source.microsecond,
    );
  }

  static int _daysInMonth(int year, int month) {
    return DateTime.utc(year, month + 1, 0).day;
  }

  static String _readString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is String) {
      return value;
    }
    throw FormatException('$key must be a string');
  }

  static bool _readBool(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is bool) {
      return value;
    }
    throw FormatException('$key must be a boolean');
  }

  static String? _readNullableString(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value == null) {
      return null;
    }
    if (value is String) {
      return value;
    }
    throw FormatException('$key must be a string or null');
  }

  /// Optional media metadata uses JSON Schema `minLength: 1`. Treat an empty
  /// legacy string like an absent value so a load/save round-trip stays within
  /// the shared contract instead of persisting `"coverImagePath": ""`.
  static String? _readOptionalMediaString(
    Map<String, dynamic> json,
    String key,
  ) {
    final value = _readNullableString(json, key);
    return value == null || value.isEmpty ? null : value;
  }

  static int _readInt(Map<String, dynamic> json, String key) {
    final value = json[key];
    if (value is int) {
      return value;
    }
    throw FormatException('$key must be an integer');
  }

  static DateTime _readDateTime(
    Map<String, dynamic> json,
    String key, {
    required bool normalizeTimeZone,
  }) {
    final value = _readString(json, key);
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('$key must be an ISO-8601 date-time');
    }
    return normalizeTimeZone
        ? _normalizeImportedDateTime(value, parsed, allDay: false)
        : parsed;
  }

  static DateTime _readTargetAt(
    Map<String, dynamic> json,
    String key, {
    required bool allDay,
    required bool normalizeTimeZone,
  }) {
    final value = _readString(json, key);
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('$key must be an ISO-8601 date-time');
    }
    return normalizeTimeZone
        ? _normalizeImportedDateTime(value, parsed, allDay: allDay)
        : parsed;
  }

  static DateTime? _readNullableDateTime(
    Map<String, dynamic> json,
    String key, {
    bool allDay = false,
    required bool normalizeTimeZone,
  }) {
    final value = _readNullableString(json, key);
    if (value == null) {
      return null;
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null) {
      throw FormatException('$key must be an ISO-8601 date-time or null');
    }
    return normalizeTimeZone
        ? _normalizeImportedDateTime(value, parsed, allDay: allDay)
        : parsed;
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is CountdownEvent &&
            id == other.id &&
            title == other.title &&
            targetAt == other.targetAt &&
            allDay == other.allDay &&
            repeatRule == other.repeatRule &&
            emoji == other.emoji &&
            colorValue == other.colorValue &&
            isPinned == other.isPinned &&
            note == other.note &&
            startAt == other.startAt &&
            coverImagePath == other.coverImagePath &&
            soundPath == other.soundPath &&
            soundName == other.soundName &&
            createdAt == other.createdAt &&
            _sameMilestones(milestones, other.milestones);
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    targetAt,
    allDay,
    repeatRule,
    emoji,
    colorValue,
    isPinned,
    note,
    startAt,
    coverImagePath,
    soundPath,
    soundName,
    createdAt,
    Object.hashAll(milestones),
  );
}
