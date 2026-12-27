/** The curve and the lightboxes, which only the web version has so far. */
import { expect, test } from 'vitest';
import { render, type Spec } from '../src/core/color';
import { AXES, bendOf, type Curve, lay, meets, needs, type Spot, sheet } from '../src/core/curve';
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

const CURVES: Curve[] = AXES.flatMap((axis) =>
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
  // Bent all the way it is at a right angle to the screen.
  expect(Math.abs(right)).toBeCloseTo(Math.sin((Math.abs(curve.amount) * Math.PI) / 2));
  // How much of the sheet a little of the screen holds.
  const middling = meets(bend, 0.001)[0] / 0.001;
  const edge = (after - meets(bend, 0.999)[0]) / 0.001;
  if (curve.amount < 0) {
    // A hollow's middle is further off than its edge, so its pattern is smaller there.
    expect(middling).toBeGreaterThan(1.1);
    expect(edge).toBeLessThan(middling * 0.8);
  } else {
    // A bulge's edge falls away, without limit when it is bent all the way.
    expect(middling).toBeCloseTo(1, 2);
    expect(edge).toBeGreaterThan(curve.amount === 1 ? 15 : 1);
  }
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

test("a ball is edge-on along all of the screen's edge, and level in its middle", () => {
  const on = sheet({ axis: 'spherical', amount: 1 }, 40, 60);
  const lean = (x: number, y: number) => {
    const spot: Spot = [0, 0, 0, 0];
    on?.(x, y, spot);
    return Math.hypot(spot[2], spot[3]);
  };
  for (const [x, y] of [
    [0, 0],
    [20, 0],
    [40, 10],
    [33, 60],
    [0, 30],
    [40, 60],
  ]) {
    expect(lean(x, y)).toBeCloseTo(1);
  }
  expect(lean(20, 30)).toBeCloseTo(0);
});

test("a pillow's lines stay straight, and a ball's bow", () => {
  const across = (axis: Curve['axis'], y: number) => {
    const spot: Spot = [0, 0, 0, 0];
    sheet({ axis, amount: 0.8 }, 40, 60)?.(35, y, spot);
    return spot[0];
  };
  expect(across('pillow', 3)).toBeCloseTo(across('pillow', 30));
  expect(across('spherical', 3)).toBeGreaterThan(across('spherical', 30) + 1);
});
