<div align="center">

# Lens benchmark

**One photo app. Three stacks. One iPhone. Same rules.**

SwiftUI vs React Native vs Flutter, built from one shared spec by an AI coding agent, then measured the same way on a real iPhone 11 Pro.

![iOS](https://img.shields.io/badge/iOS-26%2B-000000?logo=apple&logoColor=white)
![SwiftUI](https://img.shields.io/badge/SwiftUI-Swift%206.4-F05138?logo=swift&logoColor=white)
![React Native](https://img.shields.io/badge/React%20Native-0.88%20%C2%B7%20Expo%2058-61DAFB?logo=react&logoColor=black)
![Flutter](https://img.shields.io/badge/Flutter-3.50%20%C2%B7%20Impeller-02569B?logo=flutter&logoColor=white)
![Status](https://img.shields.io/badge/status-release%201%20built%2C%20device%20runs%20pending-orange)
![License](https://img.shields.io/badge/license-MIT-blue)

<img src="docs/images/lens-overview.png" alt="The Lens app in SwiftUI, React Native and Flutter: feed, photo detail and Lab screens side by side" width="860">

<sub>Simulator screenshots of release 1. The timings visible in the Lab row are Simulator numbers and are <b>not</b> results.</sub>

</div>

---

## Why

Most "native vs cross-platform" comparisons pit a polished app against a weekend port, or quote a benchmark nobody can rerun. Lens does it the other way round:

- **One spec, three builds.** Every screen, animation, accessibility ID and signpost is defined once in [`spec/`](spec/). Each stack builds the same app from the same stack-neutral prompt.
- **Same server, same data.** All three apps talk to one local mock API with fixed fixtures and a fixed network profile.
- **Real device, release builds only.** Numbers come from an iPhone 11 Pro running release builds, driven by one XCUITest harness, in rotated order, with thermal state recorded. Simulator runs only check the plumbing.
- **The build effort counts too.** Each app was built by Claude Code (Opus 5.5, high effort). Prompts, corrections, build errors and native-code wishes are logged in [`journal/`](journal/), because "how hard was it to get right" is half the answer.

## Status

| Piece | State |
| --- | --- |
| Spec (app, API, design, build prompt) | ✅ Done |
| Mock server + fixtures + WebSocket ticker | ✅ Done, tested |
| SwiftUI app | ✅ Release 1 built, checked on Simulator |
| React Native app (Expo) | ✅ Release 1 built, checked on Simulator |
| Flutter app | ✅ Release 1 built, checked on Simulator |
| XCUITest harness + run/parse scripts | ✅ Built, dry-run on Simulator |
| Device calibration spike | ⏳ Next |
| Measurements on iPhone 11 Pro | ⏳ Pending |
| Published scorecard | ⏳ Pending |

## The app

Lens release 1 has three screens:

| Screen | What it does | What it stresses |
| --- | --- | --- |
| **Feed** | Infinite photo feed, variable-height cards, like with a pop animation, pull to refresh | List virtualization, image decode and caching, scroll smoothness |
| **Photo detail** | Shared-element hero transition, pinch zoom 1×–4×, swipe to dismiss, colour palette, credit link | Gestures, transitions, large images |
| **Lab** | Blur + sepia on a 12 MP image, a 1M-item sort on the UI thread and in the background, a 30 s live chart fed by a WebSocket | Raw compute, threading model, GPU work, real-time redraw |

## The three builds

| | SwiftUI | React Native | Flutter |
| --- | --- | --- | --- |
| Toolchain | Xcode 27.2, Swift 6.4.2 | Expo SDK 58.1.1, RN 0.88.1, New Architecture, Hermes | Flutter 3.50.1, Dart 3.14, Impeller |
| Navigation | `NavigationStack` + `TabView` | expo-router, native tabs | go_router |
| List | `List` | FlashList 2 | `ListView.builder` |
| Images | Nuke 14 | expo-image | cached_network_image |
| State | `@Observable` | zustand + TanStack Query | Riverpod 3 |
| Lab filter | Core Image | Skia (GPU offscreen) | `dart:ui` blur + colour matrix |
| Chart | Swift Charts | victory-native (Skia) | fl_chart |
| Native code allowed | all of it | bench shim only (≤150 lines) | bench shim only (≤150 lines) |

Exact versions: [`spec/VERSIONS.md`](spec/VERSIONS.md) and each app's `DEPENDENCIES.md`.

## How it's measured

```mermaid
flowchart LR
    subgraph Mac["Mac"]
        S["Mock server<br/>(Node · /feed · /images · WS /ticks)"]
        H["XCUITest harness<br/>(drives apps by bundle ID)"]
        R["run-benchmark.sh<br/>→ parse_results.py → CSV"]
    end
    subgraph Phone["iPhone 11 Pro"]
        A1["Lens · SwiftUI"]
        A2["Lens · React Native"]
        A3["Lens · Flutter"]
    end
    H -- "launch args, taps, swipes" --> A1 & A2 & A3
    A1 & A2 & A3 -- "HTTP + WebSocket (LAN)" --> S
    A1 & A2 & A3 -- "os_signpost intervals<br/>bench_status" --> H
    H --> R
```

Each app carries a tiny **bench shim** that emits the same `os_signpost` intervals (subsystem `dev.lens.bench`) and exposes a `bench_status` line (`mode`, thermal state, last event, memory). The harness reads only those, plus XCTest metrics, so it never needs to know which stack it is driving.

| Scenario | Measures |
| --- | --- |
| `cold_launch` | Launch to first frame |
| `feed_ready` | Launch to first feed card with its image |
| `feed_scroll` | Fixed 20-swipe script: hitches, frame time, memory |
| `hero` | Card → detail transition |
| `lab_filter` | Blur + sepia on the 4000×3000 image |
| `lab_sort_ui` / `lab_sort_bg` | 1M-item sort on the UI thread vs in the background |
| `lab_chart` | 30 s live chart: ticks received vs drawn |

The full protocol (runs per scenario, cool-down, rotation, what counts as a result) is in [`PLAN.md`](PLAN.md#test-protocol).

### Known gaps before the first device run

- **Filter end points differ.** SwiftUI stops the clock at the first display frame after the full output image exists; Flutter at the end of the UI frame (before GPU work finishes); React Native after a GPU-to-CPU readback. These must be aligned before `lab_filter` counts.
- **`feed_ready` is not comparable yet** for React Native: the harness times card 0's image, which the RN app does not expose to XCUITest.
- **Hero:** React Native uses an overlay animation because Reanimated shared element transitions did not animate under FlashList + native tabs.
- **Scroll script and hitch metric** still need tuning and a stall-test check on the phone.

Details per stack are in [`journal/`](journal/). The full build log, troubleshooting table, limitations and how to get accurate results: [`docs/BUILD-LOG.md`](docs/BUILD-LOG.md).

## Quick start (Simulator)

Needs Xcode 27.2, Node 26, Flutter 3.50, XcodeGen and CocoaPods.

```bash
cp local.env.example local.env          # team ID, bundle prefix, device UDID
cd server && npm install && npm run fixtures:synthetic && npm start
```

In another terminal:

```bash
scripts/build-all.sh sim
scripts/run-benchmark.sh <simulator-udid> feed_ready --stacks swiftui --iterations 2
```

Each app also builds on its own with `apps/<stack>/build.sh sim|device`; see the app's `README.md`. Simulator numbers are for checking the pipeline only. Real runs: `scripts/build-all.sh device`, then `scripts/run-benchmark.sh <iphone-udid> <scenario>`.

## Repo layout

```
PLAN.md                 the project plan (source of truth for rules)
spec/                   app, API and design spec + the stack-neutral build prompt
server/                 mock API, synthetic fixtures, WebSocket ticker (Node)
apps/swiftui/           SwiftUI app (XcodeGen)
apps/react-native/      React Native app (Expo, prebuild)
apps/flutter/           Flutter app + bench shim plugin
harness/                XCUITest project that drives all three apps
scripts/                build-all, run-benchmark, parse_results (+ tests)
assets/lab/             the shared 12 MP Lab test image
journal/                AI build logs per stack + agent-log.csv
```

## Fairness rules

- Same spec, same prompt, same model and effort for every stack.
- Idiomatic, well-maintained libraries per stack; no hand-tuning one stack after seeing numbers unless all three get the same pass.
- React Native and Flutter may only use native code for the bench shim. Anything else they would have wanted native code for is logged as a "native code wish".
- Release builds only, one phone, rotated stack order, thermal state recorded on every run.

## License

[MIT](LICENSE). Photos in real runs come from Pexels and are never committed; the default fixtures are generated.
