#!/usr/bin/env node
/**
 * JS / ArkTS-compatible side of the cross-language compatibility lab.
 * Mirrors canonical JSON, SHA-256 and date semantics used by Dart/Kotlin.
 */
import crypto from 'node:crypto';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const compatDir = path.resolve(here, '..', '..', 'shared_contracts', 'fixtures', 'compat');
const vectors = JSON.parse(fs.readFileSync(path.join(compatDir, 'vectors.json'), 'utf8'));

function canonical(value) {
  if (value === null || typeof value !== 'object') return JSON.stringify(value);
  if (Array.isArray(value)) return '[' + value.map(canonical).join(',') + ']';
  const keys = Object.keys(value).sort();
  return '{' + keys.map((k) => JSON.stringify(k) + ':' + canonical(value[k])).join(',') + '}';
}
function sha256(value) {
  return crypto.createHash('sha256').update(canonical(value), 'utf8').digest('hex');
}
function fail(msg) {
  console.error('FAIL compat (js/arkts): ' + msg);
  process.exit(1);
}
function parseInstant(iso) {
  const ms = Date.parse(iso);
  if (Number.isNaN(ms)) fail('invalid ISO timestamp ' + iso);
  return ms;
}
function utcIso(ms) {
  return new Date(ms).toISOString();
}

let checked = 0;
for (const vector of vectors.vectors) {
  const payload = JSON.parse(fs.readFileSync(path.join(compatDir, vector.file), 'utf8'));
  const text = canonical(payload);
  if (text !== vector.canonical) fail(vector.name + ' canonical mismatch');
  if (sha256(payload) !== vector.sha256) fail(vector.name + ' sha256 mismatch');
  if (canonical(JSON.parse(text)) !== text) fail(vector.name + ' canonical round-trip mismatch');
  checked += 1;
}
for (const vector of vectors.dateSemantics) {
  const epochMs = parseInstant(vector.input);
  if (epochMs !== vector.epochMs) fail(vector.name + ' epochMs mismatch');
  const iso = utcIso(epochMs);
  if (iso !== vector.utcIso) fail(vector.name + ' utcIso mismatch: ' + iso);
  if (vector.input.slice(0, 10) !== vector.dateKey) fail(vector.name + ' dateKey mismatch');
  for (const milestone of vector.milestones || []) {
    const offset = parseInstant(milestone.targetAt) - epochMs;
    const expected = vector.milestoneOffsets.find((m) => m.label === milestone.label);
    if (!expected || offset !== expected.offsetMs) fail(vector.name + ' milestone offset mismatch');
  }
  checked += 1;
}
const syncDoc = JSON.parse(fs.readFileSync(
  path.resolve(compatDir, '../valid/sync-envelope-incremental.json'), 'utf8'));
const syncPayload = {
  schemaVersion: syncDoc.schemaVersion,
  sourcePlatform: syncDoc.sourcePlatform,
  baseRevision: syncDoc.baseRevision,
  revision: syncDoc.revision,
  events: syncDoc.events,
  deletedEventIds: syncDoc.deletedEventIds,
  pendingOps: syncDoc.pendingOps,
  conflicts: syncDoc.conflicts,
  resources: syncDoc.resources,
};
if (syncDoc.schemaVersion >= 2) {
  syncPayload.eventRevisions = syncDoc.eventRevisions || {};
  syncPayload.tombstones = syncDoc.tombstones || [];
}
if (sha256(syncPayload) !== syncDoc.payloadSha256) fail('sync payload digest mismatch');
checked += 1;
console.log(`PASS compat vectors (js/arkts-compatible): ${checked} checks`);
