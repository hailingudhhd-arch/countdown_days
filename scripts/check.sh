#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
local_flutter="$repo_root/work/toolchains/flutter/bin/flutter"
local_dart="$repo_root/work/toolchains/flutter/bin/dart"

if [[ -x "$local_flutter" ]]; then
  flutter_cmd="$local_flutter"
  dart_cmd="$local_dart"
elif command -v flutter >/dev/null 2>&1 && command -v dart >/dev/null 2>&1; then
  flutter_cmd="$(command -v flutter)"
  dart_beside_flutter="$(dirname "$flutter_cmd")/dart"
  if [[ -x "$dart_beside_flutter" ]]; then
    dart_cmd="$dart_beside_flutter"
  else
    dart_cmd="$(command -v dart)"
  fi
else
  echo 'Flutter is not available. Run ./scripts/bootstrap.sh first.' >&2
  exit 1
fi

cd "$repo_root"
"$dart_cmd" tool/verify_toolchain.dart --flutter "$flutter_cmd" --dart "$dart_cmd"

"$dart_cmd" format --output=none --set-exit-if-changed lib test tool
"$flutter_cmd" analyze --fatal-infos --fatal-warnings
"$flutter_cmd" test --coverage --coverage-path=coverage/lcov.info
"$dart_cmd" tool/coverage_report.dart \
  --input coverage/lcov.info \
  --markdown coverage/coverage-summary.md \
  --json coverage/coverage-summary.json \
  --enforce
