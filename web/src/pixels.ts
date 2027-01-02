/** Display P3 pixels to and from canvases, some of which hold only sRGB. Any thread can use these. */
import { clamp, decode, encode, P3_TO_SRGB, SRGB_TO_P3 } from './core/color';
import { bearing, drawn, fitted, type PhotoPlace, WHOLE } from './core/place';

const LINEAR = Float64Array.from({ length: 256 }, (_, i) => decode(i / 255));

function convert(px: Uint8ClampedArray, m: readonly number[]) {
  for (let p = 0; p < px.length; p += 4) {
    const [r, g, b] = [LINEAR[px[p]], LINEAR[px[p + 1]], LINEAR[px[p + 2]]];
    for (let k = 0; k < 3; k++) {
      px[p + k] = encode(clamp(m[k * 3] * r + m[k * 3 + 1] * g + m[k * 3 + 2] * b)) * 255;
    }
  }
}

function context(canvas: HTMLCanvasElement | OffscreenCanvas) {
  // Read back at once, so kept where it is quick to read.
  const ctx = canvas.getContext('2d', {
    colorSpace: 'display-p3',
    willReadFrequently: true,
  }) as CanvasRenderingContext2D | null;
  if (!ctx) throw new Error('no 2D canvas');
  return [ctx, ctx.getContextAttributes?.().colorSpace === 'display-p3'] as const;
}

export function put(
  canvas: HTMLCanvasElement | OffscreenCanvas,
  px: Uint8ClampedArray<ArrayBuffer>,
) {
  const [ctx, wide] = context(canvas);
  if (!wide) convert(px, P3_TO_SRGB);
  ctx.putImageData(
    new ImageData(px, canvas.width, canvas.height, wide ? { colorSpace: 'display-p3' } : undefined),
    0,
    0,
  );
}

/** `photo` scaled to cover `w` by `h`, with the part of it at `place` showing. */
export function cover(
  photo: ImageBitmap,
  w: number,
  h: number,
  place: PhotoPlace = WHOLE,
): Uint8ClampedArray<ArrayBuffer> {
  const canvas = new OffscreenCanvas(w, h);
  const [ctx, wide] = context(canvas);
  ctx.imageSmoothingQuality = 'high';
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, w, h);
  const at = fitted(place, [photo.width, photo.height], [w, h]);
  const [across, down] = drawn(at, [photo.width, photo.height], [w, h]);
  const [cos, sin] = bearing(at.turn);
  ctx.setTransform(cos, sin, -sin, cos, w / 2, h / 2);
  ctx.drawImage(photo, -at.x * across, -at.y * down, across, down);
  const { data } = ctx.getImageData(0, 0, w, h);
  if (!wide) convert(data, SRGB_TO_P3);
  // Lets go of its memory now: Safari caps what canvases may hold together.
  canvas.width = 0;
  return data as Uint8ClampedArray<ArrayBuffer>;
}
