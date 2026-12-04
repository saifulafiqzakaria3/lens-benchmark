// Colour derivations shared by both fixture generators.
// Input: a small raw RGB buffer (3 channels, 8 bit), e.g. a 64 px wide copy of the image.

export const BUCKETS = ['red', 'orange', 'yellow', 'green', 'turquoise', 'blue', 'violet', 'pink', 'brown', 'black', 'gray', 'white'];

const clamp255 = (n) => Math.max(0, Math.min(255, Math.round(n)));

export function toHex([r, g, b]) {
  return '#' + [r, g, b].map((c) => clamp255(c).toString(16).padStart(2, '0')).join('').toUpperCase();
}

const luminance = ([r, g, b]) => 0.2126 * r + 0.7152 * g + 0.0722 * b;

export function averageColor(raw) {
  let r = 0, g = 0, b = 0;
  const n = raw.length / 3;
  for (let i = 0; i < raw.length; i += 3) { r += raw[i]; g += raw[i + 1]; b += raw[i + 2]; }
  return [r / n, g / n, b / n];
}

// Deterministic k-means (k = 5) with luminance-quantile initialisation.
// Returns 5 colours sorted dark to light.
export function palette(raw, k = 5, iterations = 12) {
  const n = raw.length / 3;
  const px = new Float64Array(raw.length);
  for (let i = 0; i < raw.length; i++) px[i] = raw[i];

  const order = Array.from({ length: n }, (_, i) => i);
  const lum = order.map((i) => luminance([px[i * 3], px[i * 3 + 1], px[i * 3 + 2]]));
  order.sort((a, b) => lum[a] - lum[b] || a - b);
  let centroids = [];
  for (let c = 0; c < k; c++) {
    const idx = order[Math.min(n - 1, Math.floor(((c + 0.5) / k) * n))];
    centroids.push([px[idx * 3], px[idx * 3 + 1], px[idx * 3 + 2]]);
  }

  const cen = new Float64Array(k * 3);
  centroids.forEach((c, i) => cen.set(c, i * 3));
  const sums = new Float64Array(k * 4);
  for (let it = 0; it < iterations; it++) {
    sums.fill(0);
    for (let i = 0; i < n; i++) {
      const r = px[i * 3], g = px[i * 3 + 1], b = px[i * 3 + 2];
      let best = 0, bestD = Infinity;
      for (let c = 0; c < k; c++) {
        const dr = r - cen[c * 3], dg = g - cen[c * 3 + 1], db = b - cen[c * 3 + 2];
        const d = dr * dr + dg * dg + db * db;
        if (d < bestD) { bestD = d; best = c; }
      }
      sums[best * 4] += r; sums[best * 4 + 1] += g; sums[best * 4 + 2] += b; sums[best * 4 + 3]++;
    }
    for (let c = 0; c < k; c++) {
      const cnt = sums[c * 4 + 3];
      if (cnt) for (let j = 0; j < 3; j++) cen[c * 3 + j] = sums[c * 4 + j] / cnt;
    }
  }
  centroids = Array.from({ length: k }, (_, c) => [cen[c * 3], cen[c * 3 + 1], cen[c * 3 + 2]]);
  return centroids.sort((a, b) => luminance(a) - luminance(b)).map(toHex);
}

export function rgbToHsl([r, g, b]) {
  r /= 255; g /= 255; b /= 255;
  const max = Math.max(r, g, b), min = Math.min(r, g, b);
  const l = (max + min) / 2;
  if (max === min) return [0, 0, l];
  const d = max - min;
  const s = l > 0.5 ? d / (2 - max - min) : d / (max + min);
  let h;
  if (max === r) h = (g - b) / d + (g < b ? 6 : 0);
  else if (max === g) h = (b - r) / d + 2;
  else h = (r - g) / d + 4;
  return [h * 60, s, l];
}

export function colorBucket(rgb) {
  const [h, s, l] = rgbToHsl(rgb);
  if (l < 0.13) return 'black';
  if (l > 0.9) return 'white';
  if (s < 0.15) {
    if (l < 0.22) return 'black';
    if (l > 0.82) return 'white';
    return 'gray';
  }
  if ((h < 50 || h >= 345) && l < 0.42 && s < 0.75) return 'brown';
  if (h < 15 || h >= 345) return 'red';
  if (h < 40) return 'orange';
  if (h < 70) return 'yellow';
  if (h < 160) return 'green';
  if (h < 195) return 'turquoise';
  if (h < 255) return 'blue';
  if (h < 290) return 'violet';
  return 'pink';
}

export function orientationOf(width, height) {
  const r = width / height;
  if (r > 1.05) return 'landscape';
  if (r < 0.95) return 'portrait';
  return 'square';
}

export const likesFor = (id) => id % 5000;

// All derived colour fields from a small raw RGB buffer.
export function deriveColors(raw) {
  const avg = averageColor(raw);
  return { avg_color: toHex(avg), palette: palette(raw), color_bucket: colorBucket(avg) };
}
