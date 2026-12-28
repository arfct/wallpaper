/** A light that was put somewhere, after the Swift's `WallpaperLightTests`. */
import { expect, test } from 'vitest';
import { render, type Spec } from '../src/core/color';
import { write } from '../src/core/line';
import { random } from '../src/core/palettes';
import { lampAt, shine } from '../src/core/texture';

const [W, H] = [80, 160];
const spec = (light?: Spec['light']): Spec => ({
  first: { l: 0.5, c: 0.1, h: 280 },
  gradient: false,
  bias: 0.5,
  texture: { kind: 'hammered', depth: 0.6, size: 1 },
  reflect: 0.6,
  light,
});

/** The mean value of the quarter of the picture at `right` and `low`. */
function mean(px: Uint8ClampedArray, right: boolean, low: boolean) {
  let sum = 0;
  for (let y = low ? H / 2 : 0; y < (low ? H : H / 2); y++)
    for (let x = right ? W / 2 : 0; x < (right ? W : W / 2); x++)
      for (let k = 0; k < 3; k++) sum += px[(y * W + x) * 4 + k];
  return sum / ((W * H * 3) / 4);
}

const QUARTERS = [false, true].flatMap((right) => [false, true].map((low) => ({ right, low })));
const colors = (light: Spec['light']) => render(spec(light), W, H, 1, 0.4);
function photo(light: Spec['light']) {
  const px = new Uint8ClampedArray(W * H * 4).fill(128);
  shine(px, spec(light), W, H, 0.4);
  return px;
}

test.each([colors, photo].flatMap((draw) => QUARTERS.map((q) => ({ ...q, draw, on: draw.name }))))(
  'a quarter is lightest with the light in it: $on, right $right, low $low',
  ({ right, low, draw }) => {
    const lit = (r: boolean, l: boolean) =>
      mean(draw([r ? 0.75 : 0.25, l ? 0.75 : 0.25]), right, low);
    const own = lit(right, low);
    for (const q of QUARTERS) {
      if (q.right === right && q.low === low) continue;
      expect(own).toBeGreaterThan(lit(q.right, q.low) + 2);
    }
  },
);

test('it goes with the surface and not the line', () => {
  const put = spec([0.2, 0.3]);
  expect(write(put)).toBe(write(spec()));
  expect(random(put).light).toEqual(put.light);
});

test('until it is moved it is at the left, where the gradient is lightest', () => {
  const down: Spec = {
    ...spec(),
    gradient: true,
    first: { l: 0.3, c: 0, h: 0 },
    second: { l: 0.9, c: 0, h: 0 },
  };
  expect(lampAt(down)).toEqual([0.12, 0.92]);
});
