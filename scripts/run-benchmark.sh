#!/bin/bash
# Run one harness scenario against each Lens app on one device or simulator.
#
#   scripts/run-benchmark.sh <device-udid|sim-udid> <scenario> [options]
#
# Scenarios: cold_launch feed_ready feed_scroll hero lab_filter lab_sort_ui lab_sort_bg lab_chart
#
# Options:
#   --stall                 launch the apps with -stall 1 (calibration only)
#   --stacks a,b,c          subset of swiftui,rn,flutter (default all three, in rotated order)
#   --trace <template>      wrap each stack's run in `xcrun xctrace record --template <template>`
#   --iterations N          XCTest measure iterations (default: LENS_ITERATIONS or 5)
#   --base-url URL          server base URL (default: LENS_BASE_URL or http://localhost:8080)
#   --cooldown SECONDS      pause between stacks (PLAN.md: let the phone cool; default 0)
#   --no-install            skip installing the apps (use what is on the device)
#   --keep-others           on a phone, do not remove the other Lens apps before installing one
#                           (by default only one Lens app is on the phone at a time: a free
#                           developer team allows 3 apps per device and the test runner is one)
#   --rotation 0|1|2        force the stack order instead of rotating automatically
#
# Steps: preflight (local.env, device available, server /health), build the harness once,
# then per stack in rotated order: on a phone remove the other Lens apps, install the app,
# run `xcodebuild test-without-building -only-testing:` with TEST_RUNNER_* variables (optionally under xctrace), tee the log to
# results/<date>/<device>/<stack>/<scenario>[-stall].log, and parse it to a .csv beside it.
# A session CSV for all stacks is written to results/<date>/<device>/<scenario>[-stall].csv.
#
# Exit codes: 0 all stacks passed, 1 at least one test failed, 2 preflight failed.
set -u
set -o pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SCENARIOS="cold_launch feed_ready feed_scroll hero lab_filter lab_sort_ui lab_sort_bg lab_chart"

usage() {
  sed -n '2,27p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}
die() { echo "preflight: $*" >&2; exit 2; }

[ $# -ge 2 ] || usage
UDID="$1"; SCENARIO="$2"; shift 2

if [ -f "$ROOT/local.env" ]; then set -a; . "$ROOT/local.env"; set +a; fi

STALL=0; STACKS_ARG=""; TRACE=""; ITERATIONS="${LENS_ITERATIONS:-5}"
BASE_URL="${LENS_BASE_URL:-}"; COOLDOWN=0; INSTALL=1; ROTATION=""; KEEP_OTHERS=0
while [ $# -gt 0 ]; do
  case "$1" in
    --stall) STALL=1 ;;
    --stacks) STACKS_ARG="${2:-}"; shift ;;
    --trace) TRACE="${2:-}"; shift ;;
    --iterations) ITERATIONS="${2:-}"; shift ;;
    --base-url) BASE_URL="${2:-}"; shift ;;
    --cooldown) COOLDOWN="${2:-}"; shift ;;
    --no-install) INSTALL=0 ;;
    --keep-others) KEEP_OTHERS=1 ;;
    --rotation) ROTATION="${2:-}"; shift ;;
    -h|--help) usage ;;
    *) echo "unknown option: $1" >&2; usage ;;
  esac
  shift
done

case "$SCENARIO" in
  cold_launch) TEST=testColdLaunch ;;
  feed_ready) TEST=testFeedReady ;;
  feed_scroll) TEST=testFeedScroll ;;
  hero) TEST=testHero ;;
  lab_filter) TEST=testLabFilter ;;
  lab_sort_ui) TEST=testLabSortUI ;;
  lab_sort_bg) TEST=testLabSortBackground ;;
  lab_chart) TEST=testLabChart ;;
  *) die "unknown scenario '$SCENARIO'; expected one of: $SCENARIOS" ;;
esac

# ---- Preflight -------------------------------------------------------------------------
[ -f "$ROOT/local.env" ] || echo "note: no local.env; using environment and defaults" >&2
export LENS_BUNDLE_PREFIX="${LENS_BUNDLE_PREFIX:-dev.lens}"
export LENS_TEAM_ID="${LENS_TEAM_ID:-}"

KIND=""
if xcrun simctl list devices 2>/dev/null | grep -q "($UDID)"; then
  KIND=sim
  if ! xcrun simctl list devices 2>/dev/null | grep "($UDID)" | grep -q "(Booted)"; then
    echo "booting simulator $UDID"
    xcrun simctl boot "$UDID" 2>/dev/null || true
  fi
  xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1 || die "simulator $UDID did not boot"
else
  line="$(xcrun devicectl list devices 2>/dev/null | grep -i -- "$UDID" || true)"
  [ -n "$line" ] || die "device $UDID not found by 'xcrun devicectl list devices' (cable, Wi-Fi pairing, or wrong UDID?)"
  echo "$line" | grep -Eqi "available|connected" \
    || die "device $UDID is listed but not available: '$line' (unlock it, keep it awake, check Developer Mode)"
  KIND=device
  [ -n "$LENS_TEAM_ID" ] || die "LENS_TEAM_ID is empty; the harness must be signed to run on a device (set it in local.env)"
