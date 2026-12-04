# Harness build log: release 1

- Start: Fri Dec  4 15:15:58 +08 2026
- End: Fri Dec  4 15:57 +08 2026

## What was built

- `harness/` (XcodeGen project, `LensHarness` scheme, tests in Release), `harness/UITests/{StackConfig,SwipeScript,BenchSupport,LensScenarioTests}.swift`, `harness/README.md`.
- `scripts/build-all.sh`, `scripts/run-benchmark.sh`, `scripts/parse_results.py`, `scripts/test_parse_results.py`.

## How it was checked

- `xcodegen` + `xcodebuild build-for-testing` on the `Lens Harness` simulator: succeeds, no warnings from harness code.
- Unknown stack (`TEST_RUNNER_LENS_STACK=nope`): fails in about 2 s with `LENS harness config: unknown LENS_STACK 'nope'. Expected one of: swiftui, rn, flutter.`
- Wrong prefix (`TEST_RUNNER_LENS_BUNDLE_PREFIX=nope.nothing`): XCTest fails the launch in about 2 s; the harness rewrites it to `app not installed or wrong bundle prefix (nope.nothing.swiftui): Failed to launch …`.
- Parser: `python3 -m unittest discover -s scripts -p 'test_*.py'` passes.
- Since no app had a `build.sh` when the harness first built, a throwaway probe app (SwiftUI, in the session scratchpad, not committed) with `bench_status`, `feed_card_n`, a `feed_scroll` animation interval and a `lab_sort_ui` interval was used to learn the real XCTest output on the Simulator.

## Simulator plumbing runs against the real apps (numbers are not results)

`scripts/build-all.sh sim` built all three (SwiftUI 6 s, RN 419 s, Flutter 17 s; incremental, not clean; Flutter's sim build is Debug by its toolchain). Against the SwiftUI Release build on `Lens Harness`, via `scripts/run-benchmark.sh … --stacks swiftui --no-install`:

- `cold_launch` (2 iterations): passed; `Duration (ApplicationFirstFramePresentationResponsive)`.
- `feed_scroll` (2 runs, 8 swipes): passed; `Duration (feed_scroll)`, CPU, memory, `last_row=15`; hitch ratio MISSING (Simulator).
- `lab_sort_bg`, `lab_filter`, `hero`, `lab_chart` (1 iteration each): passed. Sort checksum matched; chart notes received 1801, drawn 1385/1595.
- `feed_ready`: failed once with XCUITest "Failed to terminate dev.lens.swiftui" under load; not retried in time.
- RN Release build: `cold_launch`, `feed_scroll` (2 runs), `feed_ready`, `lab_sort_ui` passed; RN `tab_lab` found by identifier; RN card 0 exposes no image element, so `feed_ready_signal=card`.
- Flutter sim build reports `mode=debug`; the harness refused it with "debug build" as designed (cold_launch, feed_scroll). Flutter's `bench_status` was found and parsed.
- `scripts/run-benchmark.sh` preflight: wrong base URL, unknown UDID and unknown scenario each exit 2 with a plain reason.
- SwiftUI's `tab_lab` identifier is not visible to XCUITest (the harness falls back to the tab bar button labelled "Lab").

## Errors and fixes

- Swift 6: `config` set from the nonisolated `setUpWithError` warned about main-actor isolation. Fix: `nonisolated(unsafe)` (set once before any test code runs).
- Config error showed as "ConfigError error 1" in XCTest's skip line. Fix: `LocalizedError`.
- XCTest's own launch failure for a missing app does not contain our wording. Fix: override `record(_:)` and prefix "app not installed or wrong bundle prefix" when the failure says the app info provider returned nil. Launch *timeouts* are left alone.
- `XCTMemoryMetric(application:)` / `XCTCPUMetric(application:)` do not follow a relaunch inside `measure`: the runner logged `Unable to reset the peak interval footprint of pid <first pid>` on later iterations while the app had a new pid. Fix: `testFeedScroll` measures one scroll per fresh process (warm-up invocation is empty), and `run-benchmark.sh feed_scroll` runs the test once per iteration; the parser merges repeated metric lines.
- `${VAR:+NAME=value}` as a command prefix in bash is not an assignment. Fix: pass the TEST_RUNNER_* variables through `env`.
- The build Mac ran at a load average of 770–920 while three app agents built in parallel; Simulator launches by XCUITest timed out ("Timed out attempting to launch app") several times. These are load failures, not harness logic, but they made the Simulator checks slow and partial.

## Unverified

- Everything on the real iPhone 11 Pro: signing of the harness, wireless/cabled `xcodebuild test`, `xctrace record --device … --all-processes` while a UI test runs.
- Whether XCTest's hitch metrics ("Hitch Time Ratio (name)") appear for each stack's animation intervals on device (the stall test decides this).
- Whether `XCTApplicationLaunchMetric` measures third-party-framework apps correctly on device.
- Hero, filter and chart against RN and Flutter; every scenario against a Flutter Release build.
- Whether `Duration (<name>)` is the first interval or an aggregate when an iteration has several intervals (hero: 0.84 s for 20 cycles suggests one interval or a mean).
- `--trace` (xctrace wrapping) was not exercised; `build-all.sh device` was not run.
