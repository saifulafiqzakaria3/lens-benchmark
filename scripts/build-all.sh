#!/bin/bash
# Build the Release version of every Lens app that has an apps/<stack>/build.sh.
#
#   scripts/build-all.sh <sim|device>
#
# For each stack: runs apps/<stack>/build.sh <mode>, takes the last APP_PATH= line,
# records wall-clock build time and the size of the built .app bundle, and writes
#   results/builds/<date>-<mode>.csv          one row per stack
#   results/builds/<date>-<mode>-<stack>.log  the full build output
#   results/builds/latest-<mode>.env          APP_PATH_<stack>=… lines, read by run-benchmark.sh
#
# The .app size here is the unthinned bundle on disk. PLAN.md's "App size" metric is the
# App Thinning Size Report for the iPhone 11 Pro, which needs an archive and export; this is not that.
#
# Exit code: 0 if every stack that has a build.sh built, 1 otherwise.
set -u

usage() { echo "usage: $0 <sim|device>" >&2; exit 2; }
[ $# -eq 1 ] || usage
MODE="$1"
case "$MODE" in sim|device) ;; *) usage ;; esac

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
if [ -f "$ROOT/local.env" ]; then set -a; . "$ROOT/local.env"; set +a; fi
export LENS_BUNDLE_PREFIX="${LENS_BUNDLE_PREFIX:-dev.lens}"
export LENS_TEAM_ID="${LENS_TEAM_ID:-}"

if [ "$MODE" = device ] && [ -z "$LENS_TEAM_ID" ]; then
  echo "warning: LENS_TEAM_ID is empty; device builds need a signing team (set it in local.env)" >&2
fi

DATE="$(date +%Y-%m-%d)"
OUT_DIR="$ROOT/results/builds"
mkdir -p "$OUT_DIR"
CSV="$OUT_DIR/$DATE-$MODE.csv"
ENV_OUT="$OUT_DIR/latest-$MODE.env"
TMP_ENV="$(mktemp)"

# stack key, folder
STACKS="swiftui:swiftui rn:react-native flutter:flutter"

echo "date,mode,stack,status,build_seconds,app_bundle_mb,app_path,started_at" > "$CSV"
FAILED=0
for pair in $STACKS; do
  key="${pair%%:*}"; dir="${pair#*:}"
  script="$ROOT/apps/$dir/build.sh"
  if [ ! -f "$script" ]; then
    echo "== $key: apps/$dir/build.sh not found, skipped"
    echo "$DATE,$MODE,$key,no_build_script,,,,"  >> "$CSV"
    continue
  fi
  log="$OUT_DIR/$DATE-$MODE-$key.log"
  started="$(date +%Y-%m-%dT%H:%M:%S%z)"
  echo "== $key: building ($MODE), log: ${log#$ROOT/}"
  t0="$(date +%s)"
  bash "$script" "$MODE" > "$log" 2>&1
  rc=$?
  t1="$(date +%s)"
  secs=$((t1 - t0))
  app_path="$(grep '^APP_PATH=' "$log" | tail -n 1 | sed 's/^APP_PATH=//')"
  if [ $rc -ne 0 ] || [ -z "$app_path" ] || [ ! -d "$app_path" ]; then
    echo "   FAILED (exit $rc, ${secs}s). Last lines:"
    tail -n 15 "$log" | sed 's/^/   | /'
    echo "$DATE,$MODE,$key,failed,$secs,,${app_path},$started" >> "$CSV"
    FAILED=1
    continue
  fi
  kb="$(du -sk "$app_path" | awk '{print $1}')"
  mb="$(awk -v kb="$kb" 'BEGIN { printf "%.1f", kb / 1024 }')"
  echo "   ok in ${secs}s, ${mb} MB: $app_path"
  echo "$DATE,$MODE,$key,ok,$secs,$mb,$app_path,$started" >> "$CSV"
  echo "APP_PATH_$key=$app_path" >> "$TMP_ENV"
done

# Keep earlier entries for stacks that were not rebuilt this time.
if [ -f "$ENV_OUT" ]; then
  while IFS= read -r line; do
    k="${line%%=*}"
    grep -q "^$k=" "$TMP_ENV" || echo "$line" >> "$TMP_ENV"
  done < "$ENV_OUT"
fi
mv "$TMP_ENV" "$ENV_OUT"

echo "== wrote ${CSV#$ROOT/} and ${ENV_OUT#$ROOT/}"
exit $FAILED
