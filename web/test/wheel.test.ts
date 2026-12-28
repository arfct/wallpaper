import { expect, test } from 'vitest';
import { cusp, linearP3, maxChroma, pickColor } from '../src/core/color';
import { at, hueAt, placeOf, unturned, within } from '../src/core/wheel';

const HUES = Array.from({ length: 36 }, (_, i) => i * 10);

test.each(HUES)(
  'the disc of hue %i has white, black, gray and the purest color at its edges',
  (h) => {
    expect(at({ x: 0, y: 1 }, h).l).toBeCloseTo(1, 6);
    expect(at({ x: 0, y: -1 }, h).l).toBeCloseTo(0, 6);
    expect(pickColor(at({ x: -1, y: 0 }, h)).c).toBe(0);
    const purest = pickColor(at({ x: 1, y: 0 }, h));
    const { l, c } = cusp(h);
    expect(purest.l).toBeCloseTo(l, 4);
    expect(purest.c).toBeCloseTo(c, 2);
  },
);

test.each(HUES)('every color P3 holds at hue %i has a place, and the place has that color', (h) => {
  for (let l = 0.02; l < 0.99; l += 0.04) {
    for (let vivid = 0; vivid <= 1; vivid += 0.1) {
      const place = placeOf({ l, vivid, h });
      expect(Math.hypot(place.x, place.y)).toBeLessThanOrEqual(1 + 1e-9);
      const back = at(place, h);
      expect(back.l).toBeCloseTo(l, 6);
      expect(back.vivid).toBeCloseTo(vivid, 6);
    }
  }
});

test.each(HUES)('higher is lighter at hue %i, and every color is in P3', (h) => {
  for (let x = -0.8; x <= 0.8; x += 0.2) {
    let last = -1;
    for (let y = -0.59; y <= 0.59; y += 0.05) {
      const half = Math.sqrt(1 - y * y);
      const color = pickColor(at({ x: x * half, y }, h));
      expect(color.l).toBeGreaterThan(last);
      last = color.l;
      expect(color.c).toBeLessThanOrEqual(maxChroma(color.l, h) + 1e-9);
      expect(Math.min(...linearP3(color))).toBeGreaterThan(-1e-4);
    }
  }
});

test.each(HUES)('the purest color is beside hue %i on the ring', (h) => {
  const angle = (h / 180) * Math.PI;
  const beside = { x: Math.cos(angle), y: -Math.sin(angle) };
  expect(hueAt(beside)).toBeCloseTo(h, 6);
  const place = unturned(beside, h);
  expect(place.x).toBeCloseTo(1, 9);
  expect(place.y).toBeCloseTo(0, 9);
});

test('a point outside the disc comes to its edge, and the ring turns clockwise from the right', () => {
  expect(within({ x: 3, y: 4 })).toEqual({ x: 0.6, y: 0.8 });
  expect(hueAt({ x: 1, y: 0 })).toBeCloseTo(0);
  expect(hueAt({ x: 0, y: -1 })).toBeCloseTo(90);
  expect(hueAt({ x: -1, y: 0 })).toBeCloseTo(180);
  expect(hueAt({ x: 0, y: 1 })).toBeCloseTo(270);
});
