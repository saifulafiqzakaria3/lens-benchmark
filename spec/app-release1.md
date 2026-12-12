# Lens release 1: app spec

Release 1 has two tabs, **Feed** and **Lab**. Photo detail opens from a feed card. Everything here is identical across the three apps unless a line says otherwise. Read with `api.md` and `design.md`.

## App identity

| | SwiftUI | React Native | Flutter |
| --- | --- | --- | --- |
| Display name | Lens SwiftUI | Lens RN | Lens Flutter |
| Bundle ID | `$LENS_BUNDLE_PREFIX.swiftui` | `$LENS_BUNDLE_PREFIX.rn` | `$LENS_BUNDLE_PREFIX.flutter` |

`LENS_BUNDLE_PREFIX` comes from the environment at build time and defaults to `dev.lens`. Signing team comes from `LENS_TEAM_ID` when set; simulator builds need no team. Minimum iOS 18. iPhone only, portrait only.

## Launch arguments

Read through `UserDefaults` (iOS turns `-name value` launch arguments into defaults), via the bench shim in React Native and Flutter.

| Argument | Effect |
| --- | --- |
| `-baseURL <url>` | Server base URL. Default `http://localhost:8080` |
| `-bench 1` | Show the `bench_status` element (below) |
| `-stall 1` | While a `feed_scroll` interval is open, block drawing for 50 ms once every 1000 ms (calibration only) |
| `-overlay 1` | Show the debug overlay. Never set in benchmark runs |

## Feed tab

- Loads `GET /feed?page=1&size=30` on start. Loads the next page when the user is 5 cards from the end of what is loaded. Stops when `has_more` is false. One page request in flight at a time.
- Card layout per `design.md`. Image URL `/images/feed/{id}.jpg`.
- **Decode at display size:** feed images must be decoded to the card's display size in pixels (points × screen scale), never at the file's 1080 px width. Use the image library's resize/downsample option.
- **Image cache:** disk 100 MB, memory 50 MB where the library lets you set them. Where it does not, say so in DEPENDENCIES.md.
- **Placeholder:** the card's image area is filled with `avg_color` until the image is decoded, then the image fades in over 150 ms.
- **Pull to refresh** reloads page 1 and replaces the list. Liked state survives a refresh (kept in memory by id).
- **Like:** per `design.md`. Haptic on tap.
- **Errors:** if a page request fails, show a one-line "Couldn't load photos. Pull to retry." message where the next card would be. No crash, no alert.
- Tapping a card opens Photo detail with the hero transition from that card's image.

## Photo detail

- Per `design.md`. Image URL `/images/full/{id}.jpg`, decoded at full size (zoom needs it). While loading, show the already-cached feed image scaled up, then swap.
- **Hero transition** from the tapped card's image into the detail image, and back on dismiss. Use the library named for your stack in the build prompt.
- Dismiss: close button, swipe down (rules in `design.md`), and the system back gesture if your navigation gives one.

## Lab tab

Three sections in one scrolling screen: **Filter**, **Sort**, **Live chart**. Each shows its last result as text.

### Filter

- The source is the bundled `assets/lab/lab-12mp.jpg` (4000 × 3000). Copy it into the app bundle at build time from that repo path; do not re-encode it.
- Decode it once when the Lab tab first appears (not timed). Show a "Ready" hint when done.
- **Run filter** (button): on the GPU, apply a Gaussian blur with sigma 10 px, then this sepia colour matrix, to the **full 4000 × 3000 image**, producing a full-size output image in memory. Then show the output scaled to fit a 300 pt high box.

  ```text
  R' = 0.393 R + 0.769 G + 0.189 B
  G' = 0.349 R + 0.686 G + 0.168 B
  B' = 0.272 R + 0.534 G + 0.131 B      (clamp to 0…1, alpha unchanged)
  ```

