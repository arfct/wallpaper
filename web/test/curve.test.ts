/** The curve and the lightboxes, which only the web version has so far. */
import { expect, test } from 'vitest';
import { render, type Spec } from '../src/core/color';
import { bendOf, type Curve, lay, meets, needs } from '../src/core/curve';
import { read, write } from '../src/core/line';
import { KIND_KEYS } from '../src/core/texture';

const GRAY = 'gradient 0.80000 0.00000 0.000 0.40000 0.00000 0.000';
const [W, H] = [60, 120];
const draw = (rest: string) => render(read(`${GRAY}${rest}`) as Spec, W, H, 7, 1);
/** The mean of a picture's red over a part of it, `from` to `to` each way. */
function mean(px: Uint8ClampedArray, [x0, x1]: number[], [y0, y1]: number[]) {
  let sum = 0;
  for (let y = y0; y < y1; y++) for (let x = x0; x < x1; x++) sum += px[(y * W + x) * 4];
  return sum / ((x1 - x0) * (y1 - y0));
}
const [all, start, end] = [
  [0, W],
  [0, 12],
  [W - 12, W],
];

test('a curve and a lightbox are kept on the line', () => {
  const line = `${GRAY} texture seeded 0.700 1.000 curve horizontal -0.400 reflect 0.500`;
  expect(write(read(line) as Spec)).toBe(line);
  for (const bad of [
    'curve up 0.5',
    'curve vertical',
    'curve vertical x',
    'reflect',
    'reflect x',
  ]) {
    expect(read(`${GRAY} ${bad}`)).toBeUndefined();
  }
});

test('no curve and no lightbox is the plain picture', () => {
  for (const texture of ['', ' texture seeded 0.700 1.000']) {
    expect(draw(`${texture} curve vertical 0.000 reflect 0.000`)).toEqual(draw(texture));
  }
});

test('a bulge is lit on the side the light is, and a hollow on the other', () => {
  const [flat, out, hollow] = ['', ' curve vertical 0.7', ' curve vertical -0.7'].map(draw);
  const top = (px: Uint8ClampedArray) => mean(px, all, [0, 20]);
  const bottom = (px: Uint8ClampedArray) => mean(px, all, [H - 20, H]);
  expect(top(out)).toBeGreaterThan(top(flat) + 5);
  expect(bottom(out)).toBeLessThan(bottom(flat) - 5);
  expect(top(hollow)).toBeLessThan(top(flat) - 5);
  expect(bottom(hollow)).toBeGreaterThan(bottom(flat) + 5);
  const [wide, narrow] = [' curve horizontal 0.7', ' curve horizontal -0.7'].map(draw);
  expect(mean(wide, start, [40, 80])).toBeGreaterThan(mean(wide, end, [40, 80]) + 5);
  expect(mean(narrow, start, [40, 80])).toBeLessThan(mean(narrow, end, [40, 80]) - 5);
});

// Linen's threads lean too little to reach a panel.
test.each(KIND_KEYS.filter((kind) => kind !== 'linen'))(
  'a lightbox lights some of %s and not all of it',
  (kind) => {
    const [plain, boxed] = ['', ' reflect 1'].map((r) => draw(` texture ${kind} 1.000 1.000${r}`));
    const changed = plain.filter((v, i) => Math.abs(v - boxed[i]) > 8).length / (W * H * 3);
    expect(changed).toBeGreaterThan(0.01);
    expect(changed).toBeLessThan(0.98);
  },
);

const CURVES: Curve[] = (['vertical', 'horizontal'] as const).flatMap((axis) =>
  [-1, -0.4, 0.4, 1].map((amount) => ({ axis, amount })),
);

test.each(CURVES)('the sheet bends evenly from its middle: $axis $amount', (curve) => {
  const bend = bendOf(curve);
  if (!bend) throw new Error('flat');
  const [middle, , level] = meets(bend, 0);
  expect(middle).toBeCloseTo(0);
  expect(level).toBeCloseTo(0);
  const [before, , left] = meets(bend, -1);
  const [after, , right] = meets(bend, 1);
  expect(before).toBeCloseTo(-after);
  expect(left).toBeCloseTo(-right);
  expect(Math.sign(right)).toBe(Math.sign(curve.amount));
  expect(Math.abs(right)).toBeCloseTo(Math.sin((Math.abs(curve.amount) * 50 * Math.PI) / 180));
  // A bulge's pattern closes up toward its edge, and a hollow's opens.
  const near = meets(bend, 0.1)[0];
  const far = after - meets(bend, 0.9)[0];
  if (curve.amount > 0) expect(far).toBeGreaterThan(near);
  else expect(far).toBeLessThan(near);
});

test.each(CURVES)('a photo reaches every edge of the sheet: $axis $amount', (curve) => {
  const [w, h] = [40, 60];
  const [pw, ph] = needs(curve, w, h);
  // Its own column and row, as red and green.
  const photo = new Uint8ClampedArray(pw * ph * 4);
  for (let y = 0, p = 0; y < ph; y++)
    for (let x = 0; x < pw; x++, p += 4) photo.set([x, y, 0, 255], p);
  const px = lay(photo, curve, w, h);
  const at = (x: number, y: number) => [...px.slice((y * w + x) * 4, (y * w + x) * 4 + 2)];
  const [x, y] = at(w / 2, h / 2);
  expect(Math.abs(x - pw / 2)).toBeLessThanOrEqual(1);
  expect(Math.abs(y - ph / 2)).toBeLessThanOrEqual(1);
  // No edge is held for more than a pixel, so none of it smears.
  expect(at(2, h / 2)[0]).toBeGreaterThan(at(0, h / 2)[0]);
  expect(at(w / 2, 2)[1]).toBeGreaterThan(at(w / 2, 0)[1]);
});
