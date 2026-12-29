import { CountdownEventJson, CountdownMilestone, CountdownStatus, RepeatRule } from '../contract/ContractModels';

const DATE_PATTERN: RegExp = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?(Z|[+-]\d{2}:\d{2})?$/;

export interface ParsedDateParts {
  year: number;
  month: number;
  day: number;
  hour: number;
  minute: number;
  second: number;
  millisecond: number;
  microsecondRemainder: number;
  hasZone: boolean;
}

export function parseDateParts(raw: string): ParsedDateParts {
  const match = DATE_PATTERN.exec(raw);
  if (match === null) {
    throw new Error('目标时间不是有效的 ISO-8601 日期时间：' + raw);
  }
  const fraction = match[7] === undefined ? '' : match[7];
  const padded = (fraction + '000000').substring(0, 6);
  const millis = Number.parseInt(padded.substring(0, 3));
  const microsRemainder = Number.parseInt(padded.substring(3, 6));
  const zone = match[8] === undefined ? '' : match[8];
  return {
    year: Number.parseInt(match[1]),
    month: Number.parseInt(match[2]),
    day: Number.parseInt(match[3]),
    hour: Number.parseInt(match[4]),
    minute: Number.parseInt(match[5]),
    second: match[6] === undefined ? 0 : Number.parseInt(match[6]),
    millisecond: millis,
    microsecondRemainder: microsRemainder,
    hasZone: zone.length > 0
  };
}

function localDate(parts: ParsedDateParts): Date {
  return new Date(
    parts.year,
    parts.month - 1,
    parts.day,
    parts.hour,
    parts.minute,
    parts.second,
    parts.millisecond
  );
}

/** All-day values preserve written local fields; timed values honor Z/offset. */
export function parseEventDateTime(raw: string, allDay: boolean): Date {
  const parts = parseDateParts(raw);
  if (allDay || !parts.hasZone) {
    return localDate(parts);
  }
  return new Date(raw);
}

export function startOfDay(value: Date): Date {
  return new Date(value.getFullYear(), value.getMonth(), value.getDate());
}

function daysInMonth(year: number, month: number): number {
  return new Date(year, month, 0).getDate();
}

function hasPassed(candidate: Date, now: Date, allDay: boolean): boolean {
  if (allDay) {
    return startOfDay(candidate).getTime() < startOfDay(now).getTime();
  }
  return candidate.getTime() < now.getTime();
}

function monthlyOccurrence(target: Date, offset: number): Date {
  const monthIndex = target.getFullYear() * 12 + target.getMonth() + offset;
  const year = Math.floor(monthIndex / 12);
  const monthIndexInYear = ((monthIndex % 12) + 12) % 12;
  const day = Math.min(target.getDate(), daysInMonth(year, monthIndexInYear + 1));
  return new Date(
    year,
    monthIndexInYear,
    day,
    target.getHours(),
    target.getMinutes(),
    target.getSeconds(),
    target.getMilliseconds()
  );
}

export function effectiveTargetAt(event: CountdownEventJson, now: Date): Date {
  const target = parseEventDateTime(event.targetAt, event.allDay);
  if (event.repeatRule === RepeatRule.NONE || !hasPassed(target, now, event.allDay)) {
    return target;
  }
  if (event.repeatRule === RepeatRule.WEEKLY) {
    const calendarDays = Math.floor(
      (startOfDay(now).getTime() - startOfDay(target).getTime()) / 86400000
    );
    let weeks = Math.floor(calendarDays / 7);
    let candidate = new Date(target.getTime());
    candidate.setDate(target.getDate() + weeks * 7);
    if (hasPassed(candidate, now, event.allDay)) {
      weeks += 1;
      candidate = new Date(target.getTime());
      candidate.setDate(target.getDate() + weeks * 7);
    }
    return candidate;
  }
  if (event.repeatRule === RepeatRule.MONTHLY) {
    let months = (now.getFullYear() - target.getFullYear()) * 12 + now.getMonth() - target.getMonth();
    let candidate = monthlyOccurrence(target, months);
    if (hasPassed(candidate, now, event.allDay)) {
      months += 1;
      candidate = monthlyOccurrence(target, months);
    }
    return candidate;
  }
  if (event.repeatRule === RepeatRule.YEARLY) {
    let years = now.getFullYear() - target.getFullYear();
    const build = (offset: number): Date => {
      const year = target.getFullYear() + offset;
      const day = Math.min(target.getDate(), daysInMonth(year, target.getMonth() + 1));
      return new Date(
        year,
        target.getMonth(),
        day,
        target.getHours(),
        target.getMinutes(),
        target.getSeconds(),
        target.getMilliseconds()
      );
    };
    let candidate = build(years);
    if (hasPassed(candidate, now, event.allDay)) {
      years += 1;
      candidate = build(years);
    }
    return candidate;
  }
  return target;
}

