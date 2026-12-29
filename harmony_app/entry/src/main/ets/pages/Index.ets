import { common } from '@kit.AbilityKit';
import { promptAction } from '@kit.ArkUI';
import {
  CountdownEventJson,
  STORE_SCHEMA_VERSION
} from '../contract/ContractModels';
import { statusAt } from '../domain/CountdownCalculator';
import {
  createDefaultFoldableSnapshot,
  FoldableLayoutPlan,
  FoldableLayoutPlanner,
  FoldableSnapshot
} from '../domain/FoldableLayout';
import { AudioService } from '../services/AudioService';
import { CdbackArchiveService, CdbackExportResult, CdbackImportResult } from '../services/CdbackArchiveService';
import { DataExchangeService, ImportPreview, MergePlan } from '../services/DataExchangeService';
import { StorageService } from '../services/StorageService';
import { DesignTokens } from '../theme/DesignTokens';

@Entry
@Component
struct Index {
  @State events: CountdownEventJson[] = [];
  @State statusMessage: string = 'HarmonyOS 原生可行性演示';
  @State selectedId: string = '';
  @StorageLink('harmonyFoldableSnapshot') foldSnapshot: FoldableSnapshot = createDefaultFoldableSnapshot();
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

  private plan(): FoldableLayoutPlan {
    return FoldableLayoutPlanner.plan(this.foldSnapshot);
  }

  private selectedEvent(): CountdownEventJson | undefined {
    for (let index = 0; index < this.events.length; index++) {
      if (this.events[index].id === this.selectedId) {
        return this.events[index];
      }
    }
    return undefined;
  }

