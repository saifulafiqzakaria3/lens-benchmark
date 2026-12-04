# Lens mock server

The one local service every Lens app talks to. Contract: [`../spec/api.md`](../spec/api.md).
Node 26, plain JavaScript ES modules, dependencies `ws` and `sharp` (exact versions in `package-lock.json`).

## Commands

```sh
cd server
npm install
npm run fixtures:synthetic      # 1,200 deterministic placeholder photos, ~75 s on 12 cores
npm start                       # http://0.0.0.0:8080, profile none
npm start -- --profile 3g       # none | 4g | 3g  (+0 / +50 / +300 ms on every HTTP response)
PORT=9090 npm start             # other port
npm test                        # node:test against an in-process server (needs fixtures)
npm run fixtures:pexels         # real snapshot, needs PEXELS_API_KEY (see below)
```

Run it in the background for the app agents:

```sh
nohup npm start > /tmp/lens-server.log 2>&1 &
curl http://localhost:8080/health
```

Each HTTP request logs one line: method, path, status, time in ms.

## Endpoints

| Method and path | Returns |
| --- | --- |
| `GET /health` | `{"ok":true,"photos":1200,"profile":"none"}` |
| `GET /feed?page=1&size=30` | `{"page","size","total","has_more","photos":[…]}`. `size` default 30, max 80. A page past the end returns `photos: []`, `has_more: false`. Bad `page`/`size` → 400 |
| `GET /photos/{id}` | one photo record, or 404 `{"error":"not_found"}` |
| `GET /images/{thumb\|feed\|full}/{id}.jpg` | JPEG (400 / 1080 / 3000 px wide), `ETag`, `Cache-Control: public, max-age=31536000, immutable`; `If-None-Match` → 304 |
| `WS /ticks` | 60 text frames/s `{"seq","t","v"}`, `seq` from 0, `v` in [0,1] from a seeded smooth random walk (same sequence on every connection). Drift-corrected: 30 s gives 1800 frames ±1 |
| `GET /search?q=&color=&orientation=` | `{"photos":[…]}`. Case-insensitive substring on `alt`/`author`, exact `color_bucket` and `orientation`. Fixed 120 ms delay plus the profile |

The server re-reads `fixtures/photos.json` when it changes and serves whatever images exist on disk (missing ones are 404), so it is usable while fixtures are still being generated.

## Profiles

Server-side delay added before every HTTP response (including 304s and 404s), never to WebSocket frames: `none` 0 ms, `4g` 50 ms, `3g` 300 ms.

## Fixtures

- **Synthetic** (`npm run fixtures:synthetic`): seeded PRNG, identical output every run. Writes `fixtures/photos.json` first (about 370 KB, may be committed), then the images for feed pages 1–3, then the rest, into `fixtures/images/{thumb,feed,full}/{id}.jpg`. Images are gradients plus a soft pattern plus gaussian noise at JPEG quality 82, so file sizes and decode cost resemble photos (full ≈ 2–2.5 MB, feed ≈ 300 KB, thumb ≈ 45 KB). Existing image files are kept; `-- --force` re-renders them.
- **Pexels** (`npm run fixtures:pexels`): reads `PEXELS_API_KEY` from the environment or `../local.env`. Lists 1,200 photos with a fixed set of search queries (80 per page, about 15 requests), downloads each original once, writes the three sizes with sharp, computes the same derived fields, and writes `fixtures/photos.json` plus `fixtures/photo-ids.json` (id, photographer, url — the only Pexels file that may be committed). When `photo-ids.json` exists the run replays those ids in that order (ids the queries no longer return are fetched one by one); `-- --refresh` takes a new snapshot. Retries with backoff on 429 and 5xx. Running the synthetic generator afterwards overwrites `photos.json`.

**Images are never committed** (`server/fixtures/images/` is git-ignored; hosting Pexels files may count as redistribution).

Derived fields: `avg_color` is the mean of a 64 px wide copy; `palette` is 5-colour k-means on that copy, sorted dark to light; `color_bucket` comes from the average colour's hue, saturation and lightness; `likes` is `id % 5000`.

## Using a real iPhone

The server listens on all interfaces. Put the iPhone on the same Wi-Fi as the laptop, find the laptop's LAN IP and pass it to the app as a launch argument:

```sh
ipconfig getifaddr en0          # e.g. 192.168.1.20
# app launch argument:
-baseURL http://192.168.1.20:8080
```

Check from the phone's browser that `http://<laptop LAN IP>:8080/health` answers. If it does not, allow incoming connections for `node` in macOS firewall settings. Accept the iOS local-network prompt on each app's first launch.
