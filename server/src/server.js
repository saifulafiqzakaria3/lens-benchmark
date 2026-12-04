// Lens mock server. See spec/api.md.
// npm start [-- --profile none|4g|3g]   PORT env overrides 8080.
import http from 'node:http';
import fs from 'node:fs';
import crypto from 'node:crypto';
import { fileURLToPath } from 'node:url';
import { WebSocketServer } from 'ws';
import { PHOTOS_JSON, IMAGES_DIR, SIZES } from '../lib/paths.js';
import { mulberry32 } from '../lib/synthetic-image.js';

export const PROFILES = { none: 0, '4g': 50, '3g': 300 };
const SEARCH_DELAY_MS = 120;
const TICK_HZ = 60;
const TICK_SEED = 424242;

// ---- photos.json, reloaded when the file changes (generators may rewrite it) ----
function photoStore(file) {
  let photos = [], byId = new Map(), mtime = -1, checkedAt = 0;
  const load = () => {
    const now = Date.now();
    if (now - checkedAt < 1000) return;
    checkedAt = now;
    let st;
    try { st = fs.statSync(file); } catch { photos = []; byId = new Map(); mtime = -1; return; }
    if (st.mtimeMs === mtime) return;
    try {
      photos = JSON.parse(fs.readFileSync(file, 'utf8'));
      byId = new Map(photos.map((p) => [p.id, p]));
      mtime = st.mtimeMs;
    } catch (e) {
      console.error(`could not read ${file}: ${e.message}`);
    }
  };
  return {
    all() { load(); return photos; },
    get(id) { load(); return byId.get(id); },
  };
}