fi

if [ -z "$BASE_URL" ]; then
  [ "$KIND" = device ] && die "set LENS_BASE_URL (or --base-url) to the laptop's LAN address, e.g. http://192.168.1.10:8080; localhost on the phone is the phone"
  BASE_URL="http://localhost:8080"
fi
health="$(curl -s --max-time 5 "$BASE_URL/health" || true)"
echo "$health" | grep -q '"ok":true' || die "server not healthy at $BASE_URL/health (got: '${health:-no answer}'); start it with: cd server && npm start"

case "$ITERATIONS" in ''|*[!0-9]*) die "--iterations must be a positive integer" ;; esac

APPS_ENV="$ROOT/results/builds/latest-$KIND.env"
if [ $INSTALL -eq 1 ]; then
  [ -f "$APPS_ENV" ] || die "no ${APPS_ENV#$ROOT/}; run scripts/build-all.sh $KIND first, or pass --no-install"
fi

# ---- Stack order (PLAN.md "Each run", step 4) --------------------------------------------
DATE="$(date +%Y-%m-%d)"
DEVICE_LABEL="${LENS_DEVICE_LABEL:-$KIND-$(echo "$UDID" | cut -c1-8)}"
SESSION_DIR="$ROOT/results/$DATE/$DEVICE_LABEL"
mkdir -p "$SESSION_DIR"
SUFFIX=""; [ $STALL -eq 1 ] && SUFFIX="-stall"

ROT_FILE="$SESSION_DIR/.rotation-$SCENARIO$SUFFIX"
if [ -z "$ROTATION" ]; then
  ROTATION=0; [ -f "$ROT_FILE" ] && ROTATION="$(cat "$ROT_FILE")"
  echo $(( (ROTATION + 1) % 3 )) > "$ROT_FILE"
fi
case "$ROTATION" in
  0) ORDER="swiftui rn flutter" ;;
  1) ORDER="rn flutter swiftui" ;;
  2) ORDER="flutter swiftui rn" ;;
  *) die "--rotation must be 0, 1 or 2" ;;
esac
if [ -n "$STACKS_ARG" ]; then
  for s in $(echo "$STACKS_ARG" | tr ',' ' '); do
    case "$s" in swiftui|rn|flutter) ;; *) die "unknown stack '$s' in --stacks" ;; esac
  done
  FILTERED=""
  for s in $ORDER; do
    echo ",$STACKS_ARG," | grep -q ",$s," && FILTERED="$FILTERED $s"
  done
  ORDER="$FILTERED"
fi
echo "scenario=$SCENARIO stall=$STALL kind=$KIND device=$DEVICE_LABEL rotation=$ROTATION order:$ORDER base_url=$BASE_URL"

# ---- Harness build (once) ---------------------------------------------------------------
DD="$ROOT/harness/build/DerivedData"
HARNESS_LOG="$SESSION_DIR/harness-build.log"
( cd "$ROOT/harness" && xcodegen --quiet ) || die "xcodegen failed in harness/"
SIGN_ARGS=""
[ "$KIND" = device ] && SIGN_ARGS="-allowProvisioningUpdates DEVELOPMENT_TEAM=$LENS_TEAM_ID"
# shellcheck disable=SC2086
xcodebuild build-for-testing -project "$ROOT/harness/LensHarness.xcodeproj" -scheme LensHarness \
  -destination "id=$UDID" -derivedDataPath "$DD" $SIGN_ARGS > "$HARNESS_LOG" 2>&1 \
  || die "harness build failed; see ${HARNESS_LOG#$ROOT/}"

