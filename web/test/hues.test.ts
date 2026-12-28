import { expect, test } from 'vitest';
import { hues, linearP3 } from '../src/core/color';

test('the strip of hues goes all the way round in colors P3 holds', () => {
  const all = hues();
  expect(all[0].h).toBe(0);
  expect(all.at(-1)!.h).toBe(360);
  expect(all.at(-1)!.l).toBeCloseTo(all[0].l, 9);
  expect(all.at(-1)!.c).toBeCloseTo(all[0].c, 9);
  for (const color of all) {
    expect(Math.min(...linearP3(color)), `${color.h}`).toBeGreaterThan(-1e-6);
    expect(Math.max(...linearP3(color)), `${color.h}`).toBeLessThan(1 + 1e-6);
  }
});
