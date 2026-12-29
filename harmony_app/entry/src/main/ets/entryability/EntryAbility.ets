import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { BusinessError } from '@kit.BasicServicesKit';
import { FoldableCapabilityService } from '../services/FoldableCapabilityService';

const DOMAIN: number = 0x0000;
const TAG: string = 'CountdownDays';

export default class EntryAbility extends UIAbility {
  private foldableService: FoldableCapabilityService = new FoldableCapabilityService();

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, TAG, 'Countdown Days HarmonyOS ability created');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err: BusinessError) => {
      if (err.code !== 0) {
        hilog.error(DOMAIN, TAG, 'loadContent failed: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'loadContent succeeded');
      this.foldableService.start(windowStage);
    });
  }

  onWindowStageDestroy(): void {
    this.foldableService.stop();
  }

  onDestroy(): void {
    this.foldableService.stop();
  }
}
