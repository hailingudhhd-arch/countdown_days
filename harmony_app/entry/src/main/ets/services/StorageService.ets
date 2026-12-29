import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { CountdownEventJson, CountdownStoreEnvelope, STORE_SCHEMA_VERSION } from '../contract/ContractModels';
import { DataExchangeService } from './DataExchangeService';

/** App-sandbox persistence in the application files directory. */
export class StorageService {
  private static storePath(context: common.UIAbilityContext): string {
    return context.filesDir + '/countdowns.json';
  }

  static async loadLocal(context: common.UIAbilityContext): Promise<CountdownStoreEnvelope> {
    const path = StorageService.storePath(context);
    const source = await DataExchangeService.readTextFile(path);
    if (source === undefined) {
      return { schemaVersion: STORE_SCHEMA_VERSION, events: [] };
    }
    const preview = await DataExchangeService.parseAndVerifyStore(source);
    if (preview.errors.length > 0) {
      throw new Error('本地数据校验失败：' + preview.errors[0].message);
    }
    return { schemaVersion: preview.schemaVersion, events: preview.events };
  }

  static async saveLocal(
    context: common.UIAbilityContext,
    events: CountdownEventJson[]
  ): Promise<void> {
    const content = await DataExchangeService.encodeStore(events);
    await DataExchangeService.writeTextFile(StorageService.storePath(context), content);
  }

  static hasLocalStore(context: common.UIAbilityContext): boolean {
    return fileIo.accessSync(StorageService.storePath(context));
  }
}
