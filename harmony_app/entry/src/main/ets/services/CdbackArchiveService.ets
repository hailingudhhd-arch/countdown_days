import { common } from '@kit.AbilityKit';
import { zlib } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import {
  CountdownEventJson,
  FULL_BACKUP_APP_NAME,
  FULL_BACKUP_FORMAT,
  FULL_BACKUP_FORMAT_VERSION,
  FULL_BACKUP_PET_FILE,
  FULL_BACKUP_SETTINGS_FILE,
  FullBackupFileEntry,
  FullBackupManifest,
  FullBackupReference,
  MAX_ARCHIVE_BYTES,
  MAX_ARCHIVE_ENTRIES,
  MAX_AUDIO_BYTES,
  MAX_BACKGROUND_BYTES,
  MAX_COVER_BYTES,
  MAX_JSON_BYTES,
  MAX_SNAPSHOT_ATTEMPTS,
  MAX_UNCOMPRESSED_BYTES
} from '../contract/ContractModels';
import { sha256BytesHex } from '../contract/CryptoUtil';
import { isSafeArchivePath, ZipDirectoryEntry, ZipDirectoryReader, ZipEntryInput, ZipStoreWriter } from '../contract/ZipStoreCodec';
import { DataExchangeService, ImportPreview } from './DataExchangeService';

export const HARMONY_BACKUP_APP_VERSION: string = '0.1.2+3';

export interface CdbackExportResult {
  fileName: string;
  uri: string;
  byteSize: number;
  eventCount: number;
  coverCount: number;
  audioCount: number;
}

export interface CdbackImportResult {
  eventCount: number;
  coverCount: number;
  audioCount: number;
  petName: string;
  settingsSchemaVersion: number;
}

interface PetBackupJson {
  schemaVersion?: number;
  name?: string;
  level?: number;
  experience?: number;
  happiness?: number;
  energy?: number;
  lastCaredAt?: string;
}

interface SettingsBackupJson {
  schemaVersion?: number;
  backgroundPath?: string;
}

interface FileSnapshot {
  path: string;
  existed: boolean;
  backupPath: string;
}

interface LoadedFile {
  bytes: Uint8Array;
  entry: FullBackupFileEntry;
}

