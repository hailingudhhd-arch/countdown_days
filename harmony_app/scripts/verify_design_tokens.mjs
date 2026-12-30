#!/usr/bin/env node
/**
 * Verifies that HarmonyOS ArkUI design tokens stay numerically aligned with
 * the shared design-token contract. This is a parity check, not a visual test.
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(here, '..', '..');
const jsonPath = path.join(root, 'shared_contracts/contracts/design-tokens.json');
const arkPath = path.join(root, 'harmony_app/entry/src/main/ets/theme/DesignTokens.ets');
const tokens = JSON.parse(fs.readFileSync(jsonPath, 'utf8'));
const source = fs.readFileSync(arkPath, 'utf8');

const failures = [];
function readNumber(name) {
  const pattern = new RegExp(name + '\\s*:\\s*number\\s*=\\s*(-?\\d+(?:\\.\\d+)?)');
  const match = pattern.exec(source);
  if (!match) {
    failures.push(`missing numeric token ${name}`);
    return NaN;
  }
  return Number(match[1]);
}
function readString(name) {
  const pattern = new RegExp(name + "\\s*:\\s*string\\s*=\\s*'([^']*)'");
  const match = pattern.exec(source);
  if (!match) {
    failures.push(`missing string token ${name}`);
    return '';
  }
  return match[1];
}
function expectNumber(label, actual, expected) {
  if (actual !== expected) failures.push(`${label}: ArkTS=${actual} contract=${expected}`);
}

const numericMap = {
  radiusPill: tokens.radii.pill,
  radiusHeader: tokens.radii.header,
  radiusCard: tokens.radii.card,
  radiusBadge: tokens.radii.badge,
  radiusDialog: tokens.radii.dialog,
  radiusSheetTop: tokens.radii.sheetTop,
  radiusListTile: tokens.radii.listTile,
  radiusPopupMenu: tokens.radii.popupMenu,
  radiusSnackBar: tokens.radii.snackBar,
  spacingPageHorizontal: tokens.spacing.pageHorizontal,
  spacingCard: tokens.spacing.card,
  appBarTitleSize: tokens.typography.appBarTitleSize,
  appBarTitleLetterSpacing: tokens.typography.appBarTitleLetterSpacing,
  ...tokens.breakpoints,
  motionPageForwardMs: tokens.motion.pageForwardMs,
  motionPageReverseMs: tokens.motion.pageReverseMs,
  motionCountdownSwitchForwardMs: tokens.motion.countdownSwitchForwardMs,
  motionCountdownSwitchReverseMs: tokens.motion.countdownSwitchReverseMs,
  motionPressMs: tokens.motion.pressMs,
  motionHoverMs: tokens.motion.hoverMs,
  spacingXs: tokens.spacingScale.xs,
  spacingSm: tokens.spacingScale.sm,
  spacingMd: tokens.spacingScale.md,
  spacingLg: tokens.spacingScale.lg,
  spacingXl: tokens.spacingScale.xl,
  spacingXxl: tokens.spacingScale.xxl,
  typeDisplaySize: tokens.typographyScale.display.size,
  typeDisplayLineHeight: tokens.typographyScale.display.lineHeight,
  typeDisplayLetterSpacing: tokens.typographyScale.display.letterSpacing,
  typeHeadlineSize: tokens.typographyScale.headline.size,
  typeHeadlineLineHeight: tokens.typographyScale.headline.lineHeight,
  typeHeadlineLetterSpacing: tokens.typographyScale.headline.letterSpacing,
  typeTitleSize: tokens.typographyScale.title.size,
  typeTitleLineHeight: tokens.typographyScale.title.lineHeight,
  typeTitleLetterSpacing: tokens.typographyScale.title.letterSpacing,
  typeSubtitleSize: tokens.typographyScale.subtitle.size,
  typeSubtitleLineHeight: tokens.typographyScale.subtitle.lineHeight,
  typeSubtitleLetterSpacing: tokens.typographyScale.subtitle.letterSpacing,
  typeBodySize: tokens.typographyScale.body.size,
  typeBodyLineHeight: tokens.typographyScale.body.lineHeight,
  typeBodyLetterSpacing: tokens.typographyScale.body.letterSpacing,
  typeCaptionSize: tokens.typographyScale.caption.size,
  typeCaptionLineHeight: tokens.typographyScale.caption.lineHeight,
  typeCaptionLetterSpacing: tokens.typographyScale.caption.letterSpacing,
  typeOverlineSize: tokens.typographyScale.overline.size,
  typeOverlineLineHeight: tokens.typographyScale.overline.lineHeight,
  typeOverlineLetterSpacing: tokens.typographyScale.overline.letterSpacing,
  elevationNoneBlur: tokens.elevation.none.blur,
  elevationNoneOffsetY: tokens.elevation.none.offsetY,
  elevationNoneAlpha: tokens.elevation.none.alpha,
  elevationLowBlur: tokens.elevation.low.blur,
  elevationLowOffsetY: tokens.elevation.low.offsetY,
  elevationLowAlpha: tokens.elevation.low.alpha,
  elevationCardBlur: tokens.elevation.card.blur,
  elevationCardOffsetY: tokens.elevation.card.offsetY,
  elevationCardAlpha: tokens.elevation.card.alpha,
  elevationDialogBlur: tokens.elevation.dialog.blur,
  elevationDialogOffsetY: tokens.elevation.dialog.offsetY,
  elevationDialogAlpha: tokens.elevation.dialog.alpha,
  elevationWearBlur: tokens.elevation.wear.blur,
  elevationWearOffsetY: tokens.elevation.wear.offsetY,
  elevationWearAlpha: tokens.elevation.wear.alpha,
  scrimAlpha: tokens.elevation.scrimAlpha,
  motionSpringStiffness: tokens.motionCurves.spring.stiffness,
  motionSpringDamping: tokens.motionCurves.spring.damping,
  motionSpringMass: tokens.motionCurves.spring.mass,
  a11yHighContrastOutlineWidth: tokens.accessibility.highContrast.outlineWidth,
  a11yHighContrastMinRatio: tokens.accessibility.highContrast.minimumContrastRatio,
  a11yHighContrastScrimAlpha: tokens.accessibility.highContrast.scrimAlpha,
  a11yReduceMotionDurationScale: tokens.accessibility.reduceMotion.durationScale,
  a11yTextScaleMin: tokens.accessibility.textScaling.minScale,
  a11yTextScaleMax: tokens.accessibility.textScaling.maxScale,
  a11yMinimumTouchTarget: tokens.accessibility.minimumTouchTarget,
  a11yWearMinimumTouchTarget: tokens.accessibility.wearMinimumTouchTarget,
};
for (const [name, expected] of Object.entries(numericMap)) {
  expectNumber(name, readNumber(name), expected);
}
for (const [name, key] of Object.entries({
  motionCurveStandard: 'standard',
  motionCurveEmphasized: 'emphasized',
  motionCurveExit: 'exit',
  motionCurveLinear: 'linear',
})) {
  const pattern = new RegExp(name + '\\s*:\\s*number\\[\\]\\s*=\\s*\\[([^\\]]+)\\]');
  const match = pattern.exec(source);
  const actual = match ? match[1].split(',').map((v) => Number(v.trim())) : [];
  if (JSON.stringify(actual) !== JSON.stringify(tokens.motionCurves[key])) {
    failures.push(`${name} curve mismatch`);
  }
}
if (readString('appBarTitleWeight') !== tokens.typography.appBarTitleWeight) {
  failures.push('appBarTitleWeight mismatch');
}
for (const [name, theme] of Object.entries(tokens.themes)) {
  const blockPattern = new RegExp("'" + name + "'\\s*:\\s*\\{([\\s\\S]*?)\\}");
  const block = blockPattern.exec(source);
  if (!block) {
    failures.push(`missing theme ${name}`);
    continue;
  }
  const body = block[1];
  const seedMatch = /seed\s*:\s*'([^']+)'/.exec(body);
  const seed = seedMatch ? seedMatch[1] : '';
  const colors = [...body.matchAll(/#[0-9A-Fa-f]{6,8}/g)].map((m) => m[0]);
  const stopsMatch = /stops\s*:\s*\[([^\]]+)\]/.exec(body);
  const stops = stopsMatch ? stopsMatch[1].split(',').map((v) => Number(v.trim())) : [];
  if (seed !== theme.seed) failures.push(`theme ${name} seed mismatch`);
  if (JSON.stringify(colors) !== JSON.stringify([theme.seed, ...theme.gradient])) {
    failures.push(`theme ${name} colors mismatch: ${JSON.stringify(colors)}`);
  }
  if (JSON.stringify(stops) !== JSON.stringify(theme.stops)) {
    failures.push(`theme ${name} stops mismatch`);
  }
}
if (failures.length > 0) {
  console.error('FAIL design token parity:\n' + failures.map((v) => ' - ' + v).join('\n'));
  process.exit(1);
}
console.log(`PASS design token parity: ${Object.keys(numericMap).length} numeric tokens, ${Object.keys(tokens.themes).length} themes`);
