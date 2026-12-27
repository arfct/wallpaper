/** Display P3 pixels to and from canvases, some of which hold only sRGB. */
import { clamp, decode, encode, P3_TO_SRGB, SRGB_TO_P3 } from './core/color';

const LINEAR = Float64Array.from({ length: 256 }, (_, i) => decode(i / 255));

function convert(px: Uint8ClampedArray, m: readonly number[]) {
  for (let p = 0; p < px.length; p += 4) {
    const [r, g, b] = [LINEAR[px[p]], LINEAR[px[p + 1]], LINEAR[px[p + 2]]];
    for (let k = 0; k < 3; k++) {
      px[p + k] = encode(clamp(m[k * 3] * r + m[k * 3 + 1] * g + m[k * 3 + 2] * b)) * 255;
    }
  }
}

function context(canvas: HTMLCanvasElement): [CanvasRenderingContext2D, boolean] {
  const ctx = canvas.getContext('2d', { colorSpace: 'display-p3' });
  if (!ctx) throw new Error('no 2D canvas');
  return [ctx, ctx.getContextAttributes?.().colorSpace === 'display-p3'];
}

export function put(canvas: HTMLCanvasElement, px: Uint8ClampedArray<ArrayBuffer>) {
  const [ctx, wide] = context(canvas);
  if (!wide) convert(px, P3_TO_SRGB);
  ctx.putImageData(
    new ImageData(px, canvas.width, canvas.height, wide ? { colorSpace: 'display-p3' } : undefined),
    0,
    0,
  );
}

/** `photo` scaled to cover `w` by `h` and centered. */
export function cover(photo: ImageBitmap, w: number, h: number): Uint8ClampedArray<ArrayBuffer> {
  const canvas = document.createElement('canvas');
  canvas.width = w;
  canvas.height = h;
  const [ctx, wide] = context(canvas);
  ctx.imageSmoothingQuality = 'high';
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, w, h);
  const scale = Math.max(w / photo.width, h / photo.height);
  const [across, down] = [photo.width * scale, photo.height * scale];
  ctx.drawImage(photo, (w - across) / 2, (h - down) / 2, across, down);
  const { data } = ctx.getImageData(0, 0, w, h);
  if (!wide) convert(data, SRGB_TO_P3);
  // Lets go of its memory now: Safari caps what canvases may hold together.
  canvas.width = 0;
  return data as Uint8ClampedArray<ArrayBuffer>;
}
