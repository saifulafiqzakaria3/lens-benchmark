#!/usr/bin/env bash
# Lens RN release build. Usage: build.sh sim | device
# Last stdout line: APP_PATH=<absolute path to the .app>
set -euo pipefail

MODE="${1:-}"
if [[ "$MODE" != "sim" && "$MODE" != "device" ]]; then
  echo "usage: $0 sim|device" >&2
  exit 2
fi

APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$APP_DIR/../.." && pwd)"
if [[ -f "$REPO_DIR/local.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$REPO_DIR/local.env"
  set +a
fi
export LENS_BUNDLE_PREFIX="${LENS_BUNDLE_PREFIX:-dev.lens}"
export LENS_TEAM_ID="${LENS_TEAM_ID:-}"
export LANG="${LANG:-en_US.UTF-8}"
export LC_ALL="${LC_ALL:-en_US.UTF-8}"
export CI=1
export EXPO_NO_TELEMETRY=1

cd "$APP_DIR"

# One build at a time: prebuild --clean deletes ios/, so a second concurrent run would break the first.
LOCK="$APP_DIR/.build.lock"
until mkdir "$LOCK" 2>/dev/null; do
  echo "waiting for another build.sh run to finish ($LOCK)" >&2
  sleep 5
done
trap 'rmdir "$LOCK" 2>/dev/null || true' EXIT

{
  [[ -d node_modules ]] || npm ci

  # The Lab source image is copied byte-for-byte from the repo (never re-encoded).
  mkdir -p assets/lab
  cp "$REPO_DIR/assets/lab/lab-12mp.jpg" assets/lab/lab-12mp.jpg

  # Continuous Native Generation: ios/ is regenerated from app.config.ts every build.
  npx expo prebuild -p ios --clean --no-install
  (cd ios && pod install)
} >&2

WORKSPACE="$(ls -d ios/*.xcworkspace | head -1)"
SCHEME="$(basename "$WORKSPACE" .xcworkspace)"
DERIVED="$APP_DIR/build/$MODE"

COMMON=(
  -workspace "$WORKSPACE"
  -scheme "$SCHEME"
  -configuration Release
  -derivedDataPath "$DERIVED"
  TARGETED_DEVICE_FAMILY=1
)

if [[ "$MODE" == "sim" ]]; then
  # Apple-silicon simulator slice only (arm64); the x86_64 slice is never run.
  xcodebuild "${COMMON[@]}" -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' \
    ARCHS=arm64 ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO build >&2
  PRODUCTS="$DERIVED/Build/Products/Release-iphonesimulator"
else
  if [[ -z "$LENS_TEAM_ID" ]]; then
    echo "LENS_TEAM_ID is required for device builds" >&2
    exit 1
  fi
  xcodebuild "${COMMON[@]}" -sdk iphoneos -destination 'generic/platform=iOS' \
    -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$LENS_TEAM_ID" CODE_SIGN_STYLE=Automatic build >&2
  PRODUCTS="$DERIVED/Build/Products/Release-iphoneos"
fi

APP_PATH="$(ls -d "$PRODUCTS"/*.app | head -1)"

# The JS bundle must be Hermes bytecode.
if ! file "$APP_PATH/main.jsbundle" | grep -qi hermes; then
  echo "error: $APP_PATH/main.jsbundle is not Hermes bytecode" >&2
  exit 1
fi

echo "APP_PATH=$APP_PATH"
