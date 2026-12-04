# Server, release 1

- Start: Fri Dec 4 15:15:57 +08 2026
- Server first up on 8080 (synthetic photos.json + pages 1–3 images): 15:19:26
- End: Fri Dec 4 15:22:14 +08 2026

## What was built

`server/`: Node 26 ES modules, `ws` 8.23.1 + `sharp` 0.35.6 (exact). `src/server.js` (all endpoints, profiles, request log), `lib/` (colour derivations, synthetic renderer, paths), `scripts/synthetic.js` (worker pool), `scripts/pexels.js`, `test/server.test.js` (8 tests, all pass), `README.md`.

## Measurements

- Synthetic fixtures: photos.json in ~6 s, first 3 feed pages after 15 s, all 3,600 images in 73.8 s on 12 workers. 364 KB photos.json; images 1.9 GB (full ≈ 0.9–2.5 MB each).
- Deterministic: second run gave identical photos.json md5 and identical bytes for a re-rendered full image.
- WS /ticks over 30 s against the running server: 1801 frames, 0 seq gaps.

## Errors hit and fixes

- First k-means version took 13 s for 1,200 records (array destructuring in the inner loop); rewrote on typed arrays, ~3 s.
- `node --test test/` failed on Node 26 (treated the directory as a module); changed the script to `node --test test/*.test.js`.
- Pexels docs say `X-Ratelimit-Reset` is the monthly rollover and the rate headers come only on 2xx, so the 429 handler uses Retry-After or a 30 s → 5 min exponential backoff, not the reset time.

## Untested

- `npm run fixtures:pexels` was never run (no API key here; running it was also blocked by the session's permission check). Only syntax-checked and written against the Pexels API docs. Its replay path (photo-ids.json present, missing ids fetched one by one) is also untested.
- Colour buckets for synthetic data skew to gray/green (no black/white); fine for development, not representative of the real snapshot.
