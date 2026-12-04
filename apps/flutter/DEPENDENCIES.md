# Dependencies (Flutter, release 1)

Resolved 4 Dec 2026. Exact versions are pinned in `pubspec.yaml` and locked in `pubspec.lock`.

## Toolchain

| Tool | Version |
| --- | --- |
| Flutter | 3.50.1 stable (framework ae9b586f34, engine 51379e6df4) |
| Dart | 3.14.0 |
| Renderer | Impeller (iOS default; not overridden) |
| Xcode | 27.2, iOS 27.2 simulator SDK |
| Plugin linking | Swift Package Manager (Flutter 3.50 default; no Podfile, CocoaPods not used) |

## Direct packages

| Package | Version | Why |
| --- | --- | --- |
| `material_ui` | 1.12.0 | Material library (in Flutter 3.50 Material ships as this package; `flutter create` adds it). `MaterialApp.router`, `Scaffold`, `AppBar`, `RefreshIndicator.adaptive`, `FilledButton` |
| `cupertino_ui` | 1.1.7 | Cupertino library (separate package in 3.50). `CupertinoTabBar` and `CupertinoIcons` |
| `cupertino_icons` | 1.0.9 | Icon font for `CupertinoIcons` (added by `flutter create`) |
| `flutter_riverpod` | 3.5.0 | State (named in the build prompt). Brings `riverpod` 3.5.0 |
| `go_router` | 18.1.5 | Navigation, `StatefulShellRoute.indexedStack` (named) |
| `dio` | 5.11.1 | Networking (named) |
| `cached_network_image` | 4.1.1 | Image loading and cache (named). Brings `flutter_cache_manager` 3.5.0, `octo_image` 2.3.0, `sqflite_darwin` 2.4.6, `path_provider_foundation` 2.6.0 |
| `fl_chart` | 1.3.2 | Live chart (named) |
| `url_launcher` | 6.3.3 | **Not named in the prompt.** Opening `author_url` in the system browser (design.md, Photo detail credit line) needs either this package or native code, and native code beyond the bench shim is not allowed. Brings `url_launcher_ios` 6.4.2 |
| `bench_shim` | 0.0.1 (local, `packages/bench_shim`) | The bench shim plugin (Swift, 100 lines) |

Dev only: `flutter_test` (SDK), `flutter_lints` 6.0.0.

Not used: `web_socket_channel`. The Lab live chart uses `dart:io` `WebSocket` from the Dart SDK, so no extra package was needed.

## Icons

`CupertinoIcons` from `cupertino_ui` 1.1.7 (font from `cupertino_icons` 1.0.9):

| SF Symbol | CupertinoIcons |
| --- | --- |
| `photo.on.rectangle` | `CupertinoIcons.photo_on_rectangle` |
| `flask` | `CupertinoIcons.lab_flask` |
| `heart` / `heart.fill` | `CupertinoIcons.heart` / `CupertinoIcons.heart_fill` |
| `xmark` | `CupertinoIcons.xmark` |

## Cache settings

| Cache | Spec | What the app does |
| --- | --- | --- |
| Memory (decoded images) | 50 MB | Set: `PaintingBinding.instance.imageCache.maximumSizeBytes = 50 MB` (Flutter's default is 100 MB, 1000 images). cached_network_image decodes through Flutter's `ImageCache`, so this is its memory cache |
| Disk | 100 MB | **Cannot be set.** `flutter_cache_manager` 3.5.0 (used by cached_network_image) has no byte limit; its `Config` only takes `maxNrOfCacheObjects` (default 200 files) and `stalePeriod` (default 30 days). The app keeps the library default (`DefaultCacheManager`, 200 objects, 30 days) rather than guessing an object count that approximates 100 MB |

Display-size decode: feed images pass `memCacheWidth` (or `memCacheHeight` for photos wider than the card box) = card points × device pixel ratio, so cached_network_image decodes through `ResizeImage` at display size. Only the constraining dimension is passed, so the aspect ratio is kept and `BoxFit.cover` crops instead of stretching.