class CdbackManifestValidator {
  static parse(text: string): FullBackupManifest {
    let raw: FullBackupManifest;
    try {
      raw = JSON.parse(text) as FullBackupManifest;
    } catch (error) {
      throw new Error('manifest.json 不是有效的 JSON 文件。');
    }
    if (raw === null || typeof raw !== 'object') {
      throw new Error('manifest.json 顶层必须是 JSON 对象。');
    }
    if (raw.format !== FULL_BACKUP_FORMAT) {
      throw new Error('备份格式标识无效。');
    }
    if (raw.formatVersion !== FULL_BACKUP_FORMAT_VERSION) {
      throw new Error('仅支持 v2 完整备份，当前版本：' + String(raw.formatVersion));
    }
    if (raw.appName !== FULL_BACKUP_APP_NAME) {
      throw new Error('备份 appName 无效。');
    }
    if (typeof raw.appVersion !== 'string' || raw.appVersion.trim().length === 0) {
      throw new Error('manifest.json 缺少有效的 appVersion 字段。');
    }
    if (typeof raw.createdAt !== 'string' || Number.isNaN(Date.parse(raw.createdAt))) {
      throw new Error('manifest.json 的 createdAt 字段无效。');
    }
    const eventCount = raw.eventCount;
    const coverCount = raw.coverCount;
    const audioCount = raw.audioCount;
    const attempt = raw.snapshotAttempt;
    if (typeof eventCount !== 'number' || eventCount < 0 ||
      typeof coverCount !== 'number' || coverCount < 0 ||
      typeof audioCount !== 'number' || audioCount < 0) {
      throw new Error('manifest.json 的计数字段无效。');
    }
    if (typeof attempt !== 'number' || attempt < 1 || attempt > MAX_SNAPSHOT_ATTEMPTS) {
      throw new Error('manifest.json 的 snapshotAttempt 字段无效。');
    }
    if (!Array.isArray(raw.dataFiles) || !Array.isArray(raw.resourceFiles) ||
      !Array.isArray(raw.references)) {
      throw new Error('manifest.json 缺少有效的文件或引用列表。');
    }
    if (raw.moduleRevisions === undefined || raw.moduleRevisions === null) {
      throw new Error('manifest.json 缺少有效的 moduleRevisions。');
    }
    const all = raw.dataFiles.concat(raw.resourceFiles);
    const seenPaths: Set<string> = new Set<string>();
    for (let index = 0; index < all.length; index++) {
      const entry = all[index];
      if (seenPaths.has(entry.path)) {
        throw new Error('manifest.json 包含重复的文件条目：' + entry.path);
      }
      seenPaths.add(entry.path);
      if (!isSafeArchivePath(entry.path) || entry.path.endsWith('/')) {
        throw new Error('manifest.json 包含不安全的文件路径：' + entry.path);
      }
      if (typeof entry.byteSize !== 'number' || entry.byteSize < 0 ||
        !/^[0-9a-f]{64}$/.test(entry.sha256)) {
        throw new Error('manifest.json 文件条目大小或摘要无效：' + entry.path);
      }
      if (typeof entry.required !== 'boolean') {
        throw new Error('manifest.json 文件条目缺少 required 标记：' + entry.path);
      }
    }
    const expectedRoles: string[] = ['events', 'pet', 'settings'];
    const expectedPaths: string[] = ['countdowns.json', FULL_BACKUP_PET_FILE, FULL_BACKUP_SETTINGS_FILE];
    for (let roleIndex = 0; roleIndex < expectedRoles.length; roleIndex++) {
      let matches = 0;
      for (let index = 0; index < raw.dataFiles.length; index++) {
        const entry = raw.dataFiles[index];
        if (entry.role === expectedRoles[roleIndex] && entry.path === expectedPaths[roleIndex] &&
          entry.required) {
          matches += 1;
        }
      }
      if (matches !== 1) {
        throw new Error('manifest.json 缺少必需的 ' + expectedRoles[roleIndex] + ' 数据文件定义。');
      }
    }
    for (let index = 0; index < raw.dataFiles.length; index++) {
      const entry = raw.dataFiles[index];
      if (!entry.required || expectedRoles.indexOf(entry.role) < 0) {
        throw new Error('manifest.json 的 dataFiles 条目无效：' + entry.path);
      }
    }
    let covers = 0;
    let audio = 0;
    let backgrounds = 0;
    for (let index = 0; index < raw.resourceFiles.length; index++) {
      const entry = raw.resourceFiles[index];
      let pathValid = false;
      if (entry.role === 'cover') {
        covers += 1;
        pathValid = CdbackManifestValidator.isAllowedResourcePath(entry.path, 'assets/covers/',
          ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp']);
      } else if (entry.role === 'audio') {
        audio += 1;
        if (!entry.required) {
          throw new Error('自定义音频资源必须标记为必需：' + entry.path);
        }
        pathValid = CdbackManifestValidator.isAllowedResourcePath(entry.path, 'assets/audio/',
          ['mp3', 'wav', 'm4a', 'aac', 'ogg']);
      } else if (entry.role === 'background') {
        backgrounds += 1;
        if (!entry.required) {
          throw new Error('背景图片资源必须标记为必需：' + entry.path);
        }
        pathValid = entry.path === 'assets/backgrounds/custom-background.jpg' ||
          entry.path === 'assets/backgrounds/custom-background.jpeg' ||
          entry.path === 'assets/backgrounds/custom-background.png';
      } else {
        throw new Error('manifest.json 的资源角色无效：' + entry.role);
      }
      if (!pathValid) {
        throw new Error('manifest.json 的资源路径无效：' + entry.path);
      }
    }
    if (backgrounds > 1) {
      throw new Error('manifest.json 包含多个背景图片资源。');
    }
    if (coverCount !== covers || audioCount !== audio) {
      throw new Error('manifest.json 记录的资源数量与文件清单不一致。');
    }
    return raw;
  }

  static isAllowedResourcePath(path: string, prefix: string, extensions: string[]): boolean {
    if (!path.startsWith(prefix)) {
      return false;
    }
    const fileName = path.substring(prefix.length);
    if (!/^[A-Za-z0-9_-]+\.[A-Za-z0-9]+$/.test(fileName)) {
      return false;
    }
    const dot = fileName.lastIndexOf('.');
    return extensions.indexOf(fileName.substring(dot + 1).toLowerCase()) >= 0;
  }
}

/**
 * Native `.cdbak` v2 full-backup import/export.
 *
 * Export writes a deterministic stored ZIP with manifest/data/resource files
 * in the same layout as Flutter's full backup. Import validates the central
 * directory before using zlib extraction, then re-validates every manifest
 * file entry, SHA-256 checksum, module revision, event store, pet/settings
 * payload and cross-file reference before applying anything to the sandbox.
 * All writes are staged and rolled back if applying fails.
 */
export class CdbackArchiveService {
  static async exportToDocuments(
    context: common.UIAbilityContext,
    events: CountdownEventJson[]
  ): Promise<CdbackExportResult> {
    const root = context.filesDir;
    const eventBytes = new util.TextEncoder().encodeInto(await DataExchangeService.encodeStore(events));
    CdbackArchiveService.requireBytesLimit(eventBytes, MAX_JSON_BYTES, '事件数据');
    const petBytes = await CdbackArchiveService.loadOrStarterPet(root);
    const settingsResult = await CdbackArchiveService.loadOrStarterSettings(root);
    const settingsBytes = settingsResult.bytes;
    const settings = settingsResult.settings;
    const resourceBytes: Map<string, Uint8Array> = new Map<string, Uint8Array>();
    const references: FullBackupReference[] = [];
    const coverPaths: string[] = [];
    const audioPaths: string[] = [];

    for (let index = 0; index < events.length; index++) {
      const event = events[index];
      if (event.coverImagePath !== undefined && event.coverImagePath.length > 0) {
        CdbackArchiveService.collectResource(root, event.coverImagePath, 'cover',
          MAX_COVER_BYTES, resourceBytes);
        if (coverPaths.indexOf(event.coverImagePath) < 0) {
          coverPaths.push(event.coverImagePath);
        }
        references.push({
          from: 'event:' + event.id,
          to: event.coverImagePath,
          type: 'event_cover'
        });
      }
      if (event.soundPath !== undefined && event.soundPath.length > 0) {
        CdbackArchiveService.collectResource(root, event.soundPath, 'audio',
          MAX_AUDIO_BYTES, resourceBytes);
        if (audioPaths.indexOf(event.soundPath) < 0) {
          audioPaths.push(event.soundPath);
        }
        references.push({
          from: 'event:' + event.id,
          to: event.soundPath,
          type: 'event_sound'
        });
      }
    }
    if (settings.backgroundPath !== undefined && settings.backgroundPath.length > 0) {
      CdbackArchiveService.collectResource(root, settings.backgroundPath, 'background',
        MAX_BACKGROUND_BYTES, resourceBytes);
      references.push({
        from: 'settings',
        to: settings.backgroundPath,
        type: 'background'
      });
    }

    coverPaths.sort();
    audioPaths.sort();
    const dataFiles: FullBackupFileEntry[] = [
      CdbackArchiveService.entry('countdowns.json', 'events', true, eventBytes),
      CdbackArchiveService.entry(FULL_BACKUP_PET_FILE, 'pet', true, petBytes),
      CdbackArchiveService.entry(FULL_BACKUP_SETTINGS_FILE, 'settings', true, settingsBytes)
    ];
    const resourceFiles: FullBackupFileEntry[] = [];
    const sortedPaths = Array.from(resourceBytes.keys()).sort();
    for (let index = 0; index < sortedPaths.length; index++) {
      const path = sortedPaths[index];
      const bytes = resourceBytes.get(path);
      if (bytes === undefined) {
        continue;
      }
      if (path.startsWith('assets/covers/')) {
        resourceFiles.push(CdbackArchiveService.entry(path, 'cover', true, bytes));
      } else if (path.startsWith('assets/audio/')) {
        resourceFiles.push(CdbackArchiveService.entry(path, 'audio', true, bytes));
      } else {
        resourceFiles.push(CdbackArchiveService.entry(path, 'background', true, bytes));
      }
    }
    const revisions: Record<string, string> = {
      'events': sha256BytesHex(eventBytes),
      'pet': sha256BytesHex(petBytes),
      'settings': sha256BytesHex(settingsBytes),
      'background': settings.backgroundPath !== undefined && settings.backgroundPath.length > 0 ?
        sha256BytesHex(resourceBytes.get(settings.backgroundPath) as Uint8Array) : 'none',
      'covers': CdbackArchiveService.collectionRevision(coverPaths, resourceBytes),
      'audio': CdbackArchiveService.collectionRevision(audioPaths, resourceBytes)
    };
    const manifest: FullBackupManifest = {
      format: FULL_BACKUP_FORMAT,
      formatVersion: FULL_BACKUP_FORMAT_VERSION,
      appName: FULL_BACKUP_APP_NAME,
      appVersion: HARMONY_BACKUP_APP_VERSION,
      createdAt: new Date().toISOString(),
      eventCount: events.length,
      coverCount: coverPaths.length,
      audioCount: audioPaths.length,
      dataFiles: dataFiles,
      resourceFiles: resourceFiles,
      references: references,
      moduleRevisions: revisions,
      snapshotAttempt: 1
    };
    const manifestBytes = new util.TextEncoder().encodeInto(JSON.stringify(manifest));
    const zipEntries: ZipEntryInput[] = [
      { path: 'manifest.json', data: manifestBytes },
      { path: 'countdowns.json', data: eventBytes },
      { path: FULL_BACKUP_PET_FILE, data: petBytes },
      { path: FULL_BACKUP_SETTINGS_FILE, data: settingsBytes }
    ];
    for (let index = 0; index < sortedPaths.length; index++) {
      const path = sortedPaths[index];
      const bytes = resourceBytes.get(path);
      if (bytes !== undefined) {
        zipEntries.push({ path: path, data: bytes });
      }
    }
    const archive = ZipStoreWriter.encode(zipEntries);
    CdbackArchiveService.requireBytesLimit(archive, MAX_ARCHIVE_BYTES, '备份归档');
    const stamp = CdbackArchiveService.timestamp(new Date());
    const fileName = 'countdown-days-backup-' + stamp + '.cdbak';
    const tempPath = root + '/cdback-export-' + Date.now().toString() + '.cdbak';
    CdbackArchiveService.writeBytesAtomic(tempPath, archive);
    try {
      const saveOptions = new picker.DocumentSaveOptions();
      saveOptions.newFileNames = [fileName];
      saveOptions.fileSuffixChoices = ['.cdbak'];
      const documentPicker = new picker.DocumentViewPicker(context);
      const uris: string[] = await documentPicker.save(saveOptions);
      if (uris.length === 0) {
        throw new Error('用户取消了导出。');
      }
      const dest = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
      try {
        fileIo.writeSync(dest.fd, archive.buffer);
      } finally {
        fileIo.closeSync(dest);
      }
      return {
        fileName: fileName,
        uri: uris[0],
        byteSize: archive.length,
        eventCount: events.length,
        coverCount: coverPaths.length,
        audioCount: audioPaths.length
      };
    } finally {
      CdbackArchiveService.removeFileQuietly(tempPath);
    }
  }

