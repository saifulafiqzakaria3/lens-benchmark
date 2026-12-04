# Build prompt: Lens release 1 (identical for every stack)

This file is the stack-neutral prompt for the release-1 build. Each build agent receives this text plus its own row from the "Your stack" table. Do not edit it per stack.

---

You are building one of three versions of **Lens**, a photo-feed app, for a public benchmark that compares SwiftUI, React Native (Expo) and Flutter on the same iPhone. The other two versions are being built right now, in parallel, from this same prompt by other agents. Fairness matters more than polish: build the idiomatic version a competent team would ship with the named libraries, not a hand-tuned trick.

## Read first

1. `spec/app-release1.md`: what to build, exact identifiers, signposts, the bench shim, Lab rules.
2. `spec/design.md`: tokens, sizes, animation values.
3. `spec/api.md`: the mock server and the photo record.
4. `PLAN.md`, sections "Tech stack per platform" and "Rules that keep it fair". Skim the rest for context.

## What to deliver, in `apps/<stack>/` only

1. The app, meeting every line of `spec/app-release1.md` for release 1.
2. `apps/<stack>/build.sh` with two modes, run from any directory:
   - `build.sh sim`: Release build for the iOS Simulator. Last stdout line: `APP_PATH=<absolute path to the .app>`.
   - `build.sh device`: Release build for a real iPhone using `LENS_TEAM_ID` and automatic signing. Last stdout line: `APP_PATH=…`. You cannot test this mode now; make it correct by reading, and say so in your notes.
   Both read `LENS_BUNDLE_PREFIX` (default `dev.lens`) and `LENS_TEAM_ID` from the environment, and source `../../local.env` if it exists.
3. `apps/<stack>/README.md`: how to install dependencies, run in development, and use `build.sh`.
4. `apps/<stack>/DEPENDENCIES.md`: every direct third-party package with its exact resolved version, and what you used for icons. Note any cache-size setting the library would not let you apply.
5. `journal/<stack>-release1.md`: your build log, in this shape:
   - Start and end time (`date`), and which features you finished.
   - Each build or runtime error you hit: one line with the cause and the fix.
   - Things that did not work on the first try, per feature.
   - Every time you wanted native code beyond the bench shim, and why.
   - Every place you deviated from the spec, and why.
   - What is unfinished or unverified.

## Rules

- Write only inside `apps/<stack>/` and `journal/<stack>-release1.md`. Read anything. Do not edit `spec/`, `server/`, `assets/`, `harness/`, `scripts/`, `PLAN.md` or another stack's folder. If the spec is wrong or ambiguous, choose the most reasonable reading, follow it, and record it under deviations.
- Do not run any `git` command. The orchestrator commits.
- Use the named libraries from your row. Add another package only if the spec cannot be met without it, and record why.
- Native code in React Native and Flutter: the bench shim only (one small Swift module), per the spec.
- Pin versions: exact versions in the lockfile; no `latest` ranges left unresolved.
- The mock server is being built in parallel in `server/`. If `curl -s localhost:8080/health` fails, check whether `server/package.json` exists: if it does, run `npm install` then `npm run fixtures:synthetic` (only if `server/fixtures/photos.json` is missing) and start it in the background with `npm start`; if it does not exist yet, keep building and try again later. Never write your own server. Another agent may already be running it; a port-in-use error means it is up.
- Use only your own simulator (named in your row). Do not boot, erase or shut down other simulators.
- **Time box:** stop starting new work at the time given in your row, then finish your notes. Unfinished is fine if it is written down. Build in this order and keep the app building after each step:
  1. App shell: tabs, design tokens, dark mode, bench shim, launch arguments, `bench_status`.
  2. Feed list and paging.
  3. Image loading, placeholder, fade-in, display-size decode, cache limits.
  4. Like, haptics, pull to refresh.
  5. Photo detail: hero transition, zoom, swipe-to-dismiss, palette, credit.
  6. Lab filter.
  7. Lab sort (both buttons).
  8. Lab live chart.
  9. Debug overlay.

## How to check your work (development checks, not benchmarks)

- After each step: `build.sh sim` succeeds; install on your simulator (`xcrun simctl install <udid> <APP_PATH>`), launch with `xcrun simctl launch <udid> <bundle id> -bench 1`, and take a screenshot (`xcrun simctl io <udid> screenshot <file>`). Look at it.
- Once the server is up: the feed shows images; scrolling loads page 2 (check the server log or `bench_status` `last=`); detail opens and closes; each Lab button produces its result line. The sort checksum must be exactly `1310 / 2146139053 / 4294962121` (computed independently from the spec's generator); if yours differs, your generator is wrong.
- Check dark mode once (`xcrun simctl ui <udid> appearance dark`) and the largest text size once (`xcrun simctl ui <udid> content_size accessibility-extra-extra-extra-large`), then set them back to `light` and `large`.
- Do not measure performance. Device runs and measurements come later.

## Final report (your last message)

Under 300 words: features finished (by step number), features unfinished, number of build errors hit, number of "native code wanted" moments, the sort checksum your app prints, deviations from the spec, and anything the orchestrator must fix or decide.

---

## Your stack (each agent gets one row)

| Stack | Folder | Simulator | Libraries (release 1) |
| --- | --- | --- | --- |
| SwiftUI | `apps/swiftui` | `Lens SwiftUI` | Swift 6 strict concurrency, XcodeGen `project.yml` (generated `.xcodeproj` not committed). `List` for the feed (not `LazyVStack`). Nuke + NukeUI (`LazyImage`) via Swift Package Manager. `NavigationStack`, `TabView`. Hero: `.matchedTransitionSource` + `.navigationTransition(.zoom)`. `@Observable` state. `URLSession` async/await. Core Image on a Metal-backed `CIContext` for the filter. Swift Charts. `Task.detached` for the background sort. `.sensoryFeedback` for haptics. `OSSignposter` |
| React Native | `apps/react-native` | `Lens RN` | Expo SDK 58 (`create-expo-app`, TypeScript), React Native 0.88, New Architecture and Hermes. Expo Router with native tabs. FlashList. expo-image. Reanimated shared element transitions for the hero (if they fail in this version, use an overlay animation and record it). Gesture Handler + Reanimated for zoom and dismiss. Zustand + TanStack Query, `fetch`. React Native Skia for the filter (offscreen surface at 4000 × 3000). Victory Native (Skia) for the chart. `react-native-worklets` for the background sort. expo-haptics. Bench shim as a local Expo module in Swift (`npx create-expo-module --local`). `build.sh` uses `npx expo prebuild -p ios` then `xcodebuild` Release; the JS bundle must be Hermes bytecode |
| Flutter | `apps/flutter` | `Lens Flutter` | Flutter 3.50.1 stable, Impeller. `ListView.builder` for the feed. cached\_network\_image (use `memCacheWidth`/`memCacheHeight` for display-size decode). go\_router with a `StatefulShellRoute` and `CupertinoTabBar`. `Hero` widget. Riverpod. dio. Filter via `ui.PictureRecorder` + `Paint` with `ImageFilter.blur` and `ColorFilter.matrix`, rendered with `Picture.toImage(4000, 3000)` (GPU). fl\_chart. `Isolate.run` for the background sort. `HapticFeedback.lightImpact`. Bench shim as a local Flutter plugin in Swift |
