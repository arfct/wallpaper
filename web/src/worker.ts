/** The work too long for a frame: a texture's tile, and the wallpaper's picture at its full size. */
import { render, type Spec } from './core/color';
import { lay } from './core/curve';
import { png } from './core/png';
import { type Kind, shine, tile } from './core/texture';
import { applyWash } from './core/wash';

export type Job =
  | { kind: Kind; width: number }
  | { spec: Spec; w: number; h: number; photo?: Uint8ClampedArray<ArrayBuffer> };

/** A tile's values as red, green and blue from 1 to 255, 128 the middle. */
export interface TileBytes {
  w: number;
  h: number;
  bytes: Uint8Array<ArrayBuffer>;
}

addEventListener('message', async ({ data }: MessageEvent<Job>) => {
  if ('spec' in data) {
    const { spec, w, h, photo } = data;
    if (photo) {
      const px = applyWash(lay(photo, spec.curve, w, h), w, h, spec);
      shine(px, spec, w, h);
      postMessage(await png(px, w, h));
    } else postMessage(await png(render(spec, w, h), w, h));
    return;
  }
  const { w, h, values } = tile(data.kind, data.width);
  const bytes = new Uint8Array(w * h * 4);
  for (let i = 0; i < w * h; i++) {
    for (let k = 0; k < 3; k++) bytes[i * 4 + k] = Math.round(128 + 127 * values[i * 3 + k]);
    bytes[i * 4 + 3] = 255;
  }
  postMessage({ w, h, bytes } satisfies TileBytes, { transfer: [bytes.buffer] });
});
