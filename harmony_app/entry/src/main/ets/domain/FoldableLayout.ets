import { DesignTokens } from '../theme/DesignTokens';

/** Logical posture mirrored from Flutter's FoldPosture. */
export enum FoldPosture {
  FLAT = 'flat',
  HALF_OPENED = 'halfOpened',
  FOLDED = 'folded',
  TENT = 'tent',
  UNKNOWN = 'unknown'
}

export enum FoldPanelFormFactor {
  SINGLE = 'single',
  DUAL_SCREEN = 'dualScreen',
  TRI_FOLD = 'triFold',
  MULTI_PANEL = 'multiPanel'
}

/**
 * Window and fold snapshot produced natively by FoldableCapabilityService.
 * Dimensions are already converted to vp; crease rects stay in vp too.
 */
export interface FoldableSnapshot {
  windowWidthVp: number;
  windowHeightVp: number;
  avoidTopVp: number;
  avoidBottomVp: number;
  avoidLeftVp: number;
  avoidRightVp: number;
  keyboardInsetVp: number;
  isFoldable: boolean;
  foldStatus: number;
  posture: FoldPosture;
  formFactor: FoldPanelFormFactor;
  panelCount: number;
  verticalCreaseCount: number;
  horizontalCreaseCount: number;
  largestVerticalCreaseVp: number;
  largestHorizontalCreaseVp: number;
}

export interface FoldableLayoutPlan {
  layoutClass: string;
  useRail: boolean;
  contentColumns: number;
  showDetailPane: boolean;
  paneCount: number;
  contentMaxWidth: number;
  availableHeight: number;
  availableContentHeight: number;
  paneGapVp: number;
  foldLimit: number;
  reason: string;
}

export const HARMONY_FOLDABLE_STORAGE_KEY: string = 'harmonyFoldableSnapshot';

export function createDefaultFoldableSnapshot(): FoldableSnapshot {
  return {
    windowWidthVp: 360,
    windowHeightVp: 780,
    avoidTopVp: 0,
    avoidBottomVp: 0,
    avoidLeftVp: 0,
    avoidRightVp: 0,
    keyboardInsetVp: 0,
    isFoldable: false,
    foldStatus: 0,
    posture: FoldPosture.FLAT,
    formFactor: FoldPanelFormFactor.SINGLE,
    panelCount: 1,
    verticalCreaseCount: 0,
    horizontalCreaseCount: 0,
    largestVerticalCreaseVp: 0,
    largestHorizontalCreaseVp: 0
  };
}

/**
 * Pure layout policy shared by the native page and Node mirror checks.
 * Width alone never forces a dense layout: height, safe areas, keyboard and
 * the physical panel ceiling are applied together.
 */
export class FoldableLayoutPlanner {
  static postureFromStatus(status: number): FoldPosture {
    if (status === 2 || status === 12 || status === 22) {
      return FoldPosture.FOLDED;
    }
    if (status === 3 || status === 13 || status === 21 || status === 23) {
      return FoldPosture.HALF_OPENED;
    }
    if (status === 1 || status === 11) {
      return FoldPosture.FLAT;
    }
    return FoldPosture.UNKNOWN;
  }

  static formFactorFor(panelCount: number, isFoldable: boolean): FoldPanelFormFactor {
    if (!isFoldable || panelCount <= 1) {
      return FoldPanelFormFactor.SINGLE;
    }
    if (panelCount === 2) {
      return FoldPanelFormFactor.DUAL_SCREEN;
    }
    if (panelCount === 3) {
      return FoldPanelFormFactor.TRI_FOLD;
    }
    return FoldPanelFormFactor.MULTI_PANEL;
  }

