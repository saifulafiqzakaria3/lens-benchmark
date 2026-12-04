# React Native (Expo) release 1 build log

- **Start:** Fri Dec 4 15:15:57 +08 2026
- **End:** Fri Dec  4 16:10:23 +08 2026
- **Agent:** Claude Code, Claude Opus 5.5 (claude-opus-5-5)

## Features finished

All nine steps are built and were checked on the `Lens RN` simulator in a Release build (Hermes bytecode, `-bench 1`):

1. App shell: native tabs (SF Symbols `photo.on.rectangle`, `flask`), tokens, dark mode (checked), bench shim, launch arguments, `bench_status` (updates every second).
2. Feed list and paging: FlashList + `useInfiniteQuery`; `last=42` reached after scrolling, so page 2 loaded; error line shown with `-baseURL http://localhost:9`.
3. Images: expo-image, `avg_color` placeholder, 150 ms fade, `allowDownscaling`, cache limits via `Image.configureCache` (100 MB disk, 50 MB memory).
4. Like (pop + count + light haptic; checked), pull to refresh (the pull gesture ran and the like survived; I did not confirm the page-1 request in the server log).
5. Detail: hero (overlay fallback, see below), pinch/double-tap zoom, swipe-down dismiss (checked), palette, credit link.
6. Lab filter: `Filter: 84 ms` with the output drawn (first run 978 ms before the readback fix, includes shader warm-up).
7. Lab sort: `Sort (UI): 876 ms · 1310 / 2146139053 / 4294962121`, `Sort (background): 1186 ms · 1310 / 2146139053 / 4294962121` (simulator, not measurements).
8. Lab live chart: `Chart: received 1801 · drawn 1732`.
9. Debug overlay (`-overlay 1`): fps from `requestAnimationFrame`, mem from the shim.

## Build and runtime errors (cause → fix)

1. `create-expo-app react-native` refused the folder name ("conflicts with a dependency of the same name") → scaffolded as `lens-rn` and renamed the folder.
2. `pod install` warned `[Expo] lens-bench was not linked: requires iOS 18.0 but app targets 16.4` (the shim podspec says iOS 18, the generated Podfile defaults to 16.4; an `IPHONEOS_DEPLOYMENT_TARGET` xcodebuild override does not reach autolinking) → set `ios.deploymentTarget: '18.0'` in `app.config.ts` (supported natively by SDK 58, no extra package).

3. Release build failed with `'reanimated/PseudoStyles/PseudoSelector.h' file not found`. Cause: not a code error. Someone ran `scripts/build-all.sh sim` at 15:33, which ran this `build.sh` concurrently; its `expo prebuild --clean` deleted `ios/` (including `Pods/Headers`) under my running `xcodebuild`. Fix: waited for that run, then added a lock directory in `build.sh` so two runs of it wait for each other instead of clobbering `ios/`.
4. First successful Release build crashed at launch: `NSInvalidArgumentException ... attempt to insert nil object from objects[7]` in `RCTThirdPartyComponentsProvider`. Cause: `victory-native` 44.0.0 (and every 43.x) peer-depends on `react-native-skia` 2.15.7, the **wcandillon fork** (github.com/wcandillon/react-native-skia), not `@shopify/react-native-skia`; npm auto-installed it, so two Skia libraries were linked, and the fork's codegen registers a `SkiaGraphiteView` component whose class is not compiled (nil). Fix: pinned `victory-native` 42.0.1, the last release that uses `@shopify/react-native-skia` (2.14.0, the version Expo SDK 58 pins). One Skia in the app.

## Did not work on the first try

- **App shell:** feed and Lab content had a doubled top inset (I added `insets.top` and the scroll views also used automatic content inset adjustment under the native tab bar). Fixed by dropping the manual inset.
- **Lab filter:** the filter ran (`Filter: 978 ms` on the simulator) but the 300 pt box stayed empty. A `makeImageSnapshot()` of an offscreen GPU surface is a texture in Skia's offscreen context and the on-screen `Canvas` cannot draw it. Fixed with `.makeNonTextureImage()` (the documented RN Skia pattern), which reads the full 4000 × 3000 result back to CPU memory inside the timed interval.
- **Sort:** worked first time; background sort printed `1310 / 2146139053 / 4294962121`.
- **bench_status:** `mem=` and `thermal=` froze at their first values (`mem=30` while the overlay showed 113 MB). Cause: the template enables the **React Compiler**, which memoized the render-time `bench.memoryFootprintMB()` / `thermalState()` calls because their inputs never changed. Fixed by reading the shim inside the 1 s timer and storing the result in state.
- **Signposts (checked with `log show --signpost`):** `feed_ready`, `feed_scroll`, `lab_filter`, `hero` (open) appeared. Two bugs: `feed_scroll` began at launch from the initial content-inset adjustment (fixed: ignore the first scroll event and unchanged offsets), and the dismiss `hero` interval never fired because the detail screen unmounts before its own `transitionEnd` (fixed: begin in `close()` or on the tabs screen's `transitionStart`, end on the tabs screen's `transitionEnd`).
- **Hero (Reanimated shared element transition): did not work.** With `ENABLE_SHARED_ELEMENT_TRANSITIONS: true` confirmed in the compiled `REANIMATED_FEATURE_FLAGS` and matching `sharedTransitionTag`s on the card image (inside FlashList, inside a `NativeTabs` tab) and the detail image (an Expo Router native-stack screen), a mid-transition screenshot showed only the plain native push: the detail slid in with its image already at the final position, no morph from the card. Not debugged further (time box). Per the build prompt, replaced with an **overlay animation** (`src/features/hero.tsx`): on tap the card image rect is measured, the detail route fades in (`animation: 'fade'`), and an overlay `expo-image` flies from the card rect to the detail image rect over 350 ms (the UIKit push duration), then the real detail image is shown; close does the reverse.
- **Dynamic Type:** text scales and wraps at the largest accessibility size after a relaunch; changing the size while the app runs does not re-lay-out already rendered feed cards until they re-render.
- **Template cleanup:** `create-expo-app` also wrote `.claude/settings.json` enabling an Expo Claude plugin, plus `AGENTS.md`; removed both so the RN build gets no extra agent tooling the other stacks do not get.