  private postureLabel(): string {
    const status = this.foldSnapshot.foldStatus;
    if (!this.foldSnapshot.isFoldable) {
      return '普通窗口';
    }
    if (status === 2 || status === 12 || status === 22) {
      return '折叠态';
    }
    if (status === 3 || status === 13 || status === 21 || status === 23) {
      return '半折叠态';
    }
    if (status === 11) {
      return '三屏全展开';
    }
    if (status === 1) {
      return '展开态';
    }
    return '折叠状态未知';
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

  async exportBackup(): Promise<void> {
    try {
      const result: CdbackExportResult = await CdbackArchiveService.exportToDocuments(
        this.getContextOrThrow(), this.events);
      this.showToast('已导出 .cdbak：' + result.eventCount + ' 条事件，' +
        result.coverCount + ' 张封面，' + result.audioCount + ' 个音频');
    } catch (error) {
      this.showToast('导出备份失败：' + (error as Error).message);
    }
  }

  async importBackup(): Promise<void> {
    try {
      const result: CdbackImportResult | undefined = await CdbackArchiveService.importFromPicker(
        this.getContextOrThrow());
      if (result === undefined) {
        return;
      }
      const envelope = await StorageService.loadLocal(this.getContextOrThrow());
      this.events = envelope.events;
      this.selectedId = '';
      this.showToast('已恢复 .cdbak：' + result.eventCount + ' 条事件，宠物「' + result.petName + '」');
    } catch (error) {
      this.showToast('导入备份失败：' + (error as Error).message);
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

  @Builder
  private header() {
    Column({ space: 6 }) {
      Text('倒数日 · HarmonyOS 原生')
        .fontSize(DesignTokens.appBarTitleSize)
        .fontWeight(FontWeight.Bolder)
        .width('100%')
      Text(this.statusMessage)
        .fontSize(13)
        .fontColor('#666666')
        .width('100%')
      Text(this.postureLabel() + ' · ' + this.plan().layoutClass + ' · 面板 ' +
        this.foldSnapshot.panelCount + ' · 可用列 ' + this.plan().paneCount +
        (this.plan().useRail ? ' · 侧栏' : ' · 底部导航形态'))
        .fontSize(12)
        .fontColor('#6750A4')
        .width('100%')
    }
    .width('100%')
  }

  @Builder
  private actionButtons() {
    Flex({ wrap: FlexWrap.Wrap }) {
      Button('新建示例')
        .backgroundColor(DesignTokens.theme('aurora').seed)
        .onClick(() => { this.seedSampleEvent(); })
        .margin({ right: 8, bottom: 8 })
      Button('导入 JSON').onClick(() => { this.importFromPicker(); }).margin({ right: 8, bottom: 8 })
      Button('导出 JSON').onClick(() => { this.exportToPicker(); }).margin({ right: 8, bottom: 8 })
      Button('导入 .cdbak').onClick(() => { this.importBackup(); }).margin({ right: 8, bottom: 8 })
      Button('导出 .cdbak').onClick(() => { this.exportBackup(); }).margin({ right: 8, bottom: 8 })
    }
    .width('100%')
  }

  @Builder
  private rail() {
    Column({ space: 16 }) {
      Text('日').fontSize(18).fontWeight(FontWeight.Bold).fontColor(DesignTokens.theme('aurora').seed)
      Text('列表').fontSize(12).fontColor('#6750A4')
      Text('日历').fontSize(12).fontColor('#666666')
      Text('设置').fontSize(12).fontColor('#666666')
    }
    .width(72)
    .padding({ top: 16, bottom: 16 })
    .backgroundColor('#F3EFFA')
    .borderRadius(DesignTokens.radiusListTile)
  }

  @Builder
  private inlineDetail() {
    if (this.selectedEvent() !== undefined) {
      Column({ space: 4 }) {
        Text('已选：' + (this.selectedEvent() as CountdownEventJson).title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .width('100%')
        Text(statusAt(this.selectedEvent() as CountdownEventJson, new Date()).text)
          .fontSize(12)
          .fontColor('#6750A4')
          .width('100%')
      }
      .padding(DesignTokens.spacingCard)
      .backgroundColor('#F7F3FF')
      .borderRadius(DesignTokens.radiusBadge)
      .width('100%')
    }
  }

  @Builder
  private eventList() {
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
              .fontColor(DesignTokens.theme('aurora').seed)
              .width('100%')
          }
          .padding(DesignTokens.spacingCard)
          .backgroundColor(this.selectedId === item.id ? '#E8E0FF' : '#F3EFFA')
          .borderRadius(DesignTokens.radiusListTile)
          .width('100%')
        }
        .onClick(() => {
          this.selectedId = item.id;
          if (!this.plan().showDetailPane) {
            promptAction.showToast({ message: statusAt(item, new Date()).text, duration: 1600 });
          }
        })
      }, (item: CountdownEventJson) => item.id)
    }
    .layoutWeight(1)
    .width('100%')
  }

  @Builder
  private detailPane() {
    if (this.plan().showDetailPane) {
      Column({ space: 8 }) {
        Text('事件详情')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .width('100%')
        if (this.selectedEvent() !== undefined) {
          Text((this.selectedEvent() as CountdownEventJson).emoji + ' ' +
            (this.selectedEvent() as CountdownEventJson).title)
            .fontSize(18)
            .width('100%')
          Text(statusAt(this.selectedEvent() as CountdownEventJson, new Date()).text)
            .fontSize(14)
            .fontColor(DesignTokens.theme('aurora').seed)
            .width('100%')
          Text('目标：' + (this.selectedEvent() as CountdownEventJson).targetAt)
            .fontSize(12)
            .fontColor('#666666')
            .width('100%')
        } else {
          Text('从列表左侧选择一条事件查看常驻详情。')
            .fontSize(13)
            .fontColor('#666666')
            .width('100%')
        }
      }
      .padding(DesignTokens.spacingCard)
      .backgroundColor('#F7F3FF')
      .borderRadius(DesignTokens.radiusCard)
      .layoutWeight(1)
      .alignSelf(ItemAlign.Stretch)
      .constraintSize({ minWidth: 280 })
    }
  }

  build() {
    Column({ space: 12 }) {
      this.header()
      this.actionButtons()
      if (!this.plan().showDetailPane) {
        this.inlineDetail()
      }
      Row({ space: this.plan().paneGapVp }) {
        if (this.plan().useRail) {
          this.rail()
        }
        Column({ space: 8 }) {
          this.eventList()
        }
        .layoutWeight(2)
        .width('100%')
        if (this.plan().showDetailPane) {
          this.detailPane()
        }
      }
      .layoutWeight(1)
      .width('100%')
      .alignItems(VerticalAlign.Top)
      .constraintSize({ maxWidth: this.plan().contentMaxWidth })
    }
    .padding({
      top: this.foldSnapshot.avoidTopVp,
      bottom: this.foldSnapshot.avoidBottomVp,
      left: this.foldSnapshot.avoidLeftVp + DesignTokens.spacingPageHorizontal,
      right: this.foldSnapshot.avoidRightVp + DesignTokens.spacingPageHorizontal
    })
    .width('100%')
    .height('100%')
    .backgroundColor('#FFFDFF')
  }
}
