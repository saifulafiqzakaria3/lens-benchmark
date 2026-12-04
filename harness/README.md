# Lens harness

One XCUITest project that drives the three release-1 Lens apps (SwiftUI, React Native, Flutter) by bundle id and measures them with XCTest metrics. It never touches app code: everything goes through the accessibility identifiers, launch arguments, `bench_status` and signposts in `spec/app-release1.md`.

| Piece | File |
| --- | --- |
| Project (XcodeGen; the `.xcodeproj` is generated and git-ignored) | `project.yml` → host app `LensHarnessHost`, UI-test bundle `LensHarnessUITests`, scheme `LensHarness` (tests run in Release, no debugger) |
| Environment → stack, bundle id, options | `UITests/StackConfig.swift` |
| Fixed scroll input | `UITests/SwipeScript.swift` |
| Launch, `bench_status`, `LENS_NOTE`, helpers | `UITests/BenchSupport.swift` |
| Scenarios | `UITests/LensScenarioTests.swift` |
| Build all apps | `../scripts/build-all.sh <sim\|device>` |
| Run a scenario | `../scripts/run-benchmark.sh <udid> <scenario> …` |
| Log → CSV | `../scripts/parse_results.py` (tests: `python3 -m unittest discover -s scripts -p 'test_*.py'`) |

## Configuration

The tests read these from the test-runner environment. `xcodebuild` forwards `TEST_RUNNER_<NAME>` to the tests as `<NAME>`; `run-benchmark.sh` sets them for you.

| Variable | Meaning | Default |
| --- | --- | --- |
| `LENS_STACK` | `swiftui`, `rn` or `flutter` (required) | — |
| `LENS_BUNDLE_PREFIX` | app bundle id is `<prefix>.<stack>` | `dev.lens` |
| `LENS_STALL` | `1` launches with `-stall 1` (calibration only) | `0` |
| `LENS_BASE_URL` | passed as `-baseURL`; on the phone use the laptop's LAN address | app default (`http://localhost:8080`) |
| `LENS_ITERATIONS` | XCTest measure iterations | `5` |
| `LENS_SWIPES` | swipe count, for tuning the scroll script in the spike only | `20` |

A missing or unknown value fails the test at once with a line like `LENS harness config: unknown LENS_STACK 'nope'. Expected one of: swiftui, rn, flutter.`

Every launch passes `-bench 1`. Before measuring, the harness reads `bench_status` and fails with `debug build` unless it says `mode=release`. If the bundle id is not installed, XCTest fails within seconds and the harness labels it `app not installed or wrong bundle prefix`. Otherwise it waits at most 15 s for the app to reach the foreground.

## Build the harness

```bash
cd harness
xcodegen
# Simulator
xcodebuild build-for-testing -project LensHarness.xcodeproj -scheme LensHarness \
  -destination 'id=<sim-udid>' -derivedDataPath build/DerivedData
# Phone (LENS_TEAM_ID must be set before xcodegen, or pass DEVELOPMENT_TEAM=…)
xcodebuild build-for-testing -project LensHarness.xcodeproj -scheme LensHarness \
  -destination 'id=<device-udid>' -derivedDataPath build/DerivedData -allowProvisioningUpdates
```

`run-benchmark.sh` does this for you on every run.

## Run one scenario

On the Simulator (plumbing checks only; never a result):

```bash
cd server && npm start &                       # or check: curl -s localhost:8080/health
scripts/build-all.sh sim                        # writes results/builds/latest-sim.env
scripts/run-benchmark.sh <sim-udid> feed_scroll --stacks swiftui --iterations 2
```

On the iPhone 11 Pro:

```bash
# local.env: LENS_TEAM_ID, LENS_DEVICE_UDID, LENS_BUNDLE_PREFIX, and
# LENS_BASE_URL=http://<laptop LAN IP>:8080 (localhost on the phone is the phone)
scripts/build-all.sh device
# open each app once on the phone and accept the local-network prompt
scripts/run-benchmark.sh "$LENS_DEVICE_UDID" feed_scroll --iterations 10 --cooldown 300
scripts/run-benchmark.sh "$LENS_DEVICE_UDID" feed_scroll --stall            # calibration
scripts/run-benchmark.sh "$LENS_DEVICE_UDID" hero --trace 'Animation Hitches'
```

The script checks the device is available and the server's `/health` answers before it builds anything (exit 2 with the reason if not). It rotates the stack order on each run of the same scenario on the same day (SwiftUI, RN, Flutter; then RN, Flutter, SwiftUI; then Flutter, SwiftUI, RN), installs each app, runs only that scenario's test and writes:

```text
results/<date>/<device-label>/<stack>/<scenario>[-stall].log     full xcodebuild output
results/<date>/<device-label>/<stack>/<scenario>[-stall].csv     parsed
results/<date>/<device-label>/<stack>/<scenario>[-stall].xcresult
results/<date>/<device-label>/<stack>/<scenario>[-stall].trace   with --trace
results/<date>/<device-label>/<scenario>[-stall].csv             all stacks of this invocation
```

`<device-label>` is `LENS_DEVICE_LABEL` if set, otherwise `sim-` or `device-` plus the first 8 characters of the UDID, so no device name ends up in the results. An earlier run of the same scenario on the same day is renamed with its time stamp, not overwritten.

