# Mock server API (release 1)

One local Node service in `server/`. Every app talks only to it. Never benchmark against live Pexels.

- **Base URL:** `http://localhost:8080` by default. Apps read an override from the launch argument `-baseURL <url>` (used on the real iPhone, where the laptop's LAN IP replaces localhost).
- **Start:** `cd server && npm start` (port 8080). `npm start -- --profile 3g` adds latency (see below).
- **Health:** `GET /health` → `200 {"ok":true,"photos":1200,"profile":"none"}`.
- **Plain HTTP.** Apps must allow it for local networking only (iOS: `NSAppTransportSecurity` → `NSAllowsLocalNetworking = YES`, plus `NSLocalNetworkUsageDescription`). No other ATS exceptions.

## Photo record

Every endpoint that returns photos returns this exact JSON shape.

```json
{
  "id": 2014422,
  "author": "Jane Doe",
  "author_url": "https://www.pexels.com/@jane-doe",
  "alt": "Brown rocks beside the sea at sunset",
  "width": 3000,
  "height": 4500,
  "orientation": "portrait",
  "avg_color": "#7A6B5C",
  "palette": ["#2B2420", "#5E4F44", "#8C7A69", "#B9A794", "#E4D6C4"],
  "color_bucket": "brown",
  "likes": 1834
}
```

- `width`/`height` are the **full** image size in pixels. Use them for the aspect ratio.
- `orientation`: `landscape` | `portrait` | `square`.
- `avg_color` and `palette` are `#RRGGBB` strings. `palette` always has 5 entries, dark to light.
- `color_bucket`: one of `red orange yellow green turquoise blue violet pink brown black gray white`.
- `likes`: fixed integer derived from the id. Liking a photo is local state only; there is no POST.

## Endpoints

| Method and path | Returns | Notes |
| --- | --- | --- |
| `GET /feed?page=1&size=30` | `{"page":1,"size":30,"total":1200,"has_more":true,"photos":[…]}` | Fixed order. `page` starts at 1. `size` defaults to 30, max 80 |
| `GET /photos/{id}` | one photo record | 404 `{"error":"not_found"}` if unknown |
| `GET /images/{size}/{id}.jpg` | JPEG bytes | `size` is `thumb` (400 px wide), `feed` (1080 px wide) or `full` (3000 px wide). `Cache-Control: public, max-age=31536000, immutable` and an `ETag` |
| `WS /ticks` | text frames `{"seq":0,"t":1733290000123,"v":0.4821}` | 60 frames per second from connect, `seq` from 0, `v` in [0, 1] from a seeded smooth random walk. Runs until the client closes |
| `GET /search?q=&color=&orientation=` | `{"photos":[…]}` | Release 2. Fixed 120 ms delay plus the profile delay |

## Network profiles

Server-side only; apps do nothing. Added to every HTTP response (not to WebSocket frames): `none` 0 ms, `4g` 50 ms, `3g` 300 ms.

## Fixtures

- `npm run fixtures:synthetic` builds 1,200 deterministic placeholder photos (gradients plus noise, real JPEG sizes) so development needs no API key.
- `npm run fixtures:pexels` downloads the real snapshot. It needs `PEXELS_API_KEY` in the environment and is run by the owner. Images are never committed.
