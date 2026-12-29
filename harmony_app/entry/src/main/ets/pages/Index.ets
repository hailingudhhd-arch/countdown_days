import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  CountdownEventJson,
  STORE_SCHEMA_VERSION
} from '../contract/ContractModels';
import { statusAt } from '../domain/CountdownCalculator';
import { AudioService } from '../services/AudioService';
import { DataExchangeService, ImportPreview, MergePlan } from '../services/DataExchangeService';
import { StorageService } from '../services/StorageService';

@Entry
@Component
struct Index {
  @State events: CountdownEventJson[] = [];
  @State statusMessage: string = 'HarmonyOS 原生可行性演示';
  private audioService: AudioService = new AudioService();

  aboutToAppear(): void {
    this.loadEvents();
  }

  aboutToDisappear(): void {
    this.audioService.release();
  }

  private getContextOrThrow(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  private showToast(message: string): void {
    this.statusMessage = message;
    promptAction.showToast({ message, duration: 2000 });
  }

  async loadEvents(): Promise<void> {
    try {
      const envelope = await StorageService.loadLocal(this.getContextOrThrow());
      this.events = envelope.events;
      this.statusMessage = '已加载 ' + this.events.length + ' 条本地事件';
    } catch (error) {
      this.showToast('加载失败：' + (error as Error).message);
    }
  }

  async importFromPicker(): Promise<void> {
    try {
      const source = await DataExchangeService.pickAndReadText(this.getContextOrThrow());
      if (source === undefined) {
        return;
      }
      const preview: ImportPreview = await DataExchangeService.parseAndVerifyStore(source);
      if (preview.errors.length > 0) {
        this.showToast('导入校验失败：' + preview.errors[0].message);
        return;
      }
      const plan: MergePlan = DataExchangeService.merge(this.events, preview.events, false);
      this.events = plan.events;
      await StorageService.saveLocal(this.getContextOrThrow(), this.events);
      this.showToast('导入成功：新增 ' + plan.addedCount + ' 条，跳过 ' + plan.skippedCount + ' 条');
    } catch (error) {
      this.showToast('导入失败：' + (error as Error).message);
    }
  }

  async exportToPicker(): Promise<void> {
    try {
      const content = await DataExchangeService.encodeStore(this.events);
      const fileName = 'countdown-days-export.json';
      await DataExchangeService.exportToDocuments(this.getContextOrThrow(), fileName, content);
      this.showToast('已导出 ' + this.events.length + ' 条事件');
    } catch (error) {
      this.showToast('导出失败：' + (error as Error).message);
    }
  }

  async seedSampleEvent(): Promise<void> {
    const sample: CountdownEventJson = {
      id: 'harmony-sample-' + Date.now().toString(),
      title: '鸿蒙原生倒数日',
      targetAt: '2027-01-01T00:00:00.000',
      allDay: true,
      repeatRule: 'yearly',
      emoji: '📅',
      colorValue: 4285096100,
      isPinned: false,
      createdAt: new Date().toISOString()
    };
    const plan = DataExchangeService.merge(this.events, [sample], false);
    this.events = plan.events;
    await StorageService.saveLocal(this.getContextOrThrow(), this.events);
    this.showToast('已写入并保存契约 v' + STORE_SCHEMA_VERSION + ' 事件');
  }

  build() {
    Column({ space: 12 }) {
      Text('倒数日 · HarmonyOS 原生')
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .width('100%')
      Text(this.statusMessage)
        .fontSize(13)
        .fontColor('#666666')
        .width('100%')
      Row({ space: 8 }) {
        Button('新建示例').onClick(() => { this.seedSampleEvent(); })
        Button('导入 JSON').onClick(() => { this.importFromPicker(); })
        Button('导出 JSON').onClick(() => { this.exportToPicker(); })
      }
      .width('100%')
      List({ space: 8 }) {
        ForEach(this.events, (item: CountdownEventJson) => {
          ListItem() {
            Column({ space: 4 }) {
              Text(item.emoji + ' ' + item.title)
                .fontSize(17)
                .fontWeight(FontWeight.Medium)
                .width('100%')
              Text(statusAt(item, new Date()).text)
                .fontSize(13)
                .fontColor('#6750A4')
                .width('100%')
            }
            .padding(12)
            .backgroundColor('#F3EFFA')
            .borderRadius(12)
            .width('100%')
          }
        }, (item: CountdownEventJson) => item.id)
      }
      .layoutWeight(1)
      .width('100%')
    }
    .padding(16)
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFDFF')
  }
}
