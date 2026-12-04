# SwiftUI release 1 build log

- **Agent:** Claude Code, Claude Opus 5.5 (claude-opus-5-5). One session, prompt `spec/prompts/release1-build.md`.
- **Toolchain:** Xcode 27.2 (27B52), Swift 6.4.2, XcodeGen 2.49.0, simulator "Lens SwiftUI" (iPhone 17, iOS 27.2).
- **Start:** Fri 4 Dec 2026 15:15:57 +08 (`date`).
- **End:** see the last line of this file.

## Features finished (build order from the prompt)

| Step | Feature | Status |
| --- | --- | --- |
| 1 | App shell: `TabView` (Feed, Lab), tokens, dark mode, bench shim, launch arguments, `bench_status` | Done, checked on simulator |
| 2 | Feed `List` and paging (page 2 loads 5 cards from the end, one request at a time, stops on `has_more=false`) | Done; page 2 seen loading on simulator (`last=27`, list grew) |
| 3 | Nuke `LazyImage`, `avg_color` placeholder, 150 ms fade-in, display-size decode (`ImageProcessors.Resize`, points x scale), disk 100 MB / memory 50 MB | Done |
| 4 | Like (heart pop 1 → 1.3 → 1 over 200 ms, `.sensoryFeedback(.impact(weight: .light))`), pull to refresh, liked state kept by id | Done; like checked; XCUITest pulls to refresh and sees card 0 still liked |
| 5 | Detail: `.matchedTransitionSource` + `.navigationTransition(.zoom)`, full-size image with cached feed image as placeholder, pinch 1–4x, double-tap 1x/2x, swipe-down dismiss (120 pt / 800 pt/s, follows finger, background fades), palette, credit link | Done; open, close button, pinch zoom, pan-while-zoomed checked by hand; double-tap (402 → 804 pt wide and back) and a 200 pt swipe-down dismiss checked by XCUITest |
| 6 | Lab filter: Core Image on Metal `CIContext`, blur sigma 10 + sepia matrix on the full 4000 x 3000 image, rendered to a full-size `CGImage` | Done (`Filter: 391 ms` on simulator) |
| 7 | Lab sort, both buttons (`Task.detached` for background) | Done, checksum `1310 / 2146139053 / 4294962121` from both buttons |
| 8 | Lab live chart: `URLSessionWebSocketTask` + Swift Charts, last 300 values, closes after 30 s | Done (`Chart: received 1801 · drawn 1727` on simulator) |
| 9 | Debug overlay (`-overlay 1`): fps from `CADisplayLink`, mem from the shim | Done |

Also checked: dark mode, accessibility-XXXL text (feed, Lab, detail), error line with an unreachable `-baseURL`, every accessibility identifier in the spec (XCUITest `LensUITests/IdentifierTests.swift`, passes), signposts in `log show --signpost` (`feed_ready`, `feed_scroll`, `hero`, `lab_filter`, `lab_sort_ui`, `lab_sort_bg`, `lab_chart`).

## Build and runtime errors

Build errors (compile or dependency): **0**. The first `build.sh sim` succeeded, and so did every later build.

Runtime problems found and fixed:

1. `tab_feed` / `tab_lab` missing from the accessibility tree. Cause: `.accessibilityIdentifier` on the iOS 18 `Tab` value compiles but does not reach the tab bar button. Fix: `Tab(value:content:label:)` with the identifier on the `Label`. Found by the XCUITest. Note for the harness: the tab identifiers appeared about 1 s after `bench_status` in one run, so query them with `waitForExistence`, not `exists`.
2. `feed_scroll` began at launch with no user scroll. Cause: `List` changes its content offset during the first layout. Fix: only open the interval while `onScrollPhaseChange` reports a non-idle phase.
3. Chart `drawn` equalled `received` (1767 / 1767). Cause: I counted chart `body` evaluations, which happen once per WebSocket message, not once per frame. Fix: sample the newest `seq` once per frame from a `CADisplayLink`.
4. Chart line squeezed into the right edge after a run. Cause: Swift Charts' automatic x domain includes 0 and `seq` keeps growing. Fix: `.chartXScale(domain: last-299...last)`.

## Things that did not work on the first try, per feature

- Step 1: tab identifiers (problem 1 above).
- Step 2: `feed_scroll` start condition (problem 2).
- Step 8: `drawn` count and x axis (problems 3 and 4).
- Everything else worked on the first build.

## Native code wanted beyond the bench shim