  static async importFromPicker(context: common.UIAbilityContext): Promise<CdbackImportResult | undefined> {
    const selectOptions = new picker.DocumentSelectOptions();
    selectOptions.maxSelectNumber = 1;
    selectOptions.fileSuffixFilters = ['CDBAK|.cdbak'];
    const documentPicker = new picker.DocumentViewPicker(context);
    const uris: string[] = await documentPicker.select(selectOptions);
    if (uris.length === 0) {
      return undefined;
    }
    const archiveBytes = CdbackArchiveService.readWholeFile(uris[0], MAX_ARCHIVE_BYTES);
    return CdbackArchiveService.importArchiveBytes(context, archiveBytes);
  }

  /** Separated from the picker so fixture archives can be verified headlessly. */
  static async importArchiveBytes(
    context: common.UIAbilityContext,
    archiveBytes: Uint8Array
  ): Promise<CdbackImportResult> {
    CdbackArchiveService.requireBytesLimit(archiveBytes, MAX_ARCHIVE_BYTES, '备份归档');
    const directory = ZipDirectoryReader.read(archiveBytes);
    let totalUncompressed = 0;
    let fileCount = 0;
    const listedPaths: string[] = [];
    for (let index = 0; index < directory.length; index++) {
      const item: ZipDirectoryEntry = directory[index];
      if (item.path.endsWith('/')) {
        continue;
      }
      fileCount += 1;
      if (fileCount > MAX_ARCHIVE_ENTRIES) {
        throw new Error('备份包条目数超过上限。');
      }
      totalUncompressed += item.uncompressedSize;
      if (totalUncompressed > MAX_UNCOMPRESSED_BYTES) {
        throw new Error('备份包解压后大小超过上限。');
      }
      if (item.compressionMethod !== 0 && item.compressionMethod !== 8) {
        throw new Error('备份包使用了不支持的压缩方法：' + item.path);
      }
      if (!CdbackArchiveService.isAllowedArchiveMember(item.path)) {
        throw new Error('备份包包含不支持的文件：' + item.path);
      }
      listedPaths.push(item.path);
    }
    const workDir = context.filesDir + '/.cdback_import_' + Date.now().toString() + '_' +
      Math.floor(Math.random() * 100000).toString();
    const zipPath = workDir + '/archive.zip';
    const extractDir = workDir + '/content';
    CdbackArchiveService.ensureDir(workDir);
    CdbackArchiveService.ensureDir(extractDir);
    try {
      CdbackArchiveService.writeBytesAtomic(zipPath, archiveBytes);
      await zlib.decompressFile(zipPath, extractDir, {});
      const manifestText = CdbackArchiveService.readUtf8File(extractDir + '/manifest.json', MAX_JSON_BYTES);
      const manifest = CdbackManifestValidator.parse(manifestText);
      const dataFiles = manifest.dataFiles as FullBackupFileEntry[];
      const resourceFiles = manifest.resourceFiles as FullBackupFileEntry[];
      const allEntries = dataFiles.concat(resourceFiles);
      const manifestPaths: Set<string> = new Set<string>();
      for (let index = 0; index < allEntries.length; index++) {
        manifestPaths.add(allEntries[index].path);
      }
      const archivePaths: Set<string> = new Set<string>();
      for (let index = 0; index < listedPaths.length; index++) {
        const path = listedPaths[index];
        if (path === 'manifest.json') {
          continue;
        }
        archivePaths.add(path);
      }
      if (archivePaths.size !== manifestPaths.size) {
        throw new Error('备份包文件列表与 manifest.json 不一致。');
      }
      for (let index = 0; index < allEntries.length; index++) {
        if (!archivePaths.has(allEntries[index].path)) {
          throw new Error('备份包缺少 manifest.json 列出的文件：' + allEntries[index].path);
        }
      }
      const loaded: Map<string, LoadedFile> = new Map<string, LoadedFile>();
      let totalActual = 0;
      for (let index = 0; index < allEntries.length; index++) {
        const entry = allEntries[index];
        const limit = CdbackArchiveService.limitForRole(entry.role);
        CdbackArchiveService.requireBytesLimitFromNumber(entry.byteSize, limit, entry.path);
        const bytes = CdbackArchiveService.readWholeFile(extractDir + '/' + entry.path, limit);
        totalActual += bytes.length;
        if (totalActual > MAX_UNCOMPRESSED_BYTES) {
          throw new Error('备份包实际解压大小超过上限。');
        }
        if (bytes.length !== entry.byteSize) {
          throw new Error('文件大小与 manifest.json 不一致：' + entry.path);
        }
        if (sha256BytesHex(bytes) !== entry.sha256) {
          throw new Error('文件 SHA-256 与 manifest.json 不一致：' + entry.path);
        }
        loaded.set(entry.path, { bytes: bytes, entry: entry });
      }
      const eventFile = loaded.get('countdowns.json') as LoadedFile;
      const eventsText = new util.TextDecoder().decodeToString(eventFile.bytes);
      const preview: ImportPreview = await DataExchangeService.parseAndVerifyStore(eventsText);
      if (preview.errors.length > 0) {
        throw new Error('备份事件数据校验失败：' + preview.errors[0].message);
      }
      if (preview.events.length !== manifest.eventCount) {
        throw new Error('manifest.json 的事件数量与 countdowns.json 不一致。');
      }
      const petFile = loaded.get(FULL_BACKUP_PET_FILE) as LoadedFile;
      const pet = CdbackArchiveService.validatePet(util.TextDecoder.create('utf-8').decodeToString(petFile.bytes));
      const settingsFile = loaded.get(FULL_BACKUP_SETTINGS_FILE) as LoadedFile;
      const settings = CdbackArchiveService.validateSettings(
        util.TextDecoder.create('utf-8').decodeToString(settingsFile.bytes));
      CdbackArchiveService.verifyRevisions(manifest, loaded);
      CdbackArchiveService.verifyReferences(manifest, preview.events, settings, resourceFiles);
      await CdbackArchiveService.applyToSandbox(context, loaded);
      return {
        eventCount: preview.events.length,
        coverCount: manifest.coverCount,
        audioCount: manifest.audioCount,
        petName: pet.name as string,
        settingsSchemaVersion: settings.schemaVersion ?? 1
      };
    } finally {
      CdbackArchiveService.removeDirectoryQuietly(workDir);
    }
  }