- The timed interval runs from the button tap to the first frame that shows the output. Show `Filter: 123 ms`.
- The interval includes waiting for the GPU to finish and the full-size output being readable from CPU memory (a readback), in every stack: `CIContext.createCGImage` in SwiftUI, `makeNonTextureImage` in React Native, `Image.toByteData` in Flutter. It ends at the first vsync after the frame showing the output is committed (SwiftUI: `CADisplayLink` tick; React Native: `requestAnimationFrame` after the commit; Flutter: the frame callback after that frame's post-frame callback). Changed 12 Dec 2026: Flutter previously stopped at the UI-frame end, before the GPU finished.
- Do not filter a downscaled copy and do not let the filter run only at display size. The full-resolution output must exist.

### Sort

- Generate 1,000,000 unsigned 32-bit integers with xorshift32. Seed `2463534242`. Each step, on a 32-bit unsigned state `x`: `x ^= x << 13; x ^= x >> 17; x ^= x << 5`, then append `x`. Keep values as unsigned 32-bit (mask with `0xFFFFFFFF` where the language's integers are wider).
- Store them in the language's ordinary growable list (`[UInt32]` in Swift, a plain `number[]` in JavaScript, `List<int>` in Dart) and sort ascending with the standard library sort (`sort()`; in JavaScript `arr.sort((a, b) => a - b)`).
- Generation is not timed. The timed interval is the sort call only, plus, for the background version, the hop back to the UI thread with the result.
- Two buttons:
  - **Sort on UI thread:** generate and sort on the UI thread (in React Native: the JS thread; in Flutter: the main isolate).
  - **Sort in background:** generate and sort off the UI thread (SwiftUI `Task.detached`, React Native a worklet runtime from `react-native-worklets`, Flutter `Isolate.run`), then return the checksum to the UI.
- Show `Sort (UI): 123 ms · 1310 / 2146139053 / 4294962121` where the three numbers are the values at index 0, 500000 and 999999 of the sorted list. Those are the correct values; all three apps must print exactly them.

### Live chart

- **Start chart** opens `WS {baseURL}/ticks` (http → ws). Keep the last 300 values and draw them as a line chart, y from 0 to 1. After 30 seconds, close the socket and stop.
- Count `received` (frames that arrived) and `drawn` (distinct `seq` values that were the newest value at some chart render). Show `Chart: received 1800 · drawn 1790`.
- Use the chart library named for your stack.

## Accessibility

- Every interactive element has a VoiceOver label in plain English ("Like photo by Jane Doe", "Close", "Run filter").
- Layouts must not clip at the largest Dynamic Type size; text wraps.
- Dark mode per `design.md`.

### Accessibility identifiers (the test harness depends on these exact strings)

| Element | Identifier |
| --- | --- |
| Feed tab button | `tab_feed` |
| Lab tab button | `tab_lab` |
| Feed scroll view / list | `feed_list` |
| Card at index n (0-based, load order) | `feed_card_n` |
| Like button at index n | `feed_like_n` |
| Feed error line | `feed_error` |
| Detail root view | `detail_screen` |
| Detail image | `detail_image` |
| Detail close button | `detail_close` |
| Palette strip | `detail_palette` |
| Run filter button | `lab_filter_run` |
| Filter result text | `lab_filter_result` |
| Sort on UI thread button | `lab_sort_ui_run` |
| Sort in background button | `lab_sort_bg_run` |
| Sort result text | `lab_sort_result` |
| Start chart button | `lab_chart_start` |
| Chart result text | `lab_chart_result` |
| Bench status (only with `-bench 1`) | `bench_status` |
| Feed-ready marker (only with `-bench 1`) | `bench_feed_ready` |

`bench_status` is a small text element pinned to the top-left safe-area corner, above all content, whose text is `mode=release;thermal=0;last=212;mem=143` where `mode` is `release`/`debug`, `thermal` is `ProcessInfo.thermalState.rawValue` (0–3), `last` is the highest feed card index that has been on screen, and `mem` is the physical memory footprint in MB (integer). It updates at least once a second and must stay in the accessibility tree.

`bench_feed_ready` is a second small text (`feed_ready`) directly below `bench_status`. It does not exist until the app emits the `feed_ready` signpost; the app then shows it in the next frame. The harness stops the `feed_ready` clock when this element appears, so the end point is the same in every stack. Added 12 Dec 2026: before, the harness looked for an image inside card 0, which React Native and Flutter do not expose.

## Benchmark signposts

All signposts use `OSSignposter(subsystem: "dev.lens.bench", category: "scenario")` (React Native and Flutter call it through the bench shim). Names are exact.

| Name | Kind | Begins | Ends |
| --- | --- | --- | --- |
| `feed_ready` | event | — | Emitted once, the first time a feed image is drawn on screen |
| `feed_scroll` | animation interval | Feed scroll offset first changes after being idle | Offset unchanged for 300 ms |
| `hero` | animation interval | Card tapped, or dismiss starts | Transition finished |
| `lab_filter` | interval | Run filter tapped | Output first drawn |
| `lab_sort_ui` | interval | Sort call starts | Result back on the UI thread |
| `lab_sort_bg` | interval | Background sort starts, after the values are generated (generation is never timed) | Result back on the UI thread |
| `lab_chart` | animation interval | First tick drawn | Socket closed after 30 s |

"Animation interval" means `beginAnimationInterval` so XCTest reports hitch metrics for it.

## Bench shim

React Native and Flutter each get one small native iOS module in Swift, under 150 lines, with exactly these operations. It is the only native code allowed in those apps during the main build. SwiftUI implements the same operations as a plain Swift type.

```text
event(name: String)
beginInterval(name: String, animation: Bool)
endInterval(name: String)
thermalState() -> Int
memoryFootprintMB() -> Int              // task_vm_info.phys_footprint / 1_048_576
launchString(name: String) -> String?   // UserDefaults.standard.string(forKey:)
launchFlag(name: String) -> Bool        // UserDefaults.standard.bool(forKey:)
stallMainThread(ms: Int)                // busy-wait on the main thread
```

For `-stall 1`, SwiftUI and React Native call `stallMainThread(50)`. Flutter instead busy-waits 50 ms in Dart on the UI isolate (that is Flutter's drawing path).

## Debug overlay (`-overlay 1` only)

A small caption-size box, bottom-left, showing `fps` (frames drawn in the last second, measured with the stack's own frame callback) and `mem` (MB from the shim). Never shown otherwise.

## Out of scope for release 1

Search, Favorites, Capture, SQLite, sign-in, push, widgets, Android.
