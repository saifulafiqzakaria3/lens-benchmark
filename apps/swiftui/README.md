# Lens SwiftUI

The SwiftUI build of Lens for the benchmark. Spec: `spec/app-release1.md`, `spec/design.md`, `spec/api.md`.

## Requirements

- Xcode 27.2 (Swift 6.4.2, iOS 27.2 SDK). Deployment target iOS 18.0, iPhone only, portrait.
- XcodeGen 2.49.0 (`brew install xcodegen`). The `.xcodeproj` is generated from `project.yml` and is not committed.
- The mock server from `server/` running on port 8080 (`cd server && npm start`).

## Dependencies

One Swift package, Nuke 14.0.0 (products `Nuke` and `NukeUI`), pinned with `exactVersion` in `project.yml`. Xcode resolves it on the first build; `build.sh` clones it into `build/SourcePackages`. See `DEPENDENCIES.md`.

## Develop

```sh
cd apps/swiftui
xcodegen generate
open Lens.xcodeproj    # scheme "Lens", run on the "Lens SwiftUI" simulator
```

Launch arguments (Product > Scheme > Edit Scheme > Arguments, or `xcrun simctl launch`):

| Argument | Effect |
| --- | --- |
| `-baseURL http://192.168.1.10:8080` | Server base URL (default `http://localhost:8080`) |
| `-bench 1` | Shows `bench_status` top-left |
| `-stall 1` | Blocks the main thread 50 ms once a second while `feed_scroll` is open |
| `-overlay 1` | Debug overlay (fps, mem) bottom-left |

## build.sh

```sh
apps/swiftui/build.sh sim      # Release build for the iOS Simulator
apps/swiftui/build.sh device   # Release build for a real iPhone (automatic signing)
```

- Runs from any directory. Sources `../../local.env` when it exists.
- `LENS_BUNDLE_PREFIX` (default `dev.lens`) gives the bundle ID `<prefix>.swiftui`.
- `device` needs `LENS_TEAM_ID`; it passes `-allowProvisioningUpdates`, `CODE_SIGN_STYLE=Automatic` and `DEVELOPMENT_TEAM`.
- `sim` builds with `CODE_SIGNING_ALLOWED=NO` (no team needed).
- xcodebuild output goes to `build/xcodebuild-<mode>.log`; on failure the errors are printed to stderr.
- The last stdout line is `APP_PATH=<absolute path to Lens.app>`.

Install and run on the simulator:

```sh
APP=$(apps/swiftui/build.sh sim | tail -1 | cut -d= -f2-)
xcrun simctl install "Lens SwiftUI" "$APP"
xcrun simctl launch "Lens SwiftUI" dev.lens.swiftui -bench 1
```

## Layout

| Path | Contents |
| --- | --- |
| `Lens/LensApp.swift` | App entry, `TabView`, bench status and debug overlay |
| `Lens/Bench/` | Bench shim (`OSSignposter`, thermal, memory, launch args, stall), `bench_status`, debug overlay |
| `Lens/Design/Tokens.swift` | Colour tokens, type scale, sizes |
| `Lens/Feed/` | Photo model, API client, Nuke pipeline config, `FeedStore`, feed `List`, card |
| `Lens/Detail/` | Photo detail: zoom transition, pinch/double-tap zoom, swipe-down dismiss, palette, credit |
| `Lens/Lab/` | Core Image filter, sort, WebSocket + Swift Charts live chart |

The Lab image `assets/lab/lab-12mp.jpg` is referenced from `project.yml` and copied byte-for-byte into the app bundle by the Resources build phase.

## Development check (not a benchmark)

`LensUITests/IdentifierTests.swift` checks every accessibility identifier from the spec, double-tap zoom, swipe-down dismiss, likes surviving pull to refresh, and the background sort checksum. It needs the server on `localhost:8080`:

```sh
xcodegen generate
xcodebuild test -project Lens.xcodeproj -scheme LensUITests \
  -destination 'platform=iOS Simulator,name=Lens SwiftUI'
```