  private static async applyToSandbox(
    context: common.UIAbilityContext,
    loaded: Map<string, LoadedFile>
  ): Promise<void> {
    const root = context.filesDir;
    const snapshots: FileSnapshot[] = [];
    const stamp = Date.now().toString();
    const targets: string[] = Array.from(loaded.keys());
    try {
      for (let index = 0; index < targets.length; index++) {
        const relative = targets[index];
        if (!isSafeArchivePath(relative) || relative.endsWith('/')) {
          throw new Error('拒绝写入不安全的路径：' + relative);
        }
        const target = root + '/' + relative;
        const parent = target.substring(0, target.lastIndexOf('/'));
        CdbackArchiveService.ensureDir(parent);
        const existed = fileIo.accessSync(target);
        let backupPath = '';
        if (existed) {
          backupPath = root + '/.cdback_backup_' + stamp + '_' + index.toString();
          CdbackArchiveService.copyFile(target, backupPath);
        }
        snapshots.push({ path: target, existed: existed, backupPath: backupPath });
      }
      for (let index = 0; index < targets.length; index++) {
        const relative = targets[index];
        const item = loaded.get(relative) as LoadedFile;
        CdbackArchiveService.writeBytesAtomic(root + '/' + relative, item.bytes);
      }
    } catch (error) {
      for (let index = snapshots.length - 1; index >= 0; index--) {
        const snapshot = snapshots[index];
        if (snapshot.existed) {
          try {
            if (fileIo.accessSync(snapshot.backupPath)) {
              CdbackArchiveService.copyFile(snapshot.backupPath, snapshot.path);
            }
          } catch (rollbackError) {
            // Continue restoring other files; original error is surfaced below.
          }
        } else {
          CdbackArchiveService.removeFileQuietly(snapshot.path);
        }
      }
      throw new Error('应用备份失败，已回滚：' + (error as Error).message);
    } finally {
      for (let index = 0; index < snapshots.length; index++) {
        CdbackArchiveService.removeFileQuietly(snapshots[index].backupPath);
      }
    }
  }

