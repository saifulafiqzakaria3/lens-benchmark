# Flutter build log: release 1

Agent: Claude Code, Claude Opus 5.5 (claude-opus-5-5). Simulator: `Lens Flutter` (430A5F6F-397A-4396-9DC1-C5634860C302, iPhone 17, iOS 27.2). Toolchain: Flutter 3.50.1 stable, Dart 3.14.0, Xcode 27.2.

- **Start:** Fri 4 Dec 2026 15:15:57 +08
- **End:** Fri 4 Dec 2026 15:44 +08 (all nine steps done well before the 16:38 cut-off)

## Features finished (build-prompt step numbers)

| Step | Feature | Status | Checked on the simulator |
| --- | --- | --- | --- |
| 1 | App shell: tabs, tokens, dark mode, bench shim, launch arguments, `bench_status` | Done | Tabs switch; `bench_status` shows `mode=debug;thermal=0;last=…;mem=…`; dark mode screenshot; `-baseURL` honoured |
| 2 | Feed list and paging | Done | Page 2 loads on scroll (`last=37` after flinging); error line shows with `-baseURL http://localhost:9` |
| 3 | Image loading, placeholder, fade-in, display-size decode, cache limits | Done (disk cache limit not settable) | Images show; decode size by code review |
| 4 | Like, haptics, pull to refresh | Done | Like tap toggles; haptics and pull to refresh not observable/exercised in the simulator |
| 5 | Photo detail: hero, zoom, swipe-to-dismiss, palette, credit | Done | Opens with hero, palette and credit shown; swipe down dismisses; `hero` signposts begin/end both ways |
| 6 | Lab filter | Done | `Filter: 89 ms`, sepia blurred output shown |
| 7 | Lab sort (both buttons) | Done | Both print `1310 / 2146139053 / 4294962121` (UI 238 ms, background 369 ms in a debug JIT build; not measurements) |
| 8 | Lab live chart | Done | `Chart: received 1801 · drawn 1409` after 30 s (debug build) |
| 9 | Debug overlay | Done | `-overlay 1` shows fps and mem bottom-left |

All seven signposts were seen in `log show --signpost` for subsystem `dev.lens.bench`: `feed_ready`, `feed_scroll`, `hero` (push and pop), `lab_filter`, `lab_sort_ui`, `lab_sort_bg`, `lab_chart`.

## Build and runtime errors (cause → fix)

