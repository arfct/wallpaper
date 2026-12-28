import { expect, test } from 'vitest';
import { hues, linearP3 } from '../src/core/color';

test.each([0, 0.15, 0.5, 1])('hues %d vivid go all the way round in colors P3 holds', (vivid) => {
  const all = hues(vivid);
  expect(all[0].h).toBe(0);
  expect(all.at(-1)!.h).toBe(0);
  expect(all.at(-1)!.l).toBeCloseTo(all[0].l, 9);
  expect(all.at(-1)!.c).toBeCloseTo(all[0].c, 9);
  expect(hues(vivid, 90)[0]).toEqual(all[45]);
  expect(hues(vivid, 90).at(-1)).toEqual(all[45]);
  for (const color of all) {
    expect(Math.min(...linearP3(color)), `${color.h}`).toBeGreaterThan(-1e-6);
    expect(Math.max(...linearP3(color)), `${color.h}`).toBeLessThan(1 + 1e-6);
  }
});