  private static verifyRevisions(manifest: FullBackupManifest, loaded: Map<string, LoadedFile>): void {
    const revisions = manifest.moduleRevisions as Record<string, string>;
    const requiredKeys: string[] = ['events', 'pet', 'settings', 'background', 'covers', 'audio'];
    for (let index = 0; index < requiredKeys.length; index++) {
      const key = requiredKeys[index];
      if (typeof revisions[key] !== 'string') {
        throw new Error('manifest.json 的 moduleRevisions 缺少：' + key);
      }
    }
    const eventFile = loaded.get('countdowns.json') as LoadedFile;
    const petFile = loaded.get(FULL_BACKUP_PET_FILE) as LoadedFile;
    const settingsFile = loaded.get(FULL_BACKUP_SETTINGS_FILE) as LoadedFile;
    if (revisions['events'] !== sha256BytesHex(eventFile.bytes) ||
      revisions['pet'] !== sha256BytesHex(petFile.bytes) ||
      revisions['settings'] !== sha256BytesHex(settingsFile.bytes)) {
      throw new Error('moduleRevisions 的数据文件摘要不一致。');
    }
    const resourceFiles = manifest.resourceFiles as FullBackupFileEntry[];
    const coverPaths: string[] = [];
    const audioPaths: string[] = [];
    let backgroundHash = 'none';
    for (let index = 0; index < resourceFiles.length; index++) {
      const entry = resourceFiles[index];
      if (entry.role === 'cover') {
        coverPaths.push(entry.path);
      } else if (entry.role === 'audio') {
        audioPaths.push(entry.path);
      } else if (entry.role === 'background') {
        backgroundHash = entry.sha256;
      }
    }
    const bytesByPath: Map<string, Uint8Array> = new Map<string, Uint8Array>();
    for (let index = 0; index < resourceFiles.length; index++) {
      const file = loaded.get(resourceFiles[index].path) as LoadedFile;
      bytesByPath.set(resourceFiles[index].path, file.bytes);
    }
    coverPaths.sort();
    audioPaths.sort();
    if (revisions['covers'] !== CdbackArchiveService.collectionRevision(coverPaths, bytesByPath) ||
      revisions['audio'] !== CdbackArchiveService.collectionRevision(audioPaths, bytesByPath) ||
      revisions['background'] !== backgroundHash) {
      throw new Error('moduleRevisions 的资源摘要不一致。');
    }
  }

