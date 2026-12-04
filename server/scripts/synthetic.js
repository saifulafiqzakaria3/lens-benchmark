// npm run fixtures:synthetic [-- --force]
// Deterministic synthetic fixtures: 1,200 photo records + thumb/feed/full JPEGs.
// photos.json is written first, then the images for feed pages 1-3, then the rest.
// Existing images are kept (output is deterministic) unless --force is passed.
import { Worker, isMainThread, parentPort } from 'node:worker_threads';
import fs from 'node:fs';
import os from 'node:os';
import { fileURLToPath } from 'node:url';
import sharp from 'sharp';
import { mulberry32, renderRaw } from '../lib/synthetic-image.js';
import { deriveColors, orientationOf, likesFor } from '../lib/colors.js';
import { PHOTOS_JSON, IMAGES_DIR, SIZES, JPEG_QUALITY, imagePath, writePhotosJson, writeFileAtomic } from '../lib/paths.js';

const COUNT = 1200;
const SEED = 20261204;

const FIRST = ['Ava', 'Liam', 'Maya', 'Noah', 'Sofia', 'Ethan', 'Aisha', 'Lucas', 'Hana', 'Mateo', 'Chloe', 'Arjun', 'Elena', 'Kenji', 'Zara', 'Omar', 'Ingrid', 'Diego', 'Mei', 'Tomas', 'Leila', 'Felix', 'Nadia', 'Rafael', 'Yuki', 'Amara', 'Jonas', 'Priya', 'Hugo', 'Lina'];
const LAST = ['Andersen', 'Okafor', 'Rossi', 'Tanaka', 'Silva', 'Novak', 'Haddad', 'Kowalski', 'Moreau', 'Nguyen', 'Fischer', 'Ramos', 'Ibrahim', 'Larsen', 'Costa', 'Mehta', 'Becker', 'Duarte', 'Sato', 'Petrov', 'Walsh', 'Lindqvist', 'Mendes', 'Abara', 'Kim', 'Ortega', 'Hartley', 'Rahman', 'Vidal', 'Brooks'];
const ADJ = ['Brown', 'Quiet', 'Golden', 'Misty', 'Snowy', 'Green', 'Rocky', 'Calm', 'Old', 'Bright', 'Dark', 'Sunlit', 'Empty', 'Colorful', 'Wooden', 'Tall', 'Narrow', 'Frozen', 'Blue', 'Wild'];
const SUBJECT = ['rocks', 'mountains', 'trees', 'street', 'beach', 'bridge', 'lake', 'flowers', 'building', 'forest path', 'harbor', 'desert dunes', 'river', 'city skyline', 'field', 'waterfall', 'cafe table', 'staircase', 'boats', 'cliffs'];
const PLACE = ['beside the sea', 'under a cloudy sky', 'in the morning fog', 'near a small village', 'in the city', 'along the coast', 'in the hills', 'by the water', 'in an old town', 'under the stars'];
const TIME = ['at sunset', 'at dawn', 'in winter', 'in autumn', 'after the rain', 'at noon', 'at dusk', 'in spring'];

const SHAPES = {
  portrait: [[3000, 4500], [3000, 4000], [3000, 3750]],
  landscape: [[3000, 2000], [3000, 2250], [3000, 1688]],
  square: [[3000, 3000]],
};

function hslToRgb(h, s, l) {
  const a = s * Math.min(l, 1 - l);
  const f = (n) => {
    const k = (n + h / 30) % 12;
    return 255 * (l - a * Math.max(-1, Math.min(k - 3, 9 - k, 1)));
  };
  return [f(0), f(8), f(4)];
}

const pick = (rnd, arr) => arr[Math.floor(rnd() * arr.length)];

