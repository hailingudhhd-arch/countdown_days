import { common } from '@kit.AbilityKit';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { CountdownEventJson } from '../contract/ContractModels';
import { effectiveTargetAt } from '../domain/CountdownCalculator';

export interface ScheduledReminder {
  reminderId: number;
  eventId: string;
  triggerAt: Date;
}

/**
 * Schedules native HarmonyOS reminders. Publication requires the user-visible
 * ohos.permission.PUBLISH_AGENT_REMINDER declaration in module.json5 and the
 * runtime notification permission flow below.
 */
export class ReminderService {
  static async requestPermission(context: common.UIAbilityContext): Promise<boolean> {
    try {
      await notificationManager.requestEnableNotification(context);
      return true;
    } catch (error) {
      return false;
    }
  }

  static async schedule(event: CountdownEventJson, now: Date): Promise<ScheduledReminder> {
    const target = effectiveTargetAt(event, now);
    const reminder: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: target.getFullYear(),
        month: target.getMonth() + 1,
        day: target.getDate(),
        hour: target.getHours(),
        minute: target.getMinutes(),
        second: target.getSeconds()
      },
      title: event.title,
      content: '倒数日到期提醒',
      notificationId: Date.now() % 1000000,
      slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION
    };
    const reminderId = await reminderAgentManager.publishReminder(reminder);
    return { reminderId, eventId: event.id, triggerAt: target };
  }

  static async cancel(reminderId: number): Promise<void> {
    await reminderAgentManager.cancelReminder(reminderId);
  }

  static async publishNow(event: CountdownEventJson): Promise<void> {
    const request: notificationManager.NotificationRequest = {
      id: Math.floor(Date.now() / 1000) % 1000000,
      content: {
        notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
        normal: {
          title: event.title,
          text: '倒数日事件提醒',
          additionalText: ''
        }
      }
    };
    await notificationManager.publish(request);
  }
}