## Native code wanted beyond the bench shim

None. Two near misses, both solved without native code: image cache limits (found `Image.configureCache` in expo-image, which sets SDWebImage's limits) and the iOS 18 deployment target (`ios.deploymentTarget` in app config).

## Deviations from the spec

- **Victory Native version:** 42.0.1 instead of the latest 44.0.0, because 43+ requires the forked `react-native-skia` package (see error 4). Same library, same Skia-based `CartesianChart` + `Line` API.
- **Reanimated version:** 4.7.1 (what Expo SDK 58 pins), not the 4.8 mentioned in PLAN.md. Shared element transitions sit behind the static feature flag `ENABLE_SHARED_ELEMENT_TRANSITIONS`; I enabled it, they did not animate, and I removed the flag again once the overlay replaced them.
- **Hero is an overlay animation, not Reanimated SET** (allowed by the build prompt). 350 ms ease-out (UIKit's push duration; no shared "default" exists for an overlay). The detail route uses `animation: 'fade'` so the overlay is the only moving element. The `hero` signpost begins at the card tap / close tap and ends when the overlay lands (measured 382 ms open, 364 ms close on the simulator). Swipe-down dismiss and the system back gesture: swipe-down uses the same reverse flight; the edge back gesture gets the stack's fade only, with `hero` timed from the tabs screen's `transitionStart` to `transitionEnd`.
- **`lab_sort_bg` signpost** begins when the JS thread dispatches the work to the worklet runtime (so it includes generation on the worker), because the worklet runtime cannot call the Expo module. The on-screen `Sort (background): N ms` is the sort call plus the hop back, as the spec says; it uses `Date.now()` on both runtimes because the two Hermes runtimes do not share a `performance.now()` origin (ms resolution).
- **`lab_filter` end / shown ms:** ends in the first `requestAnimationFrame` after React commits the Skia `Canvas` with the output image. RN has no "frame presented" callback for a Skia canvas, so this is the closest JS-visible point.
- **Filter output readback:** the 4000 × 3000 output is copied from the offscreen GPU texture to a CPU image (`makeNonTextureImage`) so the on-screen canvas can draw it; that copy is inside the timed interval.
- **Live chart 30 s** runs from socket open, not from the tap.
- **Detail swipe-down background fade:** the detail is a normal native-stack push, so the feed is not rendered underneath; the black background fades to the window background, and the text block fades with it. A transparent modal would show the feed but is not what Expo Router's stack + Reanimated SET is built for.
- **`bench_status` and the detail close button** are both pinned top-left in the safe area, so they overlap on the detail screen; `bench_status` has `pointerEvents="none"`, so the close button still works.
- **iPhone only / iOS 18:** `ios.supportsTablet: false` and `ios.deploymentTarget: '18.0'` in `app.config.ts`; `build.sh` also passes `TARGETED_DEVICE_FAMILY=1`.
- **Lab image:** `build.sh` (and `npm run sync-assets`) copies `assets/lab/lab-12mp.jpg` byte-for-byte into `apps/react-native/assets/lab/` (git-ignored) so Metro can bundle it; Metro ships it unchanged.

## Unfinished or unverified

- **`build.sh device` is untested** (no device run in this session). Written by reading: Release, `-sdk iphoneos`, automatic signing, `DEVELOPMENT_TEAM=$LENS_TEAM_ID`, `-allowProvisioningUpdates`; `app.config.ts` also passes `LENS_TEAM_ID` as `ios.appleTeamId` to prebuild.
- **Hero overlay** verified only through signposts (382 ms open / 364 ms close) and before/after screenshots; I could not capture a mid-flight frame with `simctl io screenshot` (too slow). Look at it on the device.
- **Reanimated SET** was not root-caused; a later session could try SET outside FlashList/NativeTabs to find which layer breaks it.
- **Pinch zoom**, **double-tap**, **system back gesture** and **`-stall 1`** were written but not exercised in the simulator.
- **Largest Dynamic Type** checked on the feed only (after relaunch); Lab and detail at that size not looked at. Live size changes do not re-lay-out existing cards.
- **`mem=`** reads `phys_footprint`; on the simulator it stayed near 30 MB in the first build only because of the React Compiler bug (fixed). Now 94–330 MB depending on screen.
- **`lab_filter` end point** is the first `requestAnimationFrame` after commit, not a true "frame presented" time.
- **`build.sh sim`** builds the arm64 simulator slice only (`ARCHS=arm64`), which halves build time; fine on Apple-silicon Macs.
- **Concurrent `build.sh` runs** now wait on a lock (`.build.lock`); if a run is killed with SIGKILL the lock directory must be removed by hand.
