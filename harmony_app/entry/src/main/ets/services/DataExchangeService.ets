import { common } from '@kit.AbilityKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  CountdownEventJson,
  CountdownStoreEnvelope,
  INTEGRITY_ALGORITHM,
  LEGACY_STORE_SCHEMA_VERSION,
  STORE_SCHEMA_VERSION,
  StoreIntegrity
} from '../contract/ContractModels';
import { canonicalEvents } from '../contract/CanonicalJson';
import { sha256Hex } from '../contract/CryptoUtil';
import {
  duplicateSignature,
  normalizeImportedEvent,
  validateEvent
} from '../domain/CountdownCalculator';

export interface ImportIssue {
  severity: string;
  message: string;
  eventIndex: number;
}

export interface ImportPreview {
  schemaVersion: number;
  integrityVerified: boolean;
  isLegacy: boolean;
  events: CountdownEventJson[];
  errors: ImportIssue[];
  warnings: ImportIssue[];
  duplicateWithExistingIds: string[];
}

export interface MergePlan {
  events: CountdownEventJson[];
  addedCount: number;
  skippedCount: number;
  skippedIds: string[];
}

/**
 * Contract-compatible JSON store, document picker file access and merge plan.
 * It uses only HarmonyOS CoreFileKit/ArkTS facilities; no Android compatibility
 * layer or third-party runtime is involved.
 */
export class DataExchangeService {
  static async encodeStore(events: CountdownEventJson[]): Promise<string> {
    const digest = await sha256Hex(canonicalEvents(events));
    const envelope: CountdownStoreEnvelope = {
      schemaVersion: STORE_SCHEMA_VERSION,
      integrity: { algorithm: INTEGRITY_ALGORITHM, digest },
      events
    };
    return JSON.stringify(envelope);
  }

  static async parseAndVerifyStore(source: string): Promise<ImportPreview> {
    let parsed: CountdownStoreEnvelope;
    try {
      parsed = JSON.parse(source) as CountdownStoreEnvelope;
    } catch (error) {
      throw new Error('导入文件不是有效的 JSON 对象。');
    }
    if (parsed === null || typeof parsed !== 'object') {
      throw new Error('导入文件不是有效的 JSON 对象。');
    }
    const schemaVersion = parsed.schemaVersion;
    if (schemaVersion !== STORE_SCHEMA_VERSION && schemaVersion !== LEGACY_STORE_SCHEMA_VERSION) {
      throw new Error('不支持的倒数日数据版本：' + String(schemaVersion));
    }
    if (!Array.isArray(parsed.events)) {
      throw new Error('倒数日数据的 events 必须是数组。');
    }
    if (schemaVersion === LEGACY_STORE_SCHEMA_VERSION && parsed.integrity !== undefined) {
      throw new Error('schemaVersion 1 数据不允许包含 integrity 字段。');
    }
    let integrityVerified = false;
    if (schemaVersion === STORE_SCHEMA_VERSION) {
      const integrity: StoreIntegrity | undefined = parsed.integrity;
      if (integrity === undefined || integrity.algorithm !== INTEGRITY_ALGORITHM) {
        throw new Error('缺少或不支持的数据完整性算法。');
      }
      if (!/^[0-9a-f]{64}$/.test(integrity.digest)) {
        throw new Error('数据完整性摘要格式无效。');
      }
      const computed = await sha256Hex(canonicalEvents(parsed.events));
      if (computed !== integrity.digest) {
        throw new Error('数据完整性校验失败，文件可能已被修改。');
      }
      integrityVerified = true;
    }

    const errors: ImportIssue[] = [];
    const warnings: ImportIssue[] = [];
    const events: CountdownEventJson[] = [];
    for (let index = 0; index < parsed.events.length; index++) {
      const raw = parsed.events[index];
      const issues = validateEvent(raw);
      if (issues.length > 0) {
        errors.push({ severity: 'error', message: issues.join('；'), eventIndex: index });
        continue;
      }
      events.push(normalizeImportedEvent(raw));
    }
    return {
      schemaVersion,
      integrityVerified,
      isLegacy: schemaVersion === LEGACY_STORE_SCHEMA_VERSION,
      events,
      errors,
      warnings,
      duplicateWithExistingIds: []
    };
  }