// Records + image params, all from one seeded PRNG.
export function buildFixtures() {
  const rnd = mulberry32(SEED);
  const ids = new Set();
  const out = [];
  while (out.length < COUNT) {
    const id = 1000000 + Math.floor(rnd() * 9000000);
    if (ids.has(id)) continue;
    ids.add(id);
    const o = rnd();
    const orientation = o < 0.55 ? 'portrait' : o < 0.9 ? 'landscape' : 'square';
    const [width, height] = pick(rnd, SHAPES[orientation]);
    const hue = rnd() * 360;
    const hue2 = (hue + (rnd() - 0.5) * 120 + 360) % 360;
    const sat = 0.15 + rnd() * 0.75;
    const params = {
      c1: hslToRgb(hue, sat, 0.03 + rnd() * 0.42),
      c2: hslToRgb(hue2, sat * (0.5 + rnd() * 0.5), 0.45 + rnd() * 0.52),
      angle: rnd() * 2 * Math.PI,
      fx: 1 + rnd() * 3,
      fy: 1 + rnd() * 3,
      phase: rnd() * 2 * Math.PI,
      amp: 10 + rnd() * 25,
      sigma: 6 + rnd() * 6,
      seed: id,
    };
    const first = pick(rnd, FIRST), last = pick(rnd, LAST);
    const alt = `${pick(rnd, ADJ)} ${pick(rnd, SUBJECT)} ${pick(rnd, PLACE)} ${pick(rnd, TIME)}`;
    const small = renderRaw(64, Math.round((64 * height) / width), params);
    out.push({
      record: {
        id,
        author: `${first} ${last}`,
        author_url: `https://www.pexels.com/@${first.toLowerCase()}-${last.toLowerCase()}`,
        alt,
        width,
        height,
        orientation: orientationOf(width, height),
        ...deriveColors(small),
        likes: likesFor(id),
      },
      params,
    });
  }
  return out;
}

// ---- worker ----
async function renderJob({ id, width, height, params, force }) {
  for (const [size, w] of Object.entries(SIZES)) {
    const file = imagePath(size, id);
    if (!force && fs.existsSync(file)) continue;
    const h = Math.round((w * height) / width);
    const raw = renderRaw(w, h, params);
    const jpeg = await sharp(raw, { raw: { width: w, height: h, channels: 3 } })
      .jpeg({ quality: JPEG_QUALITY, mozjpeg: false })
      .toBuffer();
    await writeFileAtomic(file, jpeg);
  }
}

if (!isMainThread) {
  sharp.concurrency(1);
  parentPort.on('message', async (job) => {
    try {
      await renderJob(job);
      parentPort.postMessage({ ok: true, id: job.id });
    } catch (e) {
      parentPort.postMessage({ ok: false, id: job.id, error: String(e?.stack || e) });
    }
  });
} else if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const force = process.argv.includes('--force');
  const t0 = performance.now();
  const fixtures = buildFixtures();
  writePhotosJson(fixtures.map((f) => f.record));
  const kb = (fs.statSync(PHOTOS_JSON).size / 1024).toFixed(0);
  console.log(`photos.json: ${fixtures.length} records, ${kb} KB (${((performance.now() - t0) / 1000).toFixed(1)} s)`);

  for (const size of Object.keys(SIZES)) fs.mkdirSync(`${IMAGES_DIR}/${size}`, { recursive: true });
  // Feed order = array order, so the queue already puts pages 1-3 (first 90) first.
  const queue = fixtures.map(({ record, params }) => ({ id: record.id, width: record.width, height: record.height, params, force }));
  const total = queue.length;
  const nWorkers = Math.max(1, Math.min(os.availableParallelism(), total));
  let done = 0, failed = 0;
  console.log(`rendering ${total * 3} images with ${nWorkers} workers`);

  await new Promise((resolve) => {
    let active = nWorkers;
    for (let i = 0; i < nWorkers; i++) {
      const w = new Worker(fileURLToPath(import.meta.url));
      const next = () => {
        const job = queue.shift();
        if (!job) { w.terminate(); if (--active === 0) resolve(); return; }
        w.postMessage(job);
      };
      w.on('message', (m) => {
        done++;
        if (!m.ok) { failed++; console.error(`image ${m.id} failed: ${m.error}`); }
        if (done === 90) console.log(`first 3 feed pages ready (${((performance.now() - t0) / 1000).toFixed(1)} s)`);
        if (done % 100 === 0) console.log(`${done}/${total} photos (${((performance.now() - t0) / 1000).toFixed(1)} s)`);
        next();
      });
      w.on('error', (e) => { console.error('worker error', e); failed++; if (--active === 0) resolve(); });
      next();
    }
  });
  console.log(`done: ${done - failed}/${total} photos, ${failed} failed, ${((performance.now() - t0) / 1000).toFixed(1)} s`);
  if (failed) process.exitCode = 1;
}
