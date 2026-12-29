/** A photo seen through a texture, which the apps don't have. */
import { expect, test } from 'vitest';
import { lay, needs } from '../src/core/curve';
import { read } from '../src/core/line';
import {
  behind,
  bendsBy,
  blursBy,
  KIND_KEYS,
  shine,
  start,
  tile,
  tileWidth,
} from '../src/core/texture';

const GRAY = 'gradient 0.80000 0.00000 0.000 0.40000 0.00000 0.000';
const [W, H, UNIT] = [120, 90, 1];
const spec = (rest: string) => {
  const made = read(`${GRAY} ${rest}`);
  if (!made) throw new Error(rest);
  return made;
};
/** A photo whose red is its column and green its row. */
function places(w: number, h: number) {
  const px = new Uint8ClampedArray(w * h * 4);
  for (let y = 0, p = 0; y < h; y++) for (let x = 0; x < w; x++, p += 4) px.set([x, y, 0, 255], p);
  return px;
}

test.each(KIND_KEYS)('%s moves the photo by its slopes, and flat leaves it alone', (kind) => {
  const photo = places(W, H);
  expect(behind(photo, spec(`texture ${kind} 0 1`), W, H, UNIT)).toEqual(photo);
  const look = spec(`texture ${kind} 1 1`);
  const texture = look.texture!;
  const px = behind(photo, look, W, H, UNIT);
  const { w: tw, h: th, values } = tile(kind, tileWidth(texture, UNIT));
  const [sx, sy] = start(kind, tw, th, W, H);
  const far = bendsBy(texture, UNIT);
  let off = 0;
  let count = 0;
  let moved = 0;
  for (let y = 32; y < H - 32; y++) {
    for (let x = 32; x < W - 32; x++) {
      const n = (((y + sy) % th) * tw + ((x + sx) % tw)) * 3;
      off += Math.abs(px[(y * W + x) * 4] - (x - values[n] * far));
      moved += Math.abs(px[(y * W + x) * 4] - x);
      count++;
    }
  }
  // A pixel is the mean of what it holds, so a steep one is a little off its middle's place.
  expect(off / count).toBeLessThan(1.5);
  expect(moved).toBeGreaterThan(0);
});

test('a photo turns back at its edges', () => {
  const look = spec('texture hammered 1 2');
  const texture = look.texture!;
  // The blur evens the turn itself, so only what is well past it is held to its place.
  const clear = 2 * blursBy(texture, UNIT)[0];
  const px = behind(places(W, H), look, W, H, UNIT);
  const { w: tw, h: th, values } = tile('hammered', tileWidth(texture, UNIT));
  const [sx, sy] = start('hammered', tw, th, W, H);
  let off = 0;
  let count = 0;
  for (let y = 0; y < H; y++) {
    for (let x = 0; x < W; x++) {
      const n = (((y + sy) % th) * tw + ((x + sx) % tw)) * 3;
      const from = x + 0.5 - values[n] * bendsBy(texture, UNIT);
      if (from > -clear && from < W + clear) continue;
      off += Math.abs(px[(y * W + x) * 4] + 0.5 - (from < 0 ? -from : 2 * W - from));
      count++;
    }
  }
  expect(count).toBeGreaterThan(100);
  expect(off / count).toBeLessThan(2);
});

test('a textured photo bends with its curve', () => {
  const look = spec('texture hammered 0.5 1 curve vertical 0.6');
  const photo = places(...needs(look.curve, W, H));
  const plain = lay(photo, look.curve, W, H);
  const px = behind(photo, look, W, H, UNIT);
  expect(px).not.toEqual(plain);
  let off = 0;
  for (let p = 1; p < px.length; p += 4) off += Math.abs(px[p] - plain[p]);
  expect(off / (W * H)).toBeLessThan(bendsBy(look.texture!, UNIT));
});

test('a texture lights the photo, and none leaves it alone', () => {
  const gray = () => new Uint8ClampedArray(W * H * 4).fill(128);
  const flat = gray();
  shine(flat, spec(''), W, H, UNIT);
  expect(flat).toEqual(gray());
  const lit = gray();
  shine(lit, spec('texture hammered 1 1'), W, H, UNIT);
  const reds = lit.filter((_, i) => i % 4 === 0);
  expect(Math.max(...reds)).toBeGreaterThan(135);
  expect(Math.min(...reds)).toBeLessThan(120);
});

test('a Highlight only lightens a photo, and lights nothing on a flat one', () => {
  const drawn = (rest: string) => {
    const px = new Uint8ClampedArray(W * H * 4).fill(100);
    shine(px, spec(rest), W, H, UNIT);
    return px;
  };
  expect(drawn('reflect 1')).toEqual(drawn(''));
  for (const slope of ['texture reeded 1 1', 'curve vertical 0.8']) {
    const plain = drawn(slope);
    const lit = drawn(`${slope} reflect 1`);
    expect(lit.every((v, i) => v >= plain[i])).toBe(true);
    expect(lit.some((v, i) => v > plain[i] + 20)).toBe(true);
  }
});

test('Mosaic shows one color of the photo in each square', () => {
  const look = spec('texture mosaic 1 2');
  const px = behind(places(W, H), look, W, H, UNIT);
  const { w: tw, h: th } = tile('mosaic', tileWidth(look.texture!, UNIT));
  const [sx, sy] = start('mosaic', tw, th, W, H);
  for (let y = 0; y < H; y++)
    for (let x = 0; x < W; x++) {
      // Eight pixels a square here, the line after it with it.
      if ((x + sx) % 8 === 0 || (y + sy) % 8 === 0) continue;
      const p = (y * W + x) * 4;
      // Within the rounding of a pixel read more than once.
      if (x) expect(Math.abs(px[p] - px[p - 4])).toBeLessThanOrEqual(1);
      if (y) expect(Math.abs(px[p + 1] - px[p + 1 - W * 4])).toBeLessThanOrEqual(1);
    }
});
