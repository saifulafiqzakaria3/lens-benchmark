# Lens RN dependencies (release 1)

Exact versions resolved in `package-lock.json` on 4 Dec 2026 and pinned (no ranges) in `package.json`. Installed with `npx expo install`, which picks the SDK 58 compatible version.

## Framework

| Package | Version | Notes |
| --- | --- | --- |
| expo | 58.1.1 | SDK 58, `create-expo-app` default template (`default@sdk-58`), TypeScript |
| react-native | 0.88.1 | New Architecture (default, cannot be turned off in SDK 58) and Hermes |
| react | 19.3.0 | |
| typescript (dev) | 6.0.3 | |
| @types/react (dev) | 19.3.3 | |

## Libraries named in the build prompt

| Package | Version | Repo | Used for |
| --- | --- | --- | --- |
| expo-router | 58.0.34 | expo/expo | Navigation, `NativeTabs` (native tabs) and the root native stack |
| @shopify/flash-list | 2.3.3 | github.com/Shopify/flash-list | Feed list |
| expo-image | 58.0.19 | expo/expo | Feed and detail images, memory + disk cache |
| react-native-reanimated | 4.7.1 | github.com/software-mansion/react-native-reanimated | Hero overlay animation, like pop, zoom and dismiss. Shared element transitions were tried (static flag `ENABLE_SHARED_ELEMENT_TRANSITIONS`) and did not animate, so the flag was removed again and the hero is an overlay animation (see the journal) |
| react-native-gesture-handler | 3.3.0 | github.com/software-mansion/react-native-gesture-handler | Pinch, pan, double tap in detail |
| zustand | 5.1.0 | github.com/pmndrs/zustand | Liked ids, last seen card index, photo records by id |
| @tanstack/react-query | 5.108.4 | github.com/TanStack/query | Feed paging (`useInfiniteQuery`) over `fetch` |
| @shopify/react-native-skia | 2.14.0 | github.com/Shopify/react-native-skia (the Shopify repo, not a fork) | Lab filter on a 4000 × 3000 GPU offscreen surface |
| victory-native | 42.0.1 | github.com/FormidableLabs/victory-native-xl | Lab live chart (Skia based). **Not the latest (44.0.0):** 43.0.0 and later depend on `react-native-skia`, the wcandillon fork (github.com/wcandillon/react-native-skia, 2.15.x), instead of `@shopify/react-native-skia`. Installing 44 linked both Skias and the app crashed at launch (fork's `SkiaGraphiteView` registered but not compiled). 42.0.1 uses `@shopify/react-native-skia`, so the app has one Skia |
| react-native-worklets | 0.13.0 | github.com/software-mansion/react-native-reanimated (packages/react-native-worklets) | Background sort on a separate worklet runtime |
| expo-haptics | 58.0.8 | expo/expo | Light impact on like |

Note: PLAN.md mentions Reanimated 4.8. Expo SDK 58 pins Reanimated 4.7.1 with worklets 0.13.0; `npx expo install` resolves those and `expo-doctor` passes, so 4.7.1 is what is used.

## Template and supporting packages (kept from `create-expo-app`, required by Expo Router or the template)

| Package | Version |
| --- | --- |
| expo-constants | 58.0.16 |
| expo-font | 58.0.12 |
| expo-linking | 58.0.17 |
| expo-splash-screen | 58.0.15 |
| expo-status-bar | 58.0.5 |
| expo-system-ui | 58.0.7 |
| expo-symbols | 58.0.5 |
| react-native-safe-area-context | 5.11.1 |
| react-native-screens | 4.30.1 |

Removed from the template: `@expo/ui`, `expo-glass-effect`, `expo-device`, `expo-web-browser`, `react-dom`, `react-native-web` (unused; iOS only).

## Icons

`expo-symbols` (`SymbolView`) renders the real SF Symbols, so the glyphs are identical to SwiftUI: `heart`, `heart.fill`, `xmark`. The tab icons use the `sf` prop of Expo Router `NativeTabs.Trigger.Icon`: `photo.on.rectangle`, `flask`. No `@expo/vector-icons`.

## Native code

`modules/lens-bench` (local Expo module, Swift, created with `npx create-expo-module --local`): the bench shim only.

## Cache-size settings

- **expo-image: set.** `Image.configureCache({ maxDiskSize: 100 MB, maxMemoryCost: 50 MB })` at app start (`src/app/_layout.tsx`). On iOS this sets `SDImageCache.shared.config.maxDiskSize` and `maxMemoryCost`; SDWebImage counts memory cost as decoded bitmap bytes. The disk limit is enforced by SDWebImage's periodic expiry pass (on background / app termination), not on every write.
- **Display-size decode:** expo-image `allowDownscaling` (default true, set explicitly on feed cards) makes SDWebImage downsample to the view's pixel size on iOS.
