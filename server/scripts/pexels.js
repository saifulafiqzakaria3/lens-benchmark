// npm run fixtures:pexels [-- --refresh]
// Real snapshot from the Pexels API (https://www.pexels.com/api/documentation/).
//
// 1. Listing: runs a fixed list of search queries (80 per page) until 1,200 unique photos,
//    about 15 API requests. If fixtures/photo-ids.json exists (committed), its ids and order
//    are the target: photos not returned by the queries are fetched one by one with
//    GET /v1/photos/:id. --refresh ignores photo-ids.json and takes a new snapshot.
// 2. Downloads each original once, writes thumb/feed/full JPEGs with sharp, computes the
//    derived fields, then writes fixtures/photos.json and fixtures/photo-ids.json.
// Images already on disk are reused, so an interrupted run can be resumed.
// Needs PEXELS_API_KEY in the environment or in ../local.env.
import fs from 'node:fs';
import path from 'node:path';
import sharp from 'sharp';
import { deriveColors, orientationOf, likesFor } from '../lib/colors.js';
import { SERVER_DIR, FIXTURES_DIR, IMAGES_DIR, SIZES, JPEG_QUALITY, imagePath, writePhotosJson, writeFileAtomic } from '../lib/paths.js';

const API = 'https://api.pexels.com/v1';
const TARGET = 1200;
const PER_PAGE = 80;
const DOWNLOAD_CONCURRENCY = 6;
const IDS_FILE = path.join(FIXTURES_DIR, 'photo-ids.json');
// Fixed, varied queries so colour buckets and orientations are mixed.
const QUERIES = ['landscape', 'city', 'ocean', 'forest', 'mountains', 'portrait', 'food', 'architecture', 'flowers', 'animals', 'desert', 'night', 'street', 'autumn', 'snow', 'beach', 'interior', 'abstract', 'sunset', 'travel'];