  /** Physical panel limit derived from API crease geometry and fold status. */
  static resolveFoldLimit(snapshot: FoldableSnapshot): number {
    if (!snapshot.isFoldable) {
      return 0;
    }
    if (snapshot.posture === FoldPosture.HALF_OPENED &&
      snapshot.horizontalCreaseCount > 0 &&
      snapshot.verticalCreaseCount === 0) {
      // Tabletop posture has no room for side-by-side panes.
      return 1;
    }
    const fromCreases = 1 + Math.max(snapshot.verticalCreaseCount, snapshot.horizontalCreaseCount);
    if (snapshot.foldStatus === 11) {
      // API 15+ double-axis status: both axes expanded => three panels.
      return Math.max(3, fromCreases);
    }
    if (snapshot.foldStatus === 2 || snapshot.foldStatus === 22) {
      return 1;
    }
    if (snapshot.foldStatus === 3 || snapshot.foldStatus === 13 ||
      snapshot.foldStatus === 21 || snapshot.foldStatus === 23) {
      return Math.max(1, Math.min(3, fromCreases > 1 ? fromCreases : 2));
    }
    if (fromCreases > 1) {
      return Math.min(3, fromCreases);
    }
    if (snapshot.foldStatus === 1 || snapshot.foldStatus === 12) {
      return 2;
    }
    return 1;
  }

  static plan(snapshot: FoldableSnapshot): FoldableLayoutPlan {
    const width = Math.max(0, snapshot.windowWidthVp);
    const height = Math.max(0, snapshot.windowHeightVp);
    const keyboard = Math.max(0, snapshot.keyboardInsetVp);
    const availableHeight = height - snapshot.avoidTopVp - snapshot.avoidBottomVp - keyboard;
    const availableContentHeight = availableHeight -
      DesignTokens.homeHeaderHeight - DesignTokens.mobileNavigationBarHeight;
    const availableWidth = width - snapshot.avoidLeftVp - snapshot.avoidRightVp;

    let layoutClass = 'mobile';
    if (availableWidth >= DesignTokens.desktopMinWidth) {
      layoutClass = 'desktop';
    } else if (availableWidth >= DesignTokens.tabletMinWidth) {
      layoutClass = 'tablet';
    } else if (availableWidth >= DesignTokens.compactTabletMinWidth) {
      layoutClass = 'compactTablet';
    }

    const keyboardVisible = keyboard >= DesignTokens.keyboardVisibilityThreshold;
    let useRail = !keyboardVisible && availableWidth >= DesignTokens.compactTabletMinWidth;
    let showDetailPane = !keyboardVisible && availableWidth >= DesignTokens.tabletMinWidth &&
      availableHeight >= DesignTokens.minimumWindowHeightForMultiPaneHome &&
      availableContentHeight >= DesignTokens.minimumContentHeightForMultiPaneHome &&
      availableHeight >= DesignTokens.minimumAvailableHeightForExtendedRail;
    let paneCount = showDetailPane ? 3 : (useRail ? 2 : 1);

    const foldLimit = FoldableLayoutPlanner.resolveFoldLimit(snapshot);
    const reasons: string[] = [layoutClass];
    if (keyboardVisible) {
      // A software keyboard must never push the page into a new multi-pane
      // layout while the user is typing.
      reasons.push('keyboard-visible-single-column');
    }
    if (foldLimit > 0) {
      paneCount = Math.min(paneCount, foldLimit);
      if (paneCount < 3) {
        showDetailPane = false;
      }
      if (paneCount < 2) {
        useRail = false;
      }
      reasons.push('foldLimit=' + foldLimit);
    }
    if (!showDetailPane && availableWidth >= DesignTokens.tabletMinWidth && foldLimit === 0) {
      reasons.push('short-window-single-column');
    }
    if (paneCount < 1) {
      paneCount = 1;
    }

    let contentMaxWidth = 760;
    if (layoutClass === 'desktop') {
      contentMaxWidth = 1720;
    } else if (layoutClass === 'tablet') {
      contentMaxWidth = 1180;
    }
    let paneGapVp = 0;
    if (snapshot.verticalCreaseCount > 0 && paneCount > 1) {
      paneGapVp = Math.min(24, snapshot.largestVerticalCreaseVp + 8);
    }
    return {
      layoutClass: layoutClass,
      useRail: useRail,
      contentColumns: showDetailPane ? 2 : 1,
      showDetailPane: showDetailPane,
      paneCount: paneCount,
      contentMaxWidth: contentMaxWidth,
      availableHeight: Math.max(0, availableHeight),
      availableContentHeight: Math.max(0, availableContentHeight),
      paneGapVp: paneGapVp,
      foldLimit: foldLimit,
      reason: reasons.join('|')
    };
  }
}
