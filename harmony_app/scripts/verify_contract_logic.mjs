#!/usr/bin/env node
/**
 * Desktop reference-vector check for the HarmonyOS ArkTS contract logic.
 * The ArkTS sources cannot be compiled without the HarmonyOS SDK; this script
 * mirrors the exact canonical JSON, duplicate signature and occurrence rules
 * to prove that fixtures from shared_contracts produce the same results.
 */
import fs from 'node:fs';
import path from 'node:path';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..', '..');
const shared = path.join(root, 'shared_contracts');

function readJson(p) { return JSON.parse(fs.readFileSync(p, 'utf8')); }
function canonicalEvent(e) {
  const fields = [];
  fields.push(`"allDay":${e.allDay ? 'true' : 'false'}`);
  fields.push(`"colorValue":${e.colorValue}`);
  if (e.coverImagePath !== undefined) fields.push(`"coverImagePath":${JSON.stringify(e.coverImagePath)}`);
  fields.push(`"createdAt":${JSON.stringify(e.createdAt)}`);
  fields.push(`"emoji":${JSON.stringify(e.emoji)}`);
  fields.push(`"id":${JSON.stringify(e.id)}`);
  fields.push(`"isPinned":${e.isPinned ? 'true' : 'false'}`);
  if (e.milestones !== undefined) {
    const items = e.milestones.map((m) => `{"label":${JSON.stringify(m.label)},"targetAt":${JSON.stringify(m.targetAt)}}`).join(',');
    fields.push(`"milestones":[${items}]`);
  }
  if (e.note !== undefined) fields.push(`"note":${JSON.stringify(e.note)}`);
  fields.push(`"repeatRule":${JSON.stringify(e.repeatRule)}`);
  if (e.soundName !== undefined) fields.push(`"soundName":${JSON.stringify(e.soundName)}`);
  if (e.soundPath !== undefined) fields.push(`"soundPath":${JSON.stringify(e.soundPath)}`);
  if (e.startAt !== undefined) fields.push(`"startAt":${JSON.stringify(e.startAt)}`);
  fields.push(`"targetAt":${JSON.stringify(e.targetAt)}`);
  fields.push(`"title":${JSON.stringify(e.title)}`);
  return `{${fields.join(',')}}`;
}
function canonicalEvents(events) { return `[${events.map(canonicalEvent).join(',')}]`; }
function sha256(text) { return crypto.createHash('sha256').update(text, 'utf8').digest('hex'); }

function parseDateParts(raw) {
  const m = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d{1,6}))?)?(Z|[+-]\d{2}:\d{2})?$/.exec(raw);
  if (!m) throw new Error(`invalid date-time ${raw}`);
  const fraction = m[7] ?? '';
  const padded = (fraction + '000000').slice(0, 6);
  return {
    year: +m[1], month: +m[2], day: +m[3], hour: +m[4], minute: +m[5],
    second: m[6] === undefined ? 0 : +m[6],
    millisecond: parseInt(padded.slice(0, 3), 10),
    microsRemainder: parseInt(padded.slice(3, 6), 10),
    hasZone: m[8] !== undefined,
  };
}
function parseEventDateTime(raw, allDay) {
  const p = parseDateParts(raw);
  if (allDay || !p.hasZone) return new Date(p.year, p.month - 1, p.day, p.hour, p.minute, p.second, p.millisecond);
  return new Date(raw);
}
function epochMicros(raw, allDay) {
  const p = parseDateParts(raw);
  return parseEventDateTime(raw, allDay).getTime() * 1000 + p.microsRemainder;
}
function duplicateSignature(e) {
  return `${e.title.trim().toLowerCase()}|${epochMicros(e.targetAt, e.allDay)}|${e.allDay}|${e.repeatRule}`;
}
function startOfDay(d) { return new Date(d.getFullYear(), d.getMonth(), d.getDate()); }
function hasPassed(candidate, now, allDay) {
  return allDay ? startOfDay(candidate).getTime() < startOfDay(now).getTime() : candidate.getTime() < now.getTime();
}
function effectiveTargetAt(event, now) {
  const target = parseEventDateTime(event.targetAt, event.allDay);
  if (event.repeatRule === 'none' || !hasPassed(target, now, event.allDay)) return target;
  if (event.repeatRule === 'weekly') {
    const days = Math.floor((startOfDay(now).getTime() - startOfDay(target).getTime()) / 86400000);
    let weeks = Math.floor(days / 7);
    let candidate = new Date(target.getTime()); candidate.setDate(target.getDate() + weeks * 7);
    if (hasPassed(candidate, now, event.allDay)) { weeks += 1; candidate = new Date(target.getTime()); candidate.setDate(target.getDate() + weeks * 7); }
    return candidate;
  }
  if (event.repeatRule === 'monthly') {
    const monthOcc = (offset) => {
      const index = target.getFullYear() * 12 + target.getMonth() + offset;
      const year = Math.floor(index / 12);
      const month0 = ((index % 12) + 12) % 12;
      const lastDay = new Date(year, month0 + 1, 0).getDate();
      return new Date(year, month0, Math.min(target.getDate(), lastDay), target.getHours(), target.getMinutes(), target.getSeconds(), target.getMilliseconds());
    };
    let months = (now.getFullYear() - target.getFullYear()) * 12 + now.getMonth() - target.getMonth();
    let candidate = monthOcc(months);
    if (hasPassed(candidate, now, event.allDay)) { months += 1; candidate = monthOcc(months); }
    return candidate;
  }
  if (event.repeatRule === 'yearly') {
    const yearOcc = (offset) => {
      const year = target.getFullYear() + offset;
      const lastDay = new Date(year, target.getMonth() + 1, 0).getDate();
      return new Date(year, target.getMonth(), Math.min(target.getDate(), lastDay), target.getHours(), target.getMinutes(), target.getSeconds(), target.getMilliseconds());
    };
    let years = now.getFullYear() - target.getFullYear();
    let candidate = yearOcc(years);
    if (hasPassed(candidate, now, event.allDay)) { years += 1; candidate = yearOcc(years); }
    return candidate;
  }
  return target;
}