  private static verifyReferences(
    manifest: FullBackupManifest,
    events: CountdownEventJson[],
    settings: SettingsBackupJson,
    resourceFiles: FullBackupFileEntry[]
  ): void {
    const allowed: Set<string> = new Set<string>();
    for (let index = 0; index < resourceFiles.length; index++) {
      allowed.add(resourceFiles[index].path);
    }
    const expected: Set<string> = new Set<string>();
    for (let index = 0; index < events.length; index++) {
      const event = events[index];
      if (event.coverImagePath !== undefined && event.coverImagePath.length > 0) {
        expected.add('event:' + event.id + '|' + event.coverImagePath + '|event_cover');
      }
      if (event.soundPath !== undefined && event.soundPath.length > 0) {
        expected.add('event:' + event.id + '|' + event.soundPath + '|event_sound');
      }
    }
    let backgroundPath = '';
    for (let index = 0; index < resourceFiles.length; index++) {
      if (resourceFiles[index].role === 'background') {
        backgroundPath = resourceFiles[index].path;
      }
    }
    const settingsBackground = settings.backgroundPath;
    if (backgroundPath.length > 0) {
      if (settingsBackground !== backgroundPath) {
        throw new Error('备份包设置引用的背景与文件清单不一致。');
      }
      expected.add('settings|' + backgroundPath + '|background');
    } else if (settingsBackground !== undefined && settingsBackground.length > 0) {
      throw new Error('备份包缺少设置引用的背景图片。');
    }
    const actual: Set<string> = new Set<string>();
    const references = manifest.references as FullBackupReference[];
    for (let index = 0; index < references.length; index++) {
      const reference = references[index];
      if (!allowed.has(reference.to)) {
        throw new Error('manifest.json 的引用关系指向未列出的文件：' + reference.to);
      }
      const key = reference.from + '|' + reference.to + '|' + reference.type;
      if (actual.has(key)) {
        throw new Error('manifest.json 包含重复的引用关系：' + key);
      }
      actual.add(key);
    }
    if (actual.size !== expected.size) {
      throw new Error('manifest.json 的引用关系与事件及资源实际引用不一致。');
    }
    expected.forEach((key: string) => {
      if (!actual.has(key)) {
        throw new Error('manifest.json 的引用关系与事件及资源实际引用不一致。');
      }
    });
  }