1. `flutter analyze`: `const` list containing non-const `Semantics` in the tab bar items → removed `const`.
2. `flutter analyze`: template `test/widget_test.dart` referenced the removed `MyApp` → replaced with a sort-checksum test.
3. `flutter build ios --simulator --profile` → "Profile mode is not supported for simulators" → no fix possible; see deviations.
4. `xcodebuild -configuration Release -sdk iphonesimulator` → Flutter assemble: "release/profile builds are only supported for physical devices" → `build.sh sim` uses `--debug`.
5. Runtime: overlay texts (`bench_status`, debug overlay) drawn with the yellow double underline (no `Material` ancestor above the router's navigator) → wrapped the `MaterialApp.builder` stack in a transparent `Material`.
6. Runtime: "Sort in background" never finished; `Isolate.run` was called with a closure created inside a `State` method, which captured the `State` (not sendable), and the exception was unhandled → moved the `Isolate.run` call into a top-level function and added error handling.
7. Test: a whole-app widget test (`LensApp` under `flutter_test`) hung until its 300 s timeout (likely the real `rootBundle`/network/channel awaits under the fake-async test zone) → replaced it with a focused test that pumps `CupertinoTabBar` + `LikeButton` and checks the identifiers.

Build errors hit: 4 (2 analyzer, 2 toolchain refusals for simulator release/profile). Runtime bugs: 3 (overlay styling, isolate closure, detail info text drawn over the zoomed image → info hidden while zoomed). Test problems: 1 (hung widget test).

## Did not work on the first try, per feature

- Shell: overlay text styling (error 5).
- Sort: background isolate closure capture (error 6).
- Detail: after pinch zoom the author/alt/palette text was drawn on top of the enlarged image → info is hidden while zoomed.
- Large text: `CupertinoTabBar` labels overlapped the icons at the largest size → tab bar opts out of text scaling (deviation 9).
- Build: no Release/Profile for the simulator (errors 3–4).
- Plugin template: Flutter 3.50's plugin template generates a Pigeon-based API with `plugin_platform_interface`; stripped it to a plain `MethodChannel` plugin to keep the shim small.

## Native code wanted beyond the bench shim

- 1 moment: opening `author_url` in the system browser needs native code or a plugin. Used `url_launcher` (a first-party Flutter plugin) instead of writing native code; recorded in DEPENDENCIES.md as a package outside the named list.

## Deviations from the spec

1. **Simulator build is debug, not Release.** Flutter 3.50.1 cannot build release or profile Dart for the iOS Simulator (errors 3–4). `build.sh sim` runs `flutter build ios --simulator --debug`, so the app reports `mode=debug`. `build.sh device` is a real Release (AOT) build.
2. **Disk cache 100 MB not set.** `flutter_cache_manager` has no byte limit (only an object count, default 200, and a 30-day stale period). Library default kept. Memory cache set to 50 MB via Flutter's `ImageCache`.
3. **Extra package `url_launcher` 6.3.3** for the credit link (no other way without native code).
4. **Display-size decode passes one dimension.** The prompt says `memCacheWidth`/`memCacheHeight`; passing both would force an exact resize that distorts the aspect ratio (cover-fit would then show a stretched image). The app passes only the constraining dimension (width for photos at least as tall as the card box, else height), so the decoded image is the display size in pixels along the fill axis.
5. **Filter colour step order.** Implemented with one `Paint` whose `imageFilter` is `ImageFilter.compose(outer: ColorFilter.matrix(sepia), inner: ImageFilter.blur(σ 10, clamp))`, so blur runs before sepia as the spec says. (A `Paint` with separate `colorFilter` + `imageFilter` would apply the colour filter first.) Edge mode is `TileMode.clamp`.
6. **Filter timing end** is the post-frame callback after the frame that shows the output (UI-thread frame end), not GPU present.
7. **Hero/detail route** is a non-opaque `CustomTransitionPage` with a fade (default 300 ms duration of `CustomTransitionPage`, not hand-tuned), pushed on the root navigator so it covers the tab bar and the feed shows through during the swipe-down fade. No iOS edge back gesture on this route (it is not a Cupertino page route); close button and swipe down dismiss.
8. **`lab_sort_bg` signpost begins inside the isolate** (via `BackgroundIsolateBinaryMessenger`) after generation and before the sort; the displayed time is from sort start (wall clock in the isolate) to the result back on the UI isolate. For `lab_sort_ui` and `lab_filter`, the app awaits the shim's `beginInterval` before starting the work, because in Flutter 3.50 the UI isolate and the iOS main thread are the same thread, so an un-awaited channel call would only be handled after the blocking work.
9. **Tab bar labels do not scale with Dynamic Type** (`MediaQuery.withNoTextScaling` around `CupertinoTabBar`). At the largest size the default `CupertinoTabBar` overlapped labels and icons; the native iOS tab bar does not scale its labels either.
10. **`bench_status` `mode`** is `debug` only in debug builds; profile and release builds report `release`.
11. **Bench shim size.** The Swift file is 100 lines: within the spec's 150, but over PLAN.md's "under 50 lines".
12. **`feed_card_n` element** is a semantics container; the tap target inside it is the image ("Open photo by …" button). Tapping the card's centre opens the detail.
13. Feed and Lab screens have a plain Material `AppBar` title ("Feed", "Lab"); the spec does not define screen titles.
14. Process note: I ran `git status`, `git branch --show-current` and `git log` once at the start, before reading the build prompt's "no git" rule. Read-only; no further git commands.

## Unfinished or unverified

- `build.sh device` not run (no device step allowed now); written by reading. It runs `flutter build ios --release --no-codesign` then `xcodebuild` Release for `iphoneos` with automatic signing and `-allowProvisioningUpdates`.
- Pinch zoom verified on the simulator (two-finger drag). Double-tap 1×/2× toggle not verified: the simulator tool could not send two taps inside the double-tap window (code only).
- Pull to refresh was dragged once with no error; I did not confirm the page-1 request in the server log. Haptics, the like pop animation and the 150 ms fade-in were not visually verified.
- `-stall 1` implemented (50 ms Dart busy-wait on the UI isolate every 1000 ms while `feed_scroll` is open), not exercised.
- Accessibility identifiers: `test/semantics_test.dart` confirms `tab_feed`, `tab_lab` and `feed_like_3` survive as semantics nodes (and the like label "Like photo by Jane Doe"). The other identifiers use the same `Semantics(identifier:, container: true)` pattern but were not checked in the iOS accessibility tree (no Accessibility Inspector / XCUITest run).
- VoiceOver labels set on every control; not checked with VoiceOver itself.
- Dark mode checked once (Feed), largest text size checked once (Feed, detail); both set back to `light` and `large`.
- `bench_status` updates every 500 ms; `mem` comes from the shim's `phys_footprint`.

## Checks run

- `flutter analyze`: no errors (3 info-level lints about braces after `dart format`).
- `flutter test`: 2 tests pass (sort checksum; semantics identifiers).
- `build.sh sim` from `/tmp`: succeeds, last line `APP_PATH=/Users/saiful/Documents/Works/lens-benchmark/apps/flutter/build/ios/iphonesimulator/Runner.app`.
- Installed and launched with `xcrun simctl launch … dev.lens.flutter -bench 1` (also `-overlay 1`, `-stall 1`, `-baseURL http://localhost:9`).
- Sort checksum printed by both buttons: `1310 / 2146139053 / 4294962121`.
