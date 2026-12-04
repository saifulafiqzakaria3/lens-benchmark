// npm test — needs fixtures (npm run fixtures:synthetic) for the image test.
import { test, before, after } from 'node:test';
import assert from 'node:assert/strict';
import fs from 'node:fs';
import WebSocket from 'ws';
import { createServer } from '../src/server.js';
import { PHOTOS_JSON, imagePath } from '../lib/paths.js';
import { BUCKETS } from '../lib/colors.js';

async function listen(opts) {
  const server = createServer({ log: false, ...opts });
  await new Promise((r) => server.listen(0, '127.0.0.1', r));
  return { server, base: `http://127.0.0.1:${server.address().port}` };
}
const close = (server) => new Promise((r) => { server.closeAllConnections?.(); server.close(r); });

let srv;
before(async () => {
  assert.ok(fs.existsSync(PHOTOS_JSON), 'fixtures missing: run npm run fixtures:synthetic first');
  srv = await listen({});
});
after(() => close(srv.server));

const HEX = /^#[0-9A-F]{6}$/;

test('/health shape', async () => {
  const res = await fetch(`${srv.base}/health`);
  assert.equal(res.status, 200);
  const body = await res.json();
  assert.equal(body.ok, true);
  assert.equal(typeof body.photos, 'number');
  assert.ok(body.photos > 0);
  assert.equal(body.profile, 'none');
});

test('/feed page 1 has 30 full records', async () => {
  const body = await (await fetch(`${srv.base}/feed?page=1&size=30`)).json();
  assert.equal(body.page, 1);
  assert.equal(body.size, 30);
  assert.equal(body.total, 1200);
  assert.equal(body.has_more, true);
  assert.equal(body.photos.length, 30);
  for (const p of body.photos) {
    assert.deepEqual(Object.keys(p).sort(), ['alt', 'author', 'author_url', 'avg_color', 'color_bucket', 'height', 'id', 'likes', 'orientation', 'palette', 'width'].sort());
    assert.ok(Number.isInteger(p.id) && p.id >= 1000000 && p.id <= 9999999, `id ${p.id}`);
    assert.equal(typeof p.author, 'string');
    assert.match(p.author_url, /^https:\/\/www\.pexels\.com\/@[a-z0-9-]+$/);
    assert.equal(typeof p.alt, 'string');
    assert.ok(Number.isInteger(p.width) && p.width > 0);
    assert.ok(Number.isInteger(p.height) && p.height > 0);
    assert.ok(['landscape', 'portrait', 'square'].includes(p.orientation));
    assert.match(p.avg_color, HEX);
    assert.equal(p.palette.length, 5);
    p.palette.forEach((c) => assert.match(c, HEX));
    assert.ok(BUCKETS.includes(p.color_bucket), p.color_bucket);
    assert.ok(Number.isInteger(p.likes));
  }
});

test('/feed default size, last page, out of range, bad input', async () => {
  const d = await (await fetch(`${srv.base}/feed`)).json();
  assert.equal(d.photos.length, 30);
  const last = await (await fetch(`${srv.base}/feed?page=40&size=30`)).json();
  assert.equal(last.photos.length, 30);
  assert.equal(last.has_more, false);
  const out = await (await fetch(`${srv.base}/feed?page=41&size=30`)).json();
  assert.deepEqual(out.photos, []);
  assert.equal(out.has_more, false);
  assert.equal((await fetch(`${srv.base}/feed?page=0`)).status, 400);
  assert.equal((await fetch(`${srv.base}/feed?size=81`)).status, 400);
});

test('/photos/{id} and 404', async () => {
  const first = (await (await fetch(`${srv.base}/feed?page=1`)).json()).photos[0];
  assert.deepEqual(await (await fetch(`${srv.base}/photos/${first.id}`)).json(), first);
  const res = await fetch(`${srv.base}/photos/1`);
  assert.equal(res.status, 404);
  assert.deepEqual(await res.json(), { error: 'not_found' });
});

test('/images returns JPEG with ETag, 304 on revalidate', async () => {
  const first = (await (await fetch(`${srv.base}/feed?page=1`)).json()).photos[0];
  for (const size of ['thumb', 'feed', 'full']) {
    assert.ok(fs.existsSync(imagePath(size, first.id)), `missing ${size} image for ${first.id}`);
    const res = await fetch(`${srv.base}/images/${size}/${first.id}.jpg`);
    assert.equal(res.status, 200);
    assert.equal(res.headers.get('content-type'), 'image/jpeg');
    assert.equal(res.headers.get('cache-control'), 'public, max-age=31536000, immutable');
    const etag = res.headers.get('etag');
    assert.ok(etag);
    const bytes = Buffer.from(await res.arrayBuffer());
    assert.equal(bytes[0], 0xff);
    assert.equal(bytes[1], 0xd8);
    const again = await fetch(`${srv.base}/images/${size}/${first.id}.jpg`, { headers: { 'If-None-Match': etag } });
    assert.equal(again.status, 304);
    assert.equal(again.headers.get('etag'), etag);
  }
  assert.equal((await fetch(`${srv.base}/images/feed/1.jpg`)).status, 404);
  assert.equal((await fetch(`${srv.base}/images/huge/${first.id}.jpg`)).status, 404);
});

test('/search filters', async () => {
  const t0 = performance.now();
  const body = await (await fetch(`${srv.base}/search?q=BEACH&orientation=portrait`)).json();
  assert.ok(performance.now() - t0 >= 115);
  assert.ok(body.photos.length > 0);
  for (const p of body.photos) {
    assert.equal(p.orientation, 'portrait');
    assert.ok(p.alt.toLowerCase().includes('beach') || p.author.toLowerCase().includes('beach'));
  }
  const blue = await (await fetch(`${srv.base}/search?color=blue`)).json();
  assert.ok(blue.photos.length > 0 && blue.photos.every((p) => p.color_bucket === 'blue'));
});

test('profile 3g adds >= 300 ms', async () => {
  const slow = await listen({ profile: '3g' });
  try {
    const t0 = performance.now();
    const res = await fetch(`${slow.base}/health`);
    const ms = performance.now() - t0;
    assert.equal((await res.json()).profile, '3g');
    assert.ok(ms >= 300, `took ${ms} ms`);
  } finally {
    await close(slow.server);
  }
});

test('WS /ticks yields >= 55 frames in 1 s with consecutive seq', async () => {
  const ws = new WebSocket(`${srv.base.replace('http', 'ws')}/ticks`);
  const frames = [];
  ws.on('message', (d) => frames.push(JSON.parse(d.toString())));
  await new Promise((r, j) => { ws.once('open', r); ws.once('error', j); });
  await new Promise((r) => setTimeout(r, 1000));
  ws.close();
  assert.ok(frames.length >= 55, `got ${frames.length} frames`);
  frames.forEach((f, i) => {
    assert.equal(f.seq, i);
    assert.equal(typeof f.t, 'number');
    assert.ok(f.v >= 0 && f.v <= 1);
  });
});
