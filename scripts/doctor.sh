#!/usr/bin/env bash
set -u

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

status() {
  local name="$1"
  local command_name="$2"
  local hint="$3"
  if command -v "$command_name" >/dev/null 2>&1; then
    printf '[OK     ] %s: %s\n' "$name" "$(command -v "$command_name")"
  else
    printf '[MISSING] %s: %s\n' "$name" "$hint"
  fi
}

echo 'Cross-platform development host audit'
echo "Workspace: $repo_root"
echo

status 'Git' git 'Install Git.'
status 'CMake' cmake 'Install CMake.'
status 'Ninja' ninja 'Install Ninja.'
status 'Clang' clang 'Install Clang.'

case "$(uname -s)" in
  Darwin)
    status 'Xcode command-line tools' xcodebuild 'Install Xcode and run xcode-select.'
    status 'CocoaPods' pod 'Install CocoaPods for Flutter plugins.'
    ;;
  Linux)
    if command -v pkg-config >/dev/null 2>&1 && pkg-config --exists gtk+-3.0; then
      echo '[OK     ] GTK 3 development files'
    else
      echo '[MISSING] GTK 3 development files: install libgtk-3-dev (Debian/Ubuntu).'
    fi
    ;;
esac

local_flutter="$repo_root/work/toolchains/flutter/bin/flutter"
if [[ -x "$local_flutter" ]]; then
  flutter_cmd="$local_flutter"
elif command -v flutter >/dev/null 2>&1; then
  flutter_cmd="$(command -v flutter)"
else
  flutter_cmd=''
fi

if [[ -n "$flutter_cmd" ]]; then
  echo "[OK     ] Flutter: $flutter_cmd"
  echo
  "$flutter_cmd" doctor -v || true
else
  echo '[MISSING] Flutter: run ./scripts/bootstrap.sh.'
fi