function apiKey() {
  if (process.env.PEXELS_API_KEY) return process.env.PEXELS_API_KEY.trim();
  const envFile = path.resolve(SERVER_DIR, '..', 'local.env');
  if (fs.existsSync(envFile)) {
    for (const line of fs.readFileSync(envFile, 'utf8').split('\n')) {
      const m = line.match(/^\s*(?:export\s+)?PEXELS_API_KEY\s*=\s*["']?([^"'\s#]*)/);
      if (m && m[1]) return m[1];
    }
  }
  return null;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// fetch with polite retry: honours 429 (Retry-After or X-Ratelimit-Reset), backs off on 5xx/network errors.
async function fetchRetry(url, init = {}, what = url, attempts = 6) {
  let wait = 2000;
  for (let i = 1; ; i++) {
    let res;
    try {
      res = await fetch(url, init);
    } catch (e) {
      if (i >= attempts) throw new Error(`${what}: ${e.message}`);
      console.warn(`${what}: ${e.message}, retry in ${wait / 1000}s`);
      await sleep(wait); wait *= 2; continue;
    }
    if (res.ok) return res;
    if (res.status === 401 || res.status === 403) throw new Error(`${what}: HTTP ${res.status} (check PEXELS_API_KEY)`);
    if (res.status === 404) return res;
    if ((res.status === 429 || res.status >= 500) && i < attempts) {
      // Pexels sends X-Ratelimit-* only on 2xx (Reset is the monthly rollover), so a 429
      // gets Retry-After if present, else a long exponential backoff (30 s, 60 s, ... max 5 min).
      let ms = wait;
      const retryAfter = Number(res.headers.get('retry-after'));
      if (res.status === 429) ms = retryAfter > 0 ? retryAfter * 1000 : 30000 * 2 ** (i - 1);
      ms = Math.min(ms, 5 * 60 * 1000);
      console.warn(`${what}: HTTP ${res.status}, retry in ${Math.round(ms / 1000)}s`);
      await res.body?.cancel();
      await sleep(ms); wait *= 2; continue;
    }
    throw new Error(`${what}: HTTP ${res.status} ${await res.text().catch(() => '')}`.trim());
  }
}

let lastRemaining = null;
async function api(key, pathAndQuery) {
  const res = await fetchRetry(`${API}${pathAndQuery}`, { headers: { Authorization: key } }, `GET ${pathAndQuery}`);
  const rem = res.headers.get('x-ratelimit-remaining');
  if (rem !== null) lastRemaining = Number(rem);
  if (res.status === 404) return null;
  await sleep(250); // be polite between API calls
  return res.json();
}

async function listPhotos(key, wantIds) {
  const found = new Map();
  const want = wantIds ? new Set(wantIds) : null;
  let requests = 0;
  const enough = () => (want ? [...want].every((id) => found.has(id)) : found.size >= TARGET);
  outer: for (let page = 1; page <= 3; page++) {
    for (const q of QUERIES) {
      if (enough()) break outer;
      const body = await api(key, `/search?query=${encodeURIComponent(q)}&per_page=${PER_PAGE}&page=${page}`);
      requests++;
      for (const p of body?.photos ?? []) {
        if (found.has(p.id)) continue;
        if (want && !want.has(p.id)) continue;
        if (!want && found.size >= TARGET) break;
        found.set(p.id, p);
      }
      console.log(`search "${q}" page ${page}: ${found.size} photos (${requests} requests, rate limit remaining ${lastRemaining ?? '?'})`);
      if (want && requests >= QUERIES.length) break outer; // one pass, then fetch the rest by id
    }
  }
  if (want) {
    const missing = wantIds.filter((id) => !found.has(id));
    if (missing.length) console.log(`fetching ${missing.length} photos by id (1 request each)`);
    for (const id of missing) {
      const p = await api(key, `/photos/${id}`);
      if (p) found.set(id, p); else console.warn(`photo ${id} no longer exists on Pexels, skipped`);
    }
    return wantIds.filter((id) => found.has(id)).map((id) => found.get(id));
  }
  return [...found.values()];
}

function altFor(p) {
  if (p.alt && p.alt.trim()) return p.alt.trim();
  // Fall back to the slug in the page URL: https://www.pexels.com/photo/brown-rocks-123/
  const m = (p.url || '').match(/\/photo\/(.+)-\d+\/?$/);
  return m ? m[1].replace(/-/g, ' ').replace(/^./, (c) => c.toUpperCase()) : 'Photo';
}

async function processPhoto(p) {
  const files = Object.keys(SIZES).map((s) => imagePath(s, p.id));
  let base;
  if (files.every((f) => fs.existsSync(f))) {
    base = sharp(imagePath('full', p.id));
  } else {
    const res = await fetchRetry(p.src.original, {}, `download ${p.id}`);
    if (res.status === 404) throw new Error(`original for ${p.id} not found`);
    const original = Buffer.from(await res.arrayBuffer());
    base = sharp(original, { limitInputPixels: false }).rotate().toColourspace('srgb');
    for (const [size, width] of Object.entries(SIZES)) {
      const jpeg = await base.clone().resize({ width }).jpeg({ quality: JPEG_QUALITY }).toBuffer();
      await writeFileAtomic(imagePath(size, p.id), jpeg);
    }
    base = sharp(imagePath('full', p.id));
  }
  const meta = await base.metadata();
  const { data } = await base.clone().resize({ width: 64 }).removeAlpha().raw().toBuffer({ resolveWithObject: true });
  return {
    id: p.id,
    author: p.photographer,
    author_url: p.photographer_url,
    alt: altFor(p),
    width: meta.width,
    height: meta.height,
    orientation: orientationOf(meta.width, meta.height),
    ...deriveColors(data),
    likes: likesFor(p.id),
  };
}

async function main() {
  const key = apiKey();
  if (!key) {
    console.error('PEXELS_API_KEY is not set. Export it or put PEXELS_API_KEY=... in ../local.env (see local.env.example).');
    process.exit(1);
  }
  const refresh = process.argv.includes('--refresh');
  const t0 = performance.now();
  let wantIds = null;
  if (!refresh && fs.existsSync(IDS_FILE)) {
    wantIds = JSON.parse(fs.readFileSync(IDS_FILE, 'utf8')).map((e) => e.id);
    console.log(`replaying ${wantIds.length} ids from ${path.relative(SERVER_DIR, IDS_FILE)} (use --refresh for a new snapshot)`);
  }
  const listed = await listPhotos(key, wantIds);
  console.log(`listed ${listed.length} photos`);

  for (const size of Object.keys(SIZES)) fs.mkdirSync(path.join(IMAGES_DIR, size), { recursive: true });
  const records = new Array(listed.length);
  let next = 0, done = 0, failed = 0;
  await Promise.all(Array.from({ length: DOWNLOAD_CONCURRENCY }, async () => {
    while (next < listed.length) {
      const i = next++;
      try {
        records[i] = await processPhoto(listed[i]);
      } catch (e) {
        failed++;
        console.error(`photo ${listed[i].id} failed: ${e.message}`);
      }
      if (++done % 50 === 0) console.log(`${done}/${listed.length} photos (${((performance.now() - t0) / 1000).toFixed(0)} s)`);
    }
  }));

  const ok = records.filter(Boolean);
  writePhotosJson(ok);
  const ids = listed.filter((_, i) => records[i]).map((p) => ({ id: p.id, photographer: p.photographer, url: p.url }));
  fs.writeFileSync(IDS_FILE, '[\n' + ids.map((e) => JSON.stringify(e)).join(',\n') + '\n]\n');
  console.log(`done: ${ok.length} photos, ${failed} failed, ${((performance.now() - t0) / 1000).toFixed(0)} s`);
  if (ok.length < TARGET) console.warn(`warning: fewer than ${TARGET} photos; /feed total will be ${ok.length}`);
  if (failed) process.exitCode = 1;
}

main().catch((e) => { console.error(e.message); process.exit(1); });
