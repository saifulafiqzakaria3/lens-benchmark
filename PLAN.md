<!-- Markdown export of the Claude doc "Lens Benchmark Plan v2" (https://claude.ai/artifact/UGqhRjQwTQXrgctVVs3pqA), exported 2026-12-04. The doc is the source of truth; re-export after it changes. -->

# Lens Benchmark Plan v2

Dec 4, 2026 · @Master

## Start here

Lens is one photo-feed app built three times (SwiftUI, React Native, Flutter) and measured the same way on real iPhones. The output is a public, reproducible scorecard that says which stack fits which kind of app.

**Status on 4 Dec 2026:** release 1 is built for all three stacks and pushed (public) to [github.com/saifulafiqzakaria3/lens-benchmark](https://github.com/saifulafiqzakaria3/lens-benchmark), branch main. No device runs or measurements exist yet. Every build step, problem and fix is in the Build log tab ([docs/BUILD-LOG.md](docs/BUILD-LOG.md)). This doc replaces plan v1 and is the single source of truth.

**If you are a person or an AI tool picking this up:**

1. Read "Decisions log" first. It separates what the owner decided from what is still a proposal.
2. Treat every section from "Goals" to "Timeline" as the spec. Record any rule change in the decisions log before acting on it.
3. Check "Risks and unverified facts" before relying on a tool or version named here. Several facts postdate the AI's training data.
4. The next action is the week-1 spike in "Timeline": prove the test harness on a real iPhone before building any screen.

**Who does the work:** one owner, part-time, with AI coding agents writing most of the code. The owner runs device tests, reviews and approves.

**Source documents:** plan v1 ("Swift vs React Native vs Flutter: Benchmark App Plan", 4 Dec 2026) and the research report ("Three Mobile Stacks Win Different Races", Dec 2026). Their key points are folded in here. The last two sections say what changed and why.

## Decisions log

Decision 1 and the test phone are the owner's; decisions 2 to 11 are Claude's proposals from the 4 Dec 2026 review and stay open until the owner changes their status.

**Go-ahead, 4 Dec 2026:** the owner said to start. Claude takes that as approval to plan against proposals 2 to 11. The owner can still change any status below.

| # | Decision | Status | By | Why |
| --- | --- | --- | --- | --- |
| 1 | The build is AI-assisted and logged: Claude Code with Claude Opus 5.5 at high effort writes all three apps | Decided | Owner, 4 Dec 2026 | No public per-framework comparison of AI coding effort exists |
| 2 | First release is Feed, Photo detail and Lab on one iPhone 11 Pro. Search, Favorites and Capture follow as a second release | Proposed | Claude | The full version is about 800 measured runs for one part-time person |
| 3 | XCUITest drives all three apps on real iPhones. Maestro runs only on the simulator in CI | Proposed | Claude | Maestro has no official real-iPhone support |
| 4 | A week-1 spike proves the harness and calibrates the smoothness metric before any screen is built | Proposed | Claude | It is unverified that Apple's hitch metric sees Flutter's dropped frames |
| 5 | Feed and grid images decode to display size in all three apps | Proposed | Claude | Decode size drives memory more than the framework does |
| 6 | The Lab filter runs on the GPU in all three. Compute is reported both on the UI thread and off it | Proposed | Claude | v1 compared off-thread Swift and Flutter against on-thread React Native |
| 7 | The SwiftUI feed uses `List`. A `LazyVStack` variant is measured in the optimized pass | Proposed | Claude | `List` recycles views like FlashList and `ListView.builder`; `LazyVStack` does not |
| 8 | Image placeholder is the photo's average colour. The detail palette is pre-computed by the snapshot script | Proposed | Claude | Pexels gives one average colour per photo; blur and on-device palette need unequal extra libraries |
| 9 | Content is identical across apps. Navigation bar, tab bar and sheets are each stack's default | Proposed | Claude | "Identical design" and "native look" conflicted in v1 |
| 10 | Scoring uses fixed thresholds and one weight set per situation. There is no single overall winner | Proposed | Claude | The v1 formula breaks when the best value is 0 |
| 11 | Energy is 3 runs of a 10-minute loop, recorded without a USB cable. Battery % is dropped | Proposed | Claude | v1 needed 12 hours of energy runs, and "unplugged" conflicted with a tethered recording |

**Owner decisions made in doc comments on 4 Dec 2026:** one test phone, an iPhone 11 Pro; the build agent is Claude Code with Claude Opus 5.5 at high effort; the project is iOS only for now, with Android optional later; the repo is lens-benchmark under github.com/saifulafiqzakaria3 (Claude chose the name).

**Smaller calls Claude made after a builder review on 4 Dec 2026, all open to change:** the scroll test is a fixed swipe script; scroll runs use a warm disk cache; the hero transition uses each stack's default duration; a stack that passes the prompt cap continues as "over budget"; counts that can be zero score with (best + 1) ÷ (theirs + 1); the optimized pass is measured separately after Gate C.

**Open questions for the owner**

- [ ] Which two iPhones are the test devices (model and iOS version)? Answered 4 Dec 2026: one phone, an iPhone 11 Pro. It runs iOS 26.6.2, checked 4 Dec 2026.
- [ ] Which AI agent and model build the apps? Answered 4 Dec 2026: Claude Code with Claude Opus 5.5 at high effort, the same for all three.
- [ ] Who reviews each app's code before measuring (one person per stack)?
- [ ] What is your experience with each stack (years, apps shipped)? It is published with the results.
- [ ] Is the Android phase in or out? Answered 4 Dec 2026: iOS only for now; Android stays optional and is decided after release 1. It decides whether "cross-platform reach" is scored.
- [ ] What is the repo name, and which GitHub account hosts it? Answered 4 Dec 2026: lens-benchmark, under github.com/saifulafiqzakaria3. The repo is not created yet.

## Goals and research questions

Build Lens three times to one shared spec, measure each version the same way, and publish a scorecard anyone can reproduce.

**Questions the project must answer**

1. **Runtime performance:** how do startup time, scroll smoothness, memory, CPU, app size and energy compare on the same device?
2. **AI build effort:** how many prompts, how much rework and how much human steering does each feature take per stack, with the same agent and model?
3. **Platform fidelity:** does each version look and feel native (navigation, gestures, accessibility, dark mode)?
4. **Native access (second release):** how hard is it to reach the camera, photo library and location?
5. **Cross-platform reach (Android phase, optional):** how much code is shared when the same app also ships on Android?

**Scope**

- **The primary comparison is on iOS.** All three versions run on the same iPhone 11 Pro, so SwiftUI has a fair baseline.
- **Android is an optional later phase.** A Kotlin and Jetpack Compose version is added only if a native Android baseline is wanted.
- **Out of scope:** web and desktop targets, backend performance, app-store release, home-screen widgets and Live Activities.

**Done means (first release)**

- All three apps pass the same behaviour checklist for Feed, Photo detail and Lab.
- Every scenario-based runtime metric has 10 measured runs per stack on the iPhone 11 Pro. Energy has 3, and app size is read once per build.
- The noise floor is measured and published, so readers can tell real gaps from ties.
- Code, raw data, traces and the agent log are public in one repo, with a write-up.

## The app: Lens

Lens is a photo-discovery app with six screens; three ship in the first release and three in the second. Each screen stresses one attribute where the stacks really differ.

| # | Screen | Release | What it does | What it stresses |
| --- | --- | --- | --- | --- |
| 1 | Feed | 1 | Infinite scroll of 1,000+ photo cards (image, author, likes), pull to refresh, like button with animation | List recycling, image decoding and caching, memory, dropped frames |
| 2 | Photo detail | 1 | Hero transition from the feed, pinch to zoom, swipe down to dismiss, a five-colour palette strip served by the API | Animation and gesture smoothness, navigation |
| 3 | Lab | 1 | (a) blur and sepia filter on a 12 MP image; (b) live chart with 60 updates per second from a mock WebSocket; (c) sort 1 million numbers | GPU and CPU work, threading, rendering under load |
| 4 | Search | 2 | Search-as-you-type with 300 ms debounce, filter chips (colour, orientation), results grid | State management, re-render cost, request cancellation |
| 5 | Favorites | 2 | Saved photos in SQLite, works offline, sort, swipe to delete | Local database, persistence, offline handling |
| 6 | Capture | 2 | Take a photo or pick one, tag location, save to Favorites | Camera, photo library, location, permissions |

**Navigation.** Release 1 has two tabs, Feed and Lab; Photo detail opens from a feed card. Release 2 adds Search and Favorites tabs, and Capture opens from Favorites.

**Lab rules, so the three versions do the same work**

- **Filter:** the same 12 MP JPEG is bundled in each app. Apply a Gaussian blur and a sepia tone on the GPU, then draw the result. Time runs from tap to result on screen.
- **Sort:** each app generates the same 1 million integers from the same seed and generator, then calls its standard library sort. Run it once on the UI thread and once off it, and report both.
- **Live chart:** the server sends 60 numbers per second for 30 seconds. The app counts every update it failed to draw.

**Cross-cutting features (all screens)**

- Dark mode and Dynamic Type (large text)
- VoiceOver labels on every interactive element
- The same accessibility identifier on every interactive element in all three apps; the test harness depends on it
- Haptic feedback on like (and on save in release 2)
- A hidden debug overlay for FPS and memory, off in benchmark runs
- The shared benchmark signposts listed in "Metrics"

**Deliberately left out:** sign-in, push notifications, payments and widgets. They add work without showing differences in the questions above.

## Shared contract

All three apps talk to the same local mock server and follow one written spec, so any measured difference comes from the stack, not the data or the design.

**Data source: a frozen Pexels snapshot**

- Use the [Pexels API](https://www.pexels.com/api/documentation/) once to download about 1,200 photos with metadata. At 80 photos per page that is about 15 requests, well inside the default limit of 200 per hour ([Pexels help](https://help.pexels.com/hc/en-us/articles/900005852323)).
- The snapshot script resizes every image to three fixed sizes: thumb (400 px), feed (1080 px) and full (3000 px).
- The script also computes what Pexels does not provide: a five-colour palette, a colour bucket for the search filter, and a fixed like count derived from the photo ID.
- Commit only the script and the photo IDs. Each person fetches the images with their own API key, because hosting the files may count as redistribution.
- Credit photographers in the app, as Pexels' terms require.

**Photo record (every endpoint returns this shape)**

`id`, `author`, `author_url`, `alt`, `width`, `height`, `orientation`, `avg_color`, `palette` (5 colours), `color_bucket`, `likes`

**Mock server (one small Node service)**

| Endpoint | Returns | Notes |
| --- | --- | --- |
| `GET /feed?page=&size=30` | 30 photo records | Fixed order, so every run scrolls the same content |
| `GET /images/{size}/{id}.jpg` | JPEG file | Correct cache headers, served from disk |
| `WS /ticks` | 60 numbers per second | Feeds the Lab live chart |
| `GET /search?q=&color=&orientation=` | Matching records | Release 2. Server-side filtering, fixed 120 ms delay |

- **Network profiles:** none, 4G (about 50 ms added latency) and 3G (about 300 ms), applied as a server-side delay. Main benchmarks run on "none"; the feed test repeats on 3G.
- **Local network access:** the apps use plain HTTP to the laptop over Wi-Fi. Each app needs the local-networking allowance, and iOS shows a permission prompt on first launch. A setup step opens each app once and accepts it before any measured run.
- **Live mode** calls Pexels directly, for demos only. Never benchmark against it.

**Design rules (a markdown spec in the repo)**

- **Content is identical:** colour tokens, type scale, 8 pt spacing grid, corner radius, and exact sizes for the feed card, grid cell and buttons.
- **System bars are each stack's default:** the navigation bar, tab bar and sheets use what the stack ships. No community Liquid Glass package in the main build. The fidelity checklist records the gap.
- **Animation durations are fixed:** like pop 200 ms and image fade-in 150 ms. The hero transition uses each stack's default duration, because SwiftUI's zoom transition sets its own. Record the measured duration.
- **Icons:** SF Symbols names mapped to the same glyphs in all three.
- **Image decoding:** feed and grid images decode to their display size (points times screen scale), never the file's full size. The Photo detail image decodes at its 3000 px file size for zoom, and the Lab image stays at 12 MP.
- **Image cache:** 100 MB on disk and 50 MB in memory where the library exposes the setting. Where it does not, record the library's default in `DEPENDENCIES.md` and report it as a caveat.
- **Placeholder:** the photo's `avg_color`, then a 150 ms fade to the image.

**Behaviour checklist: release 1 (each app must pass before measuring)**

- [ ] Feed loads the next page when the user is 5 cards from the end
- [ ] Images show the average-colour placeholder, then fade in over 150 ms
- [ ] Feed images are decoded at display size (confirmed in code review)
- [ ] Hero transition runs both ways at the stack's default duration; pinch to zoom and swipe-down dismiss work
- [ ] Lab sort returns the same checksum in all three apps; the filtered image looks the same
- [ ] Large text, dark mode and VoiceOver work on every screen
- [ ] Every interactive element carries the shared accessibility identifier
- [ ] Each app emits every shared signpost at the same moments

**Behaviour checklist: release 2**

- [ ] Search cancels the previous request when the user keeps typing
- [ ] Favorites survive app restart and airplane mode
- [ ] Permission denial for camera or location shows the same explanation screen

## Tech stack per platform

Each app uses the idiomatic, well-known option for its stack, not a hand-tuned trick. A separate optimized pass at the end shows how far each stack can be pushed.

**Toolchain to pin**

These versions come from plan v1 and were not re-checked on 4 Dec 2026. Confirm each one in the week-1 spike, then freeze it in a lockfile.

| Stack | Version | Notes |
| --- | --- | --- |
| SwiftUI | Xcode 27.2, Swift 6.4.2, iOS 27.2 SDK, as installed on the build Mac ([release notes](https://developer.apple.com/documentation/xcode-release-notes/xcode-27_1-release-notes)) | Swift 6 strict concurrency on |
| React Native | Expo SDK 58 with React Native 0.88 ([Expo SDK 58](https://expo.dev/changelog/sdk-58)) | New Architecture and Hermes only. React Native 0.89 is due 7 Dec 2026 ([schedule](https://reactnative.dev/releases/overview)); do not adopt it mid-project |
| Flutter | Flutter 3.50 stable ([what's new](https://docs.flutter.dev/release/whats-new)) | Impeller renderer, the default on iOS |

Minimum deployment target is iOS 18 on all three. The test iPhone 11 Pro stays on iOS 26.6.2 for the whole project.

**Build Mac, checked 4 Dec 2026:** Xcode 27.2, Swift 6.4.2, Node 26.4, CocoaPods 1.17 and the GitHub CLI are installed. Flutter, Maestro and cloc are not installed yet. The iPhone 11 Pro is paired, has Developer Mode on, and runs iOS 26.6.2.

**Libraries by feature**

| Feature | Release | SwiftUI | React Native (Expo) | Flutter |
| --- | --- | --- | --- | --- |
| Long list | 1 | `List` | FlashList | `ListView.builder` |
| Image loading and cache | 1 | Nuke (`LazyImage`) | expo-image | cached\_network\_image |
| Navigation and tabs | 1 | `NavigationStack`, `TabView` | Expo Router with native tabs | go\_router with the Cupertino tab bar |
| Hero transition | 1 | `.navigationTransition(.zoom)` | Reanimated shared element transitions | `Hero` widget |
| Gestures and animation | 1 | Built in | Gesture Handler + Reanimated | Built in |
| State | 1 | `@Observable` | Zustand + TanStack Query | Riverpod |
| Networking | 1 | `URLSession` async/await | `fetch` via TanStack Query | dio |
| Image filter (Lab) | 1 | Core Image | React Native Skia | `ImageFilter` and `ColorFilter` (GPU) |
| Live chart (Lab) | 1 | Swift Charts | Victory Native (Skia) | fl\_chart |
| Sort off the UI thread (Lab) | 1 | `Task.detached` | A worklet runtime (react-native-worklets) | `Isolate.run` |
| Haptics | 1 | `.sensoryFeedback` | expo-haptics | `HapticFeedback` |
| Benchmark signposts | 1 | `OSSignposter` | One small Expo module in Swift | One small plugin in Swift |
| SQLite | 2 | GRDB | expo-sqlite | sqflite |
| Camera, photo picker, location | 2 | AVFoundation, `PhotosPicker`, Core Location | expo-camera, expo-image-picker, expo-location | camera, image\_picker, geolocator |

Reanimated 4.8 turns shared element transitions on by default and supports React Native 0.87 to 0.89 ([docs](https://docs.swmansion.com/react-native-reanimated/docs/shared-element-transitions/overview), [4.8 release notes](https://newreleases.io/project/npm/react-native-reanimated/release/4.8.0)). If it misbehaves in the pinned version, use an overlay animation and record that as a finding.

**Rules that keep it fair**

- **No native code in the React Native and Flutter apps during the main build.** The one exception is the signpost shim, which does the same job in both and stays under 150 lines. Log every other time native code was wanted: that count is a result.
- **Same work, same settings.** Same decode size, same cache limits, same animation durations, and in release 2 the same SQL schema and queries.
- **Pin the libraries that are changing hands.** The research report says FlashList is looking for new maintainers and React Native Skia is being forked. Record the exact repo and version used.
- **Check that every package installs on day one.** The research report says CocoaPods stopped accepting new versions on 2 Dec 2026. Prefer the Swift Package Manager path where a package offers one.
- **Log every third-party package** with its version in `DEPENDENCIES.md` per app.
- **Freeze versions on day one** and do not upgrade mid-project. If an upgrade is forced, re-run every measurement.

## AI-assisted build protocol

The same AI agent and model write all three apps from the same prompts, and every prompt, correction and human edit is logged per stack. This section is new in v2 and replaces v1's hand-written "developer experience" approach.

**Rules for every feature**

1. **One agent, one model, pinned.** Claude Code with Claude Opus 5.5 (model ID claude-opus-5-5) at high effort, the same for all three apps. The owner chose the model and effort on 4 Dec 2026; Claude chose the tool. Record the exact versions in the repo README.
2. **One prompt file per feature**, in `spec/prompts/`. The wording is stack-neutral. Each stack's session gets the same text plus that stack's row from the library table.
3. **A fresh agent session per feature per stack.** No context carries from one stack's session to another, so the second and third builds get no head start.
4. **Rotate which stack goes first** for each feature anyway, in case the owner's own steering improves with repetition.
5. **"Done" is objective:** the release build succeeds and the feature's behaviour checklist flows pass on the simulator.
6. **The same budget per stack:** a fixed cap on prompts per feature, set at Gate A from what the spike shows. If a stack passes the cap, mark that feature "over budget", then keep going until it passes, logging every extra prompt.
7. **The owner may answer the agent's questions, run device steps and approve.** Any corrective prompt or hand edit is allowed, but it is logged as an intervention.

**Features in release 1 (one log row each, per stack)**

1. App shell: tabs, design tokens, dark mode, signpost shim
2. Feed list and paging
3. Image loading, placeholder and cache
4. Like, haptics and pull to refresh
5. Photo detail: hero, zoom, dismiss, palette strip
6. Lab filter
7. Lab live chart
8. Lab sort

**What gets logged (`journal/agent-log.csv`, one row per feature per stack)**

| Field | Meaning |
| --- | --- |
| Prompts to green | Prompts sent until the checklist flows first pass |
| Corrective prompts | Prompts that fix something the agent got wrong |
| Human-edited lines | Lines the owner changed by hand |
| Agent time | Wall-clock minutes the agent worked |
| Tokens or cost | If the tool reports it |
| First-attempt failures | Checklist items that failed on the agent's first "done" |
| Build errors | Compile or dependency errors hit along the way |
| Native code wishes | Times the agent or owner wanted native code in React Native or Flutter, with the reason |
| Later bugs | Bugs found after "done" and traced to this feature, by cause (framework, library, generated code) |
| Steering score | Owner's 1 to 5 rating of how much steering it took, plus two lines of notes |

**Review before measuring**

One experienced developer per stack reviews the code, so no app loses from an obvious mistake. Fixes from review are logged as rework for that stack. The reviewers are an open question for the owner.

**What this can and cannot claim**

The result is "build effort for this agent and model in December 2026", from one owner. It is not a general measure of developer experience, and the write-up must say so.

## Metrics

Measure with Apple's own tools from outside the app wherever possible, and use framework tools (Flutter DevTools, React Native DevTools) only to find causes. The week-1 spike must confirm each tool works for all three stacks before any number counts.

**Shared signposts (each app emits these at the same moments)**

| Signpost | Begins | Ends |
| --- | --- | --- |
| `feed_ready` | App launch | First feed image is drawn |
| `feed_scroll` | Scripted fling starts | Scrolling stops |
| `hero` | Tap on a feed card, or dismiss gesture ends | Transition finishes |
| `lab_filter` | Tap "Run filter" | Filtered image is on screen |
| `lab_sort` | Tap "Run sort" | Sorted result is ready |
| `lab_chart` | First tick drawn | 30 seconds later |
| `search_results` (release 2) | Last keystroke | Results grid is drawn |

**Runtime performance**

| Metric | Scenario | How to measure | Unit |
| --- | --- | --- | --- |
| Cold start to first frame | App terminated, then launched by the harness | XCTest launch metric, with an Instruments App Launch trace as evidence | ms |
| Cold start to content | Launch until the first feed image is drawn | `feed_ready` signpost | ms |
| Scroll smoothness | Fling through 300 feed cards | Hitch time ratio inside `feed_scroll` (Instruments Animation Hitches) | ms of hitch per s |
| Transition smoothness | Open and close Photo detail 20 times | Hitch time ratio inside `hero` | ms per s |
| Memory | Peak during the scroll; steady state 30 s after | Physical footprint (XCTest memory metric, Instruments VM Tracker) | MB |
| CPU | The scroll scenario | CPU time (XCTest CPU metric, Instruments Time Profiler) | s of CPU |
| Energy | 10-minute scripted loop of all screens, 3 runs, no USB cable | Instruments Power Profiler | mW |
| App size | Release build | Xcode App Thinning Size Report: download and install size for the iPhone 11 Pro | MB |
| Lab filter | 12 MP blur and sepia | `lab_filter` duration, 10 runs, median | ms |
| Lab sort | 1 million integers, on the UI thread and off it | `lab_sort` duration, 10 runs, median, two numbers | ms |
| Lab live chart | 60 updates per second for 30 s | Hitch time ratio inside `lab_chart`, plus the dropped-updates counter | ms per s, count |
| Search latency (release 2) | Type "forest" | `search_results` duration | ms |

The smoothness rows depend on the stall test in "Test protocol". If Apple's hitch metric misses Flutter's dropped frames, all three stacks switch to video frame analysis.

**AI build effort and tooling**

| Metric | How to measure |
| --- | --- |
| Agent effort per feature | The fields in `journal/agent-log.csv` (see "AI-assisted build protocol") |
| Lines of code | `cloc`, excluding generated and config files |
| Dependencies | Count of direct third-party packages |
| Clean build time | Release build from a clean checkout, median of 3 |
| Edit-to-screen time | Change one colour, time until visible (hot reload, SwiftUI preview or rebuild) |
| Native code wishes | Count and reasons, from the agent log |
| Bugs | GitHub issues labelled by stack and by cause |

**Platform fidelity (pass or fail per item, per stack)**

- [ ] iOS back-swipe gesture and large-title navigation bar behave natively
- [ ] Tab bar and sheets match the current iOS look (Liquid Glass since iOS 26)
- [ ] VoiceOver reads every control correctly
- [ ] Dynamic Type at the largest size does not break layouts
- [ ] Text selection, context menus and keyboard behaviour feel native
- [ ] Haptics fire at the same moments
- [ ] Reduce Transparency and Reduce Motion are respected

## Test protocol

Every number comes from a scripted run of a release build on a prepared iPhone: 2 warm-up runs, then 10 measured runs, with the stack order rotated. Hand-run tests, debug builds and the Simulator do not count.

**Harness**

- **One XCUITest project drives all three apps on real iPhones.** It launches each app by bundle ID and finds controls by the shared accessibility identifiers.
- **Inside a measured window the harness only sends swipes and taps by coordinate.** Looking up elements costs CPU on the phone and would pollute the numbers.
- **Instruments records each run** through `xcrun xctrace record`, so every number has a saved trace behind it.
- **Maestro is used only on the iOS Simulator in CI**, to run the behaviour checklist flows. It has no official support for real iPhones.
- **Builds use the Release configuration with development signing**, so Instruments can attach: Xcode Release, `flutter build --release`, and an Expo production build with Hermes bytecode. Debug overlay and verbose logging are off.

**Calibration (run before any number counts)**

1. **Stall test.** A debug flag makes each app block its drawing for 50 ms once a second during a scroll. The hitch metric must report that stall in all three apps. If it misses it in any stack, measure smoothness for all three from 240 fps video of the screen instead.
2. **A/A test.** Run the SwiftUI app through the full protocol twice, as if it were two stacks. The gap between the two results is the noise floor. Any real gap smaller than that is reported as a tie.

**Devices**

| Device | Why |
| --- | --- |
| iPhone 11 Pro (2019, 60 Hz screen) | The only test phone for release 1. An older phone shows gaps that a new one hides |
| Android phase: a mid-range Android (for example a Pixel a-series) | Typical Android user |
| Android phase: a low-end Android (about US$150) | Worst case; cross-platform gaps are largest here |

The owner chose one phone on 4 Dec 2026, so results describe this phone only; a current iPhone can be added later. It runs iOS 26.6.2, which has the Liquid Glass design, and Xcode 27.2 connects to it. Do not update its iOS during the project. On Android, add [Flashlight](https://github.com/bamlab/flashlight), which scores native, React Native and Flutter apps the same way.

**Before each session**

1. Install the release builds, then open each app once and accept the local-network prompt.
2. Restart the phone. Keep it on the same iOS version for every session.
3. Brightness fixed at 50%, Low Power Mode off, battery above 80%, notifications silenced.
4. Wi-Fi on and connected only to the laptop running the mock server; mobile data off.
5. Let the phone cool to room temperature, and check it is not warm between stacks.
6. Keep the USB cable connected for every scenario except energy. Record energy without a cable.

**Each run**

1. For cold start, the harness terminates the app, waits 10 seconds, then launches it. First launch after a fresh install is measured separately.
2. Run the scenario while Instruments records.
3. Do 2 warm-up runs (discarded), then 10 measured runs. Energy is 1 warm-up and 3 measured.
4. Rotate the stack order: SwiftUI, React Native, Flutter; then React Native, Flutter, SwiftUI; then Flutter, SwiftUI, React Native.
5. Save every `.trace` file and the raw numbers in `results/<date>/<device>/<stack>/`.
6. Report the median and the full range, and plot all 10 points. Never report a single best run.

**Scenario definitions**

- **Scroll input is fixed, not the distance.** The harness sends the same number of identical swipes (same points, speed and pause) to every app. Tune the count in the spike so the slowest app passes card 300. Each app logs the last card reached when `feed_scroll` ends, and that number is reported next to CPU and memory.
- **Cache state.** The app is relaunched before every run, so the memory cache starts empty. Scroll, memory and CPU runs use a warm disk cache, which the warm-up runs fill. `feed_ready` is measured both ways: warm, and once per session after a fresh install with an empty disk cache.
- **Dropped chart update.** A tick counts as drawn if it was the newest tick when a frame was rendered. Dropped is the 1,800 ticks sent minus the ticks drawn.
- **Energy without a cable.** The spike must prove one way to drive and record the loop with no cable: wireless XCUITest with wireless Instruments, or an on-device trace with a scripted in-app loop. Use the same way for all three apps.
- **Optimized pass.** It starts after Gate C. Native code and stack-specific tuning are allowed, and the agent's work is logged the same way. Re-measure only the scenarios it targets, 10 runs each, and report them in a separate column that never feeds the main scores.

**Controlling bias**

- Publish the owner's experience with each stack (years, apps shipped) next to the results.
- Build feature by feature, not app by app, and rotate which stack goes first.
- Give each feature the same prompt budget per stack.
- Have one experienced developer per stack review the code before measuring.

## Scorecard and publishing

Score each stack 0 to 10 per category, then publish one weighted total per situation, not one overall winner. The raw data sits next to every score so readers can apply their own weights.

**How a metric becomes a score**

1. **Where an outside standard exists, use fixed thresholds.** For hitch time ratio, Apple calls under 5 ms per second good ([Apple tech talk](https://developer.apple.com/videos/play/tech-talks/10855)). At or under 5 scores 10, at or over 20 scores 0, and values between scale in a straight line.
2. **For metrics that can never be zero** (start time, memory, size, energy, compute time), the best stack scores 10 and the others score 10 × best ÷ theirs. For counts that can be zero (corrective prompts, hand-edited lines, dropped chart updates), use 10 × (best + 1) ÷ (theirs + 1).
3. **Gaps inside the noise floor are ties.** Both stacks get the better score.
4. **Pass or fail lists** score 10 × the share of items passed.
5. **Average the metric scores inside each category.**
6. **Freeze the thresholds and the weights in `spec/` before the first measured run.**

**Weight sets for release 1 (proposed, in %)**

| Category | What feeds it | iOS-only app | Small team, build speed first | Animation-heavy app |
| --- | --- | --- | --- | --- |
| Runtime performance | Start time, hitches, memory, CPU, energy, size, Lab | 45 | 35 | 60 |
| AI build effort | Prompts to green, rework, interventions, build and reload times | 30 | 45 | 20 |
| Platform fidelity | Fidelity checklist pass rate | 25 | 20 | 20 |

**What is scored inside AI build effort:** prompts to green, corrective prompts, human-edited lines, first-attempt failures, clean build time and edit-to-screen time, averaged. The other log fields are published but not scored.

**Categories that join later.** Native access is scored when release 2 ships the Capture screen. Cross-platform reach is scored only if the Android phase runs. Until then both are shown as "not measured", never as 0, and the weights above are re-split when they join.

**What to publish**

1. A write-up that leads with verdicts by situation. Three are scored in release 1: "iOS-only app", "small team, build speed first" and "animation-heavy app". Two are written in prose from the data: "team that already knows React", and "small team shipping iOS and Android", which is scored only after the Android phase.
2. One chart per key metric: median with the full range, per stack, per device.
3. The repo with code, harness, flows, traces, CSVs and a README that reproduces every number.
4. The agent log and the owner's notes, including where each stack needed the most steering.
5. A short screen recording of the three feeds scrolling side by side on the iPhone 11 Pro.

## Repo structure and automation

Use one public monorepo, so the spec, the three apps, the harness and the results always move together.

```text
lens-benchmark/
├── spec/                 # feature spec, design tokens, behaviour checklist, scoring thresholds
│   └── prompts/          # one stack-neutral prompt file per feature
├── server/               # mock API, image files, WebSocket ticker
│   └── fixtures/         # photo IDs and metadata; images are fetched, not committed
├── apps/
│   ├── swiftui/          # Xcode project
│   ├── react-native/     # Expo project
│   └── flutter/          # Flutter project
├── harness/              # XCUITest project that drives all three apps on real iPhones
├── flows/                # Maestro flows for the behaviour checklist (Simulator only)
├── scripts/              # snapshot, build-all, run-benchmark, parse-results, report
├── results/
│   └── <date>/<device>/<stack>/   # raw traces and numbers per run
├── journal/              # agent-log.csv and the owner's notes per feature
├── PLAN.md               # a Markdown export of this doc
└── README.md             # how to reproduce every number; agent and model used
```

**Scripts to write**

| Script | What it does |
| --- | --- |
| `scripts/snapshot` | Downloads the Pexels snapshot with the user's own API key, resizes to three sizes, computes palette, colour bucket and like count |
| `scripts/build-all.sh` | Builds release versions of all three apps; records build time and app size |
| `scripts/run-benchmark.sh <device> <scenario>` | Starts the server, installs each app, runs the XCUITest scenario under `xcrun xctrace record`, rotates stack order, saves traces |
| `scripts/parse-results.py` | Collects the XCTest metric output and `xctrace export` data into one CSV per session |
| `scripts/report.py` | Turns all CSVs into the scorecard charts |

**CI (GitHub Actions on a macOS runner)**

- On every push: build all three apps, run the Maestro checklist flows on the iOS Simulator, run `cloc`, count dependencies.
- Never take performance numbers from CI or the Simulator. Those come only from real devices.

## Timeline and gates

Release 1 takes about 10 weeks part-time, in 7 phases with 3 gates. The week counts are Claude's estimate; the real pace of an AI-assisted build is unknown until the Feed phase is done.

&#91;embedded content: release 1 roadmap · 7 phases, 3 gates\]

**The same roadmap as text** (a Markdown export drops the drawing)

1. **Week 1, Spike.** Prove the harness on a real iPhone with three hello-world apps: XCUITest, signposts, stall test.
2. **Week 2, Foundations.** Repo, snapshot script, mock server, design spec, feature prompts, CI.
3. **Gate A.** Harness proven on device, spec frozen.
4. **Weeks 3 to 4, Feed.** Built in all three apps; checklist flows pass on the Simulator.
5. **Week 5, Photo detail.** Hero transition, pinch to zoom, swipe to dismiss.
6. **Week 6, Lab.** GPU filter, live chart, sort on and off the UI thread.
7. **Gate B.** All three apps pass the checklist and expert review.
8. **Weeks 7 to 8, Measure.** A/A noise test, then 10 runs per metric on the iPhone 11 Pro.
9. **Gate C.** Every metric has its runs; the noise floor is known.
10. **Weeks 9 to 10, Optimize and publish.** Optimized pass shown separately, scorecard, write-up, public repo.

Inside the three build phases, finish one feature in all three apps before starting the next. Release 2 (Search, Favorites, Capture) and the optional Android phase start only after release 1 is published.

**Week-1 spike checklist (the next action)**

- [ ] Install Flutter, confirm the Expo and Flutter versions, and create three hello-world apps
- [ ] Add the signpost shim to each app and emit one test signpost
- [ ] Drive all three apps from one XCUITest project on a real iPhone
- [ ] Read launch, memory, CPU and hitch numbers for each app
- [ ] Run the stall test, then choose the hitch metric or video analysis
- [ ] Prove one cable-free way to drive and record the energy loop
- [ ] Tune the scroll script, and set the prompt cap per feature
- [ ] Check that every package in the library table installs
- [ ] Check the cache-size settings in expo-image and cached\_network\_image

## Risks and unverified facts

The biggest risk is that a result measures a tool's blind spot, a library choice or the agent's skill instead of the stack. Most rows below guard against that.

| Risk | Effect | How to handle it |
| --- | --- | --- |
| Apple's hitch metric may not see Flutter's dropped frames | Smoothness numbers are invalid | Stall test in the week-1 spike; fall back to 240 fps video for all three |
| The harness itself uses CPU on the phone | CPU and energy read too high | Coordinate-only input inside measured windows; the same harness for all three |
| The agent is better at one stack than another | "AI build effort" reflects the model, not the stack | Same prompts and budget; name the model and date; state the limit in the write-up |
| One library choice decides the result (for example a slow list) | Unfair comparison | Idiomatic-library rule; expert review; optimized pass shown separately |
| FlashList and React Native Skia are changing maintainers | A pinned version may go stale or break | Pin exact versions; record the repo used; note it as a finding |
| CocoaPods no longer accepts new package versions | A package may fail to install | Install check on day one; prefer Swift Package Manager |
| Measuring debug builds or the Simulator | Numbers off by several times | Real devices and release builds only |
| Heat and background activity | Noisy numbers | Session checklist, cool-down, rotated order, 10 runs, A/A noise floor |
| A framework updates mid-project | Results from mixed versions | Pin on day one; re-run everything if an upgrade is forced |
| Pexels licence | Hosting image files publicly may count as redistribution | Commit only the script and photo IDs |
| Scope creep and burnout | The project stalls part-way | Release 1 is three screens; freeze the spec at Gate A |

**Facts not yet verified**

| Claim | Where it stands on 4 Dec 2026 | How to settle it |
| --- | --- | --- |
| Pinned versions: Expo SDK 58, React Native 0.88, Flutter 3.50 (Xcode 27.2 and Swift 6.4.2 are confirmed on the build Mac) | Taken from plan v1. They postdate Claude's training data and were not re-checked | Open the three release-notes links in "Tech stack" |
| Maestro has no official real-iPhone support | Seen in search results ([AWS post](https://aws.amazon.com/blogs/devops/run-maestro-tests-on-real-android-devices-using-aws-device-farm/), [closed PR 2856](https://github.com/mobile-dev-inc/Maestro/pull/2856)). The official docs page was not opened | Read the current Maestro docs |
| Reanimated 4.8 has shared element transitions on by default | Seen in search results; pages not opened | Read the docs page, then try it in the spike |
| XCTest can measure launch, memory, CPU and hitches for an app built with any framework, by bundle ID | Claude's working assumption | Prove it in the spike on all three hello-world apps |
| Apple's hitch metric counts Flutter's dropped frames | Unknown. No source found either way | Stall test in the spike |
| expo-image and cached\_network\_image let you set cache size limits | Unknown | Check each library's docs in the spike |
| CocoaPods read-only date; FlashList and Skia maintainer changes | From the research report; not re-checked | Open the links in "Background" |

## Changes from plan v1

V2 keeps v1's structure (shared contract, rotated order, bias controls) and makes the 18 changes below, from the 4 Dec 2026 review.

| Area | Plan v1 | Plan v2 | Why |
| --- | --- | --- | --- |
| Who builds | Owner writes the code by hand | AI agents build; every prompt and fix is logged | Owner's decision; fills a public gap |
| Device automation | Maestro drives real iPhones | XCUITest on devices; Maestro on the Simulator only | Maestro has no official real-iPhone support |
| Smoothness metric | Trusted Animation Hitches for all three | Stall test first; video fallback | Unverified for Flutter's rendering path |
| First release | All six screens | Feed, Photo detail, Lab | About 800 measured runs is too much for a part-time start |
| Developer experience | Hours, journal scores | "AI build effort" from the agent log | Hand-coding hours no longer apply |
| Energy | 10 runs, unplugged, plus battery % | 3 runs, recorded without a cable, no battery % | 12 hours of runs; cable conflict; battery % too coarse |
| Image decoding | Not specified | Decode to display size in all three | Biggest driver of memory |
| Placeholder | Blurred image | Average colour | No blur data in Pexels; unequal extra libraries |
| Detail palette | Extracted from the image, no library named | Pre-computed by the snapshot script | Keeps the three apps doing the same work |
| SwiftUI list | `LazyVStack` in `ScrollView` | `List`; `LazyVStack` in the optimized pass | The other two stacks recycle views |
| Lab compute | Swift and Flutter off-thread, React Native on-thread | All three measured both ways | The v1 setup decided the result in advance |
| Lab filter in Flutter | "Shader or CPU package" | GPU only | The two options differ hugely in speed |
| Design | "Identical" and "native look" both required | Content identical; system bars are stack defaults | The two rules conflicted |
| Scoring formula | 10 × best ÷ theirs for everything | Fixed thresholds where the best can be 0; ties inside the noise floor | Zero hitches would divide by zero |
| Overall result | One weighted total | One weighted total per situation | v1 also promised "verdicts by situation" |
| Runs per metric | "5" in one place, "10" in another | 10 (energy 3) | Inconsistent |
| Timeline | An embedded chart that did not export | Phases and gates written out | The section was empty |
| Setup details | Not covered | Signpost shim, local-network prompt, release build with development signing | Each one blocks the first measured run |

## Background from the research report

No careful, current three-way benchmark is public, which is the gap this project fills. The points below are from the December 2026 research report ("Three Mobile Stacks Win Different Races") and explain several rules in this plan.

- **No stack wins everywhere.** Flutter reaches the most platforms, React Native has the largest hiring pool and leads top-grossing apps, and SwiftUI makes the smallest, leanest apps with Apple features on day one.
- **Existing benchmarks are old or flawed.** Most predate React Native's Hermes V1 engine and single-architecture runtime, and Flutter's Impeller renderer. The best recent one ([SynergyBoat, 2025](https://www.synergyboat.com/blog/flutter-vs-react-native-vs-native-performance-benchmark-2025)) measured React Native through the legacy bridge.
- **A zero is realistic.** That test reported 0% dropped frames for Flutter, 1.61% for Swift and 15.51% for React Native. This is why the scoring formula must survive a best value of 0.
- **AI agents changed the cost argument.** Shopify moved from React Native back to Swift and Kotlin in 2026 and said coding agents made building twice affordable ([Shopify](https://shopify.engineering/back-to-native)). This is why AI build effort is a measured category.
- **Flutter lags on the current iOS look.** Its official Liquid Glass work was still a draft on 1 Dec 2026 ([PR 13731](https://github.com/flutter/packages/pull/13731)). This is why system bars are stack defaults and the gap is recorded, not hidden.
- **The React Native library base is shifting.** After Shopify left, FlashList sought new maintainers and React Native Skia was being forked ([Shopify](https://shopify.engineering/back-to-native)).
- **CocoaPods went read-only on 2 Dec 2026** ([CocoaPods](https://blog.cocoapods.org/CocoaPods-Specs-Repo/)), so iOS dependencies are moving to Swift Package Manager.
- **Ideas from the report left for later:** widget cost per stack, web and desktop reach, and store download sizes.

**Sources checked in the 4 Dec 2026 review**

- [AWS: Maestro on Device Farm](https://aws.amazon.com/blogs/devops/run-maestro-tests-on-real-android-devices-using-aws-device-farm/)
- [Maestro physical-device PR 2856](https://github.com/mobile-dev-inc/Maestro/pull/2856)
- [maestro-ios-device, an unofficial bridge](https://dev.to/omnarayan/maestro-on-real-ios-devices-working-guide-5dfk)
- [Reanimated shared element transitions docs](https://docs.swmansion.com/react-native-reanimated/docs/shared-element-transitions/overview)
- [Reanimated 4.8.0 release notes](https://newreleases.io/project/npm/react-native-reanimated/release/4.8.0)
- [Apple tech talk on hitch time ratio](https://developer.apple.com/videos/play/tech-talks/10855)

These were read as search results, not opened page by page. Treat them as leads to confirm.