CSV columns: `stack,scenario,stall,metric,unit,average,values,valid`. `valid` is `0` when any thermal reading was 2 (serious) or higher, the build was not Release, or the test failed. A metric the scenario should produce but did not is a row `MISSING:<metric>`.

## Scenarios

Inside every measured block the harness only taps or swipes pre-resolved coordinates and sleeps. Element lookups happen before `startMeasuring()` and after `stopMeasuring()`.

| Scenario (`run-benchmark.sh`) | Test | What it measures |
| --- | --- | --- |
| `cold_launch` | `testColdLaunch` | Cold start to first frame: `XCTApplicationLaunchMetric(waitUntilResponsive: true)` (“Duration (ApplicationFirstFramePresentationResponsive)”, confirmed on the Simulator). Each iteration terminates the app, waits 10 s, launches it |
| `feed_ready` | `testFeedReady` | Cold start to content, **fallback**: wall clock (`XCTClockMetric`, “Clock Monotonic Time”) from `launch()` until feed card 0 has an image in the accessibility tree. See limits below |
| `feed_scroll` | `testFeedScroll` | `feed_scroll` signpost (duration and hitch metrics), memory (`XCTMemoryMetric`) and CPU (`XCTCPUMetric`) over the fixed swipe script: 20 swipes from 80 % to 20 % of the screen height, fast, 0.4 s apart, then 2.5 s to settle. One measured scroll per freshly launched process; `run-benchmark.sh` runs the test once per iteration and the parser merges the values (see limits). Notes `last_row` and `mem_after_scroll_mb` (from `bench_status`) per iteration |
| `hero` | `testHero` | `hero` signpost (duration and hitch metrics) over 20 open/close cycles of card 0 per iteration, 1.2 s per transition |
| `lab_filter` | `testLabFilter` | `lab_filter` signpost; checks `lab_filter_result` afterwards |
| `lab_sort_ui` | `testLabSortUI` | `lab_sort_ui` signpost; asserts the checksum `1310 / 2146139053 / 4294962121` |
| `lab_sort_bg` | `testLabSortBackground` | `lab_sort_bg` signpost; same checksum assertion |
| `lab_chart` | `testLabChart` | `lab_chart` signpost (duration and hitch metrics) over a 33 s window; notes `chart_received`, `chart_drawn` and `chart_dropped` (1,800 − drawn) per iteration |

Every log also carries `LENS_NOTE` lines for `stack`, `test`, `stall`, `bundle_id`, `iterations`, `build_mode`, `thermal_before`, `thermal_during` (per iteration where it applies), `thermal_after`, `mem` and `last_row`.

## Known limits

- **`feed_ready` is a signpost event, and XCTest cannot time events.** `XCTOSSignpostMetric` only measures intervals. The fallback number includes XCUITest's own launch handshake and polling, so it is larger than the true time and only comparable between stacks if all three expose card 0's image in the accessibility tree (`LENS_NOTE feed_ready_signal=image`; `card` means the stack does not expose the image and the number stops at card 0 existing instead). The precise number is the `feed_ready` event in an xctrace recording (`--trace Logging` or any template with os_signpost) relative to process start.
- **XCUITest waits for the app to go idle around every tap and swipe, and re-finds the application element** (`Find the Application …` in the log) for every coordinate action, even with pre-resolved coordinates. That is the floor of what XCUITest allows; it happens inside the measured window and is the same for all three stacks. It also means each swipe's fling mostly finishes before the next one starts. PLAN.md's harness-overhead check (scroll vs. idle CPU) measures its cost.
- **Lab waits are fixed** (filter 8 s, sort 10 s, chart 33 s) so no element is polled inside the window. If a result only appears after the window, the test fails and says so; raise the constant in `LensScenarioTests.swift`.
- **The sort check cannot tell a fresh result from the previous iteration's** when the text is identical; the signpost metric is the timing source of truth.
- **Memory and CPU metrics do not follow a relaunch.** `XCTMemoryMetric(application:)` and `XCTCPUMetric(application:)` stay bound to the first process they saw; after a relaunch inside the same `measure` block the runner logs `Unable to reset the peak interval footprint of pid <old pid>`. So `testFeedScroll` measures exactly one scroll per test run on a fresh process (its discarded warm-up invocation is empty), and `run-benchmark.sh feed_scroll` repeats the test `--iterations` times. Run it directly with `xcodebuild` and you get one value.
- **XCTest suffixes app-bound metrics with the bundle id's last component**, for example `CPU Time (rn)`. The parser strips it, so the CSV says `CPU Time` for every stack.
- **No hitch metrics on the Simulator.** On the Simulator, signpost animation intervals produced only `Duration (<name>)`; `Hitch Time Ratio (<name>)` never appeared, so the parser reports it as `MISSING`. Whether it appears on the iPhone, for all three stacks, is the week-1 stall test.
- **`Duration (<name>)` with several intervals per iteration** (hero has 20; `feed_scroll` can close and reopen between swipes when the 300 ms idle timer fires) is whatever XCTest aggregates; it is unverified whether that is the first interval or a total. Use the hitch ratio and the xctrace recording for those scenarios.
- **XCTest runs one extra, unreported iteration** before the measured ones; it acts as a warm-up. PLAN.md asks for 2 warm-ups and 10 measured runs: use `--iterations 10` and treat the first run of the session as a warm-up.
- **The App Thinning size** is not what `build-all.sh` records; it records the `.app` bundle size on disk.
