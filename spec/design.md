# Design spec (release 1)

Content is identical in all three apps. System chrome (navigation bar, tab bar, sheets, back gesture) is whatever each stack gives by default. Do not add a third-party "Liquid Glass" or Cupertino look-alike package.

## Colour tokens

| Token | Light | Dark |
| --- | --- | --- |
| `background` | `#FFFFFF` | `#000000` |
| `surface` (card) | `#F2F2F7` | `#1C1C1E` |
| `textPrimary` | `#000000` | `#FFFFFF` |
| `textSecondary` | `#6C6C70` | `#AEAEB2` |
| `separator` | `#C6C6C8` | `#38383A` |
| `accent` (liked heart, buttons) | `#FF2D55` | `#FF375F` |
| `detailBackground` | `#000000` | `#000000` |

Follow the system light/dark setting. No in-app toggle.

## Type scale

All text scales with Dynamic Type (iOS text size setting), up to the largest accessibility size, without clipping. Base sizes at the default setting:

| Style | Size / weight | Use |
| --- | --- | --- |
| `title` | 28 / bold | Screen titles inside content (Lab section headers) |
| `headline` | 17 / semibold | Author name on a card |
| `body` | 17 / regular | Alt text, Lab results |
| `subhead` | 15 / regular | Like count, credit line |
| `caption` | 12 / regular | Debug overlay, hints |

Use the system font.

## Spacing, sizes, radius

- 8 pt grid. Screen side margin 16. Gap between feed cards 16.
- Corner radius: card 12, image 12 (top corners of the card's image), palette swatch 8, buttons 10.
- Minimum tap target 44 × 44.

## Feed card

- Width: screen width minus 2 × 16.
- Image: full card width; height = width × (photo height ÷ photo width), with that ratio clamped to between 0.5625 (16:9) and 1.25 (4:5). Fill mode is aspect-fill, clipped.
- Footer row, height 56, padding 16 horizontal: author name (`headline`, one line, truncated) on the left; like button and like count (`subhead`) on the right.
- Like button: SF Symbol `heart` / `heart.fill` (map to the same glyph in each stack), 24 pt, inside a 44 × 44 target. Liked colour `accent`; not liked `textSecondary`. Liking adds 1 to the shown count.

## Icons (SF Symbols names; use the same glyph everywhere)

| Use | SF Symbol |
| --- | --- |
| Feed tab | `photo.on.rectangle` |
| Lab tab | `flask` |
| Like | `heart`, `heart.fill` |
| Close detail | `xmark` |

React Native and Flutter render these with the closest equivalent from their idiomatic icon set (Expo: `@expo/vector-icons` or `expo-symbols`; Flutter: `CupertinoIcons`). Record what you used in DEPENDENCIES.md.

## Animation and timing

| Thing | Value |
| --- | --- |
| Like pop | scale 1.0 → 1.3 → 1.0, 200 ms total |
| Image fade-in | opacity 0 → 1 over 150 ms once the image is decoded |
| Hero transition | the stack's default duration for its hero/zoom transition. Do not hand-tune it |

## Haptics

- Like (both liking and unliking): one light impact.

## Photo detail

- Background `detailBackground`. Image fit to screen width (aspect-fit), vertically centred.
- Close button top-left (`xmark`, 44 × 44), respecting the safe area.
- Under the image: author (`headline`, white), alt text (`body`, white at 80%), palette strip (5 swatches, 32 × 32, radius 8, gap 8), credit line `Photo by {author} on Pexels` (`subhead`) that opens `author_url` in the system browser.
- Pinch to zoom from 1× to 4×. Double-tap toggles 1× / 2×. Swipe down while at 1× dismisses when the drag passes 120 pt or the release velocity is above 800 pt/s; the image follows the finger and the background fades during the drag.
