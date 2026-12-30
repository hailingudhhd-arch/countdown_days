import { Callback } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { display, window } from '@kit.ArkUI';
import {
  createDefaultFoldableSnapshot,
  FoldableLayoutPlanner,
  FoldableSnapshot,
  FoldPosture,
  HARMONY_FOLDABLE_STORAGE_KEY
} from '../domain/FoldableLayout';

const DOMAIN: number = 0x0000;
const TAG: string = 'CountdownFold';

/**
 * Native HarmonyOS fold/window adapter.
 *
 * It reads the real window size, system avoid areas, fold status and the
 * current fold crease region (API 10+), converts px to vp and publishes an
 * immutable snapshot through AppStorage. No device resolution is hard-coded.
 * Crease rectangles are the physical hinge/crease approximation exposed by
 * the public API; a future API with richer hinge bounds can update this
 * adapter without changing FoldableLayoutPlanner consumers.
 */
export class FoldableCapabilityService {
  private mainWindow?: window.Window;
  private running: boolean = false;
  private keyboardHeightPx: number = -1;
  private sizeCallback: Callback<window.Size> = (size: window.Size): void => {
    this.refresh(size.width, size.height);
  };
  private keyboardCallback: Callback<number> = (height: number): void => {
    this.keyboardHeightPx = height >= 0 ? height : 0;
    this.refresh();
  };
  private avoidCallback: Callback<window.AvoidAreaOptions> = (options: window.AvoidAreaOptions): void => {
    hilog.info(DOMAIN, TAG, 'avoid area changed: %{public}d', options.type);
    this.refresh();
  };
  private foldCallback: Callback<display.FoldStatus> = (foldStatus: display.FoldStatus): void => {
    hilog.info(DOMAIN, TAG, 'fold status changed: %{public}d', foldStatus as number);
    this.refresh();
  };

