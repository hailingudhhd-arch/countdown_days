/**
 * ArkUI design tokens mirrored from shared_contracts/contracts/design-tokens.json.
 *
 * Keep these values aligned with Flutter's `docs/DESIGN_TOKENS.md`. Components
 * keep native ArkUI interaction behavior (ripple, back gesture, system font),
 * while color, radius, spacing, breakpoint and duration values come from here.
 */
export interface ThemeGradientTokens {
  label: string;
  seed: string;
  gradient: string[];
  stops: number[];
}

export class DesignTokens {
  static readonly version: number = 1;

  static readonly radiusPill: number = 999;
  static readonly radiusHeader: number = 30;
  static readonly radiusCard: number = 30;
  static readonly radiusBadge: number = 15;
  static readonly radiusDialog: number = 28;
  static readonly radiusSheetTop: number = 30;
  static readonly radiusListTile: number = 20;
  static readonly radiusPopupMenu: number = 20;
  static readonly radiusSnackBar: number = 18;

  static readonly spacingPageHorizontal: number = 20;
  static readonly spacingCard: number = 16;

  static readonly appBarTitleSize: number = 22;
  static readonly appBarTitleWeight: string = 'w800';
  static readonly appBarTitleLetterSpacing: number = -0.4;

  static readonly compactTabletMinWidth: number = 600;
  static readonly tabletMinWidth: number = 840;
  static readonly desktopMinWidth: number = 1200;
  static readonly eventGridMinWidth: number = 1360;
  static readonly minimumWindowHeightForMultiPaneHome: number = 560;
  static readonly minimumContentHeightForMultiPaneHome: number = 460;
  static readonly minimumWindowHeightForSplitCalendar: number = 480;
  static readonly minimumContentHeightForSplitCalendar: number = 360;
  static readonly minimumWindowHeightForEventGrid: number = 620;
  static readonly minimumContentHeightForEventGrid: number = 480;
  static readonly minimumWindowHeightForEditorSidePanel: number = 492;
  static readonly minimumContentHeightForEditorSidePanel: number = 420;
  static readonly minimumAvailableHeightForExtendedRail: number = 520;
  static readonly homeHeaderHeight: number = 72;
  static readonly mobileNavigationBarHeight: number = 80;
  static readonly keyboardVisibilityThreshold: number = 80;

  static readonly motionPageForwardMs: number = 240;
  static readonly motionPageReverseMs: number = 200;
  static readonly motionCountdownSwitchForwardMs: number = 180;
  static readonly motionCountdownSwitchReverseMs: number = 140;
  static readonly motionPressMs: number = 140;
  static readonly motionHoverMs: number = 180;

  static readonly brandHighlight: string[] = ['#66FFFFFF', '#00FFFFFF'];

  static readonly themes: Record<string, ThemeGradientTokens> = {
    'aurora': {
      label: '极光',
      seed: '#6558F5',
      gradient: ['#6558F5', '#9A6BFF', '#FF8DB8'],
      stops: [0, 0.52, 1]
    },
    'ocean': {
      label: '海湾',
      seed: '#0077D9',
      gradient: ['#0068C9', '#27A8FF', '#7BE8F2'],
      stops: [0, 0.54, 1]
    },
    'sunset': {
      label: '落日',
      seed: '#D95F2B',
      gradient: ['#E2552B', '#FF914D', '#FFD36E'],
      stops: [0, 0.55, 1]
    },
    'mint': {
      label: '薄荷',
      seed: '#008F70',
      gradient: ['#008A6C', '#2AC7A0', '#B6F2D9'],
      stops: [0, 0.55, 1]
    }
  };

  static theme(name: string): ThemeGradientTokens {
    return DesignTokens.themes[name] ?? DesignTokens.themes['aurora'];
  }
}
