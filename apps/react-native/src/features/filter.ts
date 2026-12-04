import { Skia, TileMode, type SkImage } from '@shopify/react-native-skia';
import { Image } from 'react-native';

// Sepia matrix from the spec, 4x5 row-major, alpha unchanged.
const SEPIA = [
  0.393, 0.769, 0.189, 0, 0,
  0.349, 0.686, 0.168, 0, 0,
  0.272, 0.534, 0.131, 0, 0,
  0, 0, 0, 1, 0,
];

export async function loadLabImage(): Promise<SkImage> {
  // Bundled asset, copied unchanged from assets/lab/lab-12mp.jpg by build.sh / `npm run sync-assets`.
  const uri = Image.resolveAssetSource(require('../../assets/lab/lab-12mp.jpg'))?.uri;
  if (!uri) throw new Error('lab image missing from bundle');
  const data = await Skia.Data.fromURI(uri);
  const encoded = Skia.Image.MakeImageFromEncoded(data);
  if (!encoded) throw new Error('decode failed');
  // Force the decode now (Skia decodes lazily) so the filter run does not include it.
  return encoded.makeNonTextureImage() ?? encoded;
}

// Blur (sigma 10) then sepia, on the GPU, into a full 4000 x 3000 offscreen surface.
export function runFilter(src: SkImage): SkImage {
  const w = src.width();
  const h = src.height();
  const surface = Skia.Surface.MakeOffscreen(w, h);
  if (!surface) throw new Error('no GPU surface');
  const blur = Skia.ImageFilter.MakeBlur(10, 10, TileMode.Clamp, null);
  const paint = Skia.Paint();
  paint.setImageFilter(Skia.ImageFilter.MakeColorFilter(Skia.ColorFilter.MakeMatrix(SEPIA), blur));
  surface.getCanvas().drawImage(src, 0, 0, paint);
  surface.flush();
  // An offscreen GPU snapshot cannot be drawn by the on-screen Canvas (different GPU context), so per
  // the RN Skia docs it is copied out with makeNonTextureImage(). This is the full 4000 x 3000 output.
  const out = surface.makeImageSnapshot().makeNonTextureImage();
  if (!out) throw new Error('filter readback failed');
  return out;
}
