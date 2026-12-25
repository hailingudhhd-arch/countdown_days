import 'package:countdown_days/features/countdowns/domain/countdown_event.dart';
import 'package:countdown_days/platform/platform_io.dart';
import 'package:flutter/services.dart';

class AndroidAlarmSyncResult {
  const AndroidAlarmSyncResult({
    required this.scheduledCount,
    required this.exactAlarmAllowed,
    required this.notificationAllowed,
  });

  final int scheduledCount;
  final bool exactAlarmAllowed;
  final bool notificationAllowed;
}

/// Thin Flutter-to-Android bridge for deadline alarms.
///
/// No Flutter background isolate is used: Android stores a compact copy of the
/// next occurrences and can therefore alert after the Dart VM is suspended or
/// reclaimed.
class AndroidCountdownAlarmBridge {
  const AndroidCountdownAlarmBridge();

  static const MethodChannel _channel = MethodChannel(
    'countdown_days/android_alarm',
  );

  bool get isSupported => Platform.isAndroid;

  Future<AndroidAlarmSyncResult> synchronize(
    List<CountdownEvent> events, {
    DateTime? now,
  }) async {
    if (!isSupported) {
      return const AndroidAlarmSyncResult(
        scheduledCount: 0,
        exactAlarmAllowed: true,
        notificationAllowed: true,
      );
    }
    final reference = now ?? DateTime.now();
    final alarms = events
        .map((event) {
          final target = event.targetAt.toLocal();
          final occurrence = event.effectiveTargetAt(reference).toLocal();
          return <String, Object?>{
            'id': event.id,
            'title': event.title,
            'emoji': event.emoji,
            'triggerAtMillis': occurrence.millisecondsSinceEpoch,
            'targetYear': target.year,
            'targetMonth': target.month,
            'targetDay': target.day,
            'targetHour': target.hour,
            'targetMinute': target.minute,
            'targetSecond': target.second,
            'allDay': event.allDay,
            'repeatRule': event.repeatRule.name,
            'soundPath': event.soundPath,
            'soundName': event.soundName,
          };
        })
        .toList(growable: false);
    final raw = await _channel.invokeMapMethod<String, Object?>(
      'syncAlarms',
      <String, Object?>{'alarms': alarms},
    );
    return AndroidAlarmSyncResult(
      scheduledCount: (raw?['scheduledCount'] as num?)?.toInt() ?? 0,
      exactAlarmAllowed: raw?['exactAlarmAllowed'] as bool? ?? false,
      notificationAllowed: raw?['notificationAllowed'] as bool? ?? false,
    );
  }

  Future<bool> requestNotificationPermission() async {
    if (!isSupported) {
      return true;
    }
    return await _channel.invokeMethod<bool>('requestNotificationPermission') ??
        false;
  }

  Future<bool> canScheduleExactAlarms() async {
    if (!isSupported) {
      return true;
    }
    return await _channel.invokeMethod<bool>('canScheduleExactAlarms') ?? false;
  }

  Future<void> openExactAlarmSettings() async {
    if (isSupported) {
      await _channel.invokeMethod<void>('openExactAlarmSettings');
    }
  }

  Future<void> stopAlarmSound() async {
    if (isSupported) {
      await _channel.invokeMethod<void>('stopAlarmSound');
    }
  }
}
