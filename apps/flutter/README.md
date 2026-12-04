# Lens (Flutter)

The Flutter version of Lens, release 1 (Feed, Photo detail, Lab). Spec: `../../spec/app-release1.md`, `../../spec/design.md`, `../../spec/api.md`.

- Display name **Lens Flutter**, bundle ID `$LENS_BUNDLE_PREFIX.flutter` (default `dev.lens.flutter`).
- Flutter 3.50.1 stable, Dart 3.14.0, Impeller (the iOS default). iOS 18 minimum, iPhone only, portrait only.
- Plugins are linked with Swift Package Manager (Flutter's default in 3.50; there is no Podfile).
- The only native code is the bench shim, a local Flutter plugin in Swift: `packages/bench_shim/ios/bench_shim/Sources/bench_shim/BenchShimPlugin.swift`.

## Layout

| Path | What |
| --- | --- |
| `lib/main.dart` | App, go_router `StatefulShellRoute` with `CupertinoTabBar`, bench overlays |
| `lib/feed.dart` | Feed (`ListView.builder`), cards, like button, `feed_scroll` signpost |
| `lib/detail.dart` | Photo detail: `Hero`, `InteractiveViewer` zoom, swipe-down dismiss, palette, credit |
| `lib/lab.dart` | Lab: GPU filter, sort (UI isolate and `Isolate.run`), fl_chart live chart |
| `lib/data.dart` | Photo model, dio client, Riverpod feed and likes state |
| `lib/bench.dart` | Launch arguments, `bench_status`, debug overlay, scroll signpost and `-stall` |
| `lib/theme.dart` | Design tokens |
| `packages/bench_shim/` | Bench shim plugin (Dart `MethodChannel` + Swift) |

## Install dependencies

```bash
cd apps/flutter
flutter pub get --enforce-lockfile
```

The Lab image is copied from `../../assets/lab/lab-12mp.jpg` into `assets/lab/` by `build.sh` (byte-for-byte). For `flutter run` without `build.sh`, copy it once:

```bash
mkdir -p assets/lab && cp ../../assets/lab/lab-12mp.jpg assets/lab/
```

## Run in development

Start the mock server first (`cd ../../server && npm start`), then:

```bash
flutter run -d 430A5F6F-397A-4396-9DC1-C5634860C302   # the "Lens Flutter" simulator
```

Launch arguments (`-baseURL`, `-bench 1`, `-stall 1`, `-overlay 1`) are read from `UserDefaults` by the shim, so pass them with `simctl`:

```bash
xcrun simctl launch <udid> dev.lens.flutter -bench 1 -overlay 1
```

## build.sh

```bash
./build.sh sim      # simulator build, last line APP_PATH=…/build/ios/iphonesimulator/Runner.app
./build.sh device   # Release build for an iPhone, signed with LENS_TEAM_ID
```

Both read `LENS_BUNDLE_PREFIX` (default `dev.lens`) and `LENS_TEAM_ID` from the environment and source `../../local.env` if it exists. They write `ios/Flutter/Lens.xcconfig` (git-ignored), which the Debug and Release xcconfigs include.

**Simulator builds are debug builds.** Flutter 3.50.1 cannot build release or profile (AOT) Dart for the iOS Simulator: `flutter build ios --simulator --profile` stops with "Profile mode is not supported for simulators", and an `xcodebuild -configuration Release -sdk iphonesimulator` build stops in Flutter's assemble step with "release/profile builds are only supported for physical devices". So `build.sh sim` runs `flutter build ios --simulator --debug` (JIT Dart, asserts on) and `bench_status` reports `mode=debug`. Release is device-only.

`build.sh device` runs `flutter build ios --release --no-codesign` (AOT, generates the Xcode config) and then `xcodebuild -configuration Release -sdk iphoneos -allowProvisioningUpdates` with automatic signing and `DEVELOPMENT_TEAM=$LENS_TEAM_ID`. The app lands in `build/ios/device-derived/Build/Products/Release-iphoneos/Runner.app`.

Install and launch on the simulator:

```bash
APP=$(./build.sh sim | tail -1 | cut -d= -f2)
xcrun simctl install <udid> "$APP"
xcrun simctl launch <udid> dev.lens.flutter -bench 1
```

## Tests

`flutter test` checks the sort checksum (`1310 / 2146139053 / 4294962121`) and that the tab and like-button accessibility identifiers survive as semantics nodes.