  private static validatePet(text: string): PetBackupJson {
    let pet: PetBackupJson;
    try {
      pet = JSON.parse(text) as PetBackupJson;
    } catch (error) {
      throw new Error('备份包中的宠物存档不是有效 JSON。');
    }
    if (pet === null || typeof pet !== 'object') {
      throw new Error('备份包中的宠物存档无效。');
    }
    if (pet.schemaVersion !== undefined && (pet.schemaVersion < 1 || pet.schemaVersion > 2)) {
      throw new Error('备份包中的宠物存档版本不受支持。');
    }
    if (typeof pet.name !== 'string' || typeof pet.level !== 'number' ||
      typeof pet.experience !== 'number' || typeof pet.happiness !== 'number' ||
      typeof pet.energy !== 'number' || typeof pet.lastCaredAt !== 'string' ||
      Number.isNaN(Date.parse(pet.lastCaredAt))) {
      throw new Error('备份包中的宠物存档无效。');
    }
    return pet;
  }

  private static validateSettings(text: string): SettingsBackupJson {
    let settings: SettingsBackupJson;
    try {
      settings = JSON.parse(text) as SettingsBackupJson;
    } catch (error) {
      throw new Error('备份包中的应用设置不是有效 JSON。');
    }
    if (settings === null || typeof settings !== 'object') {
      throw new Error('备份包中的应用设置无效。');
    }
    if (settings.schemaVersion !== undefined &&
      (settings.schemaVersion < 1 || settings.schemaVersion > 2)) {
      throw new Error('备份包中的应用设置版本不受支持。');
    }
    if (settings.backgroundPath !== undefined && typeof settings.backgroundPath !== 'string') {
      throw new Error('备份包中的应用设置背景路径字段无效。');
    }
    return settings;
  }

  private static async loadOrStarterPet(root: string): Promise<Uint8Array> {
    const path = root + '/' + FULL_BACKUP_PET_FILE;
    if (fileIo.accessSync(path)) {
      const text = CdbackArchiveService.readUtf8File(path, MAX_JSON_BYTES);
      CdbackArchiveService.validatePet(text);
      return new util.TextEncoder().encodeInto(text);
    }
    const starter = '{"schemaVersion":2,"name":"团子","level":1,"experience":0,' +
      '"happiness":76,"energy":82,"coins":40,"lastCaredAt":"' + new Date().toISOString() +
      '","inviteRewardCount":0,"createdCountdownRewards":0,"completedCountdownIds":[]}';
    return new util.TextEncoder().encodeInto(starter);
  }

  private static async loadOrStarterSettings(root: string): Promise<StarterSettings> {
    const path = root + '/' + FULL_BACKUP_SETTINGS_FILE;
    if (fileIo.accessSync(path)) {
      const text = CdbackArchiveService.readUtf8File(path, MAX_JSON_BYTES);
      const settings = CdbackArchiveService.validateSettings(text);
      return {
        settings: settings,
        bytes: new util.TextEncoder().encodeInto(text)
      };
    }
    const text = '{"schemaVersion":2}';
    return {
      settings: { schemaVersion: 2 },
      bytes: new util.TextEncoder().encodeInto(text)
    };
  }

