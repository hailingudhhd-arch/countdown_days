#!/usr/bin/env bash
# Native ArkTS/ArkUI compile preflight using the public OpenHarmony SDK.
#
# This is NOT official HarmonyOS SDK acceptance: the public OpenHarmony
# command-line tools are used with a temporary project copy whose target is
# switched to OpenHarmony API 15 and whose device types are limited to the
# definitions present in that SDK. The checked-in project keeps its
# HarmonyOS target. The generated HAP is unsigned and has not been installed
# or run on a device.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HVIGORW="${HVIGORW:-/home/user/harmony_tools/clt-5.0.11/bin/hvigorw}"
DEVECO_NODE_HOME="${DEVECO_NODE_HOME:-/opt/nodejs/22}"
DEVECO_SDK_HOME="${DEVECO_SDK_HOME:-/home/user/harmony_tools/sdk}"
OHOS_BASE_SDK_HOME="${OHOS_BASE_SDK_HOME:-$DEVECO_SDK_HOME}"
OUT_DIR="${1:-$ROOT/build/harmony-preview}"

if [[ ! -x "$HVIGORW" ]]; then
  echo "hvigorw not executable: $HVIGORW" >&2
  exit 2
fi
if [[ ! -d "$DEVECO_SDK_HOME/default/openharmony/ets" && ! -d "$DEVECO_SDK_HOME/15/ets" ]]; then
  echo "OpenHarmony SDK not found under $DEVECO_SDK_HOME" >&2
  exit 2
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/countdown-harmony-preflight.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT
cp -a "$ROOT" "$WORK/project"
rm -rf "$WORK/project/build" "$WORK/project/entry/build" "$WORK/project/.hvigor"

python3 - "$WORK/project" <<'PY'
import re
import sys
from pathlib import Path

project = Path(sys.argv[1])
profile = project / 'build-profile.json5'
text = profile.read_text(encoding='utf-8')
text = re.sub(r'"compatibleSdkVersion"\s*:\s*"[^"]+"', '"compileSdkVersion": 15,\n        "compatibleSdkVersion": 15', text, count=1)
text = re.sub(r'"runtimeOS"\s*:\s*"[^"]+"', '"runtimeOS": "OpenHarmony"', text, count=1)
profile.write_text(text, encoding='utf-8')

module = project / 'entry/src/main/module.json5'
module_text = module.read_text(encoding='utf-8')
module_text = re.sub(r'"deviceTypes"\s*:\s*\[[^\]]*\]', '"deviceTypes": [\n      "default",\n      "tablet"\n    ]', module_text, count=1)
module.write_text(module_text, encoding='utf-8')
PY

export DEVECO_NODE_HOME
export DEVECO_SDK_HOME
export OHOS_BASE_SDK_HOME
export PATH="$DEVECO_NODE_HOME/bin:$PATH"
cd "$WORK/project"
"$HVIGORW" assembleHap --mode module -p product=default --no-daemon

HAP="$WORK/project/entry/build/default/outputs/default/entry-default-unsigned.hap"
if [[ ! -f "$HAP" ]]; then
  echo "assembleHap succeeded but unsigned HAP was not produced" >&2
  exit 3
fi
mkdir -p "$OUT_DIR"
cp "$HAP" "$OUT_DIR/entry-default-unsigned.hap"
{
  echo "sdk=OpenHarmony 5.0.3.135 (API 15) public SDK"
  echo "runtimeOS=OpenHarmony (temporary preflight copy; checked-in target is HarmonyOS)"
  echo "deviceTypes=default,tablet (temporary preflight copy)"
  echo "hap=entry-default-unsigned.hap"
  echo "sha256=$(sha256sum "$OUT_DIR/entry-default-unsigned.hap" | awk '{print $1}')"
  echo "signed=false"
  echo "deviceRun=not-run"
  echo "officialHarmonyOSAcceptance=false"
} > "$OUT_DIR/preflight.txt"
echo "OpenHarmony SDK preflight HAP: $OUT_DIR/entry-default-unsigned.hap"
cat "$OUT_DIR/preflight.txt"
