import { fileURLToPath } from 'node:url';
import path from 'node:path';
import fs from 'node:fs';

export const SERVER_DIR = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
export const FIXTURES_DIR = path.join(SERVER_DIR, 'fixtures');
export const PHOTOS_JSON = path.join(FIXTURES_DIR, 'photos.json');
export const IMAGES_DIR = path.join(FIXTURES_DIR, 'images');
export const SIZES = { thumb: 400, feed: 1080, full: 3000 };
export const JPEG_QUALITY = 82;

export const imagePath = (size, id, imagesDir = IMAGES_DIR) => path.join(imagesDir, size, `${id}.jpg`);

// One record per line: readable diffs, small file.
export function writePhotosJson(records, file = PHOTOS_JSON) {
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const text = '[\n' + records.map((r) => JSON.stringify(r)).join(',\n') + '\n]\n';
  const tmp = file + '.tmp';
  fs.writeFileSync(tmp, text);
  fs.renameSync(tmp, file);
}

// Write atomically so the server never serves a half-written JPEG.
export async function writeFileAtomic(file, buf) {
  const tmp = `${file}.${process.pid}.tmp`;
  await fs.promises.writeFile(tmp, buf);
  await fs.promises.rename(tmp, file);
}