  private static collectResource(
    root: string,
    path: string,
    role: string,
    limit: number,
    target: Map<string, Uint8Array>
  ): void {
    if (!isSafeArchivePath(path) || target.has(path)) {
      if (target.has(path)) {
        return;
      }
      throw new Error('资源路径不安全：' + path);
    }
    let valid = false;
    if (role === 'cover') {
      valid = CdbackManifestValidator.isAllowedResourcePath(path, 'assets/covers/',
        ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp']);
    } else if (role === 'audio') {
      valid = CdbackManifestValidator.isAllowedResourcePath(path, 'assets/audio/',
        ['mp3', 'wav', 'm4a', 'aac', 'ogg']);
    } else {
      valid = path === 'assets/backgrounds/custom-background.jpg' ||
        path === 'assets/backgrounds/custom-background.jpeg' ||
        path === 'assets/backgrounds/custom-background.png';
    }
    if (!valid) {
      throw new Error('资源路径或格式无效，无法完整备份：' + path);
    }
    const fullPath = root + '/' + path;
    if (!fileIo.accessSync(fullPath)) {
      throw new Error('缺失资源文件，无法完整备份：' + path);
    }
    target.set(path, CdbackArchiveService.readWholeFile(fullPath, limit));
  }

  private static entry(path: string, role: string, required: boolean, bytes: Uint8Array): FullBackupFileEntry {
    return {
      path: path,
      role: role,
      required: required,
      byteSize: bytes.length,
      sha256: sha256BytesHex(bytes)
    };
  }

  private static collectionRevision(paths: string[], files: Map<string, Uint8Array>): string {
    const lines: string[] = [];
    for (let index = 0; index < paths.length; index++) {
      const path = paths[index];
      const bytes = files.get(path);
      lines.push(path + ':' + (bytes === undefined ? '' : sha256BytesHex(bytes)));
    }
    return sha256BytesHexText(lines.join('\n'));
  }

  private static isAllowedArchiveMember(path: string): boolean {
    if (path === 'manifest.json' || path === 'countdowns.json' ||
      path === FULL_BACKUP_PET_FILE || path === FULL_BACKUP_SETTINGS_FILE) {
      return true;
    }
    if (path.startsWith('assets/covers/')) {
      return CdbackManifestValidator.isAllowedResourcePath(path, 'assets/covers/',
        ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp']);
    }
    if (path.startsWith('assets/audio/')) {
      return CdbackManifestValidator.isAllowedResourcePath(path, 'assets/audio/',
        ['mp3', 'wav', 'm4a', 'aac', 'ogg']);
    }
    return path === 'assets/backgrounds/custom-background.jpg' ||
      path === 'assets/backgrounds/custom-background.jpeg' ||
      path === 'assets/backgrounds/custom-background.png';
  }

  private static limitForRole(role: string): number {
    if (!(role === 'events' || role === 'pet' || role === 'settings') &&
      !(role === 'cover' || role === 'audio' || role === 'background')) {
      return 0;
    }
    if (role === 'cover') {
      return MAX_COVER_BYTES;
    }
    if (role === 'audio') {
      return MAX_AUDIO_BYTES;
    }
    if (role === 'background') {
      return MAX_BACKGROUND_BYTES;
    }
    return MAX_JSON_BYTES;
  }

  private static requireBytesLimit(bytes: Uint8Array, limit: number, label: string): void {
    CdbackArchiveService.requireBytesLimitFromNumber(bytes.length, limit, label);
  }

  private static requireBytesLimitFromNumber(size: number, limit: number, label: string): void {
    if (size > limit) {
      throw new Error(label + ' 超过允许的大小上限。');
    }
  }

  private static readWholeFile(path: string, limit: number): Uint8Array {
    CdbackArchiveService.requireBytesLimitFromNumber(fileIo.statSync(path).size, limit, path);
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = fileIo.statSync(file.fd);
      if (stat.size > limit) {
        throw new Error('文件超过大小上限：' + path);
      }
      const buffer = new ArrayBuffer(stat.size);
      const read = fileIo.readSync(file.fd, buffer);
      if (read !== stat.size) {
        throw new Error('文件读取不完整：' + path);
      }
      return new Uint8Array(buffer);
    } finally {
      fileIo.closeSync(file);
    }
  }

  private static readUtf8File(path: string, limit: number): string {
    const bytes = CdbackArchiveService.readWholeFile(path, limit);
    return util.TextDecoder.create('utf-8').decodeToString(bytes);
  }

  private static writeBytesAtomic(path: string, bytes: Uint8Array): void {
    const tempPath = path + '.tmp_' + Math.floor(Math.random() * 100000).toString();
    const file = fileIo.openSync(tempPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(file.fd, bytes.buffer, { offset: bytes.byteOffset, length: bytes.byteLength });
      fileIo.fsyncSync(file.fd);
    } finally {
      fileIo.closeSync(file);
    }
    if (fileIo.accessSync(path)) {
      fileIo.unlinkSync(path);
    }
    fileIo.renameSync(tempPath, path);
  }

  private static copyFile(source: string, target: string): void {
    const bytes = CdbackArchiveService.readWholeFile(source, MAX_UNCOMPRESSED_BYTES);
    CdbackArchiveService.writeBytesAtomic(target, bytes);
  }

  private static ensureDir(path: string): void {
    if (!fileIo.accessSync(path)) {
      fileIo.mkdirSync(path, true);
    }
  }

  private static removeFileQuietly(path: string): void {
    if (path.length === 0) {
      return;
    }
    try {
      if (fileIo.accessSync(path)) {
        fileIo.unlinkSync(path);
      }
    } catch (error) {
      // Cleanup is best-effort.
    }
  }

  private static removeDirectoryQuietly(path: string): void {
    try {
      if (fileIo.accessSync(path)) {
        fileIo.rmdirSync(path);
      }
    } catch (error) {
      // Cleanup is best-effort.
    }
  }

  private static timestamp(date: Date): string {
    const pad = (value: number): string => value.toString().padStart(2, '0');
    return date.getFullYear().toString() + pad(date.getMonth() + 1) + pad(date.getDate()) +
      '-' + pad(date.getHours()) + pad(date.getMinutes()) + pad(date.getSeconds());
  }
}

function sha256BytesHexText(text: string): string {
  return sha256BytesHex(new util.TextEncoder().encodeInto(text));
}

interface StarterSettings {
  settings: SettingsBackupJson;
  bytes: Uint8Array;
}
