#!/usr/bin/env bash
# Release build of Lens SwiftUI.
#   build.sh sim      Release build for the iOS Simulator
#   build.sh device   Release build for a real iPhone (needs LENS_TEAM_ID, automatic signing)
# Reads LENS_BUNDLE_PREFIX (default dev.lens) and LENS_TEAM_ID, and sources
# ../../local.env when it exists. The last stdout line is APP_PATH=<path to .app>.
set -euo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "$DIR/../../local.env" ]]; then
    set -a
    # shellcheck disable=SC1091
    source "$DIR/../../local.env"
    set +a
fi

MODE="${1:-}"
PREFIX="${LENS_BUNDLE_PREFIX:-dev.lens}"
[[ -z "$PREFIX" ]] && PREFIX="dev.lens"
TEAM="${LENS_TEAM_ID:-}"
BUNDLE_ID="$PREFIX.swiftui"
DERIVED="$DIR/build/DerivedData"
PACKAGES="$DIR/build/SourcePackages"
LOG="$DIR/build/xcodebuild-$MODE.log"

case "$MODE" in
    sim)
        DESTINATION="generic/platform=iOS Simulator"
        PRODUCTS="Release-iphonesimulator"
        SIGNING=(CODE_SIGNING_ALLOWED=NO)
        ;;
    device)
        if [[ -z "$TEAM" ]]; then
            echo "build.sh device: set LENS_TEAM_ID (environment or local.env)" >&2
            exit 1
        fi
        DESTINATION="generic/platform=iOS"
        PRODUCTS="Release-iphoneos"
        SIGNING=(-allowProvisioningUpdates CODE_SIGN_STYLE=Automatic "DEVELOPMENT_TEAM=$TEAM")
        ;;
    *)
        echo "usage: build.sh sim|device" >&2
        exit 2
        ;;
esac

command -v xcodegen >/dev/null || { echo "xcodegen not found (brew install xcodegen)" >&2; exit 1; }

mkdir -p "$DIR/build"
cd "$DIR"
xcodegen generate --spec "$DIR/project.yml" --project "$DIR" --quiet >&2

if ! xcodebuild \
    -project "$DIR/Lens.xcodeproj" \
    -scheme Lens \
    -configuration Release \
    -destination "$DESTINATION" \
    -derivedDataPath "$DERIVED" \
    -clonedSourcePackagesDirPath "$PACKAGES" \
    "PRODUCT_BUNDLE_IDENTIFIER=$BUNDLE_ID" \
    "${SIGNING[@]}" \
    build >"$LOG" 2>&1; then
    grep -E "error:|BUILD FAILED" "$LOG" | head -40 >&2 || true
    echo "build.sh: xcodebuild failed, full log: $LOG" >&2
    exit 1
fi

APP="$DERIVED/Build/Products/$PRODUCTS/Lens.app"
[[ -d "$APP" ]] || { echo "build.sh: $APP not found" >&2; exit 1; }
echo "Built $BUNDLE_ID ($MODE), log: $LOG"
echo "APP_PATH=$APP"
