/**
 * Cross-platform contract v1.
 * Values mirror shared_contracts/contracts/platform-contract.json.
 */
export const CONTRACT_VERSION: number = 1;
export const STORE_SCHEMA_VERSION: number = 2;
export const LEGACY_STORE_SCHEMA_VERSION: number = 1;
export const INTEGRITY_ALGORITHM: string = 'sha256';
export const FULL_BACKUP_FORMAT: string = 'countdown-days-full-backup';
export const FULL_BACKUP_FORMAT_VERSION: number = 2;
export const LEGACY_FULL_BACKUP_FORMAT_VERSION: number = 1;
export const FULL_BACKUP_EXTENSION: string = 'cdbak';
export const FULL_BACKUP_APP_NAME: string = '倒数日';
export const FULL_BACKUP_REQUIRED_FILES: string[] = [
  'manifest.json',
  'countdowns.json',
  'pet-companion.v1.json',
  'glass-settings.v1.json'
];
export const FULL_BACKUP_PET_FILE: string = 'pet-companion.v1.json';
export const FULL_BACKUP_SETTINGS_FILE: string = 'glass-settings.v1.json';
export const MAX_ARCHIVE_BYTES: number = 256 * 1024 * 1024;
export const MAX_UNCOMPRESSED_BYTES: number = 512 * 1024 * 1024;
export const MAX_ARCHIVE_ENTRIES: number = 5000;
export const MAX_JSON_BYTES: number = 20 * 1024 * 1024;
export const MAX_COVER_BYTES: number = 10 * 1024 * 1024;
export const MAX_AUDIO_BYTES: number = 50 * 1024 * 1024;
export const MAX_BACKGROUND_BYTES: number = 10 * 1024 * 1024;
export const MAX_SNAPSHOT_ATTEMPTS: number = 5;
export const REPEAT_RULES: string[] = ['none', 'weekly', 'monthly', 'yearly'];

export enum RepeatRule {
  NONE = 'none',
  WEEKLY = 'weekly',
  MONTHLY = 'monthly',
  YEARLY = 'yearly'
}

export interface CountdownMilestone {
  label: string;
  targetAt: string;
}

/** Canonical JSON event shape shared with Flutter schema v2. */
export interface CountdownEventJson {
  id: string;
  title: string;
  targetAt: string;
  allDay: boolean;
  repeatRule: string;
  emoji: string;
  colorValue: number;
  isPinned: boolean;
  createdAt: string;
  note?: string;
  startAt?: string;
  coverImagePath?: string;
  soundPath?: string;
  soundName?: string;
  milestones?: CountdownMilestone[];
}

export interface StoreIntegrity {
  algorithm: string;
  digest: string;
}

export interface CountdownStoreEnvelope {
  schemaVersion: number;
  integrity?: StoreIntegrity;
  events: CountdownEventJson[];
}

export interface FullBackupFileEntry {
  path: string;
  role: string;
  required: boolean;
  byteSize: number;
  sha256: string;
}

export interface FullBackupReference {
  from: string;
  to: string;
  type: string;
}

export interface FullBackupManifest {
  format: string;
  formatVersion: number;
  appName: string;
  appVersion?: string;
  createdAt: string;
  eventCount: number;
  coverCount: number;
  audioCount: number;
  dataFiles?: FullBackupFileEntry[];
  resourceFiles?: FullBackupFileEntry[];
  references?: FullBackupReference[];
  moduleRevisions?: Record<string, string>;
  snapshotAttempt?: number;
}

export interface CountdownStatus {
  target: Date;
  isPast: boolean;
  isToday: boolean;
  days: number;
  hours: number;
  minutes: number;
  seconds: number;
  text: string;
}
