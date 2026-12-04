# Dependencies: Lens SwiftUI

## Third-party packages (direct)

| Package | Products used | Exact version | Source | Via |
| --- | --- | --- | --- | --- |
| Nuke | `Nuke`, `NukeUI` (`LazyImage`) | 14.0.0 (released 22 Nov 2026) | https://github.com/kean/Nuke | Swift Package Manager, `exactVersion: 14.0.0` in `project.yml` |

Nuke has no transitive dependencies. No other third-party code is used.

Version note: 14.0.0 is the latest stable release on 4 Dec 2026 and requires Swift 6.4 / Xcode 27, which matches the build Mac. 13.2.3 was the latest 13.x.

## Apple frameworks used

SwiftUI, Observation, Charts (Swift Charts), Core Image (Metal-backed `CIContext`), Metal, ImageIO, QuartzCore (`CADisplayLink`), os (`OSSignposter`), Synchronization (`Mutex`), Foundation (`URLSession` async/await and `URLSessionWebSocketTask`).

## Icons

SF Symbols, by the exact names in `spec/design.md`: `photo.on.rectangle` (Feed tab), `flask` (Lab tab), `heart` / `heart.fill` (like), `xmark` (close). No icon package.

## Image cache settings

Both limits from the spec are applied; Nuke exposes both.

| Cache | Setting | Value |
| --- | --- | --- |
| Disk | `ImagePipeline.Configuration.withDataCache(name: "dev.lens.swiftui.images", sizeLimit:)` (Nuke `DataCache`, stores original downloaded data; `URLCache` disabled) | 100 MB |
| Memory | `ImageCache(costLimit:)` (decoded images, cost = bitmap bytes) | 50 MB |

Caveat: Nuke's `DataCache` trims lazily (in the background, down to 70 % of the limit once it is exceeded), so the disk cache can briefly exceed 100 MB.
