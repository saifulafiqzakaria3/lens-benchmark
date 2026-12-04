// Deterministic synthetic "photo": two-colour gradient + soft low-frequency
// pattern + per-pixel gaussian noise. Rendered at any size from the same params,
// so the 64 px colour-analysis copy matches the real files.

export function mulberry32(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

// 1024 standard-normal samples, fixed seed.
const GAUSS = (() => {
  const rnd = mulberry32(12345);
  const t = new Float32Array(1024);
  for (let i = 0; i < 1024; i += 2) {
    const u = Math.max(rnd(), 1e-12), v = rnd();
    const m = Math.sqrt(-2 * Math.log(u));
    t[i] = m * Math.cos(2 * Math.PI * v);
    t[i + 1] = m * Math.sin(2 * Math.PI * v);
  }
  return t;
})();

// params: { c1:[r,g,b], c2:[r,g,b], angle, fx, fy, phase, amp, sigma, seed }
export function renderRaw(width, height, p) {
  const buf = Buffer.allocUnsafe(width * height * 3);
  const cos = Math.cos(p.angle), sin = Math.sin(p.angle);
  // Project corners to normalise t to [0,1].
  const proj = (x, y) => x * cos + y * sin;
  const corners = [proj(0, 0), proj(1, 0), proj(0, 1), proj(1, 1)];
  const tMin = Math.min(...corners), tRange = Math.max(...corners) - tMin || 1;
  const sx = new Float32Array(width), sy = new Float32Array(height);
  for (let x = 0; x < width; x++) sx[x] = Math.sin((x / width) * p.fx * 2 * Math.PI + p.phase);
  for (let y = 0; y < height; y++) sy[y] = Math.sin((y / height) * p.fy * 2 * Math.PI + p.phase * 0.7);
  const [r1, g1, b1] = p.c1, [r2, g2, b2] = p.c2;
  const dr = r2 - r1, dg = g2 - g1, db = b2 - b1;
  const sigma = p.sigma, amp = p.amp;
  let s = (p.seed ^ (width * 2654435761)) >>> 0 || 1;
  let o = 0;
  for (let y = 0; y < height; y++) {
    const ny = y / height;
    for (let x = 0; x < width; x++) {
      const t = (proj(x / width, ny) - tMin) / tRange;
      const wave = sx[x] * sy[y] * amp;
      // xorshift32: one draw gives three 10-bit noise indexes
      s ^= s << 13; s ^= s >>> 17; s ^= s << 5; s >>>= 0;
      const nr = r1 + dr * t + wave + GAUSS[s & 1023] * sigma;
      const ng = g1 + dg * t + wave + GAUSS[(s >>> 10) & 1023] * sigma;
      const nb = b1 + db * t + wave + GAUSS[(s >>> 20) & 1023] * sigma;
      buf[o++] = nr < 0 ? 0 : nr > 255 ? 255 : nr;
      buf[o++] = ng < 0 ? 0 : ng > 255 ? 255 : ng;
      buf[o++] = nb < 0 ? 0 : nb > 255 ? 255 : nb;
    }
  }
  return buf;
}
