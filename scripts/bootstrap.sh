#!/usr/bin/env bash
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
version_file="$repo_root/.fvmrc"
sdk_root="$repo_root/work/toolchains/flutter"
flutter_cmd="$sdk_root/bin/flutter"

if [[ ! -f "$version_file" ]]; then
  echo "Missing version file: $version_file" >&2
  exit 1
fi

flutter_version="$(sed -n 's/.*"flutter"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$version_file" | head -n 1)"
if [[ -z "$flutter_version" ]]; then
  echo 'The flutter field in .fvmrc is empty.' >&2
  exit 1
fi

if [[ ! -x "$flutter_cmd" ]]; then
  command -v git >/dev/null 2>&1 || {
    echo 'Git is required. Install it and run this script again.' >&2
    exit 1
  }

  mkdir -p "$(dirname "$sdk_root")"
  if [[ -e "$sdk_root" ]]; then
    echo "An incomplete SDK directory already exists: $sdk_root" >&2
    echo 'Move it aside and run this script again.' >&2
    exit 1
  fi

  echo "Downloading Flutter $flutter_version into the workspace..."
  git clone \
    --branch "$flutter_version" \
    --depth 1 \
    https://github.com/flutter/flutter.git \
    "$sdk_root"
fi

installed_version="$($flutter_cmd --version --machine | sed -n 's/.*"frameworkVersion"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' | head -n 1)"
if [[ "$installed_version" != "$flutter_version" ]]; then
  echo "Expected Flutter $flutter_version but found $installed_version at $sdk_root." >&2
  exit 1
fi

cd "$repo_root"
"$flutter_cmd" config --no-analytics
"$flutter_cmd" config \
  --enable-android \
  --enable-windows-desktop \
  --enable-linux-desktop \
  --enable-macos-desktop \
  --enable-ios

case "$(uname -s)" in
  Darwin)
    "$flutter_cmd" precache --android --ios --macos
    ;;
  Linux)
    "$flutter_cmd" precache --android --linux
    ;;
  *)
    echo 'This script supports macOS and Linux. Use bootstrap.ps1 on Windows.' >&2
    exit 1
    ;;
esac

missing_platforms=()
for platform in android ios windows macos linux; do
  [[ -d "$repo_root/$platform" ]] || missing_platforms+=("$platform")
done

if (( ${#missing_platforms[@]} > 0 )); then
  platform_csv="$(IFS=,; echo "${missing_platforms[*]}")"
  echo "Generating native projects: $platform_csv"
  "$flutter_cmd" create \
    --empty \
    --platforms="$platform_csv" \
    --org io.github.hailingudhhd \
    --project-name countdown_days \
    .
fi

"$flutter_cmd" pub get
"$flutter_cmd" doctor -v || true

echo
echo 'Bootstrap complete. Run ./scripts/check.sh before committing.'