SwiftUI has no native-code boundary, so this counts places where I had to drop from SwiftUI to UIKit or Core Animation: **2**.

1. `hero` interval end: SwiftUI gives no completion callback for a navigation (zoom) transition. I embedded a tiny `UIViewControllerRepresentable` in the detail view and use its `viewDidAppear` / `viewWillDisappear` / `viewDidDisappear`.
2. "First frame that shows the output" (`lab_filter`, `feed_ready`) and the chart's per-frame `drawn` sample: SwiftUI has no after-commit callback, so I use a one-shot `CADisplayLink` (`NextFrame` in `Bench.swift`) and a running one for the chart.

## Deviations from the spec, and why

1. **`bench_status` `last=`** is `0` before any card has appeared (the spec does not define the empty value). `last` updates from each row's `onAppear`, which `List` fires as a cell is about to be displayed.
2. **`bench_status` font** is a fixed 10 pt monospaced caption, not Dynamic Type, so it stays small and on one line for the harness.
3. **`feed_scroll` begins** at the first offset change while the scroll phase is not idle (see problem 2). Offset changes from layout alone do not open it.
4. **Background sort result text** is `Sort (background): N ms · …`. The spec shows only the UI-thread format.
5. **`lab_sort_bg` begins** right before the `sort()` call inside the detached task, after generation, so the timed interval is the sort plus the hop back, as the Sort section says.
6. **Filter colour space:** the `CIContext` working and output colour space is sRGB (gamma-encoded), so blur and matrix act on the same values as Skia and Flutter's `ColorFilter`; Core Image's default would filter in linear light. The input is clamped to its extent before the blur and the result cropped back, so edges do not fade to transparent. `CIGaussianBlur.radius = 10` is taken as sigma 10 px (Core Image documents the radius as the standard deviation). A `CIColorClamp` to 0…1 follows the matrix.
7. **Filter timing** runs from the tap to the first `CADisplayLink` callback after the output image is set; the render call runs in `Task.detached` so the main thread stays free. `context.createCGImage` produces the full 4000 x 3000 output in memory.
8. **Chart `drawn`** = distinct `seq` values that were the newest point at a `CADisplayLink` tick while running (a frame-rate sample of what the chart shows), not a callback from Swift Charts' own render.
9. **`hero` interval** ends in the embedded view controller's `viewDidAppear` (push) and `viewDidDisappear` (pop). Measured about 0.85–1.0 s on the simulator, which looks longer than the visible zoom; it may include appearance-callback latency. Unverified against Instruments.
10. **Navigation titles:** Feed and Lab each sit in a `NavigationStack` with an inline title ("Feed", "Lab"); the spec does not mention screen titles. Detail hides the navigation bar and the tab bar.
11. **Swipe-down dismiss:** implemented with a SwiftUI `DragGesture` (rules from `design.md`). The zoom transition also has its own interactive dismiss gesture; I could not tell on the simulator which one handled the swipe at 1x. When zoomed, a drag pans and does not dismiss (checked).
12. **When zoomed in**, the image draws over the author/alt/palette block (the text stays on top). Not specified either way.
13. **Like button VoiceOver label** stays "Like photo by {author}" in both states, with the Selected trait when liked.
14. **After a failed page**, automatic paging stops until pull to refresh, so a dead server does not cause a request loop.
15. **Added a UI test target** (`LensUITests`, scheme `LensUITests`) as a development check of the identifiers. It is not part of `build.sh`.
16. **Process:** I ran one `git branch --show-current` at the start, before re-reading the "no git" rule. No other git command was run.

## Unfinished or unverified

- `build.sh device`: not run with signing (no team on this run). A Release `generic/platform=iOS` build with `CODE_SIGNING_ALLOWED=NO` succeeded as a compile check. The signing flags (`-allowProvisioningUpdates CODE_SIGN_STYLE=Automatic DEVELOPMENT_TEAM=$LENS_TEAM_ID`) were written by reading.
- Pull to refresh: the XCUITest shows likes survive the pull gesture, but I did not confirm from the server that page 1 was re-requested.
- Haptics: cannot be felt on the simulator.
- `-stall 1`: code path written (`ScrollMonitor.startStalling`), not observed.
- `hero` timing accuracy (deviation 9), and which gesture handles swipe-down at 1x (deviation 11).
- No performance measured, per the prompt.

- **End:** Fri 4 Dec 2026 15:37 +08 (`date`). About 21 minutes of wall-clock work; stopped well before the 16:38 cut-off with every step done.
