/** The work too long for a frame: a texture's tile, and the wallpaper's picture at its full size. */
import { render, type Spec } from './core/color';
import { needs } from './core/curve';
import type { PhotoPlace } from './core/place';
import { png } from './core/png';
import { drawTile } from './core/surface';
import { behind, type Shape, shine } from './core/texture';
import { applyWash } from './core/wash';
import { cover } from './pixels';

export type Job =
  | { shape: Shape; from: number; to: number }
  | { spec: Spec; w: number; h: number; photo?: Blob; place?: PhotoPlace };

/** The rows of a tile from `from` down, their values as red, green and blue from 1 to 255, 128 the middle. */
export interface TileBytes {
  shape: Shape;
  from: number;
  bytes: Uint8Array<ArrayBuffer>;
}

/** The picture for a download. */
async function draw({ spec, w, h, photo, place }: Extract<Job, { spec: Spec }>): Promise<Blob> {
  if (!photo) return png(render(spec, w, h), w, h);
  const bitmap = await createImageBitmap(photo);
  const covering = cover(bitmap, ...needs(spec.curve, w, h), place);
  bitmap.close();
  const px = applyWash(behind(covering, spec, w, h), w, h, spec);
  shine(px, spec, w, h);
  return png(px, w, h);
}

addEventListener('message', async ({ data }: MessageEvent<Job>) => {
  if ('spec' in data) {
    // An error in a promise doesn't reach the page by itself.
    draw(data).then(postMessage, (error) => postMessage({ failed: String(error) }));
    return;
  }
  const { shape, from, to } = data;
  const { w, h, values } = drawTile(shape, from, to);
  const bytes = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    for (let k = 0; k < 3; k++) bytes[i * 4 + k] = Math.round(128 + 127 * values[i * 3 + k]);
    bytes[i * 4 + 3] = 255;
  }
  postMessage({ shape, from, bytes } satisfies TileBytes, { transfer: [bytes.buffer] });
});