# ---- Per stack --------------------------------------------------------------------------
FAILED=0
LOGS=""
first=1
for stack in $ORDER; do
  if [ $first -eq 0 ] && [ "$COOLDOWN" -gt 0 ] 2>/dev/null; then
    echo "cooling down ${COOLDOWN}s"; sleep "$COOLDOWN"
  fi
  first=0
  out="$SESSION_DIR/$stack"
  mkdir -p "$out"
  log="$out/$SCENARIO$SUFFIX.log"
  # Keep earlier runs of the same scenario today: move them aside with their time stamp.
  for f in "$log" "${log%.log}.csv" "${log%.log}.trace" "${log%.log}.xcresult" "${log%.log}"-run[0-9]*.xcresult; do
    if [ -e "$f" ]; then
      stamp="$(stat -f %Sm -t %H%M%S "$f")"
      mv "$f" "${f%.*}.$stamp.${f##*.}"
    fi
  done
  bundle_id="$LENS_BUNDLE_PREFIX.$stack"

  if [ $INSTALL -eq 1 ]; then
    app_path="$(grep "^APP_PATH_$stack=" "$APPS_ENV" | tail -n 1 | sed "s/^APP_PATH_$stack=//")"
    if [ -z "$app_path" ] || [ ! -d "$app_path" ]; then
      echo "== $stack: no built app in ${APPS_ENV#$ROOT/}; skipped" | tee "$log"
      FAILED=1; continue
    fi
    echo "== $stack: installing $app_path"
    if [ "$KIND" = sim ]; then
      xcrun simctl install "$UDID" "$app_path" || { echo "install failed" | tee "$log"; FAILED=1; continue; }
    else
      # One Lens app on the phone at a time: a free developer team allows only 3 apps per device,
      # and the XCUITest runner is one of them. Removing an app also deletes its data (disk cache).
      if [ $KEEP_OTHERS -eq 0 ]; then
        for other in swiftui rn flutter; do
          [ "$other" = "$stack" ] && continue
          if xcrun devicectl device uninstall app --device "$UDID" "$LENS_BUNDLE_PREFIX.$other" >/dev/null 2>&1; then
            echo "   removed $LENS_BUNDLE_PREFIX.$other"
          fi
        done
      fi
      install_out="$(xcrun devicectl device install app --device "$UDID" "$app_path" 2>&1)" || {
        echo "install failed" | tee "$log"
        echo "$install_out" | grep -iE "maximum number of installed apps|not been explicitly trusted|error:" | head -3 | tee -a "$log"
        echo "$install_out" | grep -qi "maximum number of installed apps" \
          && echo "   hint: free developer team app limit; delete other free-profile apps from the phone" | tee -a "$log"
        FAILED=1; continue
      }
    fi
  fi

  echo "== $stack: $TEST ($bundle_id), log: ${log#$ROOT/}"
  trace_pid=""
  if [ -n "$TRACE" ]; then
    trace="$out/$SCENARIO$SUFFIX.trace"
    rm -rf "$trace"
    xcrun xctrace record --template "$TRACE" --device "$UDID" --all-processes \
      --time-limit 60m --output "$trace" > "$out/$SCENARIO$SUFFIX.xctrace.log" 2>&1 &
    trace_pid=$!
    sleep 5  # let the recording start before the test launches the app
  fi

  # feed_scroll measures one scroll per fresh process (XCTest's memory and CPU metrics do not
  # follow a relaunch inside one measure block), so its test runs once per iteration.
  repeat=1; [ "$SCENARIO" = feed_scroll ] && repeat="$ITERATIONS"
  rc=0
  : > "$log"
  run=1
  while [ $run -le "$repeat" ]; do
    result_bundle="$out/$SCENARIO$SUFFIX.xcresult"
    [ "$repeat" -gt 1 ] && result_bundle="$out/$SCENARIO$SUFFIX-run$run.xcresult"
    rm -rf "$result_bundle"
    {
      echo "LENS_RUN date=$(date +%Y-%m-%dT%H:%M:%S%z) device=$DEVICE_LABEL rotation=$ROTATION run=$run/$repeat trace=${TRACE:-none}"
      env TEST_RUNNER_LENS_STACK="$stack" \
        TEST_RUNNER_LENS_BUNDLE_PREFIX="$LENS_BUNDLE_PREFIX" \
        TEST_RUNNER_LENS_STALL="$STALL" \
        TEST_RUNNER_LENS_BASE_URL="$BASE_URL" \
        TEST_RUNNER_LENS_ITERATIONS="$ITERATIONS" \
        ${LENS_SWIPES:+"TEST_RUNNER_LENS_SWIPES=$LENS_SWIPES"} \
      xcodebuild test-without-building -project "$ROOT/harness/LensHarness.xcodeproj" -scheme LensHarness \
        -destination "id=$UDID" -derivedDataPath "$DD" -resultBundlePath "$result_bundle" \
        -only-testing:"LensHarnessUITests/LensScenarioTests/$TEST" 2>&1
    } | tee -a "$log"
    r=$?
    [ $r -eq 0 ] || rc=$r
    run=$((run + 1))
  done

  if [ -n "$trace_pid" ]; then
    kill -INT "$trace_pid" 2>/dev/null
    wait "$trace_pid" 2>/dev/null
    echo "   trace: ${trace#$ROOT/}"
  fi
  [ $rc -eq 0 ] || { echo "   $stack: test failed (exit $rc)"; FAILED=1; }
  if grep -q "Developer App Certificate is not trusted" "$log"; then
    # iOS forgets the trust when the last app from a developer account is removed (for example
    # the other Lens apps were removed before the test runner was ever installed).
    echo "   hint: on the phone, Settings > General > VPN & Device Management > your Apple ID > Trust, then re-run"
  fi

  python3 "$ROOT/scripts/parse_results.py" "$log" -o "${log%.log}.csv"
  LOGS="$LOGS $log"
done

if [ -n "$LOGS" ]; then
  session_csv="$SESSION_DIR/$SCENARIO$SUFFIX.csv"
  if [ -e "$session_csv" ]; then
    mv "$session_csv" "${session_csv%.csv}.$(stat -f %Sm -t %H%M%S "$session_csv").csv"
  fi
  # shellcheck disable=SC2086
  python3 "$ROOT/scripts/parse_results.py" $LOGS -o "$SESSION_DIR/$SCENARIO$SUFFIX.csv"
  echo "== session CSV: ${SESSION_DIR#$ROOT/}/$SCENARIO$SUFFIX.csv"
fi
exit $FAILED
