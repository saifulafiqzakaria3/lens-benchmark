<!-- Markdown copy of the "Build log" tab of the Claude doc "Lens Benchmark Plan v2" (https://claude.ai/artifact/UGqhRjQwTQXrgctVVs3pqA), 4 Dec 2026. The doc is the source of truth; update both together. -->

# Build log: release 1

4 Dec 2026

Release 1 of all three apps, the mock server and the test harness were built on 4 Dec 2026 between 15:14 and 17:01 (+08:00) and pushed to [github.com/saifulafiqzakaria3/lens-benchmark](https://github.com/saifulafiqzakaria3/lens-benchmark). Nothing has run on the iPhone 11 Pro yet. Use this page to retrace or repeat any step.

## Timeline

Seven commits on main, newest first. Times are 4 Dec 2026, +08:00. Commit hashes are the final ones on GitHub (the author email was rewritten to the GitHub no-reply address before the push).

| Time | Step | Result | Commit |
| --- | --- | --- | --- |
| 17:05 | Created the public repo and pushed main; added description and topics | README renders on GitHub (badges, 3×3 screenshot grid, diagram) | — |
| 17:03 | Rewrote all commit emails to the GitHub no-reply address; scanned the full history | No device ID, serial, work email or credentials in any commit | — |
| 17:01 | README, MIT licence, VERSIONS, agent log, side-by-side screenshot image | Committed | df97948 |
| 17:00 | Checked the React Native app on the Simulator myself (feed, detail, filter, background sort) | Checksum 1310 / 2146139053 / 4294962121 matches; committed | c626a9d |
| 16:10 | React Native agent finished (all 9 steps) | Report delivered as text, not through the handback tool | — |
| 15:59 | Checked the harness: build-for-testing, 11 parser tests | Pass; committed | a47b32f |
| 15:57 | Harness agent finished | Dry run on the Simulator: SwiftUI 8/8 scenarios, React Native 4 run, Flutter refused (Debug build, by design) | — |
| 15:44 | Flutter agent finished; checked with build.sh sim, install, launch | Feed loads from the server; committed | e9e8358 |
| 15:38 | SwiftUI agent finished; checked with build.sh sim, install, launch | Feed loads from the server; committed | 4a9d944 |
| 15:22 | Server agent finished | 8 tests pass, fixtures deterministic; committed | 56d69a4 |
| 15:16 | Started five agents in parallel: server, SwiftUI, React Native, Flutter, harness | Same prompt, Claude Code, Opus 5.5, high effort | — |
| 15:14 | Bootstrapped the repo: plan, spec, build prompt, Lab test image | Committed on branch build/release-1 | 2489fa4 |

## How it was built

One coordinating Claude Code session wrote the shared files, ran five build agents in parallel, then checked and committed each result itself. Agents were not allowed to run git; only the coordinator committed.

1. **Shared files first.** PLAN.md (Markdown export of the plan doc), spec/app-release1.md, spec/api.md, spec/design.md, spec/prompts/release1-build.md (the stack-neutral build prompt), spec/VERSIONS.md, local.env.example, .gitignore and the 12 MP Lab image (assets/lab/lab-12mp.jpg, made by scripts/tools/make-lab-image.swift). Committed as the bootstrap.
2. **Five agents at once,** each told to read the build prompt and its own spec section and to write a journal in journal/:
    - Server: Node mock API, synthetic fixtures, WebSocket ticker.
    - SwiftUI, React Native, Flutter: the same 9 build steps from the prompt, each on its own simulator (Lens SwiftUI, Lens RN, Lens Flutter).
    - Harness: XCUITest project plus build-all, run-benchmark and parse scripts, on the Lens Harness simulator.
3. **Every agent used the same setup:** Claude Code, Opus 5.5, high effort, one prompt, no human code edits.
4. **Check before commit.** For each app: build.sh sim, install, launch against the local server, tap through Feed, Detail and Lab, and confirm the sort checksum. For the harness: build-for-testing and the parser unit tests. Only then commit that folder.
5. **Missing reports.** Three agents (SwiftUI, Flutter, harness) ended without a report; one follow-up message asked for it. React Native wrote its report as text. None of these counted as corrective prompts.
6. **Journal and agent log.** Each agent's journal holds start and end times, build errors, first-try failures, native-code wishes and deviations. journal/agent-log.csv has one row per agent.
7. **Docs and push.** Screenshots from each simulator were tiled with scripts/tools/compose-shots.swift into docs/images/lens-overview.png. The README and an MIT licence were added, the commit emails rewritten to the no-reply address, the history scanned for private data, then a public repo was created and main pushed.

## Rebuild from scratch

Needs Xcode 27.2, Node 26, Flutter 3.50.1, XcodeGen 2.49 and CocoaPods 1.17 (React Native only). Each build.sh prints `APP_PATH=…` as its last line.

1. Clone and set up personal config (never committed):

```bash
git clone https://github.com/saifulafiqzakaria3/lens-benchmark && cd lens-benchmark
cp local.env.example local.env   # LENS_TEAM_ID, LENS_DEVICE_UDID, LENS_BUNDLE_PREFIX=dev.lens
```

2. Start the mock server and check it:

```bash
cd server && npm install && npm run fixtures:synthetic && npm start
curl -s localhost:8080/health    # {"ok":true,"photos":1200,"profile":"none"}
```

3. Install per-app dependencies once:

```bash
(cd apps/react-native && npm ci && npm run sync-assets)
(cd apps/flutter && flutter pub get --enforce-lockfile)
```

4. Build all three apps (sim for plumbing checks, device for real runs):

```bash
scripts/build-all.sh sim       # or: apps/<swiftui|react-native|flutter>/build.sh sim
scripts/build-all.sh device    # needs LENS_TEAM_ID
```

5. Install and launch one app by hand:

```bash
xcrun simctl install <udid> <APP_PATH>
xcrun simctl launch <udid> dev.lens.swiftui -baseURL http://localhost:8080 -bench 1
```

6. Run a scenario through the harness:

```bash
scripts/run-benchmark.sh <udid> feed_ready --stacks swiftui --iterations 2
```

7. Parser tests:

```bash
python3 -m unittest discover -s scripts -p 'test_*.py'
```

On the phone, set `LENS_BASE_URL=http://<laptop LAN IP>:8080` in local.env (localhost on the phone is the phone), open each app once and accept the local-network prompt.

## Troubleshooting

Every problem hit during the build, grouped by where it shows up. Start with the symptom you see.

| Symptom | Cause | Fix | Stack |
| --- | --- | --- | --- |
| `curl localhost:8080/health` fails | Server not running | `cd server && npm start`; log in the terminal (the build session used /tmp/lens-server.log) | All |
| `node --test test/` fails on Node 26 | Node treats the folder as a module | Test script uses `node --test test/*.test.js` | Server |
| App shows the error line, no feed | Wrong `-baseURL`, or on the phone `localhost` points at the phone | Pass `-baseURL http://<laptop LAN IP>:8080`; accept the local-network prompt | All |
| Harness fails with `debug build` | `bench_status` says `mode=debug` | Use Release builds. Flutter cannot build Release for the Simulator, so Flutter is device-only for the harness | Flutter |
| Harness: `app not installed or wrong bundle prefix` | App missing, or `LENS_BUNDLE_PREFIX` differs from the build | Rebuild with the same prefix; `xcrun simctl listapps <udid>` | All |
| `tab_lab` / `tab_feed` not found | SwiftUI `Tab` identifiers do not reach the tab bar button; IDs appear about 1 s after launch | Identifier on the `Label`; harness waits with `waitForExistence` and falls back to the tab label | SwiftUI |
| Memory/CPU numbers wrong after a relaunch | XCTest metrics stay attached to the first process | `feed_scroll` measures one scroll per fresh launch; run-benchmark repeats per iteration and the parser merges | Harness |
| Release build: `PseudoSelector.h file not found` | Two React Native builds at once; `expo prebuild --clean` deleted `ios/` under the other | build.sh now takes a lock (`.build.lock`); if a run is killed, delete that folder by hand | React Native |
| RN app crashes at launch, `insert nil object` in `RCTThirdPartyComponentsProvider` | victory-native 43+ pulls a forked Skia, so two Skias link | Pinned victory-native 42.0.1 (uses @shopify/react-native-skia) | React Native |
| `lens-bench was not linked: requires iOS 18.0` | Podfile defaults to iOS 16.4 | `ios.deploymentTarget: '18.0'` in app.config.ts | React Native |
| `bench_status` mem/thermal frozen | React Compiler memoised the shim calls | Read the shim inside the 1 s timer, store in state | React Native |
| Filter runs but the box stays empty | Offscreen GPU texture cannot be drawn on screen | `.makeNonTextureImage()` (adds a GPU-to-CPU copy to the timed interval) | React Native |
| Shared element hero does not animate | Reanimated SET did not work under FlashList + native tabs (not root-caused) | Replaced with an overlay animation, 350 ms | React Native |
| Background sort never finishes | `Isolate.run` closure captured a `State` object | Moved the call to a top-level function, added error handling | Flutter |
| Yellow double underline on overlay text | No `Material` ancestor above the router | Transparent `Material` in `MaterialApp.builder` | Flutter |
| Widget test hangs 300 s | Whole-app test waits on real assets/network in a fake-async zone | Focused widget test instead | Flutter |
| Chart `drawn` equals `received` | Counted `body` evaluations, not frames | Sample newest `seq` once per frame (CADisplayLink) | SwiftUI |
| `feed_scroll` signpost begins at launch | List adjusts its content offset on first layout | Open the interval only on a non-idle scroll phase / ignore the first scroll event | SwiftUI, RN |
| `feed_ready` slow or flaky on Simulator | Machine overloaded (load average 770–920 during the parallel build) | Re-run when the Mac is idle; never trust Simulator numbers | Harness |
| Black screen on first screenshot | App still launching | Wait 3–5 s after `simctl launch` | All |
| Device build: `No Account for Team` / `Your team has no devices` | Team not signed in to Xcode, or a new free team has no registered phone | Sign in to Xcode → Settings → Accounts; register the phone once with a build aimed at its UDID plus `-allowProvisioningDeviceRegistration` | All |
| Install: `maximum number of installed apps using a free developer profile` | Free team: 3 apps per phone, and the XCUITest runner is one | run-benchmark.sh keeps one Lens app on the phone at a time (`--keep-others` turns that off) | All |
| Harness: `Developer App Certificate is not trusted` | iOS drops the trust when the last app from a developer account is removed | Settings → General → VPN & Device Management → Trust; the test runner stays installed afterwards, so it is once only | All |

## Limitations

The apps are built, but several scenarios do not yet measure the same thing in all three stacks. Rows marked **Blocks** must be fixed before that scenario's numbers count; the rest limit what the results can claim.

| Limitation | Effect on results | Status |
| --- | --- | --- |
| Filter timer stops at different points: SwiftUI at the first display frame after the full output exists; Flutter at UI-frame end, before GPU work finishes (18 ms vs SwiftUI 277 ms on the Simulator); React Native after a GPU-to-CPU readback | `lab_filter` not comparable | Fixed in code 12 Dec 2026: Flutter now reads the output back (`toByteData`) and all three end at the first vsync after the output frame. Check on the phone |
| `feed_ready` uses wall-clock time to card 0's image; React Native does not expose that image to XCUITest | `feed_ready` not comparable for React Native | Fixed 12 Dec 2026: all three apps show `bench_feed_ready` in the frame after `feed_ready`; the harness stops on it. Simulator: SwiftUI and RN pass with signal `marker` |
| `lab_sort_bg` signpost starts at different points: React Native includes number generation on the worker; SwiftUI and Flutter start after generation | Background-sort signpost not comparable (the on-screen ms is) | Fixed 12 Dec 2026: RN generates first, then opens the signpost on the JS thread before hopping to the worker (one extra hop vs SwiftUI). Simulator: signpost 1.20 s vs on-screen 1.27 s, checksum matches |
| Hero differs by stack: SwiftUI zoom transition (end measured in `viewDidAppear`, about 0.85–1.0 s, may include callback latency); Flutter hero plus fade page; React Native overlay animation, not a true shared element | Hero numbers compare different animations | Limits the claim |
| Hitch metric never appeared on the Simulator; scroll script reached card 15, not 300 | `feed_scroll` unproven until the stall test passes on the phone | **Blocks** |
| XCUITest looks the app up and waits for idle on every tap or swipe inside measured windows | Adds the same overhead to every stack; small absolute bias | Limits the claim |
| One phone: iPhone 11 Pro, iOS 26.6.2, 60 Hz screen | Results do not transfer to 120 Hz ProMotion phones or newer chips | Limits the claim |
| Each app is one AI agent's first pass with prompt-named libraries, no expert tuning | Measures "idiomatic AI-built app", not each stack's ceiling | By design |
| Flutter disk cache cannot be capped at 100 MB; Flutter tab-bar labels do not scale with Dynamic Type | Small cache and accessibility differences | Limits the claim |
| Flutter Simulator builds are Debug only | No Flutter harness checks off-device | Device-only |
| Synthetic images from the local server, fixed network profile | Real-photo decode cost and real networks may differ | Limits the claim |
| Not yet tried: device signing, `build-all.sh device`, `--trace` recording; hero, filter and chart via the harness on React Native and Flutter | Unknown until the first device session | Next session |

## How to get accurate results

Fix the measurement first, then control the phone, then repeat enough times to see the spread. The phone set-up and run rules in the Test protocol of [PLAN.md](../PLAN.md#test-protocol) still apply; these are the extra steps this build showed are needed.

**Before the first counted run (code and spec)**

1. Align the filter end point in all three apps: stop the clock when the frame showing the full output is presented, including GPU work. Flutter must wait for the GPU (for example an image readback or `toImage`), not the UI-frame callback.
2. Give `feed_ready` the same definition everywhere: an interval signpost that ends when card 0's image is drawn, or expose card 0's image to XCUITest in React Native.
3. Start the `lab_sort_bg` signpost after generation in React Native, as in the other two.
4. Run the stall test (`--stall`) on the phone for each stack. If the harness does not report the injected hitches, `feed_scroll` numbers do not count.
5. Tune `LENS_SWIPES` on the phone until the scroll script reaches about card 300, then keep it fixed.

**During each session (phone and Mac)**

1. Release builds only; the harness refuses `mode=debug`.
2. Mac idle: no builds, no other simulators, nothing heavy. The Simulator dry run was distorted by a load average of 770–920.
3. Server on the same Wi-Fi as the phone, `-baseURL` set to the laptop's LAN IP, network profile fixed.
4. Wait for `thermal=0` in `bench_status` before each stack; use `--cooldown 300`. Rows with thermal 2 or higher are marked invalid; re-run them.
5. Let the script rotate the stack order; never run one stack's whole set first.
6. Record one Instruments trace per stack per scenario (`--trace`) and check it against the XCTest number. If they disagree by more than about 10%, find out why before publishing.

**Reading the numbers**

1. 2 warm-up runs discarded, 10 measured; report median and full range, never a best run.
2. Treat differences smaller than the run-to-run spread as a tie.
3. Repeat the whole session on a second day; publish only results that hold on both.
4. Watch hero and scroll by eye once per stack; a fast number on a broken animation is not a win.
5. Publish versions, device, iOS build, thermal state and every raw CSV with the scorecard.
6. If possible, repeat on a 120 Hz phone before making claims about smoothness in general.

## Where things live

| What | Where |
| --- | --- |
| Repo (public) | [github.com/saifulafiqzakaria3/lens-benchmark](https://github.com/saifulafiqzakaria3/lens-benchmark), branch main (the same commits also sit on local branch build/release-1, not pushed) |
| Per-stack build journals | journal/server-release1.md, swiftui-release1.md, react-native-release1.md, flutter-release1.md, harness-release1.md |
| AI build-effort data | journal/agent-log.csv, one row per agent |
| Exact versions | spec/VERSIONS.md and each app's DEPENDENCIES.md |
| Personal config | local.env (git-ignored): team ID, phone UDID, bundle prefix, Pexels key |
| Results (later) | results/&lt;date&gt;/&lt;device-label&gt;/&lt;stack&gt;/ (git-ignored until published) |
| Simulators | iOS 27.2 iPhone 17 devices named Lens SwiftUI, Lens RN, Lens Flutter, Lens Harness |
| Bundle IDs | dev.lens.swiftui, dev.lens.rn, dev.lens.flutter (prefix from LENS_BUNDLE_PREFIX) |
| Signposts | subsystem dev.lens.bench, category scenario; check with `log show --signpost` |
| Commit identity | GitHub no-reply address, set in this repo's local git config |
| Device-day plan | docs/superpowers/plans/2026-12-04-week1-spike.md |