const contract = readJson(path.join(shared, 'contracts/platform-contract.json'));
const store = readJson(path.join(shared, 'fixtures/valid/countdown-store-v2.json'));
const v1 = readJson(path.join(shared, 'fixtures/valid/countdown-store-v1.json'));
const manifest = readJson(path.join(shared, 'fixtures/valid/full-backup-manifest.json'));
const constants = fs.readFileSync(path.join(root, 'harmony_app/entry/src/main/ets/contract/ContractModels.ets'), 'utf8');

const assert = (condition, message) => { if (!condition) { console.error(`FAIL: ${message}`); process.exit(1); } };
const digest = sha256(canonicalEvents(store.events));
assert(digest === store.integrity.digest, 'Harmony canonical JSON + SHA-256 matches Flutter v2 fixture digest');
assert(v1.schemaVersion === contract.storage.legacySchemaVersion, 'legacy schema version alignment');
assert(manifest.format === contract.backup.format, 'backup format alignment');
assert(!constants.includes('android') && !constants.includes('AndroidManifest'), 'no Android dependency in Harmony contract models');

// Duplicate signature vectors use microsecond precision.
assert(duplicateSignature(store.events[0]) === `新年倒计时|${new Date(2027, 0, 1, 0, 0, 0, 0).getTime() * 1000}|true|yearly`, 'all-day duplicate signature');
assert(duplicateSignature(store.events[1]) === `产品发布|${new Date(2027, 2, 15, 14, 30, 0, 0).getTime() * 1000}|false|none`, 'timed duplicate signature');

// Occurrence rules: all-day does not roll before its calendar day passes;
// monthly clamp to Feb 28/29, weekly advances by calendar days.
const monthly = { id: 'm', title: 'm', targetAt: '2026-01-31T09:00:00.000', allDay: false, repeatRule: 'monthly', emoji: '📅', colorValue: 1, isPinned: false, createdAt: '2026-01-01T00:00:00.000' };
const jan31Now = new Date(2026, 0, 31, 8, 0, 0);
assert(effectiveTargetAt(monthly, jan31Now).getTime() === new Date(2026, 0, 31, 9, 0, 0).getTime(), 'monthly keeps current occurrence');
const febNow = new Date(2026, 1, 10, 0, 0, 0);
assert(effectiveTargetAt(monthly, febNow).getDate() === 28, 'monthly clamps to last day of February');
const yearly = { ...monthly, targetAt: '2024-02-29T00:00:00.000', allDay: true, repeatRule: 'yearly' };
assert(effectiveTargetAt(yearly, new Date(2026, 1, 1)).getDate() === 28, 'yearly leap day clamps to Feb 28');
const weekly = { ...monthly, targetAt: '2026-01-05T09:00:00.000', allDay: false, repeatRule: 'weekly' };
assert(effectiveTargetAt(weekly, new Date(2026, 0, 19, 10, 0, 0)).getTime() === new Date(2026, 0, 26, 9, 0, 0).getTime(), 'weekly rolls to next calendar week');

// Static source-level checks: required native capabilities have explicit services.
for (const file of [
  'entry/src/main/ets/services/DataExchangeService.ets',
  'entry/src/main/ets/services/AudioService.ets',
  'entry/src/main/ets/services/ReminderService.ets',
  'entry/src/main/ets/services/StorageService.ets',
]) {
  assert(fs.existsSync(path.join(root, 'harmony_app', file)), `missing ${file}`);
}
console.log('PASS HarmonyOS reference contract vectors: canonical digest, duplicate signature, repeat rules, native service files');
