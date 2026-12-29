import { expect, test } from 'vitest';
import { shrinks, soften } from '../src/core/blur';

const [W, H] = [180, 140];
/** One bright block, which a blur spreads. */
function block() {
  const px = new Uint8ClampedArray(W * H * 4);
  for (let y = 60; y < 80; y++) for (let x = 80; x < 100; x++) px[(y * W + x) * 4] = 255;
  return px;
}

test('an even photo stays as it is, to its edges', () => {
  const even = new Uint8ClampedArray(W * H * 4).fill(200);
  const { px } = soften(even, W, H, 9, 4);
  for (let p = 0; p < px.length; p += 4) expect(px[p]).toBe(200);
});

test.each([
  [1, 1],
  [2, 2],
  [3.3, 3.3],
  [9, 3],
  [7, 7],
])('blurs by %d across and %d down', (across, down) => {
  const { px, w, h, shrunk } = soften(block(), W, H, across, down);
  expect(shrunk).toBe(shrinks(across, down));
  expect([w, h]).toEqual([Math.ceil(W / shrunk), Math.ceil(H / shrunk)]);
  let [sum, x1, x2, y1, y2] = [0, 0, 0, 0, 0];
  for (let y = 0; y < h; y++)
    for (let x = 0; x < w; x++) {
      const v = px[(y * w + x) * 4];
      const [px0, py0] = [(x + 0.5) * shrunk, (y + 0.5) * shrunk];
      sum += v;
      x1 += v * px0;
      x2 += v * px0 * px0;
      y1 += v * py0;
      y2 += v * py0 * py0;
    }
  // It stays where it was, and is as much wider as was asked, less what reading between its pixels adds.
  expect(x1 / sum).toBeCloseTo(90, 0);
  expect(y1 / sum).toBeCloseTo(70, 0);
  const own = (20 * 20 - 1) / 12;
  const later = (shrunk * shrunk - 1) / 6;
  const wide = (m1: number, m2: number) =>
    Math.sqrt(Math.max(m2 / sum - (m1 / sum) ** 2 - own + later, 0));
  expect(Math.abs(wide(x1, x2) - across) / across).toBeLessThan(0.08);
  expect(Math.abs(wide(y1, y2) - down) / down).toBeLessThan(0.08);
});
