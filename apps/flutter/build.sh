#!/usr/bin/env bash
# Lens Flutter build script.
#   build.sh sim     Release-equivalent build for the iOS Simulator (see note below)
#   build.sh device  Release build for a real iPhone (automatic signing, LENS_TEAM_ID)
# Last stdout line: APP_PATH=<absolute path to the .app>
#
# Simulator note: Flutter 3.50.1 cannot build release or profile (AOT) Dart for
# the iOS Simulator. `flutter build ios --simulator --profile` fails with
# "Profile mode is not supported for simulators", and an xcodebuild Release
# build for the iphonesimulator SDK fails in Flutter's assemble step with
# "release/profile builds are only supported for physical devices". The only
# simulator build the toolchain allows is debug (JIT Dart, asserts on), so
# `sim` builds that; bench_status reports mode=debug. Release is device-only.
set -euo pipefail

MODE="${1:-}"
APP_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_DIR="$(cd "$APP_DIR/../.." && pwd)"

if [[ -f "$REPO_DIR/local.env" ]]; then
  set -a
  # shellcheck disable=SC1091
  source "$REPO_DIR/local.env"
  set +a
fi
LENS_BUNDLE_PREFIX="${LENS_BUNDLE_PREFIX:-dev.lens}"
LENS_TEAM_ID="${LENS_TEAM_ID:-}"
export LANG="${LANG:-en_US.UTF-8}"

cd "$APP_DIR"

# Copy the shared Lab image into the app's assets (byte-for-byte, not re-encoded).
mkdir -p assets/lab
cp -f "$REPO_DIR/assets/lab/lab-12mp.jpg" assets/lab/lab-12mp.jpg

# Bundle ID prefix and team for Xcode (included by ios/Flutter/{Debug,Release}.xcconfig).
cat > ios/Flutter/Lens.xcconfig <<EOF
LENS_BUNDLE_PREFIX = $LENS_BUNDLE_PREFIX
LENS_TEAM_ID = $LENS_TEAM_ID
EOF

flutter pub get --enforce-lockfile >&2

case "$MODE" in
  sim)
    flutter build ios --simulator --debug --no-codesign >&2
    APP_PATH="$APP_DIR/build/ios/iphonesimulator/Runner.app"
    ;;
  device)
    if [[ -z "$LENS_TEAM_ID" ]]; then
      echo "LENS_TEAM_ID is not set (environment or ../../local.env)" >&2
      exit 1
    fi
    # Flutter generates Generated.xcconfig and the AOT App.framework, then
    # xcodebuild signs automatically with the team from Lens.xcconfig.
    flutter build ios --release --no-codesign >&2
    DERIVED="$APP_DIR/build/ios/device-derived"
    xcodebuild \
      -workspace ios/Runner.xcworkspace \
      -scheme Runner \
      -configuration Release \
      -sdk iphoneos \
      -destination 'generic/platform=iOS' \
      -derivedDataPath "$DERIVED" \
      -allowProvisioningUpdates \
      CODE_SIGN_STYLE=Automatic \
      DEVELOPMENT_TEAM="$LENS_TEAM_ID" \
      build >&2
    APP_PATH="$DERIVED/Build/Products/Release-iphoneos/Runner.app"
    ;;
  *)
    echo "usage: build.sh sim|device" >&2
    exit 2
    ;;
esac

if [[ ! -d "$APP_PATH" ]]; then
  echo "build finished but $APP_PATH is missing" >&2
  exit 1
fi
echo "APP_PATH=$APP_PATH"
