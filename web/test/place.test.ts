import { readFileSync } from 'node:fs';
import { expect, test } from 'vitest';
import {
  bearing,
  drawn,
  fitted,
  moved,
  type PhotoPlace,
  pinched,
  type Size,
  WHOLE,
} from '../src/core/place';

const WIDE: Size = [400, 200];
const CANVAS: Size = [100, 200];

test('a whole photo covers the picture from its middle', () => {
  expect(drawn(WHOLE, WIDE, CANVAS)).toEqual([400, 200]);
  expect(fitted(WHOLE, WIDE, CANVAS)).toEqual(WHOLE);
});

test('no place leaves an edge of the picture uncovered', () => {
  expect(fitted({ ...WHOLE, x: 0, y: 0 }, WIDE, CANVAS)).toEqual({ ...WHOLE, x: 0.125 });
  expect(fitted({ ...WHOLE, x: 1, y: 1, zoom: 2 }, WIDE, CANVAS)).toEqual({
    ...WHOLE,
    x: 0.9375,
    y: 0.75,
    zoom: 2,
  });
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
  const near = pinched(WHOLE, 2, 0, at, WIDE, CANVAS);
  expect(near.zoom).toBe(2);
  under(near).forEach((v, k) => {
    expect(v).toBeCloseTo(under(WHOLE)[k]);
  });
  // Past the end it stops, and what was under it still is.
  expect(pinched(near, 9, 0, at, WIDE, CANVAS).zoom).toBe(3);
});

/** Where `at`, from the middle of the canvas, is on the photo. */
const on = (place: PhotoPlace, at: Size, image: Size, canvas: Size) => {
  const [w, h] = drawn(place, image, canvas);
  const [cos, sin] = bearing(place.turn);
  return [
    place.x + (cos * at[0] + sin * at[1]) / w,
    place.y + (cos * at[1] - sin * at[0]) / h,
  ] as const;
};

test('a turned photo covers every corner', () => {
  for (const image of [WIDE, [300, 900] as Size]) {
    for (let turn = -180; turn <= 180; turn += 7) {
      const place = fitted({ x: 0, y: 1, zoom: 1, turn }, image, CANVAS);
      for (const at of [
        [-50, -100],
        [50, -100],
        [-50, 100],
        [50, 100],
      ] as Size[]) {
        for (const v of on(place, at, image, CANVAS)) {
          expect(v).toBeGreaterThan(-1e-9);
          expect(v).toBeLessThan(1 + 1e-9);
        }
      }
    }
  }
});

test('a turn keeps what is between the fingers, and is held at a quarter', () => {
  const at: Size = [10, -20];
  const near = pinched(WHOLE, 2, 30, at, WIDE, CANVAS);
  expect(near.turn).toBe(30);
  const was = on(WHOLE, at, WIDE, CANVAS);
  on(near, at, WIDE, CANVAS).forEach((v, k) => {
    expect(v).toBeCloseTo(was[k]);
  });
  expect(pinched(WHOLE, 1, 3, at, WIDE, CANVAS).turn).toBe(0);
  expect(pinched(WHOLE, 1, 92, at, WIDE, CANVAS).turn).toBe(90);
  expect(pinched({ ...WHOLE, turn: 170 }, 1, 30, at, WIDE, CANVAS).turn).toBe(-160);
});

interface Case {
  start: PhotoPlace;
  image: Size;
  canvas: Size;
  times: number;
  by: number;
  at: Size;
  drag: Size;
  pinched: PhotoPlace;
  moved: PhotoPlace;
}
const cases = JSON.parse(readFileSync(new URL('place.json', import.meta.url), 'utf8')) as Case[];

test.each(cases)('the fixture the apps read: $times $by $at', (c) => {
  const near = (a: PhotoPlace, b: PhotoPlace) => {
    for (const key of ['x', 'y', 'zoom', 'turn'] as const) expect(a[key]).toBeCloseTo(b[key], 9);
  };
  near(pinched(c.start, c.times, c.by, c.at, c.image, c.canvas), c.pinched);
  near(moved(c.start, ...c.drag, c.image, c.canvas), c.moved);
});