// ---- ETag cache keyed by path + mtime + size ----
const etags = new Map();
function etagFor(file, st, buf) {
  const key = `${file}:${st.mtimeMs}:${st.size}`;
  let tag = etags.get(key);
  if (!tag) {
    tag = '"' + crypto.createHash('sha1').update(buf).digest('base64url').slice(0, 27) + '"';
    etags.set(key, tag);
  }
  return tag;
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

function sendJson(res, status, body) {
  const data = JSON.stringify(body);
  res.writeHead(status, { 'Content-Type': 'application/json; charset=utf-8', 'Content-Length': Buffer.byteLength(data) });
  res.end(data);
}

function intParam(value, fallback) {
  if (value === null || value === '') return fallback;
  return /^-?\d+$/.test(value) ? Number(value) : NaN;
}

// ---- WebSocket ticks: seeded smooth random walk, drift-corrected 60 Hz ----
function startTicks(ws) {
  const rnd = mulberry32(TICK_SEED);
  let v = 0.5, vel = 0;
  const nextValue = () => {
    vel = vel * 0.92 + (rnd() - 0.5) * 0.004;
    v += vel;
    if (v < 0) { v = -v; vel = -vel; }
    if (v > 1) { v = 2 - v; vel = -vel; }
    v = Math.min(1, Math.max(0, v));
    return Math.round(v * 10000) / 10000;
  };
  const start = performance.now();
  const period = 1000 / TICK_HZ;
  let seq = 0, timer = null;
  const tick = () => {
    if (ws.readyState !== ws.OPEN) return;
    const now = performance.now();
    // Catch up if the event loop was late, so frame count tracks wall time.
    while (start + seq * period <= now) {
      ws.send(JSON.stringify({ seq, t: Date.now(), v: nextValue() }));
      seq++;
    }
    timer = setTimeout(tick, Math.max(0, start + seq * period - performance.now()));
  };
  tick();
  ws.on('close', () => clearTimeout(timer));
  ws.on('error', () => clearTimeout(timer));
}

export function createServer({ profile = 'none', photosFile = PHOTOS_JSON, imagesDir = IMAGES_DIR, log = true } = {}) {
  if (!(profile in PROFILES)) throw new Error(`unknown profile "${profile}" (use none, 4g or 3g)`);
  const delay = PROFILES[profile];
  const store = photoStore(photosFile);

  async function handle(req, res, url) {
    const method = req.method;
    const p = url.pathname;
    if (method !== 'GET' && method !== 'HEAD') return sendJson(res, 405, { error: 'method_not_allowed' });

    if (p === '/health') {
      await sleep(delay);
      return sendJson(res, 200, { ok: true, photos: store.all().length, profile });
    }

    if (p === '/feed') {
      await sleep(delay);
      const page = intParam(url.searchParams.get('page'), 1);
      const size = intParam(url.searchParams.get('size'), 30);
      if (!Number.isInteger(page) || page < 1 || !Number.isInteger(size) || size < 1 || size > 80) {
        return sendJson(res, 400, { error: 'bad_request' });
      }
      const all = store.all();
      const startIdx = (page - 1) * size;
      const photos = all.slice(startIdx, startIdx + size);
      return sendJson(res, 200, { page, size, total: all.length, has_more: startIdx + size < all.length, photos });
    }

    let m = p.match(/^\/photos\/(\d+)$/);
    if (m) {
      await sleep(delay);
      const photo = store.get(Number(m[1]));
      return photo ? sendJson(res, 200, photo) : sendJson(res, 404, { error: 'not_found' });
    }

    m = p.match(/^\/images\/(thumb|feed|full)\/(\d+)\.jpg$/);
    if (m) {
      await sleep(delay);
      const file = `${imagesDir}/${m[1]}/${m[2]}.jpg`;
      let st, buf;
      try {
        st = await fs.promises.stat(file);
        buf = await fs.promises.readFile(file);
      } catch {
        return sendJson(res, 404, { error: 'not_found' });
      }
      const etag = etagFor(file, st, buf);
      const headers = { ETag: etag, 'Cache-Control': 'public, max-age=31536000, immutable', 'Last-Modified': st.mtime.toUTCString() };
      const inm = req.headers['if-none-match'];
      if (inm && inm.split(',').some((t) => t.trim().replace(/^W\//, '') === etag || t.trim() === '*')) {
        res.writeHead(304, headers);
        return res.end();
      }
      res.writeHead(200, { ...headers, 'Content-Type': 'image/jpeg', 'Content-Length': buf.length });
      return res.end(method === 'HEAD' ? undefined : buf);
    }

    if (p === '/search') {
      await sleep(SEARCH_DELAY_MS + delay);
      const q = (url.searchParams.get('q') || '').trim().toLowerCase();
      const color = (url.searchParams.get('color') || '').trim().toLowerCase();
      const orientation = (url.searchParams.get('orientation') || '').trim().toLowerCase();
      const photos = store.all().filter((ph) =>
        (!q || ph.alt.toLowerCase().includes(q) || ph.author.toLowerCase().includes(q)) &&
        (!color || ph.color_bucket === color) &&
        (!orientation || ph.orientation === orientation));
      return sendJson(res, 200, { photos });
    }

    await sleep(delay);
    return sendJson(res, 404, { error: 'not_found' });
  }

  const server = http.createServer((req, res) => {
    const t0 = performance.now();
    const url = new URL(req.url, 'http://localhost');
    if (log) res.on('finish', () => console.log(`${req.method} ${url.pathname}${url.search} ${res.statusCode} ${(performance.now() - t0).toFixed(1)}ms`));
    handle(req, res, url).catch((e) => {
      console.error(e);
      if (!res.headersSent) sendJson(res, 500, { error: 'internal' });
      else res.destroy();
    });
  });

  const wss = new WebSocketServer({ noServer: true });
  server.on('upgrade', (req, socket, head) => {
    const { pathname } = new URL(req.url, 'http://localhost');
    if (pathname !== '/ticks') { socket.destroy(); return; }
    wss.handleUpgrade(req, socket, head, (ws) => {
      if (log) console.log(`WS /ticks open`);
      const t0 = performance.now();
      if (log) ws.on('close', () => console.log(`WS /ticks closed after ${((performance.now() - t0) / 1000).toFixed(1)}s`));
      startTicks(ws);
    });
  });
  server.on('close', () => { for (const c of wss.clients) c.terminate(); wss.close(); });
  return server;
}

function parseArgs(argv) {
  const out = { profile: 'none' };
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i];
    if (a === '--profile') out.profile = argv[++i];
    else if (a.startsWith('--profile=')) out.profile = a.slice('--profile='.length);
  }
  return out;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const { profile } = parseArgs(process.argv.slice(2));
  const port = Number(process.env.PORT) || 8080;
  let server;
  try {
    server = createServer({ profile });
  } catch (e) {
    console.error(e.message);
    process.exit(2);
  }
  server.listen(port, '0.0.0.0', () => {
    console.log(`lens server on http://0.0.0.0:${port} profile=${profile} (+${PROFILES[profile]} ms) sizes=${Object.keys(SIZES).join(',')}`);
  });
  server.on('error', (e) => { console.error(e.message); process.exit(1); });
}