  /** Merge policy shared with Flutter's CountdownExchange. */
  static merge(
    existing: CountdownEventJson[],
    incoming: CountdownEventJson[],
    replace: boolean
  ): MergePlan {
    if (replace) {
      return {
        events: incoming.slice(),
        addedCount: incoming.length,
        skippedCount: 0,
        skippedIds: []
      };
    }
    const ids: Set<string> = new Set<string>();
    const signatures: Set<string> = new Set<string>();
    for (const event of existing) {
      ids.add(event.id);
      signatures.add(duplicateSignature(event));
    }
    const result: CountdownEventJson[] = existing.slice();
    const skippedIds: string[] = [];
    for (const event of incoming) {
      const signature = duplicateSignature(event);
      if (ids.has(event.id) || signatures.has(signature)) {
        skippedIds.push(event.id);
        continue;
      }
      ids.add(event.id);
      signatures.add(signature);
      result.push(event);
    }
    return {
      events: result,
      addedCount: result.length - existing.length,
      skippedCount: skippedIds.length,
      skippedIds
    };
  }

  static async exportToDocuments(
    context: common.UIAbilityContext,
    fileName: string,
    content: string
  ): Promise<string> {
    const saveOptions = new picker.DocumentSaveOptions();
    saveOptions.newFileNames = [fileName];
    saveOptions.fileSuffixChoices = ['.json'];
    const documentPicker = new picker.DocumentViewPicker(context);
    const uris: string[] = await documentPicker.save(saveOptions);
    if (uris.length === 0) {
      throw new Error('用户取消了导出。');
    }
    const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE);
    try {
      fileIo.writeSync(file.fd, content);
    } finally {
      fileIo.closeSync(file);
    }
    return uris[0];
  }

  static async pickAndReadText(context: common.UIAbilityContext): Promise<string | undefined> {
    const selectOptions = new picker.DocumentSelectOptions();
    selectOptions.maxSelectNumber = 1;
    selectOptions.fileSuffixFilters = ['JSON|.json'];
    const documentPicker = new picker.DocumentViewPicker(context);
    const uris: string[] = await documentPicker.select(selectOptions);
    if (uris.length === 0) {
      return undefined;
    }
    const file = fileIo.openSync(uris[0], fileIo.OpenMode.READ_ONLY);
    try {
      const stat = fileIo.statSync(file.fd);
      const buffer = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buffer);
      return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer));
    } finally {
      fileIo.closeSync(file);
    }
  }

  static async readTextFile(path: string): Promise<string | undefined> {
    try {
      if (!fileIo.accessSync(path)) {
        return undefined;
      }
      const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      try {
        const stat = fileIo.statSync(file.fd);
        const buffer = new ArrayBuffer(stat.size);
        fileIo.readSync(file.fd, buffer);
        return util.TextDecoder.create('utf-8').decodeToString(new Uint8Array(buffer));
      } finally {
        fileIo.closeSync(file);
      }
    } catch (error) {
      const businessError = error as BusinessError;
      throw new Error('读取倒数日文件失败：' + businessError.message);
    }
  }

  static async writeTextFile(path: string, content: string): Promise<void> {
    const tempPath = path + '.tmp';
    const tempFile = fileIo.openSync(tempPath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    try {
      fileIo.writeSync(tempFile.fd, content);
      fileIo.fsyncSync(tempFile.fd);
    } finally {
      fileIo.closeSync(tempFile);
    }
    if (fileIo.accessSync(path)) {
      fileIo.unlinkSync(path);
    }
    fileIo.renameSync(tempPath, path);
  }
}