  async start(windowStage: window.WindowStage): Promise<FoldableSnapshot> {
    try {
      const mainWindow = windowStage.getMainWindowSync();
      this.mainWindow = mainWindow;
      this.running = true;
      this.keyboardHeightPx = -1;
      try {
        mainWindow.on('windowSizeChange', this.sizeCallback);
        mainWindow.on('avoidAreaChange', this.avoidCallback);
        mainWindow.on('keyboardHeightChange', this.keyboardCallback);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'window listeners unavailable: %{public}s', JSON.stringify(error));
      }
      try {
        display.on('foldStatusChange', this.foldCallback);
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'fold listener unavailable: %{public}s', JSON.stringify(error));
      }
      this.refresh();
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'fold capability start degraded: %{public}s', JSON.stringify(error));
      this.publish(createDefaultFoldableSnapshot());
    }
    return AppStorage.get<FoldableSnapshot>(HARMONY_FOLDABLE_STORAGE_KEY) ?? createDefaultFoldableSnapshot();
  }

  stop(): void {
    if (!this.running) {
      return;
    }
    this.running = false;
    try {
      if (this.mainWindow !== undefined) {
        this.mainWindow.off('windowSizeChange', this.sizeCallback);
        this.mainWindow.off('avoidAreaChange', this.avoidCallback);
        this.mainWindow.off('keyboardHeightChange', this.keyboardCallback);
      }
      display.off('foldStatusChange', this.foldCallback);
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'fold capability stop degraded: %{public}s', JSON.stringify(error));
    }
  }

  private refresh(widthPx?: number, heightPx?: number): void {
    if (!this.running) {
      return;
    }
    const density = this.readDensity();
    let width = widthPx ?? 0;
    let height = heightPx ?? 0;
    if ((width <= 0 || height <= 0) && this.mainWindow !== undefined) {
      try {
        const rect = this.mainWindow.getWindowProperties().windowRect;
        width = rect.width;
        height = rect.height;
      } catch (error) {
        hilog.warn(DOMAIN, TAG, 'window rect unavailable: %{public}s', JSON.stringify(error));
      }
    }
    const avoid = this.readAvoidAreas(density);
    const fold = this.readFoldStatus();
    const creases = this.readCreases(density);
    const vertical = creases[0];
    const horizontal = creases[1];
    const keyboardInsetVp = this.readKeyboardInsetVp(density);
    let panelCount = 1;
    if (fold.isFoldable) {
      const fromCreases = 1 + Math.max(vertical.count, horizontal.count);
      if (fold.status === 11) {
        panelCount = Math.max(3, fromCreases);
      } else if (fold.status === 2 || fold.status === 22) {
        panelCount = 1;
      } else if (fold.status === 3 || fold.status === 13 ||
        fold.status === 21 || fold.status === 23) {
        panelCount = Math.max(1, Math.min(3, fromCreases > 1 ? fromCreases : 2));
      } else if (fromCreases > 1) {
        panelCount = Math.min(3, fromCreases);
      } else if (fold.status === 1 || fold.status === 12) {
        panelCount = 2;
      }
    }
    const posture = fold.isFoldable ? FoldableLayoutPlanner.postureFromStatus(fold.status) : FoldPosture.FLAT;
    const snapshot: FoldableSnapshot = {
      windowWidthVp: width / density,
      windowHeightVp: height / density,
      avoidTopVp: avoid.top,
      avoidBottomVp: avoid.bottom,
      avoidLeftVp: avoid.left,
      avoidRightVp: avoid.right,
      keyboardInsetVp: keyboardInsetVp,
      isFoldable: fold.isFoldable,
      foldStatus: fold.status,
      posture: posture,
      formFactor: FoldableLayoutPlanner.formFactorFor(panelCount, fold.isFoldable),
      panelCount: panelCount,
      verticalCreaseCount: vertical.count,
      horizontalCreaseCount: horizontal.count,
      largestVerticalCreaseVp: vertical.largest,
      largestHorizontalCreaseVp: horizontal.largest
    };
    this.publish(snapshot);
  }

  private publish(snapshot: FoldableSnapshot): void {
    AppStorage.setOrCreate<FoldableSnapshot>(HARMONY_FOLDABLE_STORAGE_KEY, snapshot);
    const plan = FoldableLayoutPlanner.plan(snapshot);
    hilog.info(DOMAIN, TAG,
      'layout %{public}s %{public}dvp x %{public}dvp fold=%{public}s panels=%{public}d plan=%{public}s',
      plan.layoutClass, Math.round(snapshot.windowWidthVp), Math.round(snapshot.windowHeightVp),
      snapshot.posture, snapshot.panelCount, plan.reason);
  }

  private readDensity(): number {
    try {
      const density = display.getDefaultDisplaySync().densityPixels;
      return density > 0 ? density : 1;
    } catch (error) {
      return 1;
    }
  }

  private readAvoidAreas(density: number): AvoidAreaVp {
    const result: AvoidAreaVp = { top: 0, bottom: 0, left: 0, right: 0 };
    if (this.mainWindow === undefined) {
      return result;
    }
    try {
      const system = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      result.top += system.topRect.height / density;
      result.bottom += system.bottomRect.height / density;
      result.left += system.leftRect.width / density;
      result.right += system.rightRect.width / density;
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'system avoid area unavailable: %{public}s', JSON.stringify(error));
    }
    return result;
  }

  private readKeyboardInsetVp(density: number): number {
    let heightPx = this.keyboardHeightPx;
    if (heightPx < 0 && this.mainWindow !== undefined) {
      try {
        heightPx = this.mainWindow.getWindowAvoidArea(window.AvoidAreaType.TYPE_KEYBOARD).bottomRect.height;
      } catch (error) {
        heightPx = 0;
      }
    }
    if (heightPx < 0) {
      return 0;
    }
    return heightPx / density;
  }

  private readFoldStatus(): FoldReading {
    try {
      return {
        isFoldable: display.isFoldable(),
        status: display.getFoldStatus() as number
      };
    } catch (error) {
      return { isFoldable: false, status: 0 };
    }
  }

  private readCreases(density: number): CreaseReading[] {
    const empty: CreaseReading = { count: 0, largest: 0 };
    const result: CreaseReading[] = [empty, { count: 0, largest: 0 }];
    try {
      const region = display.getCurrentFoldCreaseRegion();
      for (let index = 0; index < region.creaseRects.length; index++) {
        const rect = region.creaseRects[index];
        if (rect.width <= 0 || rect.height <= 0) {
          continue;
        }
        const widthVp = rect.width / density;
        const heightVp = rect.height / density;
        if (heightVp >= widthVp) {
          result[0].count += 1;
          result[0].largest = Math.max(result[0].largest, widthVp);
        } else {
          result[1].count += 1;
          result[1].largest = Math.max(result[1].largest, heightVp);
        }
      }
    } catch (error) {
      hilog.warn(DOMAIN, TAG, 'crease region unavailable: %{public}s', JSON.stringify(error));
    }
    return result;
  }
}

interface AvoidAreaVp {
  top: number;
  bottom: number;
  left: number;
  right: number;
}

interface FoldReading {
  isFoldable: boolean;
  status: number;
}

interface CreaseReading {
  count: number;
  largest: number;
}
