import { expect, test } from 'vitest';
import { drawn, fitted, moved, type Size, WHOLE, zoomed } from '../src/core/place';

const WIDE: Size = [400, 200];
const CANVAS: Size = [100, 200];

test('a whole photo covers the picture from its middle', () => {
  expect(drawn(WHOLE, WIDE, CANVAS)).toEqual([400, 200]);
  expect(fitted(WHOLE, WIDE, CANVAS)).toEqual(WHOLE);
});

test('no place leaves an edge of the picture uncovered', () => {
  expect(fitted({ x: 0, y: 0, zoom: 1 }, WIDE, CANVAS)).toEqual({ x: 0.125, y: 0.5, zoom: 1 });
  expect(fitted({ x: 1, y: 1, zoom: 2 }, WIDE, CANVAS)).toEqual({ x: 0.9375, y: 0.75, zoom: 2 });
});

test('it is from one to three times the size that covers', () => {
  expect(fitted({ ...WHOLE, zoom: 0.2 }, WIDE, CANVAS).zoom).toBe(1);
  expect(fitted({ ...WHOLE, zoom: 9 }, WIDE, CANVAS).zoom).toBe(3);
});

test('a drag moves the photo with the pointer', () => {
  expect(moved(WHOLE, 40, 0, WIDE, CANVAS).x).toBeCloseTo(0.4);
  expect(moved(WHOLE, 40, 90, WIDE, CANVAS).y).toBe(0.5);
});

test('what is under a pinch stays there', () => {
  const at: Size = [20, -30];
  const under = (place: typeof WHOLE) => {
    const [w, h] = drawn(place, WIDE, CANVAS);
    return [place.x + at[0] / w, place.y + at[1] / h];
  };
  const near = zoomed(WHOLE, 2, at, WIDE, CANVAS);
  expect(near.zoom).toBe(2);
  under(near).forEach((v, k) => {
    expect(v).toBeCloseTo(under(WHOLE)[k]);
  });
  // Past the end it stops, and what was under it still is.
  expect(zoomed(near, 9, at, WIDE, CANVAS).zoom).toBe(3);
});