export function statusAt(event: CountdownEventJson, now: Date): CountdownStatus {
  const target = effectiveTargetAt(event, now);
  if (event.allDay) {
    const diffDays = Math.round(
      (startOfDay(target).getTime() - startOfDay(now).getTime()) / 86400000
    );
    const isPast = diffDays < 0;
    const isToday = diffDays === 0;
    const text = isToday ? '就是今天' : (isPast ? '已经 ' + Math.abs(diffDays) + ' 天' : '还有 ' + diffDays + ' 天');
    return { target, isPast, isToday, days: Math.abs(diffDays), hours: 0, minutes: 0, seconds: 0, text };
  }
  const diff = target.getTime() - now.getTime();
  const absolute = Math.abs(diff);
  const days = Math.floor(absolute / 86400000);
  const hours = Math.floor((absolute % 86400000) / 3600000);
  const minutes = Math.floor((absolute % 3600000) / 60000);
  const seconds = Math.floor((absolute % 60000) / 1000);
  const isPast = diff < 0;
  const isToday = startOfDay(target).getTime() === startOfDay(now).getTime();
  const text = isPast
    ? '已经 ' + days + ' 天 ' + hours + ' 小时'
    : '还有 ' + days + ' 天 ' + hours + ' 小时';
  return { target, isPast, isToday, days, hours, minutes, seconds, text };
}

/** Microseconds since Unix epoch, including sub-millisecond digits. */
export function epochMicros(raw: string, allDay: boolean): number {
  const parts = parseDateParts(raw);
  const date = parseEventDateTime(raw, allDay);
  return date.getTime() * 1000 + parts.microsecondRemainder;
}

/** Cross-platform duplicate signature defined by Data Contract v1. */
export function duplicateSignature(event: CountdownEventJson): string {
  return event.title.trim().toLowerCase() + '|' +
    epochMicros(event.targetAt, event.allDay).toString() + '|' +
    (event.allDay ? 'true' : 'false') + '|' +
    event.repeatRule;
}

function pad(value: number, width: number): string {
  return value.toString().padStart(width, '0');
}

function formatLocalDateTime(date: Date): string {
  return pad(date.getFullYear(), 4) + '-' + pad(date.getMonth() + 1, 2) + '-' +
    pad(date.getDate(), 2) + 'T' + pad(date.getHours(), 2) + ':' +
    pad(date.getMinutes(), 2) + ':' + pad(date.getSeconds(), 2) + '.' +
    pad(date.getMilliseconds(), 3);
}

/**
 * Import rule: timed values convert to local time; all-day values preserve the
 * written calendar date/time exactly (dropping only a trailing zone marker).
 */
export function normalizeImportedDateTime(raw: string, allDay: boolean): string {
  const parts = parseDateParts(raw);
  if (allDay) {
    return pad(parts.year, 4) + '-' + pad(parts.month, 2) + '-' + pad(parts.day, 2) + 'T' +
      pad(parts.hour, 2) + ':' + pad(parts.minute, 2) + ':' + pad(parts.second, 2) + '.' +
      pad(parts.millisecond, 3);
  }
  return formatLocalDateTime(parseEventDateTime(raw, false));
}

export function normalizeImportedEvent(event: CountdownEventJson): CountdownEventJson {
  const normalized: CountdownEventJson = {
    id: event.id,
    title: event.title,
    targetAt: normalizeImportedDateTime(event.targetAt, event.allDay),
    allDay: event.allDay,
    repeatRule: event.repeatRule,
    emoji: event.emoji,
    colorValue: event.colorValue,
    isPinned: event.isPinned,
    createdAt: normalizeImportedDateTime(event.createdAt, false)
  };
  if (event.note !== undefined) normalized.note = event.note;
  if (event.startAt !== undefined) normalized.startAt = normalizeImportedDateTime(event.startAt, event.allDay);
  if (event.coverImagePath !== undefined) normalized.coverImagePath = event.coverImagePath;
  if (event.soundPath !== undefined) normalized.soundPath = event.soundPath;
  if (event.soundName !== undefined) normalized.soundName = event.soundName;
  if (event.milestones !== undefined) {
    normalized.milestones = event.milestones.map((item: CountdownMilestone): CountdownMilestone => {
      return {
        label: item.label,
        targetAt: normalizeImportedDateTime(item.targetAt, event.allDay)
      };
    });
  }
  return normalized;
}

export function validateEvent(event: CountdownEventJson): string[] {
  const errors: string[] = [];
  if (event.id.trim().length === 0) errors.push('事件 id 不能为空');
  if (event.title.trim().length === 0) errors.push('事件标题不能为空');
  try {
    parseEventDateTime(event.targetAt, event.allDay);
  } catch (error) {
    errors.push('事件 targetAt 格式无效');
  }
  try {
    parseEventDateTime(event.createdAt, false);
  } catch (error) {
    errors.push('事件 createdAt 格式无效');
  }
  const repeatRules: string[] = [RepeatRule.NONE, RepeatRule.WEEKLY, RepeatRule.MONTHLY, RepeatRule.YEARLY];
  if (repeatRules.indexOf(event.repeatRule) < 0) {
    errors.push('事件 repeatRule 不在契约枚举中');
  }
  if (!Number.isInteger(event.colorValue) || event.colorValue < 0 || event.colorValue > 4294967295) {
    errors.push('事件 colorValue 超出无符号 32 位范围');
  }
  return errors;
}
